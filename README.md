# Local AI Toolkit

Bash scripts for local AI inference on Apple Silicon. LLM benchmarking via Ollama, image generation via stable-diffusion.cpp with Metal acceleration.

Uses quantized GGUF models sized to run comfortably on machines with limited unified memory. Check your available RAM with `sysctl hw.memsize` -- models plus the OS need to fit without swapping.

## Prerequisites

- macOS on Apple Silicon
- [Ollama](https://ollama.com) (for LLM inference and vision models)
- [Homebrew](https://brew.sh) (for installing cmake)
- Python 3 (in PATH)
- cmake (`brew install cmake`)

## Setup

```bash
# 1. Create a HuggingFace token at https://huggingface.co/settings/tokens
echo 'HF_TOKEN=hf_yourtoken' > .env

# 2. Build stable-diffusion.cpp and download models (~6 GB total)
./setup-sd.sh

# 3. Pull Ollama models used by the iterate script
ollama pull moondream
ollama pull llama3.2:3b
```

`setup-sd.sh` clones and builds [stable-diffusion.cpp](https://github.com/leejet/stable-diffusion.cpp) with Metal support, then downloads three quantized models:

| Model | File | Size | Best for |
|-------|------|------|----------|
| SD 1.5 | `models/sd15-q5.gguf` | ~1.7 GB | Pixel art, retro sprites |
| SDXL Turbo | `models/sdxl-turbo-q4.gguf` | ~3.8 GB | Higher quality, 1-4 step fast gen |
| SD 3.5 Medium | `models/sd35-medium-q5k.gguf` | ~1.9 GB | Newest architecture, good all-rounder |

## Scripts

### `generate-sprite.sh` -- Single sprite generation

```bash
./generate-sprite.sh "a treasure chest" -s pixel
./generate-sprite.sh "low poly tree" -m sdxl-turbo -s lowpoly
./generate-sprite.sh "coin icon" -s flat --size 64x64
./generate-sprite.sh "a leather satchel" -s realistic -m sd35
./generate-sprite.sh "exact prompt here" --raw
```

**Options:**

| Flag | Values | Default |
|------|--------|---------|
| `-m, --model` | `sd15`, `sdxl-turbo`, `sd35` | `sd15` |
| `-s, --style` | `pixel`, `lowpoly`, `flat`, `realistic` | `pixel` |
| `-o, --output` | file path | `output/<timestamp>.png` |
| `-n, --count` | number of images | `1` |
| `--size` | `WxH` | `512x512` (sd15) / `1024x1024` (sdxl/sd35) |
| `--steps` | diffusion steps | model-dependent |
| `--seed` | RNG seed | random |
| `--lora` | path or shorthand | none |
| `--lora-weight` | `0.0`-`1.0` | `0.7` |
| `--raw` | bypass style prefixes | off |

Styles prepend prompt prefixes and negative prompts tuned for each art style.

### `generate-spritesheet.sh` -- Walk-cycle sprite sheets

Generates a strip of walk-cycle frames plus individual frame PNGs. Requires a Python venv with Pillow for frame splitting.

```bash
# One-time setup for frame splitting
python3 -m venv .venv && .venv/bin/pip install Pillow

./generate-spritesheet.sh "a little knight" -s pixel
./generate-spritesheet.sh "a slime" -f 6 --frame-size 32
```

| Flag | Default |
|------|---------|
| `-f, --frames` | `4` |
| `--frame-size` | `64` px |
| `--no-split` | skip frame splitting |

Output goes to `output/spritesheets/<timestamp>/` with `frame_00.png` ... `frame_NN.png` and a combined `spritesheet.png`.

### `iterate-sprite.sh` -- Vision model feedback loop

Generates a sprite, uses an Ollama vision model (moondream) to describe it, checks if the description matches the request via a text model (llama3.2:3b), and retries with refined prompts until accepted or max tries exhausted.

```bash
./iterate-sprite.sh "a treasure chest" -s pixel
./iterate-sprite.sh "a sword" --max-tries 5 --vision-model moondream -s flat
```

| Flag | Default |
|------|---------|
| `--max-tries N` | `10` |
| `--vision-model NAME` | `moondream` |

All other flags pass through to `generate-sprite.sh`.

**How the loop works:**

1. Generate image with `generate-sprite.sh`
2. moondream describes the image in one sentence
3. llama3.2:3b judges if the description matches the original request (YES/NO)
4. If NO, llama3.2:3b suggests a refined prompt anchored to the original request
5. Repeat until accepted or max tries reached

### `benchmark.sh` -- Ollama model speed comparison

Requires Ollama running locally. Prewarms each model, then measures prompt eval speed, generation speed, output token count, and wall-clock time.

```bash
./benchmark.sh
```

Tested models: `llama3.2:3b`, `qwen2.5:3b`, `gemma2:2b`, `phi:latest`, `smollm2:1.7b`.

## Project structure

```
.
├── setup-sd.sh              # One-time build + model download
├── generate-sprite.sh       # Single image generation
├── generate-spritesheet.sh  # Walk-cycle sprite sheets
├── iterate-sprite.sh        # Vision feedback loop
├── benchmark.sh             # Ollama LLM benchmark
├── models/                  # Downloaded GGUF weights (gitignored)
├── output/                  # Generated images (gitignored)
├── stable-diffusion.cpp/    # Cloned + built from source (gitignored)
└── .env                     # HF_TOKEN (gitignored)
```
