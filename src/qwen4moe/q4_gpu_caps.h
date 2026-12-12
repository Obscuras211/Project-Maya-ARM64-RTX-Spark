// SPDX-License-Identifier: LicenseRef-Maya-Attribution-1.0
// Project Maya - qwen4moe
//
// q4_gpu_caps.h - device-neutral hardware capability and scaling switch summary shared by host scheduling
// (q4_dev.h, q4_dev_backend.cpp, q4_dev_forward.cpp), CUDA/HIP launchers (gpu/q4_gpu.h, gpu/q4g_*.cu), and SYCL
// launchers (sycl/q4s_*.cpp). Host-only C++17 with no vendor headers.
//
// Shared environment switches:
//   MAYA_Q4_GPU_N_SM_OVERRIDE=<N>   test-only override of effective unit count (SMs / CUs / Xe-cores)
//   MAYA_Q4_GPU_SCALE=off|auto|on   enable adaptive >80-unit scaling paths (default: off; flips to auto after
//                                   RTX 5090 verification; GPUs <= 80 units stay bit-identical to v1.2.6 in auto)
//   MAYA_Q4_GPU_MOE_WIDE=0          the wide-row routed-expert MoE path off (v1.2.8's default is on)
// Both of the last two are also command-line flags - --gpu-scale and --moe-wide, q4_main.cpp - which win, and both
// are named on the backend's own log line, so a run says which kernels it actually used.

#pragma once

#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <cstring>

enum class q4_gpu_scale_mode : int {
    off       = 0,
    auto_mode = 1,
    on        = 2,
};

inline const char * q4_gpu_scale_mode_name(q4_gpu_scale_mode m) {
    switch (m) {
        case q4_gpu_scale_mode::off:       return "off";
        case q4_gpu_scale_mode::auto_mode: return "auto";
        case q4_gpu_scale_mode::on:        return "on";
    }
    return "off";
}

// A command-line setting of one of these, by whoever started the engine: -1 when the flag was not given, so the
// environment decides as before.  Flags rather than variables alone because a variable has to be set in the right
// window before every start, and a run that quietly did not have it set prints a speed number exactly like one that
// did - which is how a tuning comparison comes back meaningless.
inline int & q4_gpu_scale_cli() {
    static int v = -1;   // 0 off, 1 auto, 2 on
    return v;
}
inline int & q4_gpu_moe_wide_cli() {
    static int v = -1;   // 0 off, 1 on
    return v;
}

// Reads MAYA_Q4_GPU_SCALE (off | auto | on), or --gpu-scale when that was given. Default is off until high-SM (>80)
// scaling is verified on RTX 5090.
inline q4_gpu_scale_mode q4_gpu_scale_env() {
    if (q4_gpu_scale_cli() >= 0) {
        return (q4_gpu_scale_mode) q4_gpu_scale_cli();
    }
    const char * e = std::getenv("MAYA_Q4_GPU_SCALE");
    if (e == nullptr || *e == '\0') {
        return q4_gpu_scale_mode::off;
    }
    if (std::strcmp(e, "auto") == 0) {
        return q4_gpu_scale_mode::auto_mode;
    }
    if (std::strcmp(e, "on") == 0 || std::strcmp(e, "1") == 0) {
        return q4_gpu_scale_mode::on;
    }
    return q4_gpu_scale_mode::off;
}

// The decoupled wide-row routed-expert fast MoE path (gpu/q4g_backend.cu's decoupled zero-LDS dp4a): --moe-wide,
// else MAYA_Q4_GPU_MOE_WIDE, else on as v1.2.8 ships it.  One function so the kernels and the log line agree.
inline bool q4_gpu_moe_wide() {
    const int cli = q4_gpu_moe_wide_cli();
    if (cli >= 0) {
        return cli == 1;
    }
    const char * e = std::getenv("MAYA_Q4_GPU_MOE_WIDE");
    return e == nullptr || std::atoi(e) != 0;
}

// Reads MAYA_Q4_GPU_N_SM_OVERRIDE=<N> (test-only unit-count override). Returns 0 when unset or invalid.
inline int q4_gpu_n_sm_override_env() {
    const char * e = std::getenv("MAYA_Q4_GPU_N_SM_OVERRIDE");
    if (e == nullptr || *e == '\0') {
        return 0;
    }
    const int v = std::atoi(e);
    if (v <= 0) {
        return 0;
    }
    return v > 4096 ? 4096 : v;
}

struct q4_gpu_caps {
    int               n_cu           = 0;      // effective compute units / SMs (after MAYA_Q4_GPU_N_SM_OVERRIDE)
    int               hw_n_cu        = 0;      // real hardware compute units / SMs reported by the runtime
    int               warp           = 32;     // sub-group / warp width (16, 32, or 64)
    int               cc             = 0;      // CUDA compute capability major * 10 + minor (e.g. 70, 86, 120); 0 off CUDA
    int               cc_major       = 0;      // CUDA compute capability major; 0 off CUDA
    int               cc_minor       = 0;      // CUDA compute capability minor; 0 off CUDA
    size_t            smem_per_block = 0;      // default per-block shared memory / LDS, bytes
    size_t            smem_per_sm    = 0;      // max shared memory per SM / CU, bytes
    size_t            smem_optin     = 0;      // max opt-in shared memory per work-group, bytes
    size_t            l2_bytes       = 0;      // L2 / LLC / MALL cache size, bytes (0 when unknown)
    bool              has_sm80_mma   = false;  // true on CUDA cc >= 80 with sm_80+ MMA support
    q4_gpu_scale_mode scale_mode     = q4_gpu_scale_mode::off;
    bool              scale_enabled  = false;  // true when adaptive scaling is active on this device

    bool n_cu_overridden() const { return hw_n_cu > 0 && n_cu != hw_n_cu; }

    // Effective unit count for adaptive scaling planners: returns n_cu when scaling is enabled, 0 when off
    // (0 keeps v1.2.6 fixed launch heuristics unchanged).
    int scale_n_cu() const { return scale_enabled ? n_cu : 0; }

    // True when high-unit (>80 CU/SM) scaling branches should activate on this device.
    bool high_cu() const { return scale_enabled && n_cu > 80; }
};

// Normalizes hardware-probed fields and applies MAYA_Q4_GPU_N_SM_OVERRIDE and MAYA_Q4_GPU_SCALE.
inline q4_gpu_caps q4_gpu_caps_finalize(q4_gpu_caps c) {
    if (c.hw_n_cu <= 0) {
        c.hw_n_cu = c.n_cu;
    }
    const int ov = q4_gpu_n_sm_override_env();
    c.n_cu       = ov > 0 ? ov : c.hw_n_cu;
    if (c.cc > 0 && c.cc_major == 0) {
        c.cc_major = c.cc / 10;
        c.cc_minor = c.cc % 10;
    } else if (c.cc == 0 && c.cc_major > 0) {
        c.cc = c.cc_major * 10 + c.cc_minor;
    }
    if (c.smem_optin < c.smem_per_block) {
        c.smem_optin = c.smem_per_block;
    }
    if (c.cc >= 80) {
        c.has_sm80_mma = true;
    }
    c.scale_mode    = q4_gpu_scale_env();
    c.scale_enabled = (c.scale_mode == q4_gpu_scale_mode::on) ||
                      (c.scale_mode == q4_gpu_scale_mode::auto_mode && c.n_cu > 80);
    return c;
}
