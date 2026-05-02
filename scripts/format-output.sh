#!/bin/bash
# ABOUTME: Formats council JSON output as markdown for display and file storage
# ABOUTME: Handles single-round and debate-mode output with provider emoji headers

set -euo pipefail

# Colors — only when writing to a terminal
if [[ -t 1 ]]; then
    BLUE='\033[34m'
    WHITE='\033[37m'
    RED='\033[31m'
    GREEN='\033[32m'
    DIM='\033[2m'
    BOLD='\033[1m'
    RESET='\033[0m'
else
    BLUE='' WHITE='' RED='' GREEN='' DIM='' BOLD='' RESET=''
fi

# Provider emoji mapping
provider_emoji() {
    case "$1" in
        gemini)     echo "🟦" ;;
        openai)     echo "🔳" ;;
        grok)       echo "🟥" ;;
        perplexity) echo "🟩" ;;
        *)          echo "⬜" ;;
    esac
}

provider_color() {
    case "$1" in
        gemini)     echo "$BLUE" ;;
        openai)     echo "$WHITE" ;;
        grok)       echo "$RED" ;;
        perplexity) echo "$GREEN" ;;
        *)          echo "" ;;
    esac
}

# Build header for a provider response
# Usage: build_header <provider> <model> <role> <is_rebuttal>
build_header() {
    local provider="$1"
    local model="${2:-}"
    local role="${3:-}"
    local is_rebuttal="${4:-0}"

    local emoji color name_upper
    emoji=$(provider_emoji "$provider")
    color=$(provider_color "$provider")
    name_upper=$(echo "$provider" | tr '[:lower:]' '[:upper:]')

    local label="$name_upper"
    [[ -n "$model" ]] && label+=" · ${model}"
    [[ -n "$role" ]]  && label+=" [${role}]"
    [[ "$is_rebuttal" == "1" ]] && label+=" (rebuttal)"

    echo -e "${emoji} ${color}${BOLD}${label}${RESET}"
    echo ""
}

# Read JSON from stdin or file argument or direct string
INPUT=""
if [[ $# -gt 0 ]]; then
    if [[ -f "$1" ]]; then
        INPUT=$(cat "$1")
    else
        INPUT="$1"
    fi
else
    INPUT=$(cat)
fi

# Validate JSON
if ! echo "$INPUT" | jq empty 2>/dev/null; then
    echo "Error: Invalid JSON input" >&2
    exit 1
fi

# Extract metadata
PROMPT=$(echo "$INPUT" | jq -r '.metadata.prompt // ""')
QUIET_MODE=$(echo "$INPUT" | jq -r '.metadata.quiet_mode // false')
DEBATE_MODE=$(echo "$INPUT" | jq -r '.metadata.debate_mode // false')
TIMESTAMP=$(echo "$INPUT" | jq -r '.metadata.timestamp // ""')

# Header
echo "# Council Response"
echo ""
echo "> **Query:** ${PROMPT}"
[[ -n "$TIMESTAMP" ]] && echo "> **Date:** $(date -d "@${TIMESTAMP}" '+%Y-%m-%d %H:%M' 2>/dev/null || date -r "${TIMESTAMP}" '+%Y-%m-%d %H:%M' 2>/dev/null || echo "$TIMESTAMP")"
echo ""
echo "---"
echo ""

# Display round 1 responses
if [[ "$DEBATE_MODE" == "true" ]]; then
    echo "## Round 1: Initial Responses"
    echo ""
fi

if [[ "$QUIET_MODE" != "true" ]]; then
    echo "$INPUT" | jq -r '.round1[] | @base64' | while IFS= read -r encoded; do
        entry=$(echo "$encoded" | base64 -d)
        provider=$(echo "$entry" | jq -r '.provider')
        model=$(echo "$entry"    | jq -r '.model // ""')
        role=$(echo "$entry"     | jq -r '.role // ""')
        status=$(echo "$entry"   | jq -r '.status')
        response=$(echo "$entry" | jq -r '.response // ""')
        error=$(echo "$entry"    | jq -r '.error // ""')
        cached=$(echo "$entry"   | jq -r '.cached // false')

        build_header "$provider" "$model" "$role" "0"

        if [[ "$status" == "ok" ]]; then
            echo "$response"
            [[ "$cached" == "true" ]] && echo -e "${DIM}*(cached)*${RESET}"
        else
            echo -e "${RED}⚠ Provider error${RESET}"
            [[ -n "$error" ]] && echo -e "${DIM}${error}${RESET}"
        fi

        echo ""
        echo "---"
        echo ""
    done
fi

# Display round 2 (debate) if present
if [[ "$DEBATE_MODE" == "true" ]]; then
    round2=$(echo "$INPUT" | jq -r '.round2')
    if [[ "$round2" != "null" && "$round2" != "[]" ]]; then
        echo "## Round 2: Rebuttals"
        echo ""

        echo "$INPUT" | jq -r '.round2[] | @base64' | while IFS= read -r encoded; do
            entry=$(echo "$encoded" | base64 -d)
            provider=$(echo "$entry"  | jq -r '.provider')
            rebuttal=$(echo "$entry"  | jq -r '.rebuttal // ""')

            model=$(echo "$INPUT" | jq -r --arg p "$provider" '.round1[] | select(.provider == $p) | .model // ""')
            role=$(echo "$INPUT"  | jq -r --arg p "$provider" '.round1[] | select(.provider == $p) | .role // ""')

            build_header "$provider" "$model" "$role" "1"

            if [[ -n "$rebuttal" ]]; then
                echo "$rebuttal"
            else
                echo -e "${DIM}*(no rebuttal)*${RESET}"
            fi

            echo ""
            echo "---"
            echo ""
        done
    fi
fi

# Synthesis placeholder — council-execution skill fills this in
echo "## Synthesis"
echo ""
