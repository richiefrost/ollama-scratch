#!/bin/bash
# Iterative sprite generation with vision model feedback loop
# Wraps generate-sprite.sh and uses Ollama vision model to judge results
#
# Usage: ./iterate-sprite.sh "a treasure chest" -s pixel [generate-sprite.sh options]
#
# Extra options (must come before the prompt):
#   --max-tries N        max generation attempts    (default: 10)
#   --vision-model NAME  Ollama vision model        (default: moondream)

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OLLAMA_URL="http://localhost:11434"

# Iterate-specific defaults
MAX_TRIES=10
VISION_MODEL="moondream"
# Separate our flags from generate-sprite.sh flags
GEN_ARGS=()
PROMPT=""

while [[ $# -gt 0 ]]; do
    case $1 in
        --max-tries)    MAX_TRIES="$2"; shift 2 ;;
        --vision-model) VISION_MODEL="$2"; shift 2 ;;
        -*)             GEN_ARGS+=("$1" "$2"); shift 2 ;;
        *)
            if [ -z "$PROMPT" ]; then
                PROMPT="$1"
            else
                GEN_ARGS+=("$1")
            fi
            shift
            ;;
    esac
done

if [ -z "$PROMPT" ]; then
    echo "Usage: ./iterate-sprite.sh \"a treasure chest\" -s pixel [options]"
    echo ""
    echo "Iterate options:"
    echo "  --max-tries N        max attempts (default: 10)"
    echo "  --vision-model NAME  Ollama vision model (default: moondream)"
    echo ""
    echo "All other flags are passed to generate-sprite.sh"
    exit 1
fi

# Extract style from args for the judge prompt (default: pixel)
STYLE="pixel"
for i in "${!GEN_ARGS[@]}"; do
    if [[ "${GEN_ARGS[$i]}" == "-s" || "${GEN_ARGS[$i]}" == "--style" ]]; then
        STYLE="${GEN_ARGS[$((i+1))]}"
    fi
done

# Check Ollama is running
if ! curl -s "$OLLAMA_URL/api/tags" > /dev/null; then
    echo "Error: Ollama not running. Start it with 'ollama serve' or the Ollama app."
    exit 1
fi

# Ensure vision model is available
if ! ollama list | grep -q "$VISION_MODEL"; then
    echo "Vision model '$VISION_MODEL' not found. Pulling it..."
    ollama pull "$VISION_MODEL"
fi

judge_image() {
    local image_path="$1"
    local original_prompt="$2"
    local style="$3"

    local tmpfile
    tmpfile=$(mktemp)
    python3 -c "
import json, base64, sys
with open(sys.argv[2], 'rb') as f:
    b64 = base64.b64encode(f.read()).decode()
payload = {
    'model': sys.argv[1],
    'messages': [{
        'role': 'user',
        'content': 'Describe what you see in this image in one sentence.',
        'images': [b64]
    }],
    'stream': False
}
json.dump(payload, open(sys.argv[3], 'w'))
" "$VISION_MODEL" "$image_path" "$tmpfile"

    local response
    response=$(curl -s "$OLLAMA_URL/api/chat" -d @"$tmpfile")
    rm -f "$tmpfile"

    echo "$response" | python3 -c "import sys,json; print(json.load(sys.stdin)['message']['content'])"
}

get_tweaks() {
    local image_path="$1"
    local current_prompt="$2"
    local style="$3"
    local description="$4"
    local original_prompt="$5"

    local tmpfile
    tmpfile=$(mktemp)
    python3 -c "
import json, sys
payload = {
    'model': sys.argv[1],
    'messages': [
        {'role': 'system', 'content': 'You are a stable diffusion prompt engineer. Given a failed generation attempt, suggest a better prompt. Reply with ONLY the improved prompt text, nothing else. Keep it concise. Do not include style keywords like pixel art.'},
        {'role': 'user', 'content': (
            'I want to generate: ' + json.dumps(sys.argv[2]) + '\n'
            'I tried the prompt: ' + json.dumps(sys.argv[3]) + '\n'
            'But the result looked like: ' + json.dumps(sys.argv[4]) + '\n\n'
            'Suggest a better prompt that will produce: ' + json.dumps(sys.argv[2])
        )}
    ],
    'stream': False
}
json.dump(payload, open(sys.argv[5], 'w'))
" "$TEXT_MODEL" "$original_prompt" "$current_prompt" "$description" "$tmpfile"

    local response
    response=$(curl -s "$OLLAMA_URL/api/chat" -d @"$tmpfile")
    rm -f "$tmpfile"

    echo "$response" | python3 -c "import sys,json; print(json.load(sys.stdin)['message']['content'])"
}

TEXT_MODEL="llama3.2:3b"

description_matches() {
    # Use a text LLM to judge if the description semantically matches the prompt
    local description="$1"
    local prompt="$2"

    local tmpfile
    tmpfile=$(mktemp)
    python3 -c "
import json, sys
payload = {
    'model': sys.argv[1],
    'messages': [
        {'role': 'system', 'content': 'You judge if AI-generated images match requests. Be lenient - if the description is roughly the same subject, say YES. Only say NO if it is a completely different object.'},
        {'role': 'user', 'content': 'Request: ' + json.dumps(sys.argv[3]) + '\nImage description: ' + json.dumps(sys.argv[2]) + '\nMatch? YES or NO only.'}
    ],
    'stream': False
}
json.dump(payload, open(sys.argv[4], 'w'))
" "$TEXT_MODEL" "$description" "$prompt" "$tmpfile"

    local response
    response=$(curl -s "$OLLAMA_URL/api/chat" -d @"$tmpfile")
    rm -f "$tmpfile"

    local answer
    answer=$(echo "$response" | python3 -c "import sys,json; print(json.load(sys.stdin)['message']['content'])")
    echo "  Match check ($TEXT_MODEL): $answer" >&2
    echo "$answer" | grep -iq "yes"
}

unload_vision() {
    curl -s "$OLLAMA_URL/api/generate" -d "{\"model\":\"$VISION_MODEL\",\"prompt\":\"\",\"keep_alive\":0}" > /dev/null
}

echo "=============================================="
echo "  Iterative Sprite Generation"
echo "=============================================="
echo "Prompt:    $PROMPT"
echo "Style:     $STYLE"
echo "Max tries: $MAX_TRIES"
echo "Judge:     $VISION_MODEL"
echo ""

CURRENT_PROMPT="$PROMPT"

for attempt in $(seq 1 "$MAX_TRIES"); do
    echo "--- Attempt $attempt/$MAX_TRIES ---"
    echo "Prompt: $CURRENT_PROMPT"
    echo ""

    # Generate image
    OUTPUT="$SCRIPT_DIR/output/iterate_${attempt}.png"
    "$SCRIPT_DIR/generate-sprite.sh" "$CURRENT_PROMPT" -o "$OUTPUT" "${GEN_ARGS[@]}"
    echo ""

    # Judge it
    echo "Judging with $VISION_MODEL..."
    DESCRIPTION=$(judge_image "$OUTPUT" "$PROMPT" "$STYLE")
    echo "Sees: $DESCRIPTION"

    if description_matches "$DESCRIPTION" "$PROMPT"; then
        echo ""
        echo "=== ACCEPTED on attempt $attempt ==="
        echo "$OUTPUT"
        unload_vision
        exit 0
    else
        echo "-> does not match '$PROMPT'"
    fi

    # Get prompt tweaks for next attempt
    if [ "$attempt" -lt "$MAX_TRIES" ]; then
        echo ""
        echo "Getting prompt suggestions..."
        TWEAKED=$(get_tweaks "$OUTPUT" "$CURRENT_PROMPT" "$STYLE" "$DESCRIPTION" "$PROMPT")
        echo "Suggested: $TWEAKED"
        CURRENT_PROMPT="$TWEAKED"
    fi

    echo ""
done

# If we get here, we exhausted all tries
echo "=== GAVE UP after $MAX_TRIES attempts ==="
echo "Best effort images are in output/iterate_*.png"
unload_vision
exit 1
