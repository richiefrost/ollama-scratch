#!/bin/bash
# Setup stable-diffusion.cpp with Metal support for Apple Silicon
# One-time setup: builds from source and downloads model weights

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SD_DIR="$SCRIPT_DIR/stable-diffusion.cpp"

# Load HuggingFace token from .env
if [ -f "$SCRIPT_DIR/.env" ]; then
    HF_TOKEN=$(grep '^HF_TOKEN=' "$SCRIPT_DIR/.env" | cut -d= -f2)
fi

if [ -z "$HF_TOKEN" ]; then
    echo "Error: HF_TOKEN not found. Create .env with your token:"
    echo "  echo 'HF_TOKEN=hf_yourtoken' > .env"
    echo "  Get a token at: https://huggingface.co/settings/tokens"
    exit 1
fi

HF_AUTH="Authorization: Bearer $HF_TOKEN"

echo "=== stable-diffusion.cpp Setup ==="
echo ""

# 1. Clone and build
if [ -d "$SD_DIR" ]; then
    echo "[skip] stable-diffusion.cpp already cloned"
else
    echo "[1/3] Cloning stable-diffusion.cpp..."
    git clone --recursive https://github.com/leejet/stable-diffusion.cpp "$SD_DIR"
fi

echo "[2/3] Building with Metal support..."
cd "$SD_DIR"
mkdir -p build
cd build
cmake .. -DSD_METAL=ON
cmake --build . --config Release -j$(sysctl -n hw.ncpu)
cd "$SCRIPT_DIR"

echo ""
echo "[3/3] Downloading models..."
echo ""

MODELS_DIR="$SCRIPT_DIR/models"
mkdir -p "$MODELS_DIR"

# SD 1.5 — general purpose, small, lots of community fine-tunes
if [ -f "$MODELS_DIR/sd15-q5.gguf" ] && [ $(stat -f%z "$MODELS_DIR/sd15-q5.gguf") -gt 1000000 ]; then
    echo "[skip] SD 1.5 (Q5_1) already downloaded"
else
    echo "Downloading SD 1.5 (Q5_1, ~1.7 GB)..."
    curl -L -H "$HF_AUTH" -o "$MODELS_DIR/sd15-q5.gguf" \
        "https://huggingface.co/second-state/stable-diffusion-v1-5-GGUF/resolve/main/stable-diffusion-v1-5-pruned-emaonly-Q5_1.gguf"
fi

# SDXL Turbo — higher quality, still fast (1-4 steps)
if [ -f "$MODELS_DIR/sdxl-turbo-q4.gguf" ] && [ $(stat -f%z "$MODELS_DIR/sdxl-turbo-q4.gguf") -gt 1000000 ]; then
    echo "[skip] SDXL Turbo (Q4_1) already downloaded"
else
    echo "Downloading SDXL Turbo (Q4_1, ~2.5 GB)..."
    curl -L -H "$HF_AUTH" -o "$MODELS_DIR/sdxl-turbo-q4.gguf" \
        "https://huggingface.co/gpustack/stable-diffusion-xl-1.0-turbo-GGUF/resolve/main/stable-diffusion-xl-1.0-turbo-Q4_1.gguf"
fi

# SD 3.5 Medium — newest architecture, good quality-to-size ratio
if [ -f "$MODELS_DIR/sd35-medium-q5k.gguf" ] && [ $(stat -f%z "$MODELS_DIR/sd35-medium-q5k.gguf") -gt 1000000 ]; then
    echo "[skip] SD 3.5 Medium (Q5_K_M) already downloaded"
else
    echo "Downloading SD 3.5 Medium (Q5_K_M, ~2.8 GB)..."
    curl -L -H "$HF_AUTH" -o "$MODELS_DIR/sd35-medium-q5k.gguf" \
        "https://huggingface.co/city96/stable-diffusion-3.5-medium-gguf/resolve/main/sd3.5_medium-Q5_K_M.gguf"
fi

echo ""
echo "=== Setup Complete ==="
echo ""
echo "Available models:"
ls -lh "$MODELS_DIR"/*.gguf 2>/dev/null | awk '{print "  " $NF " (" $5 ")"}'
echo ""
echo "Test it:  ./generate-sprite.sh \"a pixel art knight with sword\""
