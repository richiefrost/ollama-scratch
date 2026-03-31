# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What This Is

A scratch workspace for local AI tooling on a **MacBook Air M2 with 8 GB RAM** — LLM inference via Ollama and image generation via stable-diffusion.cpp. The 8 GB constraint is the key design factor: models must fit in memory alongside the OS, so only small/quantized models are practical.

## Hardware Constraints

- **8 GB unified memory** shared between CPU, GPU, and OS (~5–6 GB available for models)
- Models over ~4 GB on disk will swap and run poorly or fail
- Stick to Q4_K_M or smaller quantizations for anything above 2B params
- Tested model range: smollm2:1.7b through llama3.2:3b (also phi:latest, qwen2.5:3b, gemma2:2b)

## Running the Benchmark

Requires Ollama running locally (`ollama serve` or the Ollama app).

```bash
./benchmark.sh
```

This prewarms each model (loads into memory), then measures prompt eval speed, generation speed, output token count, and wall-clock time. Results are printed as a formatted table.

## How the Benchmark Works

- Uses Ollama's `/api/generate` REST endpoint (localhost:11434) with `stream: false`
- Prewarm step: sends a trivial prompt to load the model before the timed run
- Extracts timing from Ollama's response JSON (nanosecond precision): `prompt_eval_duration`, `eval_duration`, `total_duration`
- Parses JSON with inline `python3 -c` calls — requires Python 3 available in PATH
- Models list is hardcoded in the `MODELS` array at the top of `benchmark.sh`

## Sprite/Asset Generation

Uses stable-diffusion.cpp (C++ with Metal acceleration) for local image generation. Run `./setup-sd.sh` once to build and download models. A Python venv (`.venv`, Python 3.14) is used by the spritesheet script for frame splitting via Pillow.

### Available Models

| Model | File | Best for |
|-------|------|----------|
| SD 1.5 | `models/sd15-q5.gguf` (~1.7 GB) | Pixel art, retro sprites |
| SDXL Turbo | `models/sdxl-turbo-q4.gguf` (~2.5 GB) | Higher quality, 1-4 step fast gen |
| SD 3.5 Medium | `models/sd35-medium-q5k.gguf` (~2.8 GB) | Newest arch, good all-rounder |

### generate-sprite.sh

```bash
./generate-sprite.sh "a treasure chest" -s pixel
./generate-sprite.sh "low poly tree" -m sdxl-turbo -s lowpoly
./generate-sprite.sh "coin icon" -s flat --size 64x64
./generate-sprite.sh "exact prompt here" --raw -m sd35
./generate-sprite.sh "a robot" -s realistic --lora path/to/lora.safetensors
```

- Styles (`-s`): `pixel`, `lowpoly`, `flat`, `realistic` — each prepends style-specific prompt prefixes and negative prompts
- `--raw` bypasses style prefixes for full prompt control
- `--lora` / `--lora-weight` for LoRA fine-tuning support (default weight: 0.7)
- Output goes to `output/` by default, override with `-o`
- `-n` for batch generation (each gets a different seed)
- The binary lives at `stable-diffusion.cpp/build/bin/sd-cli`

### generate-spritesheet.sh

Generates walk-cycle sprite sheets — produces a strip of frames plus individual frame PNGs.

```bash
./generate-spritesheet.sh "a little knight" -s pixel
./generate-spritesheet.sh "a slime" -f 6 --frame-size 32
```

- `-f` / `--frames` — number of walk frames (default: 4)
- `--frame-size` — final frame size in px (default: 64)
- `--no-split` — skip frame splitting, only output the raw sheet
- Output goes to `output/spritesheets/<timestamp>/` by default
- Uses `.venv/bin/python3` with Pillow for frame splitting

### iterate-sprite.sh

Iterative generation with a vision model feedback loop — generates a sprite, asks an Ollama vision model to judge it, and retries until the result is acceptable.

```bash
./iterate-sprite.sh "a treasure chest" -s pixel
./iterate-sprite.sh "a sword" --max-tries 5 --vision-model moondream -s flat
```

- `--max-tries N` — max generation attempts (default: 10)
- `--vision-model NAME` — Ollama vision model for judging (default: moondream)
- All other flags are passed through to `generate-sprite.sh`
