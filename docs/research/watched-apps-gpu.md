# Watched apps on the GPU: Ollama field data (2026-12-06 to 2026-12-08)

Input for the work on "Stay awake while an AI agent works" and watched apps (spec C5). Seen on
the author's MacBook during the ModelsBenchmarks night runs.

## Setup

Ollama 0.40.19 (Homebrew), ministral-3:8b and 14b (GGUF, llamacpp runner, 100 % GPU), a detached
Python client (`run.py`) sending `/api/chat` requests back to back.

## What happened

- Night of 2026-12-06 (no watched app, only the agent assertion): ClamStop released "ClamStop: AI
  agents at work" at 23:55, when the Claude Code session that launched the run went idle. Idle
  sleep at 00:18 while the run was generating; the run then progressed only during maintenance
  dark wakes (about every 15 min) until the Mac was woken at 07:29. Requests in flight took
  700-1800 s instead of a few seconds.
- 2026-12-07: "Ollama" (ready-made entry) and the command `run.py` added to the watched list.
  While the run was generating, "What keeps my Mac awake" showed Ollama under "Watched apps
  working". That night ran with Stay Awake until the morning, so whether the watched entry alone
  keeps the Mac awake all night was not tested.

## CPU while the model generates

`top`, 2 s samples, 2026-12-07 22:58:

- `llama-server` (child of `ollama serve`): 1.3-2.6 % of one core, 7 samples, never above 5 %.
- `ollama serve`: 0.0 %. `run.py`: near 0 % (it only waits on HTTP).
- `ps %cpu` shows about 6 % for `llama-server`, but that is the lifetime average (model load
  included), not the current load: not a usable signal.

With the GPU doing the work, no process crosses the 5 % threshold, during generation, between
requests or during an unload and reload (about 8 s). The "working" state seen on 2026-12-07
probably came from short peaks (model load, prompt processing), not a steady signal.

## Decision (2026-12-08)

Watch GPU use instead of CPU for watched apps, at least for GPU runners such as Ollama and LM
Studio. Lowering the CPU threshold would not work: 1.3 % is close to idle noise.

## Ways to measure GPU use

Chosen and checked (2026-12-08): the `ioreg` counter below, read through IOKit by the daemon
(`GPUUsage.swift`; facts in `docs/macos-behavior.md` "GPU time per process"), threshold 5 % of the
GPU's time, 90 s grace.


- Per process, no root: `ioreg -c AGXDeviceUserClient` lists GPU clients with their process and
  a cumulative GPU time (`accumulatedGPUTime`); the app works when that counter grows between
  two checks. Include child processes (`llama-server`, `ollama runner` for MLX models), as for
  CPU.
- Whole machine, root: `powermetrics --samplers gpu_power` (the daemon runs as root), but it does
  not say which process uses the GPU.
- Ollama only: `GET http://localhost:11434/api/ps` not empty (a model is loaded), or open
  connections to port 11434.

## Gaps to cover

The GPU is idle between two requests and while Ollama unloads and reloads a model (about 8 s;
the ModelsBenchmarks runner unloads on purpose every few dozen requests). Keep the Mac awake for
a grace period after the last GPU activity, for example 1 minute (several 15 s checks).
