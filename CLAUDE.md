# CLAUDE.md

See [AGENTS.md](AGENTS.md) for project context, architecture rules, and conventions shared across all AI coding agents.

This file covers Claude Code-specific guidance.

## Quick reference

```bash
# Setup (one-time)
./setup-sd.sh                    # Build sd.cpp + download models
ollama pull moondream            # Vision model for iterate-sprite
ollama pull llama3.2:3b          # Text model for iterate-sprite

# Generate sprites
./generate-sprite.sh "a treasure chest" -s pixel
./generate-sprite.sh "low poly tree" -m sdxl-turbo -s lowpoly

# Iterate with vision feedback
./iterate-sprite.sh "a sword" --max-tries 5 -s pixel

# Sprite sheets
./generate-spritesheet.sh "a knight" -s pixel

# LLM benchmark
./benchmark.sh
```

## When modifying scripts

- Run the script after changes to verify -- there are no automated tests
- Use `--max-tries 2` with `iterate-sprite.sh` for quick validation
- Keep scripts self-contained bash; see AGENTS.md for architecture rules
- Models must fit in RAM without swapping; see AGENTS.md for memory guidelines
