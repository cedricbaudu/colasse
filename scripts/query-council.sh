#!/bin/bash
# ABOUTME: Queries multiple AI providers in parallel and collects responses
# ABOUTME: Supports roles, caching, debate mode, and file context injection

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/retry.sh"
source "$SCRIPT_DIR/lib/cache.sh"
source "$SCRIPT_DIR/lib/display.sh"
source "$SCRIPT_DIR/lib/roles.sh"
source "$SCRIPT_DIR/lib/keys.sh"
source "$SCRIPT_DIR/lib/verbosity.sh"

resolve_grok_key

# ----- Defaults -----
PROVIDERS=""
ROLES=""
VERBOSITY="${COUNCIL_VERBOSITY:-standard}"
DEBATE=0
QUIET=0
NO_CACHE=0
FILE_CONTEXT=""
OUTPUT_PATH=""
PROMPT=""

# ----- Argument parsing -----
# Supports --flag=value and --flag value, and -- to stop flag parsing
parsing_flags=1
remaining_args=()

for arg in "$@"; do
    if [[ "$arg" == "--" ]]; then
        parsing_flags=0
        continue
    fi

    if [[ $parsing_flags -eq 1 && "$arg" == --* ]]; then
        case "$arg" in
            --providers=*)  PROVIDERS="${arg#--providers=}" ;;
            --roles=*)      ROLES="${arg#--roles=}" ;;
            --verbosity=*)  VERBOSITY="${arg#--verbosity=}" ;;
            --file=*)       FILE_CONTEXT="${arg#--file=}" ;;
            --output=*)     OUTPUT_PATH="${arg#--output=}" ;;
            --debate)       DEBATE=1 ;;
            --quiet)        QUIET=1 ;;
            --no-cache)     NO_CACHE=1 ;;
            *)
                # Try --flag value style (collect as remaining for next pass)
                remaining_args+=("$arg")
                ;;
        esac
    else
        remaining_args+=("$arg")
    fi
done

# Join remaining args as the prompt
PROMPT="${remaining_args[*]:-}"

if [[ -z "$PROMPT" ]]; then
    echo "Error: No prompt provided" >&2
    echo "Usage: $0 [--providers=gemini,openai] [--roles=balanced] -- \"Your question\"" >&2
    exit 1
fi

validate_verbosity "$VERBOSITY" || exit 1
export COUNCIL_VERBOSITY="$VERBOSITY"

# ----- Provider discovery -----
ALL_PROVIDERS=()
[[ -n "${GEMINI_API_KEY:-}" ]]     && ALL_PROVIDERS+=(gemini)
[[ -n "${OPENAI_API_KEY:-}" ]]     && ALL_PROVIDERS+=(openai)
[[ -n "${GROK_API_KEY:-}" ]]       && ALL_PROVIDERS+=(grok)
[[ -n "${PERPLEXITY_API_KEY:-}" ]] && ALL_PROVIDERS+=(perplexity)

if [[ ${#ALL_PROVIDERS[@]} -eq 0 ]]; then
    echo "Error: No API keys configured. Set at least one of: GEMINI_API_KEY, OPENAI_API_KEY, XAI_API_KEY, PERPLEXITY_API_KEY" >&2
    exit 1
fi

# Filter to requested providers if specified
if [[ -n "$PROVIDERS" ]]; then
    IFS=',' read -ra REQUESTED <<< "$PROVIDERS"
    ACTIVE_PROVIDERS=()
    for p in "${REQUESTED[@]}"; do
        for ap in "${ALL_PROVIDERS[@]}"; do
            [[ "$p" == "$ap" ]] && ACTIVE_PROVIDERS+=("$p")
        done
    done
    if [[ ${#ACTIVE_PROVIDERS[@]} -eq 0 ]]; then
        echo "Error: None of the requested providers ($PROVIDERS) have API keys configured" >&2
        exit 1
    fi
else
    ACTIVE_PROVIDERS=("${ALL_PROVIDERS[@]}")
fi

# ----- Role assignment -----
ROLE_ASSIGNMENTS=""
if [[ -n "$ROLES" ]]; then
    validate_roles "$ROLES" || exit 1
    ROLE_ASSIGNMENTS=$(assign_roles_to_providers "$ROLES" "${ACTIVE_PROVIDERS[@]}")
fi

# ----- File context injection -----
FULL_PROMPT="$PROMPT"
if [[ -n "$FILE_CONTEXT" && -f "$FILE_CONTEXT" ]]; then
    FILE_CONTENT=$(cat "$FILE_CONTEXT")
    FULL_PROMPT=$(cat <<EOF
${PROMPT}

--- File context: ${FILE_CONTEXT} ---
${FILE_CONTENT}
EOF
)
fi

# ----- TTY probe for lifecycle signals -----
COUNCIL_HAS_TTY=0
if [[ -t 1 ]] || { [[ -e /dev/tty ]] && exec 3>/dev/tty 2>/dev/null && exec 3>&-; }; then
    COUNCIL_HAS_TTY=1
fi
export COUNCIL_HAS_TTY

# Signal start
council_signal_state "yellow"

# ----- Open tmux pane if available -----
COUNCIL_PANE_DIR=""
if COUNCIL_PANE_DIR=$(display_pane_open 2>/dev/null); then
    :
fi

# ----- Parallel provider queries -----
TMPDIR_RESULTS=$(mktemp -d)
trap 'rm -rf "$TMPDIR_RESULTS"' EXIT

declare -A PIDS
declare -A MODELS

# Map provider to default model name
provider_default_model() {
    case "$1" in
        gemini)     echo "${GEMINI_MODEL:-gemini-3.1-pro-preview}" ;;
        openai)     echo "${OPENAI_MODEL:-gpt-5.5-pro}" ;;
        grok)       echo "${GROK_MODEL:-grok-4.20-reasoning}" ;;
        perplexity) echo "${PERPLEXITY_MODEL:-sonar-reasoning-pro}" ;;
    esac
}

for provider in "${ACTIVE_PROVIDERS[@]}"; do
    model=$(provider_default_model "$provider")
    MODELS[$provider]="$model"

    # Build prompt with role if assigned
    provider_role=$(get_provider_role "$provider" "$ROLE_ASSIGNMENTS")
    if [[ -n "$provider_role" ]]; then
        provider_prompt=$(build_prompt_with_role "$FULL_PROMPT" "$provider_role")
    else
        provider_prompt="$FULL_PROMPT"
    fi

    # Check cache first
    if [[ $NO_CACHE -eq 0 ]]; then
        key=$(cache_key "$provider" "$model" "$provider_prompt")
        cached=$(cache_get "$key" 2>/dev/null || echo "")
        if [[ -n "$cached" ]]; then
            echo "$cached" > "$TMPDIR_RESULTS/${provider}.txt"
            echo "cached" > "$TMPDIR_RESULTS/${provider}.status"
            [[ -n "$COUNCIL_PANE_DIR" ]] && {
                pane_status_event "$COUNCIL_PANE_DIR" "$provider" "cached" "" "$model"
                pane_response_write "$COUNCIL_PANE_DIR" "$provider" "$cached"
            }
            continue
        fi
    fi

    # Launch background query
    [[ -n "$COUNCIL_PANE_DIR" ]] && pane_status_event "$COUNCIL_PANE_DIR" "$provider" "querying" "" "$model"

    (
        start_ms=$(python3 -c 'import time; print(int(time.time() * 1000))' 2>/dev/null || echo 0)
        result=$(bash "$SCRIPT_DIR/providers/${provider}.sh" "$provider_prompt" 2>"$TMPDIR_RESULTS/${provider}.stderr" || true)
        end_ms=$(python3 -c 'import time; print(int(time.time() * 1000))' 2>/dev/null || echo 0)
        elapsed=$((end_ms - start_ms))

        if [[ -n "$result" ]]; then
            echo "$result" > "$TMPDIR_RESULTS/${provider}.txt"
            echo "ok:${elapsed}" > "$TMPDIR_RESULTS/${provider}.status"
            # Cache the result
            if [[ $NO_CACHE -eq 0 ]]; then
                key=$(cache_key "$provider" "$model" "$provider_prompt")
                cache_set "$key" "$provider" "$model" "$provider_prompt" "$result" 2>/dev/null || true
            fi
            [[ -n "$COUNCIL_PANE_DIR" ]] && {
                pane_status_event "$COUNCIL_PANE_DIR" "$provider" "complete" "$elapsed" "$model"
                pane_response_write "$COUNCIL_PANE_DIR" "$provider" "$result"
            }
        else
            stderr_content=$(cat "$TMPDIR_RESULTS/${provider}.stderr" 2>/dev/null || echo "Unknown error")
            echo "error" > "$TMPDIR_RESULTS/${provider}.status"
            echo "$stderr_content" > "$TMPDIR_RESULTS/${provider}.error"
            [[ -n "$COUNCIL_PANE_DIR" ]] && {
                pane_status_event "$COUNCIL_PANE_DIR" "$provider" "error" "" "$model"
                pane_error_write "$COUNCIL_PANE_DIR" "$provider" "$stderr_content"
            }
        fi
    ) &
    PIDS[$provider]=$!
done

# Wait for all background queries
for provider in "${!PIDS[@]}"; do
    wait "${PIDS[$provider]}" 2>/dev/null || true
done

# ----- Debate mode: round 2 -----
DEBATE_RESULTS=()
if [[ $DEBATE -eq 1 ]]; then
    # Build synthesis of round 1 for debate prompt
    round1_summary=""
    for provider in "${ACTIVE_PROVIDERS[@]}"; do
        if [[ -f "$TMPDIR_RESULTS/${provider}.txt" ]]; then
            response=$(cat "$TMPDIR_RESULTS/${provider}.txt")
            round1_summary+="
=== ${provider} ===
${response}
"
        fi
    done

    debate_prompt=$(cat <<EOF
You previously answered the following question. Now review what other AI systems said and provide a rebuttal or refinement of your answer.

Original question: ${PROMPT}

Other responses:
${round1_summary}

Your task: Identify where you agree, where you disagree, and what you'd add or change based on seeing these perspectives.
EOF
)

    declare -A DEBATE_PIDS
    for provider in "${ACTIVE_PROVIDERS[@]}"; do
        [[ -f "$TMPDIR_RESULTS/${provider}.txt" ]] || continue
        (
            result=$(bash "$SCRIPT_DIR/providers/${provider}.sh" "$debate_prompt" 2>/dev/null || true)
            if [[ -n "$result" ]]; then
                echo "$result" > "$TMPDIR_RESULTS/${provider}.debate.txt"
            fi
        ) &
        DEBATE_PIDS[$provider]=$!
    done

    for provider in "${!DEBATE_PIDS[@]}"; do
        wait "${DEBATE_PIDS[$provider]}" 2>/dev/null || true
    done
fi

# ----- Close tmux pane -----
[[ -n "$COUNCIL_PANE_DIR" ]] && display_pane_close "$COUNCIL_PANE_DIR"

# Signal completion
council_signal_state "green"

# ----- Build JSON output -----
TIMESTAMP=$(date +%s)
PROVIDERS_USED="${ACTIVE_PROVIDERS[*]}"

# Build providers JSON array
providers_json="["
first=1
for provider in "${ACTIVE_PROVIDERS[@]}"; do
    [[ $first -eq 0 ]] && providers_json+=","
    first=0

    status_file="$TMPDIR_RESULTS/${provider}.status"
    txt_file="$TMPDIR_RESULTS/${provider}.txt"
    error_file="$TMPDIR_RESULTS/${provider}.error"

    status="error"
    cached=false
    elapsed=""
    response=""
    error_msg=""

    if [[ -f "$status_file" ]]; then
        status_raw=$(cat "$status_file")
        case "$status_raw" in
            cached)
                status="ok"
                cached=true
                response=$(cat "$txt_file" 2>/dev/null | jq -Rs .)
                ;;
            ok:*)
                status="ok"
                elapsed="${status_raw#ok:}"
                response=$(cat "$txt_file" 2>/dev/null | jq -Rs .)
                ;;
            error)
                status="error"
                error_msg=$(cat "$error_file" 2>/dev/null | jq -Rs .)
                ;;
        esac
    fi

    model="${MODELS[$provider]:-}"
    role=$(get_provider_role "$provider" "$ROLE_ASSIGNMENTS")

    providers_json+=$(jq -n \
        --arg provider "$provider" \
        --arg status "$status" \
        --arg model "$model" \
        --arg role "$role" \
        --argjson cached "$cached" \
        --arg elapsed "$elapsed" \
        --argjson response "${response:-null}" \
        --argjson error "${error_msg:-null}" \
        '{
            provider: $provider,
            status: $status,
            model: $model,
            role: $role,
            cached: $cached,
            elapsed_ms: (if $elapsed != "" then ($elapsed | tonumber) else null end),
            response: $response,
            error: $error
        }')
done
providers_json+="]"

# Build debate JSON if applicable
debate_json="null"
if [[ $DEBATE -eq 1 ]]; then
    debate_json="["
    dfirst=1
    for provider in "${ACTIVE_PROVIDERS[@]}"; do
        debate_file="$TMPDIR_RESULTS/${provider}.debate.txt"
        [[ -f "$debate_file" ]] || continue
        [[ $dfirst -eq 0 ]] && debate_json+=","
        dfirst=0
        rebuttal=$(cat "$debate_file" | jq -Rs .)
        debate_json+=$(jq -n --arg provider "$provider" --argjson rebuttal "$rebuttal" \
            '{provider: $provider, rebuttal: $rebuttal}')
    done
    debate_json+="]"
fi

# Output final JSON
jq -n \
    --argjson timestamp "$TIMESTAMP" \
    --arg prompt "$PROMPT" \
    --arg providers "$PROVIDERS_USED" \
    --arg roles "$ROLES" \
    --arg verbosity "$VERBOSITY" \
    --argjson quiet_mode "$QUIET" \
    --argjson debate_mode "$DEBATE" \
    --argjson round1 "$providers_json" \
    --argjson round2 "$debate_json" \
    '{
        metadata: {
            timestamp: $timestamp,
            prompt: $prompt,
            providers: $providers,
            roles: $roles,
            verbosity: $verbosity,
            quiet_mode: $quiet_mode,
            debate_mode: $debate_mode
        },
        round1: $round1,
        round2: $round2
    }'
