#!/bin/bash
# Generate game sprites using stable-diffusion.cpp
# Usage: ./generate-sprite.sh "prompt" [options]
#
# Options:
#   -m, --model     sd15 | sdxl-turbo | sd35   (default: sd15)
#   -s, --style     pixel | lowpoly | flat | realistic  (default: pixel)
#   -o, --output    output file path            (default: output/<timestamp>.png)
#   -n, --count     number of images            (default: 1)
#   --size          WxH                         (default: 512x512, or 1024x1024 for sdxl)
#   --seed          RNG seed                    (default: random)
#   --steps         diffusion steps             (default: model-dependent)
#   --lora          path to LoRA file (.safetensors)
#   --lora-weight   LoRA strength 0.0-1.0        (default: 0.7)
#   --raw           use prompt as-is, no style prefix

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SD_BIN="$SCRIPT_DIR/stable-diffusion.cpp/build/bin/sd-cli"
MODELS_DIR="$SCRIPT_DIR/models"

# Defaults
MODEL="sd15"
STYLE="pixel"
COUNT=1
SEED=-1
STEPS=""
SIZE=""
RAW=false
OUTPUT=""
LORA=""
LORA_WEIGHT="0.7"

# Parse prompt (first non-flag argument)
PROMPT=""

while [[ $# -gt 0 ]]; do
    case $1 in
        -m|--model)  MODEL="$2"; shift 2 ;;
        -s|--style)  STYLE="$2"; shift 2 ;;
        -o|--output) OUTPUT="$2"; shift 2 ;;
        -n|--count)  COUNT="$2"; shift 2 ;;
        --size)      SIZE="$2"; shift 2 ;;
        --seed)      SEED="$2"; shift 2 ;;
        --steps)     STEPS="$2"; shift 2 ;;
        --lora)      LORA="$2"; shift 2 ;;
        --lora-weight) LORA_WEIGHT="$2"; shift 2 ;;
        --raw)       RAW=true; shift ;;
        -*)          echo "Unknown option: $1"; exit 1 ;;
        *)           PROMPT="$1"; shift ;;
    esac
done

if [ -z "$PROMPT" ]; then
    echo "Usage: ./generate-sprite.sh \"a pixel art knight\" [options]"
    echo ""
    echo "Models:  sd15, sdxl-turbo, sd35"
    echo "Styles:  pixel, lowpoly, flat, realistic"
    echo ""
    echo "Examples:"
    echo "  ./generate-sprite.sh \"a treasure chest\" -s pixel"
    echo "  ./generate-sprite.sh \"low poly tree\" -m sdxl-turbo -s lowpoly"
    echo "  ./generate-sprite.sh \"simple coin icon\" -s flat --size 64x64"
    echo "  ./generate-sprite.sh \"a leather satchel on stone\" -s realistic -m sd35"
    echo "  ./generate-sprite.sh \"p1x3l a treasure chest\" --lora pixelized"
    echo "  ./generate-sprite.sh \"a sword icon\" --lora pixel-style --lora-weight 0.8"
    echo ""
    echo "LoRA shortcuts: pixelized, pixel-style (or pass a full path)"
    exit 1
fi

# Check binary exists
if [ ! -f "$SD_BIN" ]; then
    echo "Error: stable-diffusion.cpp not built. Run ./setup-sd.sh first."
    exit 1
fi

# Resolve model path
case $MODEL in
    sd15)       MODEL_PATH="$MODELS_DIR/sd15-q5.gguf" ;;
    sdxl-turbo) MODEL_PATH="$MODELS_DIR/sdxl-turbo-q4.gguf" ;;
    sd35)       MODEL_PATH="$MODELS_DIR/sd35-medium-q5k.gguf" ;;
    *)          echo "Unknown model: $MODEL (use sd15, sdxl-turbo, or sd35)"; exit 1 ;;
esac

if [ ! -f "$MODEL_PATH" ]; then
    echo "Error: Model not found at $MODEL_PATH"
    echo "Run ./setup-sd.sh to download models."
    exit 1
fi

# Model-specific defaults (realistic style gets more steps for detail)
if [ -z "$STEPS" ]; then
    if [ "$STYLE" = "realistic" ]; then
        case $MODEL in
            sd15)       STEPS=30 ;;
            sdxl-turbo) STEPS=6 ;;
            sd35)       STEPS=25 ;;
        esac
    else
        case $MODEL in
            sd15)       STEPS=20 ;;
            sdxl-turbo) STEPS=4 ;;
            sd35)       STEPS=15 ;;
        esac
    fi
fi

if [ -z "$SIZE" ]; then
    case $MODEL in
        sdxl-turbo|sd35) SIZE="1024x1024" ;;
        *)               SIZE="512x512" ;;
    esac
fi

WIDTH=$(echo "$SIZE" | cut -dx -f1)
HEIGHT=$(echo "$SIZE" | cut -dx -f2)

# Style prefixes for game art
if [ "$RAW" = false ]; then
    case $STYLE in
        pixel)
            FULL_PROMPT="pixel art sprite, game asset, transparent background, clean pixels, $PROMPT"
            NEG_PROMPT="blurry, photorealistic, 3d render, noise, artifacts, watermark"
            ;;
        lowpoly)
            FULL_PROMPT="low poly 3d game asset, simple geometry, flat shading, $PROMPT"
            NEG_PROMPT="photorealistic, high detail, noise, artifacts, watermark"
            ;;
        flat)
            FULL_PROMPT="flat vector game icon, clean lines, simple shapes, game UI asset, $PROMPT"
            NEG_PROMPT="photorealistic, 3d, gradient, noise, artifacts, watermark"
            ;;
        realistic)
            FULL_PROMPT="photorealistic, highly detailed, sharp focus, professional photography, $PROMPT, natural lighting, 8k uhd"
            NEG_PROMPT="cartoon, anime, drawing, painting, illustration, pixel art, low poly, flat, blurry, noise, artifacts, watermark, deformed, disfigured"
            ;;
        *)
            echo "Unknown style: $STYLE (use pixel, lowpoly, or flat)"
            exit 1
            ;;
    esac
else
    FULL_PROMPT="$PROMPT"
    NEG_PROMPT="blurry, noise, artifacts, watermark"
fi

# Output path
OUTPUT_DIR="$SCRIPT_DIR/output"
mkdir -p "$OUTPUT_DIR"
if [ -z "$OUTPUT" ]; then
    TIMESTAMP=$(date +%Y%m%d_%H%M%S)
    OUTPUT="$OUTPUT_DIR/${STYLE}_${TIMESTAMP}.png"
fi

# Resolve LoRA shorthand names
LORAS_DIR="$MODELS_DIR/loras"
if [ -n "$LORA" ]; then
    case $LORA in
        pixelized|pixelized-art)  LORA="$LORAS_DIR/pixelized-art.safetensors" ;;
        pixel-style|pixel-art-style) LORA="$LORAS_DIR/pixel-art-style.safetensors" ;;
    esac
    if [ ! -f "$LORA" ]; then
        echo "Error: LoRA not found at $LORA"
        echo "Available LoRAs:"
        ls "$LORAS_DIR"/*.safetensors 2>/dev/null || echo "  (none — download from civitai.com)"
        exit 1
    fi
fi

echo "Model:  $MODEL ($MODEL_PATH)"
if [ -n "$LORA" ]; then
    echo "LoRA:   $LORA (weight: $LORA_WEIGHT)"
fi
echo "Style:  $STYLE"
echo "Size:   ${WIDTH}x${HEIGHT}"
echo "Steps:  $STEPS"
echo "Prompt: $FULL_PROMPT"
echo ""

# Generate
for i in $(seq 1 "$COUNT"); do
    if [ "$COUNT" -gt 1 ]; then
        OUT_PATH="${OUTPUT%.png}_${i}.png"
        echo "[$i/$COUNT] Generating..."
    else
        OUT_PATH="$OUTPUT"
        echo "Generating..."
    fi

    START_TIME=$(python3 -c "import time; print(time.time())")

    LORA_ARGS=""
    if [ -n "$LORA" ]; then
        LORA_ARGS="--lora-model-dir $(dirname "$LORA") --lora $(basename "$LORA"):$LORA_WEIGHT"
    fi

    "$SD_BIN" \
        -m "$MODEL_PATH" \
        -p "$FULL_PROMPT" \
        -n "$NEG_PROMPT" \
        -W "$WIDTH" \
        -H "$HEIGHT" \
        --steps "$STEPS" \
        --seed "$SEED" \
        $LORA_ARGS \
        -o "$OUT_PATH"

    END_TIME=$(python3 -c "import time; print(time.time())")
    ELAPSED=$(python3 -c "print(f'{$END_TIME - $START_TIME:.1f}')")

    echo "Done: $OUT_PATH (${ELAPSED}s)"

    # Use a different seed for each image in batch
    if [ "$SEED" -ne -1 ] && [ "$COUNT" -gt 1 ]; then
        SEED=$((SEED + 1))
    fi
done

echo ""
echo "$OUT_PATH"
