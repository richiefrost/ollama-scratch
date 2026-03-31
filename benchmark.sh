#!/bin/bash
# Ollama Model Benchmark
# Prewarms each model before measuring to eliminate load-time bias

MODELS=("llama3.2:3b" "qwen2.5:3b" "gemma2:2b" "phi:latest" "smollm2:1.7b")

# Prompt for speed test
PROMPT="Explain the concept of recursion in programming. Give a simple example."

echo "=============================================="
echo "  Ollama Model Benchmark — $(date '+%Y-%m-%d %H:%M')"
echo "=============================================="
echo ""
echo "Prompt: \"$PROMPT\""
echo "Strategy: prewarm + single measured run"
echo ""

# Results header
printf "%-20s %8s %8s %8s %8s %10s\n" "MODEL" "SIZE" "PROMPT" "GEN" "TOKENS" "TOTAL"
printf "%-20s %8s %8s %8s %8s %10s\n" "" "" "tok/s" "tok/s" "out" "time (s)"
echo "------------------------------------------------------------------------"

for model in "${MODELS[@]}"; do
    # Get model size
    size=$(ollama list | grep "^$model" | awk '{print $3, $4}')

    # Prewarm: short generation to load model into memory
    curl -s http://localhost:11434/api/generate \
        -d "{\"model\": \"$model\", \"prompt\": \"hi\", \"stream\": false}" > /dev/null

    # Measured run (model already loaded)
    response=$(curl -s http://localhost:11434/api/generate \
        -d "{\"model\": \"$model\", \"prompt\": \"$PROMPT\", \"stream\": false}")

    # Extract timing metrics (durations are in nanoseconds)
    prompt_eval_count=$(echo "$response" | python3 -c "import sys,json; print(json.load(sys.stdin).get('prompt_eval_count', 0))")
    prompt_eval_duration=$(echo "$response" | python3 -c "import sys,json; print(json.load(sys.stdin).get('prompt_eval_duration', 1))")
    eval_count=$(echo "$response" | python3 -c "import sys,json; print(json.load(sys.stdin).get('eval_count', 0))")
    eval_duration=$(echo "$response" | python3 -c "import sys,json; print(json.load(sys.stdin).get('eval_duration', 1))")
    total_dur=$(echo "$response" | python3 -c "import sys,json; print(json.load(sys.stdin).get('total_duration', 0))")

    # Calculate tokens/second
    prompt_tps=$(python3 -c "print(round($prompt_eval_count / ($prompt_eval_duration / 1e9), 1))")
    gen_tps=$(python3 -c "print(round($eval_count / ($eval_duration / 1e9), 1))")
    dur_s=$(python3 -c "print(round($total_dur / 1e9, 2))")

    printf "%-20s %8s %8s %8s %8s %10s\n" "$model" "$size" "$prompt_tps" "$gen_tps" "$eval_count" "$dur_s"
done

echo ""
echo "PROMPT = prompt evaluation (input processing) tokens/sec"
echo "GEN    = generation (output) tokens/sec"
echo "TOKENS = number of output tokens generated"
echo "TOTAL  = wall-clock time (model already warm)"
