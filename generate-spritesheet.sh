#!/bin/bash
# Generate a walk-cycle sprite sheet using stable-diffusion.cpp
# Produces a single strip of walk frames + individual frame PNGs
#
# Usage: ./generate-spritesheet.sh "a little knight" [options]
#
# Options:
#   -m, --model     sd15 | sdxl-turbo | sd35   (default: sd15)
#   -s, --style     pixel | lowpoly | flat      (default: pixel)
#   -o, --output    output directory            (default: output/spritesheets/<timestamp>)
#   -f, --frames    number of walk frames       (default: 4)
#   --frame-size    final frame size in px      (default: 64)
#   --seed          RNG seed                    (default: random)
#   --steps         diffusion steps             (default: model-dependent)
#   --raw           use prompt as-is, no style prefix
#   --no-split      only generate the raw sheet, skip frame splitting

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SD_BIN="$SCRIPT_DIR/stable-diffusion.cpp/build/bin/sd-cli"
MODELS_DIR="$SCRIPT_DIR/models"
PYTHON="$SCRIPT_DIR/.venv/bin/python3"

# Defaults
MODEL="sd15"
STYLE="pixel"
FRAMES=4
FRAME_SIZE=64
SEED=-1
STEPS=""
RAW=false
OUTPUT_DIR=""
NO_SPLIT=false

# Parse args
PROMPT=""

while [[ $# -gt 0 ]]; do
    case $1 in
        -m|--model)      MODEL="$2"; shift 2 ;;
        -s|--style)      STYLE="$2"; shift 2 ;;
        -o|--output)     OUTPUT_DIR="$2"; shift 2 ;;
        -f|--frames)     FRAMES="$2"; shift 2 ;;
        --frame-size)    FRAME_SIZE="$2"; shift 2 ;;
        --seed)          SEED="$2"; shift 2 ;;
        --steps)         STEPS="$2"; shift 2 ;;
        --raw)           RAW=true; shift ;;
        --no-split)      NO_SPLIT=true; shift ;;
        -*)              echo "Unknown option: $1"; exit 1 ;;
        *)               PROMPT="$1"; shift ;;
    esac
done

if [ -z "$PROMPT" ]; then
    echo "Usage: ./generate-spritesheet.sh \"a little knight\" [options]"
    echo ""
    echo "Generates a walk-cycle sprite sheet with individual frame PNGs."
    echo ""
    echo "Options:"
    echo "  -m, --model     sd15 | sdxl-turbo | sd35   (default: sd15)"
    echo "  -s, --style     pixel | lowpoly | flat      (default: pixel)"
    echo "  -f, --frames    number of walk frames       (default: 4)"
    echo "  --frame-size    final frame size in px      (default: 64)"
    echo "  --seed          RNG seed                    (default: random)"
    echo "  --steps         diffusion steps             (default: model-dependent)"
    echo "  --raw           use prompt as-is, no style prefix"
    echo "  --no-split      only generate the raw sheet, skip splitting"
    echo ""
    echo "Examples:"
    echo "  ./generate-spritesheet.sh \"a little knight\""
    echo "  ./generate-spritesheet.sh \"a cute slime\" -f 6 --frame-size 32"
    echo "  ./generate-spritesheet.sh \"hooded wizard\" --seed 42"
    exit 1
fi

# Check dependencies
if [ ! -f "$SD_BIN" ]; then
    echo "Error: stable-diffusion.cpp not built. Run ./setup-sd.sh first."
    exit 1
fi

if [ ! -f "$PYTHON" ]; then
    echo "Error: Python venv not found. Run: python3 -m venv .venv && .venv/bin/pip install Pillow"
    exit 1
fi

# Resolve model
case $MODEL in
    sd15)       MODEL_PATH="$MODELS_DIR/sd15-q5.gguf" ;;
    sdxl-turbo) MODEL_PATH="$MODELS_DIR/sdxl-turbo-q4.gguf" ;;
    sd35)       MODEL_PATH="$MODELS_DIR/sd35-medium-q5k.gguf" ;;
    *)          echo "Unknown model: $MODEL"; exit 1 ;;
esac

if [ ! -f "$MODEL_PATH" ]; then
    echo "Error: Model not found at $MODEL_PATH. Run ./setup-sd.sh"
    exit 1
fi

# Model-specific defaults
if [ -z "$STEPS" ]; then
    case $MODEL in
        sd15)       STEPS=20 ;;
        sdxl-turbo) STEPS=4 ;;
        sd35)       STEPS=15 ;;
    esac
fi

# Generation size: each frame gets 128px wide, height 128px
# SD 1.5 works well with multiples of 64
GEN_FRAME_W=128
GEN_FRAME_H=128
GEN_W=$((GEN_FRAME_W * FRAMES))
GEN_H=$GEN_FRAME_H

# For SDXL, scale up the generation frames since it prefers larger sizes
if [ "$MODEL" = "sdxl-turbo" ] || [ "$MODEL" = "sd35" ]; then
    GEN_FRAME_W=256
    GEN_FRAME_H=256
    GEN_W=$((GEN_FRAME_W * FRAMES))
    GEN_H=$GEN_FRAME_H
fi

# Build prompt
if [ "$RAW" = false ]; then
    case $STYLE in
        pixel)
            SHEET_PROMPT="pixel art sprite sheet, ${FRAMES} frames, walk cycle, side view, game character, transparent background, clean pixels, consistent character, evenly spaced, $PROMPT"
            NEG_PROMPT="blurry, photorealistic, 3d render, noise, artifacts, watermark, text, different characters, inconsistent, overlapping"
            ;;
        lowpoly)
            SHEET_PROMPT="low poly sprite sheet, ${FRAMES} frames, walk cycle, side view, game character, flat shading, consistent style, evenly spaced, $PROMPT"
            NEG_PROMPT="photorealistic, high detail, noise, artifacts, watermark, text, overlapping"
            ;;
        flat)
            SHEET_PROMPT="flat vector sprite sheet, ${FRAMES} frames, walk cycle, side view, game character, clean lines, consistent style, evenly spaced, $PROMPT"
            NEG_PROMPT="photorealistic, 3d, gradient, noise, artifacts, watermark, text, overlapping"
            ;;
        *)
            echo "Unknown style: $STYLE (use pixel, lowpoly, or flat)"
            exit 1
            ;;
    esac
else
    SHEET_PROMPT="$PROMPT"
    NEG_PROMPT="blurry, noise, artifacts, watermark, text"
fi

# Output directory
if [ -z "$OUTPUT_DIR" ]; then
    TIMESTAMP=$(date +%Y%m%d_%H%M%S)
    OUTPUT_DIR="$SCRIPT_DIR/output/spritesheets/${STYLE}_${TIMESTAMP}"
fi
mkdir -p "$OUTPUT_DIR"

RAW_SHEET="$OUTPUT_DIR/raw_sheet.png"

echo "=== Sprite Sheet Generator ==="
echo "Character: $PROMPT"
echo "Model:     $MODEL"
echo "Style:     $STYLE"
echo "Frames:    $FRAMES"
echo "Gen size:  ${GEN_W}x${GEN_H} (${GEN_FRAME_W}x${GEN_FRAME_H} per frame)"
echo "Final:     ${FRAME_SIZE}x${FRAME_SIZE} per frame"
echo "Output:    $OUTPUT_DIR"
echo "Prompt:    $SHEET_PROMPT"
echo ""

# Generate the sprite sheet as a single wide image
echo "[1/2] Generating sprite sheet..."
START_TIME=$("$PYTHON" -c "import time; print(time.time())")

"$SD_BIN" \
    -m "$MODEL_PATH" \
    -p "$SHEET_PROMPT" \
    -n "$NEG_PROMPT" \
    -W "$GEN_W" \
    -H "$GEN_H" \
    --steps "$STEPS" \
    --seed "$SEED" \
    -o "$RAW_SHEET"

END_TIME=$("$PYTHON" -c "import time; print(time.time())")
ELAPSED=$("$PYTHON" -c "print(f'{$END_TIME - $START_TIME:.1f}')")
echo "Generated in ${ELAPSED}s"

if [ "$NO_SPLIT" = true ]; then
    echo ""
    echo "Raw sheet: $RAW_SHEET"
    exit 0
fi

# Split into frames and downscale
echo ""
echo "[2/2] Splitting into ${FRAMES} frames at ${FRAME_SIZE}x${FRAME_SIZE}..."

"$PYTHON" << PYEOF
from PIL import Image
import os

sheet = Image.open("$RAW_SHEET")
w, h = sheet.size
frame_w = w // $FRAMES
frame_h = h
out_dir = "$OUTPUT_DIR"
final_size = $FRAME_SIZE

frames = []
for i in range($FRAMES):
    left = i * frame_w
    frame = sheet.crop((left, 0, left + frame_w, frame_h))
    # Nearest-neighbor resize preserves pixel art crispness
    frame = frame.resize((final_size, final_size), Image.NEAREST)
    frame_path = os.path.join(out_dir, f"frame_{i:02d}.png")
    frame.save(frame_path)
    frames.append(frame)
    print(f"  frame_{i:02d}.png")

# Reassemble final sprite sheet strip
sheet_w = final_size * $FRAMES
final_sheet = Image.new("RGBA", (sheet_w, final_size), (0, 0, 0, 0))
for i, frame in enumerate(frames):
    final_sheet.paste(frame, (i * final_size, 0))

final_path = os.path.join(out_dir, "spritesheet.png")
final_sheet.save(final_path)
print(f"\n  spritesheet.png ({sheet_w}x{final_size})")
PYEOF

echo ""
echo "=== Done ==="
echo "Frames:      $OUTPUT_DIR/frame_00.png .. frame_$(printf '%02d' $((FRAMES - 1))).png"
echo "Sheet:       $OUTPUT_DIR/spritesheet.png"
echo "Raw:         $RAW_SHEET"
