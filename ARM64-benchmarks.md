# Project Maya v1.1.84 on Windows on ARM: measured speeds

Machine: HP OmniBook X, Windows 11 ARM64, NVIDIA RTX Spark N1X (6144-core Blackwell, 96 GB unified), CUDA 13.5 ARM64.
Every engine compiled from untouched source on this PC (setup.py step 2, clang-cl for the CPU backend).
Numbers are read out of the model logs the server writes, with no bench harness between the request and the model.

| model | quant | engine | context | requests | tokens | minutes | **decode avg** | median | 10th pct | best | decode (engine) | **prefill avg** | median | prefill runs | expert cache |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| deepseek-v41-flash | DeepSeek-V4.1-Flash-1017-GGUF | ds4 | not logged | 6 | 123,832 | 128.2 | **16.1** | 14.2 | 13.5 | 21.8 | n/a | **492.8** | 489.8 | 3 | 99.9 |
| glm-5.3-flash | Maya-XS-IQ1_S | maya | 131072 | 29 | 171,598 | 110.8 | **25.8** | 28.1 | 27.7 | 35.1 | 27.99 | **705.8** | 702.0 | 64 | 100.0 |
| glm-5.3-flash | maya-s-v2-iq2_xxs | maya | 32768 / 131072 | 6 | 192,918 | 155.8 | **20.6** | 21.4 | 21.3 | 22.3 | 21.51 | **729.0** | 721.0 | 11 | 100.0 |
| hy4-flash | hy4-flash-maya-l | hy4 | 131072 | 8 | 91,527 | 60.6 | **25.2** | 23.1 | 20.7 | 34.4 | n/a | **615.0** | 726.8 | 5 | 100.0 |
| inkling-2-mini | Maya-L | maya-ik2 | 262144 | 14 | 35,608 | 15.1 | **39.3** | 48.5 | 43.1 | 69.1 | n/a | **n/a** | n/a | 0 | 100.0 |
| ling-3.2-air | Ling-3.2-air-Maya-L | maya-ling | 131072 | 8 | 95,318 | 38.6 | **41.1** | 40.7 | 37.3 | 51.1 | 40.72 | **846.6** | 726.0 | 15 | n/a |

Each row is one log the server wrote in the run folder: `deepseek-v41-flash` from `maya-ds4.log`, `glm-5.3-flash` from `maya-maya-xs-iq1_s.log`, `glm-5.3-flash` from `maya-maya-s-v2-iq2_xxs.log`, `hy4-flash` from `maya-hy4-flash-maya-l.log`, `inkling-2-mini` from `maya-inkling-2-mini.log`, `ling-3.2-air` from `maya-ling-3.2-air-maya-l.log`.

## How each number is made

- **decode avg** - generated tokens divided by generation seconds over every completed request, so a long request counts for what it ran. Cancelled requests and ones that produced nothing are left out.
- **median / 10th pct / best** - over the per-request rates the server itself printed, so these say how steady it was rather than how much it did.
- **decode (engine)** - the engine's own stat: decode line where it writes one (GLM, Ling); it is the decode loop alone, without the server's framing.
- **prefill avg** - new prompt tokens divided by prompt seconds, counting only records that read 512 or more new tokens. A prompt served from the conversation cache reports a rate for the one token it had to read, and that is not a prefill speed.
- **prefill runs / skipped** - how many records cleared that bar and how many were too small to mean anything.
- **expert cache** - the hit rate the server reports on the line it ends a request with.

## What these numbers are not

- Not a sweep. Each model was run by hand for a while, so request counts are uneven and the contexts differ per model.
- Models were loaded and unloaded in one server; a run started while another model's weights still held VRAM runs slower than one on its own, and the logs show those overlaps.
- Prefill at a small prompt is dominated by fixed costs, which is why the small records are excluded rather than averaged in.
- `maya-cyber-frost.log`: left out of the table - all 1 of its requests were cancelled or produced no tokens, so it holds no speed to report.
- `maya-maya-s-v2-iq2_xxs.log`: 2 request(s) were cancelled or produced nothing and are excluded.
- `maya-inkling-2-mini.log`: this engine logs no per-request prefill rate, so prefill is not reported for it.
- `maya-inkling-2-mini.log`: 1 request(s) were cancelled or produced nothing and are excluded.

Reproduced with `tools/arm64-speed-report.ps1`, which reads a run folder's model logs: 

    powershell -File tools/arm64-speed-report.ps1 -Dir <run folder> -Md ARM64-benchmarks.md
