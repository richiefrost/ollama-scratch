# AGENTS.md

Instructions for AI coding agents (Claude Code, Copilot, Cursor, etc.) working in this repository.

## Project context

Bash scripts for local AI inference on Apple Silicon. Two subsystems:

1. **LLM benchmarking** via Ollama (`benchmark.sh`)
2. **Image generation** via stable-diffusion.cpp (`generate-sprite.sh`, `generate-spritesheet.sh`, `iterate-sprite.sh`)

All scripts are standalone bash -- no build system, no package manager, no framework. The `.venv` is only used by `generate-spritesheet.sh` for Pillow-based frame splitting.

## Hardware constraint

This runs on Apple Silicon with **limited unified memory** shared between CPU, GPU, and OS. The key design constraint: models must fit in RAM without swapping.

- Assume ~60-70% of total RAM is available for models (the rest is OS + apps)
- Prefer quantized models (Q4_K_M or smaller for anything above 2B params)
- When choosing between model quality and fitting in memory, choose fitting in memory
- Check available memory with `sysctl hw.memsize` before suggesting larger models

## Architecture rules

- **Bash scripts, not Python/Node apps.** Keep scripts self-contained. Inline `python3 -c` for JSON parsing is fine; adding a Python project structure is not.
- **Ollama for LLM inference.** Use the REST API at `localhost:11434`. Don't introduce llama.cpp directly or other LLM runtimes.
- **stable-diffusion.cpp for image generation.** The binary is at `stable-diffusion.cpp/build/bin/sd-cli`. Don't introduce Python diffusion libraries.
- **No daemon processes.** Scripts run, produce output, and exit. No long-running servers besides Ollama itself.

## Script conventions

- All scripts start with `set -e`
- `SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"` for resolving paths
- JSON parsing uses inline `python3 -c` one-liners (not jq -- keeps dependencies minimal)
- Timing uses `python3 -c "import time; print(time.time())"` or Ollama's nanosecond durations
- Models are referenced by shorthand (`sd15`, `sdxl-turbo`, `sd35`) and resolved to paths internally
- Output goes to `output/` (gitignored)

## Working with the scripts

### Before running

- Ollama must be running (`ollama serve` or the Ollama app)
- `./setup-sd.sh` must have been run at least once (builds stable-diffusion.cpp, downloads models)
- Required Ollama models for `iterate-sprite.sh`: `moondream` (vision), `llama3.2:3b` (text)

### Testing changes

There's no test suite. Verify changes by running the script and checking the output:

```bash
# Quick smoke test for sprite generation (~80s on M2)
./generate-sprite.sh "a red mushroom" -s pixel

# Quick smoke test for iterate (use --max-tries 2 to keep it short)
./iterate-sprite.sh "a key" --max-tries 2 -s pixel

# Benchmark requires all models pulled
./benchmark.sh
```

### Common pitfalls

- **Model swapping kills performance.** If a script uses both SD and Ollama models, they compete for memory. `iterate-sprite.sh` handles this by running them sequentially (generate, then judge) rather than concurrently.
- **SDXL Turbo is 3.8 GB on disk** despite older docs saying ~2.5 GB. It's tight on low-memory machines.
- **Ollama API returns nanoseconds**, not seconds or milliseconds. Divide by 1e9.
- **`stream: false` is required** when parsing Ollama JSON responses with `python3 -c`. Streaming returns multiple JSON objects.
- **The `--raw` flag** bypasses style prefixes. Without it, prompts get wrapped with style-specific prefixes and negative prompts.

## What not to do

- Don't add a package.json, pyproject.toml, or Makefile -- this is a flat script workspace
- Don't replace inline `python3 -c` with jq (avoids adding a dependency)
- Don't add Docker, containers, or cloud deployment -- this is for local use only
- Don't add a web UI or API server -- scripts produce files
- Don't commit anything to `models/`, `output/`, `stable-diffusion.cpp/`, `.venv/`, or `.env`
