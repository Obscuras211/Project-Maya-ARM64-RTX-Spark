# Maya v1.1.86-arm64 — Windows on ARM, NVIDIA RTX Spark (N1X)

Upstream **v1.1.86**, built and run on **Windows 11 on ARM** with the NVIDIA RTX Spark SoC: a 20-core Grace CPU
(10 Cortex-X925 + 10 Cortex-A725, 1.7 GHz base / 4 GHz boost, 16 MB L3 + 16 MB L4) and a 6,144-core Blackwell GPU
(741 MHz / 2,346 MHz boost), 128 GB of unified LPDDR5X on a 256-bit bus at 300.8 GB/s, CUDA 13.5 ARM64.

Nothing here is a prebuilt binary: `START-MAYA.bat` (or `setup.py`) compiles every engine from this source on your
machine. No model math was changed — every edit is a compiler, toolchain, architecture-detection or
device-enumeration fix, and where a file has a vectorized path and a plain-C path, this port takes the plain-C one
rather than inventing arithmetic. [ARM64-changes.md](ARM64-changes.md) is the full list with the error strings to
recognise; [ARM64-session-log.md](ARM64-session-log.md) is how each was found.

## Running on this platform

- **A native ARM64 Python.** An x64 Python under emulation reports `ARM64` to `platform.machine()` while every wheel
  it installs is x64, so step 1 now reads the PE header's `Machine` field and refuses before a download.
- **clang-cl from Visual Studio's ARM64 LLVM** builds the ggml CPU backend; `/O1` on the two files whose COFF
  funclets do not survive `/O2`; OpenMP off for the vision engine.
- **The NPU is left alone.** It appears in `nvidia-smi` with no compute capability; the port drops that row instead
  of crashing on `[N/A]`. Its 55 TOPS is not what runs these models.
- **Models** live next to the checkout, in `..\Maya-data\models`, shared between builds — a new folder finds them
  with no copying.
- Tested working: GLM-5.3-Flash (Maya-S v2 and Maya-XS), Inkling 2 Mini (Maya-L), Ling-3.2-air (Maya-L),
  Hy4-Flash (Maya-L), DeepSeek-V4.1-Flash (Maya-XS), Qwen-3.8-Flash with pictures. **MiniMax-M3 is not ported.**

## Measured on this machine

From the logs the server writes itself — no bench harness between the request and the model. Full method, per-log
provenance and caveats in [ARM64-benchmarks.md](ARM64-benchmarks.md); reproduce with
`tools/arm64-speed-report.ps1 -Dir <run folder>`.

| model | quant | release | decode avg | median | best | prefill avg | requests |
|---|---|---|---|---|---|---|---|
| ling-3.2-air | Maya-L | 1.1.84 | **41.1** | 40.7 | 51.1 | 847 | 8 |
| inkling-2-mini | Maya-L | 1.1.86 | **43.5** | 53.0 | 54.8 | 1,365 | 2 |
| inkling-2-mini | Maya-L | 1.1.84 | **39.3** | 48.5 | 69.1 | 1,097 | 14 |
| glm-5.3-flash | Maya-XS iq1_s | 1.1.86 | **26.0** | 28.2 | 28.2 | 762 | 1 |
| glm-5.3-flash | Maya-XS iq1_s | 1.1.84 | **25.8** | 28.1 | 35.1 | 706 | 29 |
| hy4-flash | Maya-L | 1.1.84 | **25.2** | 23.1 | 34.4 | 615 | 8 |
| glm-5.3-flash | Maya-S v2 iq2_xxs | 1.1.84 | **20.6** | 21.4 | 22.3 | 729 | 6 |
| deepseek-v41-flash | Maya-XS | 1.1.84 | **16.1** | 14.2 | 21.8 | 493 | 6 |

The 1.1.86 pass so far is Inkling 2 Mini and GLM-5.3 Maya-XS; the 1.1.84 rows are kept as what they are instead of
standing in for the new build. Inkling's prefill is the server's prompt-read clock (the engine prints no prefill
rate of its own) and counts the whole prompt, so it is an upper bound; the long cold prompts are the ones to quote.

## What this release changes

**From upstream v1.1.82–v1.1.86**, the parts that matter on this box: Inkling 2 on Windows no longer stops at load
where the system will not pin every expert the GPU's memory holds; Inkling 2 Mini takes `--parallel` from the setup;
Inkling's GGUF load fix; answers with thinking off no longer print the reasoning; a Windows start fix; and for
Inkling 2 Small a smaller 129.7 GB file.

**From this fork:**

- *Inkling's new iq kernels are guarded to x86.* v1.1.86 added AVX-512/AVX2 kernels for IQ2_XXS / IQ2_XS / IQ1_S /
  IQ1_M outside any architecture test, so the file could not compile on ARM at all. They are kept and wrapped; on
  ARM64 the iq types take the exact scalar path they took before, unchanged.
- *The ds4 spin hint guards on the architecture first,* so both compilers take a hint that exists on their
  architecture (`__yield` on clang-cl ARM64, `_mm_pause` on x86) and upstream's own portability check can still read
  the guard. MSVC on Windows on ARM had been taking `_mm_pause`, which its `<intrin.h>` does not have.
- *About › Updates asks its two questions apart.* The fork's releases and upstream's were read inside one `try`, so
  any way the fork's side failed erased the row about upstream. A folder whose git origin is not GitHub now says it
  cannot tell which releases it follows instead of guessing at upstream's; a fork that has published nothing says so
  instead of "GitHub could not be reached"; a build published as a pre-release is found and marked; upstream's news
  is measured against what the folder runs and what it published, whichever is later. `MAYA_GITHUB_TOKEN` lifts the
  60-an-hour anonymous limit.
- *The speed baseline is in the tree* with the script that reads it out of the logs, because the four engines write
  speed lines in three dialects and one of them needs filtering before it means anything.

## Known on this platform

- **Inkling 2 Mini's first request can die with a cuBLAS internal error.** `cublasGemmEx(...): cuBLAS status 14` in
  the one-token-attention FP8-dequant path, exit code 1, engine restarted by the next request — which then works.
  Not the RAM: 71 GB of the 128 was free. The server's message blames RAM, which is the wrong lead here.
- `tools/test_setup_ling.py::test_the_template_is_the_official_text` fails on any Windows clone: the test hashes
  `tools/ling/chat_template.jinja` byte for byte and `.gitattributes` pins line endings for the frozen prompts but
  not that file, so `core.autocrlf` makes the hash move. With LF endings it matches. A checkout artifact, not a fault.
- Inkling logs no per-request prefill rate while every other engine does, so that column needs the progress clock.
- Upstream's `v1.1.86` tag ships `VERSION` reading 1.1.85, and the running server takes its version from that file:
  an install on that tag keeps offering an update it has already applied. This tag ships the version it is named for.

## Checking this build

`serve/test_update.py` 19 tests; the port's Python surface — the compiler and architecture guards, the CPU lanes'
setup paths, the Windows build path, the updater — 15 modules, all green on v1.1.86 except the line-ending test
above. The C++ that the port touches was checked against the real toolchain both ways: `clang-cl
--target=aarch64` takes the ARM path, `--target=x86_64` still compiles upstream's AVX-512.
