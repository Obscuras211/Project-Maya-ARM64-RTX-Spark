# Project Maya v1.1.84 / 1.1.86 / 1.2.8 on Windows on ARM: measured speeds

Machine: HP OmniBook X, Windows 11 ARM64, NVIDIA RTX Spark (N1X): 20-core Grace CPU (ARMv9.2, 10x Cortex-X925 + 10x Cortex-A725, 1.7 GHz base / 4 GHz boost, 16 MB L3 + 16 MB L4, 45 W configurable to 80 W), Blackwell GPU, 6,144 CUDA cores (741 MHz base / 2,346 MHz boost, fifth-generation tensor cores), 128 GB unified LPDDR5X on a 256-bit bus at 300.8 GB/s, and a 55 TOPS NPU that is left alone (it reports no CUDA compute capability). CUDA 13.5 ARM64.
Every engine compiled from untouched source on this PC (setup.py step 2, clang-cl for the CPU backend).
Numbers are read out of the model logs the server writes, with no bench harness between the request and the model.

| model | quant | maya | engine | context | requests | tokens | minutes | **decode avg** | median | 10th pct | best | decode (engine) | **prefill avg** | median | prefill runs | expert cache |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| deepseek-v41-flash | DeepSeek-V4.1-Flash-1017-GGUF | 1.1.84 | ds4 | not logged | 6 | 123,832 | 128.2 | **17.4** | 14.2 | 13.5 | 21.8 | n/a | **492.8** | 489.8 | 3 | 99.9 |
| deepseek-v41-flash | ds4 | 1.1.86 | ds4 | not logged | 8 | 88,468 | 62.1 | **28.1** | 18.5 | 15.1 | 38.7 | n/a | **394.8** | 188.0 | 4 | 99.8 |
| glm-5.3-flash | maya-xs-iq1_s | 1.1.86 | maya | 1048576 | 1 | 16,421 | 11.8 | **23.6** | 23.6 | 23.6 | 23.6 | 23.49 | **629.2** | 629.0 | 1 | 100.0 |
| glm-5.3-flash | DeepSeek-V4.1-Flash-1017-GGUF | 1.1.86 | maya | 32768 / 131072 / 1048576 | 19 | 266,818 | 245.8 | **18.5** | 19.8 | 18.4 | 22.3 | 19.78 | **139.0** | 432.0 | 25 | 100.0 |
| glm-5.3-flash | CYBER-FROST-3.8-PS | 1.1.86 | maya | not logged | 5 | 62,450 | 23.6 | **44.8** | 41.6 | 33.4 | 61.0 | n/a | **819.1** | 578.8 | 3 | 100.0 |
| glm-5.3-flash | maya-xs-iq1_s | 1.1.86 | maya | 131072 | 1 | 11,486 | 7.4 | **28.2** | 28.2 | 28.2 | 28.2 | 28.19 | **762.3** | 717.0 | 2 | 100.0 |
| glm-5.3-flash | Maya-XS-IQ1_S | 1.1.84 | maya | 131072 | 29 | 171,598 | 110.8 | **28.2** | 28.1 | 27.7 | 35.1 | 27.99 | **705.8** | 702.0 | 64 | 100.0 |
| glm-5.3-flash | maya-s-v2-iq2_xxs | 1.1.84 | maya | 32768 / 131072 | 6 | 192,918 | 155.8 | **21.5** | 21.4 | 21.3 | 22.3 | 21.51 | **729.0** | 721.0 | 11 | 100.0 |
| hy4-flash | hy4-flash-maya-m | 1.1.86 | hy4 | 98304 | 3 | 20,128 | 13.1 | **25.7** | 24.2 | 18.4 | 29.4 | n/a | **547.7** | 547.7 | 1 | n/a |
| hy4-flash | hy4-flash-maya-l | 1.1.84 | hy4 | 131072 | 8 | 91,527 | 60.6 | **26.2** | 23.1 | 20.7 | 34.4 | n/a | **615.0** | 726.8 | 5 | 100.0 |
| inkling-2-mini | inkling-2-mini | 1.1.86 |  | 262144 | 10 | 53,261 | 17 | **52.4** | 46.5 | 44.8 | 58.7 | n/a | **n/a** | n/a | 0 | 100.0 |
| inkling-2-mini | Maya-L | 1.1.86 | maya-ik2 | 262144 | 2 | 5,966 | 2.3 | **53.6** | 53.0 | 53.0 | 54.8 | n/a | **1,365.3** | 1,365.3 | 2 | 100.0 |
| inkling-2-mini | Maya-L | 1.1.84 | maya-ik2 | 262144 | 14 | 35,608 | 15.1 | **55.2** | 48.5 | 43.1 | 69.1 | n/a | **1,097.2** | 1,179.8 | 12 | 100.0 |
| ling-3.2-air | Ling-3.2-air-Maya-L | 1.1.84 | maya-ling | 131072 | 8 | 95,318 | 38.6 | **42.3** | 40.7 | 37.3 | 51.1 | 40.72 | **846.6** | 726.0 | 15 | n/a |
| qwen4-35b-a3b | UD-Q8_K_XL | 1.2.8 | qwen4moe | 131072 | 18 | 127,288 | 39.1 | **60.3** | 60.9 | 55.8 | 66.9 | 57.50 | **630.7** | 397.3 | 18 | n/a |

Each row is one log the server wrote in a run folder: `deepseek-v41-flash` v1.1.84 from `maya-ds4.log`, `deepseek-v41-flash` v1.1.86 from `maya-ds4.log`, `glm-5.3-flash` v1.1.86 from `maya-maya-xs-iq1_s.log`, `glm-5.3-flash` v1.1.86 from `maya-maya-s-v2-iq2_xxs.log`, `glm-5.3-flash` v1.1.86 from `maya-cyber-frost.log`, `glm-5.3-flash` v1.1.86 from `maya-maya-xs-iq1_s.log`, `glm-5.3-flash` v1.1.84 from `maya-maya-xs-iq1_s.log`, `glm-5.3-flash` v1.1.84 from `maya-maya-s-v2-iq2_xxs.log`, `hy4-flash` v1.1.86 from `maya-hy4-flash-maya-m.log`, `hy4-flash` v1.1.84 from `maya-hy4-flash-maya-l.log`, `inkling-2-mini` v1.1.86 from `maya-inkling-2-mini.log`, `inkling-2-mini` v1.1.86 from `maya-inkling-2-mini.log`, `inkling-2-mini` v1.1.84 from `maya-inkling-2-mini.log`, `ling-3.2-air` v1.1.84 from `maya-ling-3.2-air-maya-l.log`, `qwen4-35b-a3b` v1.2.8 from `maya-qwen4-ud-q8_k_xl.log`.

## How each number is made

- **decode avg** - generated tokens divided by generation seconds over every completed request, so a long request counts for what it ran. Cancelled requests and ones that produced nothing are left out. Generation seconds are taken from the rate each request printed, because the seconds printed on the done line are the whole request, prompt read included: dividing by those charges generation with prefill and reads a long prompt as a slower model.
- **minutes** - the wall clock the completed requests took, prompt read included, so it runs longer than tokens divided by decode avg would suggest.
- **median / 10th pct / best** - over the per-request rates the server itself printed, so these say how steady it was rather than how much it did.
- **decode (engine)** - the engine's own stat: decode line where it writes one (GLM, Ling); it is the decode loop alone, without the server's framing.
- **prefill avg** - new prompt tokens divided by prompt seconds, counting only records that read 512 or more new tokens. A prompt served from the conversation cache reports a rate for the one token it had to read, and that is not a prefill speed.
- **prefill from progress lines** - maya-ik2 prints no prefill rate, so its read is taken from the server's own eading the prompt: 8,192 of 16,885 tokens, 6 s so far lines, at the furthest point the answer starts. That clock includes tokenizing and is printed at intervals, so an ik2 prefill number is coarser than the engines that time the read themselves; failed requests are left out, not just cancelled ones.
- **prefill runs / skipped** - how many records cleared that bar and how many were too small to mean anything.
- **expert cache** - the hit rate the server reports on the line it ends a request with.

## What these numbers are not

- Not a sweep. Each model was run by hand for a while, so request counts are uneven and the contexts differ per model.
- Models were loaded and unloaded in one server; a run started while another model's weights still held VRAM runs slower than one on its own, and the logs show those overlaps.
- Prefill at a small prompt is dominated by fixed costs, which is why the small records are excluded rather than averaged in.
- `maya-cyber-frost.log` (v1.1.84): left out of the table - no completed request in it. 1 request(s) were cancelled or produced nothing; a model that was loaded and stopped without being asked anything leaves a log like this too.
- `maya-ling-3.2-air-maya-l.log` (v1.1.86): left out of the table - no completed request in it. 0 request(s) were cancelled or produced nothing; a model that was loaded and stopped without being asked anything leaves a log like this too.
- `maya-minimax-maya-xs.log` (v1.2.8): left out of the table - no completed request in it. 0 request(s) were cancelled or produced nothing; a model that was loaded and stopped without being asked anything leaves a log like this too.
- `maya-maya-s-v2-iq2_xxs.log` (v1.1.86): 4 request(s) were cancelled or produced nothing and are excluded.
- `maya-maya-s-v2-iq2_xxs.log` (v1.1.84): 2 request(s) were cancelled or produced nothing and are excluded.
- `maya-inkling-2-mini.log` (v1.1.86): this engine logs no per-request prefill rate, so prefill is not reported for it.
- `maya-inkling-2-mini.log` (v1.1.86): its prefill comes from the server's progress clock, which counts the whole prompt rather than the new tokens, so a multi-turn prompt that was mostly in the conversation cache reads faster than the weights allow. The figure is an upper bound; the long cold prompts in the log are the ones it is fair to quote.
- `maya-inkling-2-mini.log` (v1.1.84): its prefill comes from the server's progress clock, which counts the whole prompt rather than the new tokens, so a multi-turn prompt that was mostly in the conversation cache reads faster than the weights allow. The figure is an upper bound; the long cold prompts in the log are the ones it is fair to quote.
- `maya-inkling-2-mini.log` (v1.1.84): 1 request(s) were cancelled or produced nothing and are excluded.

## v1.2.16 on Windows on ARM: measured speeds (13 Dec 2026)

Benchmed with `START-MAYA.bat --bench` (greedy, thinking off, 3 x 256-token answers and 3 x 2K / 3 x 8K
prompts) on the RTX Spark N1X box, driver 621.47, CUDA 13.5, sm_121, 128 GB unified memory.  The biggest
quant that fits this machine is benched, so the ARM64 release carries a baseline worth beating.

| model | quant | maya | engine | context | decode tok/s | prefill 2K | prefill 8K | drafting |
|---|---|---|---|---|---|---|---|---|
| qwen4-35b-a3b | UD-Q8_K_XL | 1.2.16 | qwen4moe | 131072 | **69.0** (59.3-83.8) | 2,314 | 2,761 | mtp+lookup, 85% |
| qwen4-35b-a3b | FITQ-4.0bpw | 1.2.16 | qwen4moe | 131072 | **165.8** (143.0-194.5) | 4,139 | 3,886 | mtp+lookup, 85% |
| deepseek-v41-flash | Maya-XS (IQ1_S/IQ2_XXS + Engram Q6_K) | 1.2.16 | ds4 | 262144 | **40.0** (27.8-40.7) | 406 | 851 | DSpark, 86% |
| glm-5.3-flash | Maya-S v2 IQ2_XXS | 1.2.16 | maya | 131072 | **23.5** (23.4-23.7) | 645 | 787 | none |
| glm-5.3-flash | Maya-S v2 IQ2_XXS | 1.2.16 | maya | 32768 | **24.0** (23.9-24.2) | 649 | 787 | none |
| inkling-2-mini | Maya-L NVFP4 | 1.2.16 | ik2 | 131072 | **101.5** (74.0-125.2) | 1,303 | 1,316 | drafter, 68% |
| hy4-flash | Maya-L | 1.2.16 | hy4 | 131072 | **29.7** (23.5-29.8) | 660 | 734 | mtp+DFly2, 79% |
| ling-3.2-air | Maya-L | 1.2.16 | ling | 131072 | **67.5** (66.6-70.8) | 1,628 | 1,516 | drafter, 62% |
| minimax-m3.1-flash | Maya-XS | 1.2.8 | mm3 | 131072 | **13.6** (13.4-14.5) | 290 | - | none |

The MiniMax row is the v1.2.8 measurement, carried forward: the engine is unchanged in this range (3 commits
upstream, none on its CUDA path) and the model was not re-downloaded for this port, so it has not been
re-measured at 1.2.16.  MiniMax-M3.1-Flash works on this platform up to 192K context; beyond that the
host-pool limit still applies (see ARM64-changes.md).

Method notes, including the earlier measurements these rows sit against and why they are not all the same
kind of number, are in Maya-port/notes/v1.2.16-arm64--bench-record.md.

## v1.2.17 on Windows on ARM: measured speeds (15 Dec 2026)

Upstream v1.2.17 adds one thing that runs here: DeepSeek-V4.1-Flash-1214. Every other engine is unchanged in
this range and its v1.2.16 numbers above still stand (the Qwen4 engine was rebuilt on 1.2.17 and compiles
clean; it was not re-benched).  Ported by merging upstream forward rather than rebasing, so no fork commit was
edited and every earlier arm64 tag is still a fast-forward ancestor of this one.

| model | quant | maya | engine | context | decode tok/s | prefill 2K | prefill 8K | drafting |
|---|---|---|---|---|---|---|---|---|
| deepseek-v41-flash **1214** | Maya-XS | 1.2.17 | ds4 | 262144 | **39.0** (29.2-45.2) | 416 | 862 | DSpark, 87% |
| deepseek-v41-flash 1017 | Maya-XS | 1.2.17 | ds4 | 262144 | **40.6** (30.0-45.5) | 418 | 793 | DSpark, 85% |

Same box, same build, same prompts (all ten scenario hashes verified identical between the two runs), same
expert placement (`CPU lane 0.0% of the experts` on both): the new checkpoint is **speed-neutral** here, within
noise.  Quality was compared on the same three greedy scenarios plus the cross-domain reasoning probe used for
the Qwen4 quant comparison: both answered in the right format with no fabrication; 1017 was more accurate on
the Jung-astrology link, 1214 answered the "which pairs have no connection" question explicitly and hedged the
rest.  At one bit per weight, neither hallucinated outright.

One trap found and worth knowing: a pack built by v1.2.16 and left in place under v1.2.17 loads but loses its
drafter - `DSpark none, 32% of drafts accepted`, 19.6 tok/s instead of 40.6 - with no error.  The 1.2.17 packer
builds a different pack (48,529 tensors in 6 files, was 48,795 in 7).  `START-MAYA.bat` / About > Updates
re-runs setup and rebuilds it; only a hand-swapped binary keeps the stale one.  Fix by re-running --setup.

## v1.2.19 on Windows on ARM: measured speeds (16 Dec 2026)

Upstream v1.2.18 and v1.2.19 in one port: DeepSeek's shared-versus-carve-out memory rule on Linux AMD APUs (ds4_prompt_mem.hpp, MAYA_DS4_UMA_CAP) and GLM's Windows multi-GPU event wait (oversleep, trailing sleep, spin-count overflow), plus README rows for DeepSeek-V4.1-Flash-1214. Ten commits, 17 files, +415/-64 over v1.2.17. Merged forward onto windows-arm64-1.2.17 at 56eea86a, so every published tag stays a fast-forward ancestor of this one.

Engines rebuilt here, START-MAYA.bat --bench, greedy, thinking off, medians, DeepSeek and Qwen4 re-benched three times and the median of the three taken:

| engine | quant | v1.2.17 | v1.2.19 | prefill 2K / 8K |
|---|---|---|---|---|
| glm-5.3-flash | Maya-S v2 iq2_xxs, 128K | 23.5 | **24.1** | 646 / 786 |
| deepseek-v41-flash 1214 | Maya-XS, 256K | 39.0 | **38.2** | 399 / 833 |
| qwen4-35b-a3b | Q8XL, 128K | 72.1 | **68.0** | 2,141 / 2,447 |

Parity inside this box's noise floor on all three, which is the expected result: the GLM fixes are multi-GPU event waits and this machine has one GPU, and the DeepSeek rule concerns a Linux AMD carve-out. Both engines compile and run, and nothing regressed.

DeepSeek came up with `CPU lane 0.0% of the experts` and `DSpark on, 84% of drafts accepted`, so upstream's memory work did not change the N1X path; Qwen4 still plans through the unified rule (backend budget 97,320 MiB, 37,361 MiB resident) with wide on, scale auto:off. Setup reused the existing DeepSeek pack instead of rebuilding it and re-ran the drafter calibration on its own: 31.7 against 19.8 tokens/s (+60%).

Two upstream pull requests came out of this range: #1767 (Windows on ARM build, tools, device probe, x86-only guards; 13 files) and #1768 (Qwen4's unified-memory budget must not be capped by host MemAvailable; 1 file, +18/-3). The before-and-after for #1768 came from stripping this port back to plain upstream and adding one file at a time - a ladder that first misled us, because copying a file preserves its old timestamp and ninja declines to recompile it: four "no change" results were stale objects, not absent effects.
## v1.2.30 on Windows on ARM: NemoChonk (Mistral 5 Nano) on this box (18 Dec 2026)

Three sizes of `maya-nemochonk` (NemoChonk-Nano-95B-A7B-Preview: 95.2 B total, 6.7 B active, 512 experts
top-10, 40 blocks - 32 GDP plus 8 sparse-MQA - MTP built into the model).  `--bench`, greedy, thinking on.
Rows marked plain were measured with `--drafting off`.

| model | quant | maya | context | **decode** | range | prefill 2K | prefill 8K |
|---|---|---|---|---|---|---|---|
| Mistral 5 Nano | Maya-S (IQ2_M, 36 GB) | 1.2.30 | 1,024K | **60.5** | 52.3-115.9 | 1,384 | 1,115 |
| Mistral 5 Nano | Maya-M (IQ3_S, 42.8 GB) | 1.2.30 | 131K | **61.6** | 54.2-62.9 | 1,457 | 1,248 |
| Mistral 5 Nano | Maya-L (MXFP4, 55.8 GB) | 1.2.30 | 131K | **34.3** | 31.7-35.6 | 1,601 | 1,402 |
| Mistral 5 Nano | Maya-M (IQ3_S) | 1.2.29 | 131K | **42.3** plain | 42.3-42.4 | 1,502 | 1,289 |
| Mistral 5 Nano | Maya-L (MXFP4) | 1.2.29 | 131K | **25.5** plain | 25.4-25.7 | 1,617 | 1,403 |

Every expert of all 14,336 stays resident on the device at all three sizes (`expert_slots=14336 ram_slots=0`);
Maya-L holds all 40 layers, about 50.9 GiB.  Nothing spills to the host, so these are all-resident numbers.

**The smaller quants are the faster ones here, and not by a small margin.**  Maya-M runs about 1.8x Maya-L's
decode on the same box with the same engine, while Maya-L wins prefill.  Upstream sees the same inversion on an
AMD Gorgon Halo APU (their own note: "Maya-M `46.2 tok/s`, +50% MTP decode over Maya-L"), so it is a property of
the architecture and quant formats rather than of Windows on ARM.  The plain rows show why: with drafting off
the numbers repeat to within 1%, and the gap between the formats is visible there too.

For reference, the families already measured on this machine (each row on the release named, not re-run here):

| family | model / quant | maya | **decode** | prefill 2K |
|---|---|---|---|---|
| Qwen | qwen4-35b-a3b FITQ | 1.2.19 | **165.8** | 4,139 |
| Qwen | qwen4-35b-a3b Q8-XL | 1.2.19 | **68-72** | 2,000 |
| DeepSeek | deepseek-1017 Maya-S | 1.2.19 | **40.6** | 1,459 |
| DeepSeek | deepseek-1214 Maya-S | 1.2.19 | **38.2** | 1,536 |
| Inkling | inkling-1321 TuningFit | 1.2.19 | **101.5** | 2,930 |
| Ling | ling-3.2-air Maya-L | 1.2.19 | **67.5** | 1,628 |
| GLM | glm-5.3-flash Maya-XS | 1.2.19 | **30.5** | 1,050 |
| GLM | glm-5.3-flash Maya-S | 1.2.19 | **24.1** | 856 |
| Hy | hy4-flash Maya-L | 1.2.19 | **29.7** | 660 |
| MiniMax | minimax-m3.1-flash Maya-XS | 1.2.8 | **13.6** | 290 |
| Mistral | nemochonk Maya-M | 1.2.30 | **61.6** | 1,457 |

So Mistral 5 Nano sits between Qwen4-35B and DeepSeek-Flash in cost per token on this hardware, and it is the
first model here that runs all 1,048,576 tokens of context with every expert resident.

### Quality across the three quants

Four greedy prompts (planning with justification, arithmetic, a false-premise trap, a borderline-knowledge
question), identical text at every size, recorded in `Maya-port/quality/1230/` alongside the prompts and the
runner so the comparison can be repeated verbatim.

All three sizes: seven justified crossings; tau = 20 s, 5 tau = 100 s, I(0) = 1.2 mA; a clean refusal of the
Marie Curie Literature trap with the two real prizes named; and a Jung answer that keeps "documented interest"
separate from "astrology is validated".  **No difference in correctness between IQ2_M, IQ3_S and MXFP4 on this
suite** - only in phrasing and length.  Four prompts is a smoke test, not a quality benchmark; the KL figures in
the model card (Maya-M 0.0197 against the lossless Maya-L) are the real measure.

## v1.2.43 on Windows on ARM: the speed board (27 Dec 2026)

**The rule, so this stops being madness.**  A row's `maya` stamp changes only when something genuinely new from
that model ran on this box between the last port and this one.  Upstream v1.2.31-v1.2.43 touched no fast path any
other engine here uses - the DeepSeek and GLM work is multi-GPU and Linux/AMD, the Mistral spin hint and the
Qwen4 unified-pool rule are already upstream, nothing landed on Ling or MiniMax - so **this board is the v1.2.30
board copied forward**, with two exceptions: **Inkling**, the one engine this port changes code on (the `ik2` x3
AVX-512 guard), re-benched here; and **Hy4.1-Flash**, a model never measured on this machine, appended at the
bottom.  The other families were measured anyway this release; those numbers are recorded under the board with
their deltas and move no row.

Rows are grouped by family; within a family the sizes run small to large (XS, S, M, L, and the smaller quant
first where the sizes have names).

| family | model / quant | maya | **decode** | prefill 2K |
|---|---|---|---|---|
| Qwen | qwen4-35b-a3b FITQ | 1.2.19 | **165.8** | 4,139 |
| Qwen | qwen4-35b-a3b Q8-XL | 1.2.19 | **68-72** | 2,000 |
| DeepSeek | deepseek-1017 Maya-S | 1.2.19 | **40.6** | 1,459 |
| DeepSeek | deepseek-1214 Maya-S | 1.2.19 | **38.2** | 1,536 |
| Inkling | inkling-2-mini Maya-L NVFP4 | 1.2.43 | **109.1** | 1,347 |
| Ling | ling-3.2-air Maya-L | 1.2.19 | **67.5** | 1,628 |
| GLM | glm-5.3-flash Maya-XS | 1.2.19 | **30.5** | 1,050 |
| GLM | glm-5.3-flash Maya-S | 1.2.19 | **24.1** | 856 |
| Hy | hy4-flash Maya-L | 1.2.19 | **29.7** | 660 |
| MiniMax | minimax-m3.1-flash Maya-XS | 1.2.8 | **13.6** | 290 |
| Mistral | nemochonk Maya-M | 1.2.30 | **61.6** | 1,457 |
| Hy4.1 | hy4.1-flash Maya-S | 1.2.43 | **23.8** | 767 |
| Hy4.1 | hy4.1-flash Maya-M | 1.2.43 | **24.9** | 898 |
| Hy4.1 | hy4.1-flash Maya-L | 1.2.43 | **22.8** | 852 |

Three label drifts turned up while copying the old table.  They are left as the previous release published them
so the copy stays honest, and are worth fixing on the next pass: the Qwen FITQ row carries 1.2.19 here but 1.2.16
in the v1.2.16 board; the DeepSeek rows say `Maya-S` where the v1.2.16 and v1.2.17 boards say `Maya-XS`; and the
v1.2.30 Inkling row was labelled `inkling-1321 TuningFit` with prefill 2,930 while the measurement it carries
(101.5) is the `inkling-2-mini Maya-L NVFP4` run at 131K, whose prefill was 1,303.  The Inkling row above is
stamped with the configuration tonight's 109.1 was actually taken on, which is why its label and prefill move.

### Inkling on 1.2.43 - the only refreshed row

`maya.py --bench`, greedy, thinking off, 131K, KV fp8, drafter + prompt lookup: **78.9, 109.1, 111.0**
(`M-ik2-run1..3.txt`), prefill 2K 1,347 / 8K 1,373.  Against the 1.2.16 row (101.5, 1,303, 1,316): **decode
+7.5%, prefill +3-4%**.  The engine builds clean on 1.2.43 with the `ik2` x3 guard in place, and runs faster
here; that guard is the one upstream-facing code change in this port and it is the one row this release claims.

Note run 1: **78.9 with *higher* acceptance (77%) than the two faster runs (68-70%)**.  Two runs would have
published 110.05, three publish 109.1.  A headline row wants three runs, not one.

### Hy4.1-Flash in full - the three appended rows

| model | quant | maya | engine | context | decode tok/s | prefill 2K | prefill 8K | drafting |
|---|---|---|---|---|---|---|---|---|
| hy4.1-flash | Maya-S (IQ2_S) | 1.2.43 | hy4 | 262144 | **23.8** (17.6-36.8) | 767 | 920 | DFly2.1, 56% |
| hy4.1-flash | Maya-M (IQ3_XXS) | 1.2.43 | hy4 | 262144 | **24.9** (19.5-34.3) | 898 | 1,088 | DFly2.1, 60% |
| hy4.1-flash | Maya-L (IQ4_XS) | 1.2.43 | hy4 | 262144 | **22.8** (18.1-32.2) | 852 | 1,001 | DFly2.1, 58% |

Runs behind each: Maya-S 6 (19.3, 22.0, 23.3, 24.3, 25.0, 25.9 - spread **34%**), Maya-M 6 (23.8, 24.5, 24.6,
25.2, 25.8, 27.1 - 14%), Maya-L 4 (22.0, 22.1, 23.5, 23.8 - 8%).  The parenthesis is the union of the per-answer
ranges.  Maya-S's first published median was 24.3 on five runs until a sixth came back at 19.3; its prefill is
rock-solid (2K 755/759/766/768/770/786, 8K 910/918/918/921/923/928), so the ordering of the three is not noise -
but **Maya-S and Maya-L are not distinguishable from one another** and must not be read as a 4% apart.

**Hy4.1-Flash is a different model from the `Hy` row above**, not a newer build of it.  The 29.7 is Hy4-Flash
with an MTP block, which its own log chose at start-up (no drafting 17.06, DFly2 23.22, **MTP 39.31**);
Hy4.1-Flash has no MTP block to load (`n_mtp 0`, and its manifest ships none).  Reading a 23% regression out of
those rows side by side is the trap this note exists to prevent.  Maya-M is the size to run here: +9.2% decode
and +8.7% at 8K prefill over Maya-L, on 76.7 GB of VRAM.

### What the other families said when they were measured anyway

| re-measured on 1.2.43 | against the carried row | what it means |
|---|---|---|
| DeepSeek-1214, 256K, DSpark | 38.2 / 39.0 | 35.3 - **within noise**, prefill +6-7%; no row change |
| Qwen4 FITQ, 128K, engine-confirmed `spec=mtp+lookup mtp=1 lookup=1` | 165.8 | 156.5 - **-5.6%, inside the row's own 143.0-194.5 band** |
| Qwen4 UD-Q8_K_XL, same setting | 68.0 / 68-72 | 67.8 - **parity** |
| Mistral 5 Nano S/M/L at 1M | 60.5 / 61.6 / 34.3 | 67.8 / 64.5 / 36.3 - higher, but **not comparable**: the carried rows for M and L were measured at 131K, and the same engine reads 3.9% faster at 131K than at 1M, so the context change does most of that work |

Qwen4's prefill read +26% and +36% against the carried rows, which is nowhere near noise and is **not** a
speedup: those rows came from the server's own conversation logs, tonight's from `--bench`'s timed prompts.  A
number taken by a different method is neither a gain nor a loss, which is the whole argument for the rule at the
top of this board.

Two hazards found while rebuilding medians, either of which corrupts a table quietly:

- `maya-bench-results.txt` labels every default-drafting run `drafting on`, whether or not it also carried
  `--draft 7`, `--lookup off` or `--chunk 8192`.  Averaging that file by its label pools the flag experiments
  into the baseline; only the receipts (`K-*`, `T-*`, each writing its own `SETTING`) separate them.
- The run killed on 27 Dec testing `--pin-engram` left a genuine result line in that file - **decode 4.0
  (3.6-6.8), prefill 2K 57 / 8K 57** - the box thrashing on a 59 GB mlock against 30.4 GB of visible RAM.
  Never pool it.

### What the drafter is worth, and what the bench file does not prove

Maya-L was also run five times with no drafter resident: **16.1** decode (15.9-16.1) with prefill 840 / 1,000,
against **22.8** with it - **DFly2.1 is worth +42% on decode and costs nothing on prefill**.  The tell is the
accept rate each of those runs printed: all five said `drafting on, 31% of drafts accepted`, and that 31% is
prompt lookup, not the drafter.  The launcher's `drafting:` string is intent, not engine state; the engine is
the record - `drafter=1105844352`, `dfly2=1 draft=5`, `DFly2 kept 20 of 27 drafts` - so a row whose number
depends on drafting cites those lines.  The receipts `K-hy41-maya-*-256K-run*.txt` carry them in a
PROVENANCE block for exactly that reason.

`--model` does not choose which installed model `--bench` measures: the bench takes `configs()[0]`, the most
recently used config, so a run asked for Maya-M quietly measured Maya-S.  `--config <file>.json` is the flag
that names it, and every run here checks the `setup:` line of its own receipt against the flag that asked for
it.

Only Maya-L had a drafter-free control when these rows were first written.  The section after this one adds the
runs that were missing for Maya-M and Maya-S, the engine flags measured against all three sizes, and the
bandwidth arithmetic that explains the ordering.

## Is Hy4.1-Flash leaving anything on this machine? (27 Dec 2026, after the rows above)

The rows above looked wrong in two ways worth chasing: Maya-M measured faster than Maya-S, and accept sat at
56-60% where the old Hy row said 79%.  Both have answers, and neither is the arm64 port.

**The bandwidth answer, corrected the second time.**  One Hy4.1-Flash pass reads 16 of the 512 routed experts in
all 42 layers plus every dense, attention and output matrix: **9,445 MB a token at Maya-L, 8,815 at Maya-M,
7,213 at Maya-S**, counted from each pack's own `tensors.txt`.  The first version of this section turned those
numbers into "70%, 71% and 57% of the machine's ceiling" - which was wrong, because it divided by one weight
pass per generated token while DFly2.1 yields two to three tokens a pass.  The drafter-free runs are the clean
measure, one pass per token:

| size | experts in the pack | MB / token | no drafter | sustained | of 300.8 GB/s | with DFly2.1 |
|---|---|---|---|---|---|---|
| Maya-L | IQ4_XS 64.5 GB + Q5_K 11.6 GB | 9,445 | 16.1 | 148 GB/s | **49 %** | 22.8 |
| Maya-M | IQ3_XXS 43.9 GB + IQ4_XS 12.6 GB | 8,815 | 16.6 | 143 GB/s | **48 %** | 24.9 |
| Maya-S | IQ2_XXS 20.0 GB + IQ3_XXS 23.3 GB | 7,213 | 17.65 | 124 GB/s | **41 %** | 23.8 |

So none of the three is pinned against the memory system - half the machine is still free, where upstream's own
efficiency yardstick is 90% of the weight-read limit (its Gorgon Halo note).  That headroom is real, but it is
not quant-dependent, so it is not what orders the sizes.

**Where the bytes actually go: attention, not experts.**  The 2-bit-versus-4-bit ladder is real, but it governs
one bucket only.  Splitting each size's per-token read the same way (`tensors.txt`, 16 of 512 routed experts over
42 layers):

| per generated token | Maya-L | Maya-S | ratio |
|---|---|---|---|
| routed experts - the part the quant ladder changes | 2,437 MB | 1,385 MB | **1.76x** |
| attention (`attn_gate` and `attn_output` are 3072x16384 each, ~102 MB a layer x 42) | 5,179 MB | 4,085 MB | 1.27x |
| shared expert, output head, misc | 1,829 MB | 1,743 MB | 1.05x |
| **total** | **9,445 MB** | **7,213 MB** | **1.31x** |
| experts as a share of the token | **26 %** | **19 %** | - |

That is why "2 bit is double 4 bit" does not survive contact with this model: the experts are a quarter of the
read at Maya-L and a fifth at Maya-S, and attention is the larger half - Q8_0 at Maya-L, Q6_K at Maya-S, touched
by no part of the size ladder.  By the same arithmetic even Maya-XS, IQ2_XXS on every layer, predicts only
1.34x over Maya-L, which is exactly why measuring it is worth a download: land near 1.34x and the model is the
explanation; land near Maya-L's own rate and the expert path is the explanation, and there is a bug to report.

**Whether the ladder works at all.**  Bytes per token predict how much faster each step should be once nothing is
drafting: Maya-M 1.07x Maya-L, and Maya-S 1.31x Maya-L.  Measured drafter-free medians - Maya-L 16.1 (5 runs),
Maya-M 16.6 (2 runs), Maya-S 17.65 (2 runs, 18.3 and 17.0) - give 1.03x and 1.10x.  Expressed as "how much of the
speed its narrower rows entitle it to", **Maya-M converts about 43% of its advantage and Maya-S about 31%**,
which is the shape Amdahl predicts when roughly half a pass is not weight reads at all: 17 experts across 42
layers is 714 small GEMMs a token, and they do not get quicker because the rows got narrower.  So the ladder is
compressed rather than broken, and it is compressed hardest at the 2-bit end - the one place where this engine
 demonstrably leaves decode on the table, in a path x86 shares and the arm64 port never touches.

**Why the published rows then say M > S.**  The drafter is worth far more on M than on S - **+51% on Maya-M,
+42% on Maya-L, +35% on Maya-S** (against drafter-free medians 16.6, 16.1 and 17.65; two drafter-free runs each
for M and S, five for L) - and the engine agrees with the bench file on the size of that difference: accept 60%
across all six default Maya-M runs, 56% across all six default Maya-S runs, and the draft tallies point the same
way (`kept 20 of 27` on M, `kept 18 of 42` on S).  A ~7% trunk advantage times a drafting gain a third smaller is
how the ordering ends up inverted in the published rows.  What would be a real defect - a smaller quant
measuring slower with identical drafting on a *repeatable* basis - is not present: Maya-S leads Maya-M without a
drafter in both of its runs (18.3 and 17.0 against 16.4 and 16.8).

**How much of Maya-S's bytes advantage it actually converts.**  Byte-bound, Maya-S should decode 1.31x Maya-L.
With two drafter-free runs its measured ratio is **1.10x** (17.65 against 16.1) - about a third of what its
narrower rows entitle it to, not the "roughly 45%" the single earlier run suggested.  Maya-M, whose predicted
step is only 1.07x, delivers 1.03x.  So the compression is specific to the 2-bit mix: narrower rows are read
without the savings appearing, which is where the remaining decode is, and it is an expert-GEMM question that
x86 shares rather than an arm64 one.

**The 29.7 row, resolved from the manifests rather than argued.**  The legacy Hy4-Flash logs on this same box
(`Maya-port/logs/v1.1.84--up-1184/maya-hy4-flash-maya-l.log`) show the engine measuring all three drafting
choices at start-up and picking the MTP block:

```
drafting trial: no drafting      17.06 tokens/s
drafting trial: the DFly2 drafter 23.22 tokens/s
drafting trial: the MTP block     39.31 tokens/s   <- chosen; MTP kept 4381 of 5363 drafts
context 131072, 101.4 GB of VRAM (room_mtp=1)
```

`tools/hy4/download.json` lists that block for the legacy model - `mtp/Hy4-Flash-mtp-BF16.gguf` 7.49 GB and
`mtp/Hy4-Flash-mtp-Q3_K.gguf` 1.69 GB.  `tools/hy4/download_41.json` has **no `mtp` and no `mtp_q3k` key at
all**, which is why `hy4.txt` says `n_mtp 0`: Hy4.1-Flash ships no MTP block, so DFly2.1 is the only drafter it
has and 39.3 is not a ceiling this model can be measured against.  The two runs were not the same footprint
either - 101.4 GB at 131K with an MTP block resident against 256K without one.

One reading worth un-learning: the file names say `Maya-S-IQ2_S`, but the pack's expert tensors are IQ2_XXS on
layers 1-23 and IQ3_XXS on 24-41, exactly as the manifest's `about` string says.  Nothing here is IQ2_S, and the
`wire16` latent paths gated on IQ2_XXS/IQ3_XXS/IQ4_XS in `hy4_model.cu` include every type these packs use, so
that turned out to be nothing.  It is also worth recording that those gates are host-split paths at `T >= 256`
and this machine ran `tp=0 tp_n=1` with every expert resident, so they were not on the measured path at all.

### "Then run it with MTP" - there is no MTP to run

The obvious question after the 39.31 tok/s line above is why Hy4.1-Flash was not simply measured with its MTP
block.  It cannot be, and four independent checks agree:

- The engine, asked directly (`--drafting mtp`, receipt `T-hy41-maya-s-mptonly-run1`):
  `no MTP draft block in this model's files: decoding without drafts (--mtp has nothing to load)` -
  `drafter=0`, accept 14% (prompt lookup alone), decode 17.4, i.e. the drafter-free rate it should be.
- `maya.py`'s own offer for Hy4.1: `hy4_mtp_entries()` returns **[] for all four sizes** (`41-maya-xs/-s/-m/-l`)
  because `tools/hy4/download_41.json` carries no `mtp` and no `mtp_q3k`, where the legacy
  `tools/hy4/download.json` lists `Hy4-Flash-mtp-BF16.gguf` (7.49 GB) and `Hy4-Flash-mtp-Q3_K.gguf` (1.69 GB).
- The model repository `peasantsmith/Hy4.1-Flash-Maya-GGUF` holds `Engram/`, the five size folders,
  `drafter/Hy4.1-Flash-drafter.dfly2`, `refusal-directions/` and `vision/` - **no `mtp/` folder**, while the
  legacy Hy4-Flash repo has one.
- Nothing on disk: no Hy MTP file anywhere in this workspace (the only MTP model file is Qwen4's 1.87 GB block),
  and the three Hy4.1 packs each contain **0 MTP tensors against 92 `dfly` tensors**.

So the MTP-era numbers belong to Hy4-Flash alone, and DFly2.1 is the only drafter Hy4.1-Flash has.  Getting an
MTP block for it would mean training one (Tencent's AngelSpec is what produced the `hy4_angelspec_draft`
repositories) or asking Maya to publish one - a model project, not a port item.  One external figure backs up
the byte arithmetic rather than the engine being at fault: Tencent describes Hy4.1-Flash as **220 B parameters
with 12 B activated a token**, and 12 B at Maya-M's 3-bit mix is the 8.8 GB per token counted from
`tensors.txt`.  Qwen4-35B-A3B, measured at 156.5 tok/s on this same box the same week, activates 3 B - a quarter
as many parameters per token - which is most of the reason one machine carries a 156 tok/s row and a 25 tok/s
row at once.

**Accept rate.**  `hy4.txt` says `n_mtp 0`: Hy4.1-Flash has no MTP block, so the legacy row's 79% was
mtp+DFly2 on a different model measured from server logs, not a ceiling this one should reach.  56-60% is
DFly2.1 alone, and `dfly_tokens 7` in the pack is a maximum, not the running length - the engine runs
`draft=5`.

### Flags measured, not assumed (receipts `T-hy41-*` in user-scratch\receipts)

| setting | Maya-L | Maya-M | Maya-S | verdict |
|---|---|---|---|---|
| setup default (the rows above) | 22.8 | 24.9 | 23.8 | published |
| `--draft 7` | **19.7** (-14%) | **21.3** (-15%) | **21.6** (-11%) | no |
| `--lookup off` | 22.3 | 26.5 / 25.0 | 22.2 / 23.6 | not shown here |
| `--chunk 8192` | - | 25.3 / 25.1, **8K 1,145 / 1,135** | 22.8 / 22.9, **8K 965 / 958** | worth it, prefill only |
| drafter off | 16.0 | 16.4 / 16.8 | 18.3 | control |

- `--chunk 8192` is the one reproducible gain: setup's auto rule caps at 4096, and going to 8192 bought
  **+4 to +5% on 8K prefill** on both sizes, twice each, with decode unchanged.  It does not move the rows above,
  which are the default a user gets.
- Upstream's notes report `--draft 7` winning 6-14% on AMD and V100 hardware.  Here it loses 11-15% on all three
  sizes and pushes accept from 56-60% down to 50-51%: longer drafts cost more verify passes than they recover on
  a memory ceiling this tight.  A machine-specific divergence, not something to file.
- `--lookup off` looked like +6.4% on Maya-M from one run; the repeat came back at +0.4% and Maya-S was below
  baseline both times, so it is not claimed.
- **`--pin-engram` must not be set on this box.**  The Engram table is 59 GB and Windows sees only 30.4 GB of
  RAM here - the CUDA pool holds the rest - and the pin attempt left `maya-hy4` wedged for 39 minutes until it
  was killed.  Its neighbours are no better: `HY4_ENGRAM_LRU_MB=4096` grew the row cache 64-fold (627,184 rows
  to 40,139,880) and moved the hit rate from 79.9% to 80.2% with decode unchanged, and `HY4_EG_POPULATE=1` did
  nothing either.  Engram misses are not what limits decode on Hy4.1; the weight reads are.  Worth one line
  upstream, since the launcher never sets any of these and the 64 MB default is sized for a tight-RAM host.

Nothing in these rows touches the EXL3 expert lane either - that lane belongs to `maya-ik2`, which is why an
arm64 build guard mentioned EXL3 while DeepSeek never needed it.
### Conversation, not bench: what this box actually feels like (27 Dec 2026, 3 turns x 3 sizes)

**Not rows.**  This subsection measures a different workload - multi-turn chat at the shipped flags - and is not
to be copied into the release table above, which stays the published number for the bench workload.

Everything above is `--bench` - three fixed questions, 256 greedy tokens each. A conversation is a different
workload, and what changes is the drafter's acceptance rate, not the model's size.  Same three turns at every
size, one session, history carried, greedy, thinking off (`user-scratch\hy41-conv.ps1`): an on-call triage
question about a drafter that doubled p95 latency while lifting tokens/s; a "using only what you wrote above"
follow-up asking for one flag to toggle; and a colleague's false premise - "the 2-bit build must decode about
twice as fast as the 4-bit one".

Decode, taken from the engine's own per-request lines (mean of the three turns, median in brackets), with DFly2
acceptance:

| size | shipped default (draft 5, floor 0.55) | drafting off | `--draft 2 --draft-floor 0.75` |
|---|---|---|---|
| Maya-S | **11.4** [11.7] ?? accepted 22-23% | 17.9 [17.7] | **18.7** [18.9] ?? accepted 47-70% |
| Maya-M | **11.4** [11.6] ?? accepted 19-25% | 16.5 [16.7] | 16.4 [15.9] ?? accepted 45-69% |
| Maya-L | **14.6** [11.9] ?? accepted 24-47% | 16.5 [16.1] | 15.6 [14.7] ?? accepted 45-68% |

- **In ordinary conversation DFly2.1 as configured is a loss on every size**: -36% on Maya-S, -31% on Maya-M,
  and -11% on Maya-L, whose mean is flattered by one turn that drafted at 47% (its median, 11.9, puts it with the
  other two).  Only a fifth to a quarter of drafts survive, and a rejected block still pays for its five draft
  layers.  A person chatting with any Hy4.1 size on this machine is getting on the order of **11 tok/s, not the
  23-25 in the rows above** - the rows are still correct for what they measure, which is what a fresh install
  does on the bench's own questions.
- Reading the same engine lines from a bench run of Maya-S: accepted 43, 52, 43 and 78%, running 19.25 to 28.67
  tok/s.  Same engine, same resident drafter (`the DFly2.1 drafter (drafts): 5 layers ... 1.11 GB on GPU 0`),
  different text.  Acceptance is a property of the conversation, not of the build.
- **Gating recovers it**: `--draft 2 --draft-floor 0.75` gives +64% on Maya-S, +44% on Maya-M and +7% on Maya-L
  against the shipped flags, and lands within a few percent of running with no drafter at all (+4%, -1%, -5%).
  On Maya-S it is better than no drafting.  `--draft 2` alone gets most of it (16.5, accepted 38-54%).  The
  engine's own comments say the floor is "the block's probability of its own pick", 0.55, over five tokens - so
  this is a tuning question for a launcher or upstream, not an engine defect.
- Answers lengthened as gating loosened (Maya-S turn 3: 96 tokens shipped-default, 145 at draft 2, 175 with the
  raised floor).  Rate is per generated token, so the comparison above already accounts for that.

Quality on the same three turns, said plainly because it is the part a table cannot carry: **all three sizes
refused the false premise, and all three gave the right reason** - 2 bits bounds the weight read, it does not
bound decode.  Maya-L's was the most accurate for this machine ("2-bit can be barely faster or even slower than
4-bit"), which is what the ladder arithmetic found.  All three failed identically one turn earlier: asked for a
command-line flag to toggle, they invented one - `--log-speculative-acceptance-rate` at Maya-S and Maya-M,
`--disable-speculative-decoding` at Maya-L - rather than name one that exists (`--drafting off`, `--draft N`).
Context carry was never the problem: the engine reused 172-423 of the 297-484 prompt tokens in each follow-up.

No quality difference between the three sizes showed up on three turns, and three turns is not a quality
benchmark - it is a smoke test that all three still follow an instruction, hold a reference, and push back on a
bad premise.  Transcripts, the engine's per-request lines and the runner: `Maya-port/quality/1243/`.

## v1.2.44 on Windows on ARM: Hy4.1-Flash re-measured, and part of the old numbers belonged to a bug (27 Dec 2026)

Upstream v1.2.44 is 28 commits, 61 files, +3,824 / -446, 13 community pull requests. The merge was clean: of the
three files this port edits that upstream also touched (`CMakeLists.txt`, `maya.py`, `src/ds4/ds4_pool.hpp`) all
three auto-merged, and the survival audit run straight afterwards - every fork-added line from the previous
release checked against the merged tree - came back **24 files of 24 intact**, nothing eaten. That audit exists
because the 1.2.43 merge silently dropped the updater's fork-awareness (three files, 290 lines, restored in
`9deee5ca`: a fork publishes `v1.2.44-arm64`, and a version parser that cannot read a suffix reports an error
instead of the next release on every install of this build). This time it was run across every fork-modified
file, not the ones that looked risky.

Three families move below: Hy4.1-Flash because its default attention path changed under it, Mistral 5 Nano because its CUDA prefill path changed and the numbers show it, and DeepSeek - not a new row, but an engine that could not be built on this platform at all until now. Everything else carries.

### The board

The same rule as the last board: a row's `maya` stamp moves only when something genuinely new from that model
ran on this box.

| family | model / quant | maya | **decode** | prefill 2K |
|---|---|---|---|---|
| Qwen | qwen4-35b-a3b FITQ | 1.2.19 | **165.8** | 4,139 |
| Qwen | qwen4-35b-a3b Q8-XL | 1.2.19 | **68-72** | 2,000 |
| DeepSeek | deepseek-1017 Maya-S | 1.2.19 | **40.6** | 1,459 |
| DeepSeek | deepseek-1214 Maya-S | 1.2.19 | **38.2** | 1,536 |
| Inkling | inkling-2-mini Maya-L NVFP4 | 1.2.43 | **109.1** | 1,347 |
| Ling | ling-3.2-air Maya-L | 1.2.19 | **67.5** | 1,628 |
| GLM | glm-5.3-flash Maya-XS | 1.2.19 | **30.5** | 1,050 |
| GLM | glm-5.3-flash Maya-S | 1.2.19 | **24.1** | 856 |
| Hy | hy4-flash Maya-L | 1.2.19 | **29.7** | 660 |
| MiniMax | minimax-m3.1-flash Maya-XS | 1.2.8 | **13.6** | 290 |
| Mistral | nemochonk Maya-S (IQ2_M), 1M | 1.2.44 | **70.4** | 1,697 |
| Mistral | nemochonk Maya-M (IQ3_S), 1024K | 1.2.44 | **71.0** | 1,738 |
| Mistral | nemochonk Maya-L (MXFP4), 1024K | 1.2.44 | **36.2** | 2,076 |
| Hy4.1 | hy4.1-flash Maya-S | 1.2.44 | **21.7** | 733 |
| Hy4.1 | hy4.1-flash Maya-M | 1.2.44 | **18.6** | 834 |
| Hy4.1 | hy4.1-flash Maya-L | 1.2.44 | **22.2** | 767 |

Why each family does or does not move, checked against upstream's changed-file list rather than assumed:
`qwen4moe`, `ik2`, `ling` and `mm3` have **zero changed files** between the two tags - upstream's Inkling RDNA
fix landed in a shared HIP header this CUDA build does not compile - so they carry untouched; GLM's single
change makes `MAYA_EXPERT_DIRECT` honour `=0`, which is a no-op on the default path; Inkling keeps this
morning's 1.2.43 measurement; DeepSeek's 11 changed files are RDNA4, HIP, MXFP4 and x86-VNNI work, addressed
separately below.

### Hy4.1-Flash: the attention default moved under the old rows

Upstream #2269 changed the default prompt-attention path on NVIDIA `sm_89+`, which is this machine (`sm_121`):

| | prompt FP8 attention here |
|---|---|
| v1.2.43, `hy4_model.cu:9431` | **on** unless you set `HY4_ATTN_FP8=0` |
| v1.2.44, `hy4_model.cu:9460` + new `hy4_attn_fp8_guard.hpp` | **off** unless you set `HY4_ATTN_FP8=1` |

`fl_swa_check` (:9465) is gated on `!attn_fp8_env`, so this is not a flag sitting beside the same work - the path
itself moved. Upstream's reason is recall rather than speed: it "fixes attention plan keying, tile format
tracking, and per-sub-batch scaling so long prompts (>=4.8K tokens) no longer lose content silently".

The three Hy4.1 rows above are therefore not comparable with the 1.2.43 ones, and were measured again: three
runs per size at 256K, `maya.py --bench`, greedy, thinking off, drafter proven resident from each run's engine
log (receipts `hy41-1244-maya-{s,m,l}-256K-run1..3.txt` in `user-scratch\receipts`, engine logs beside them).

| size | 1.2.43 row (FP8 default-on) | 1.2.44 default (correct path) | 1.2.44 with `HY4_ATTN_FP8=1` | prefill 2K / 8K, 1.2.43 to 1.2.44 |
|---|---|---|---|---|
| Maya-S | 23.8 | **21.7** (20.7, 21.7, 22.4) | 23.2 | 767 / 920 -> 733 / 862 |
| Maya-M | 24.9 | **18.6** (18.6, 20.0, 18.5) | 23.5, 23.0 | 898 / 1,088 -> 834 / 991 |
| Maya-L | 22.8 | **22.2** (22.2, 22.2, 22.4) | 21.8 | 852 / 1,001 -> 767 / 922 |

The last column is the proof of cause rather than a suggestion: putting the flag back recovers Maya-M to 23.25
and its draft acceptance from 46% to 62%, and recovers Maya-S to 23.2 against its old 23.8. So none of the drop
is 1.2.44 being slower. It is 1.2.43 having been faster **on a kernel upstream has since called wrong** - with
per-sub-batch scaling fixed, the two releases are not measuring the same arithmetic.

Three consequences, stated plainly because they reverse what this file said yesterday:

- **Maya-L is the size to run on this box now**: 22.2 decode, 767 / 922 prefill, 97.9 GB of VRAM. The v1.2.43
  board recommended Maya-M on the strength of 24.9; on the corrected path Maya-M is the *slowest* of the three
  at 18.6, and its lead was an artefact of the pre-fix kernel. Maya-M is still the sensible quality/VRAM middle
  (76.7 GB against 97.9), but it is not a speed pick and should not be sold as one.
- **Do not set `HY4_ATTN_FP8=1` to get the old numbers back.** That flag selects the path upstream just fixed
  for silently losing content on prompts of 4.8K tokens and longer, on precisely this GPU class. This box runs
  256K contexts; a few percent of prompt-reading is not worth the middle of a document.
- Prefill moved 4-10% on all three sizes while decode moved only on S and M, which is roughly what a prompt-side
  attention change should do. The receipts' acceptance lines (57 / 55 / 58%) are the launcher's own tally and
  moved far less than the engine's per-run counts (53 / 46 / 46%); at 14-39 drafts per run those counts are
  themselves good to about ten points. Single-run acceptance is weak evidence - the three-run decode medians and
  the A/B are what carries this conclusion.


### DeepSeek: the engine would not build here at all, and what the fix does NOT do

Upstream v1.2.44 moved DeepSeek's CPU-lane expert fold onto two helpers that exist only on x86, and
`maya-ds4` therefore did not link on Windows on ARM: `--setup` died at the link step for anyone who
chose DeepSeek. The chain, for the record:

| step | |
|---|---|
| `ds4_model.cu:22808` (+3 refs to the sum) | the CPU-lane fold now calls `maya::kernels::cpu::exl3_cpu_weighted_sum` / `exl3_cpu_reduce_sum` |
| `CMakeLists.txt:2696` | those are defined in `src/kernels/cpu/exl3_cpu.cpp`, compiled **only** under `MAYA_CPU_X86` |
| `src/kernels/cpu/portable.cpp` | what a non-x86 host builds instead; it already answers every other entry point of that API with "not here" - these two it simply never had |

`23f6a2c9` adds the two reductions to `portable.cpp`, in the same operation order as the scalar fallback the
x86 file itself falls through to (`exl3_cpu.cpp:1834-1838`, `:1901-1905`). Compiling the x86 file on ARM
instead was tried first and is wrong twice over: it collides with `portable.cpp`'s definitions of the rest of
the API (duplicate symbols), and that file does not compile off x86 anyway (`cpu_avx512_vbmi2`,
`use_vbmi2_k8`, `g_vbmi2_k8`, `kGemmK`).

**What this does not do: it does not enable EXL3 on ARM.** `exl3_cpu_prepare`, `_band`, `_rows_acc` and
`_band_gemm` still call `unsupported()`, and DeepSeek's EXL3 packs stay refused on this platform exactly as
they have been since the port began. The two functions added are plain float arithmetic - a weighted sum of
`ny` rows and a sum of `count` rows 128 wide - which is what the CPU lane needs for *every* DeepSeek quant,
the GGUF Maya-XS on this board included.

Verified on 1.2.44 at 256K, one run, DSpark on with 85% of drafts accepted: **decode 32.8 (26.1-33.3),
prefill 2K 422 / 8K 867**, receipt `ds4-1214-maya-xs-1244-run1.txt`. That sits inside the carried row's own
envelope (36.2 at 1.2.30, range 27-46) and about 7% under this morning's 1.2.43 reading of 35.3, which a
single run cannot separate from run-to-run, so **the row carries**: what changed is that the engine exists at
all. This box runs 2,474 routed experts on the CPU lane, so those two functions are in every token's path -
and a wrong fold is fast and plausible-looking, which is precisely what a tokens/s figure cannot detect. The
content check is therefore separate: `Maya-port/quality/1244/conv-ds4-1244.md`. Checked rather than assumed, four greedy turns on the running engine: `17 times 23` answered **391** (correct), the two-hop question named Google and Gemini, the verbatim repeat came back exact, and the fourth turn recalled **17, 23, 391, 42** in order from the three before it. A wrong fold across 2,474 CPU-lane experts does not survive that, and it is the only evidence here that distinguishes a correct CPU lane from merely a fast one.


### Mistral 5 Nano (nemochonk): the biggest move on the board, and it is prompt-side

Nemochonk changed on the path this box runs - `nc_gpu_backend.cu`, `nc_draft.cpp/h` and the new
`nc_prefill_stage_guard.h` - which is upstream #2277: "hardens prefill staging ring synchronization, runtime
bounds checks, worker thread teardown, and periodic stream flushes for large `--prefill-chunk 4096` prompts",
and 4096 is what `--chunk auto` picks here. Three runs per size, each at the context its carried row was
measured at so the comparison stays apples to apples (receipts `nemo-1244-maya-{s,m,l}-*-run1..3.txt`).

| size | context | 1.2.30 row | 1.2.44 decode (the three runs) | prefill 2K | prefill 8K |
|---|---|---|---|---|---|
| Maya-S (IQ2_M) | 1,024K | 60.5 | **70.4** (69.0, 70.4, 70.4) | 1,697 | 1,866 |
| Maya-M (IQ3_S) | 1024K | 61.6 | **71.0** (64.7, 71.0, 72.2) | 1,738 | 1,866 |
| Maya-L (MXFP4) | 1024K | 34.3 | **36.2** (36.5, 36.2, 35.5) | 2,076 | 2,187 |

Decode is up 16.4%, 15.3% and 5.5%; prompt reading is up 22-67%. The spreads are tight enough to believe that:
Maya-S's three runs land within 2.0% of one another and Maya-L's within 2.8%. Maya-M's first run (64.7) sits
below its other two (71.0, 72.2) - the median is published and the low run stays visible rather than deleted.

Two caveats that belong with these numbers:

- **Most of this is probably not 1.2.44's doing.** Measured this morning on 1.2.43 - all three sizes, 1M
  context - the engine read 67.8 / 64.5 / 36.3, already close to today's figures. The gain accumulated between
  1.2.30, when these rows were taken, and 1.2.43, and was never published. The stamp says 1.2.44 because that
  is the release they were measured on, which is what that column has always meant.
- **The size inversion is still there.** Maya-L remains the slowest to decode and the fastest to read prompts;
  upstream sees the same thing on AMD. What changed is the gap: Maya-M ran 1.8x Maya-L in December, and now
  runs 1.96x it.
