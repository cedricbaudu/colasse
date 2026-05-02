---
name: council-execution
description: Executes a standard council query by running the council scripts and displaying results. Use when running /claude-council:ask in standard (non-agent) mode. Triggers on council query execution after provider selection.
---

# Council Query Execution

## Step 1: Run Query and Save to File

```bash
bash ${CLAUDE_PLUGIN_ROOT}/scripts/run-council.sh --providers=gemini,openai -- "Your question"
```

This outputs a saved file path (e.g., `.claude/council-cache/council-1734567890.md`).

**Flag syntax**: Use `=` with no spaces: `--providers=gemini,openai`

**CRITICAL**: Place `--` before the prompt to prevent dashes in your question from being parsed as flags.

## Step 2: Read and Display the Output VERBATIM

Use the Read tool on the file path returned by Step 1.

**CRITICAL**: Display file content EXACTLY as written. Do NOT:
- Reformat or reinterpret text
- Add your own headers or structure
- Summarize or abbreviate responses
- Skip any lines including separator lines (`---`)

Simply copy-paste the entire file content.

## Step 3: Complete the Synthesis Section

The file ends with a `## Synthesis` header. Write your synthesis UNDER that header:
- **Consensus**: Points where providers align
- **Divergence**: Points where providers differ
- **Recommendation**: Suggested best approach

## Step 4: Notify User of Saved Output

After displaying synthesis, tell the user:

> ---
> 💾 Full output saved to `.claude/council-cache/council-TIMESTAMP.md` (use actual filename)

## Output Format: Provider Names

The output file uses emoji prefixes for visual distinction:

| Provider | Prefix |
|----------|--------|
| Gemini | 🟦 Gemini |
| OpenAI | 🔳 OpenAI |
| Grok | 🟥 Grok |
| Perplexity | 🟩 Perplexity |
