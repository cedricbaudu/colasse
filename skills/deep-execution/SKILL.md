---
name: deep-execution
description: Executes an agent-enhanced council query using parallel Claude subagents for deeper analysis. Use when /claude-council:ask detects complex analysis needs (architecture decisions, design reviews, technology evaluations). Each subagent independently queries its provider and evaluates response quality.
---

# Agent-Enhanced Council Execution

## Step 1: Identify Available Providers

Check which providers are configured by looking for API key environment variables:
- `GEMINI_API_KEY` → gemini
- `OPENAI_API_KEY` → openai
- `GROK_API_KEY` or `XAI_API_KEY` → grok
- `PERPLEXITY_API_KEY` → perplexity

Get the default model for each from the provider scripts in `${CLAUDE_PLUGIN_ROOT}/scripts/providers/`.

## Step 2: Launch Parallel Subagents

Spawn all provider agents in ONE batch (single message, multiple tool calls) using `general-purpose` subagent type.

For each provider, use the agent prompt template from `${CLAUDE_PLUGIN_ROOT}/skills/deep-execution/agent-prompt-template.md`.

Pass to each agent:
- The user's question
- The provider name and script path
- The plugin root path
- Any included file context

## Step 3: Collect Results

Wait for ALL agents to complete before synthesis. Handle failures gracefully — continue with available responses.

## Step 4: Display Structured Results

For each provider that responded, display using this format:

```
## 🟦 Gemini [model-name]
**Quality:** good | **Confidence:** high

[provider response verbatim]

**Unique perspective:** [what made this response distinctive]
**Gaps identified:** [what was missing or unclear]
```

Use provider emojis: Gemini 🟦, OpenAI 🔳, Grok 🟥, Perplexity 🟩

## Step 5: Advanced Synthesis

Generate a weighted synthesis:
- **Consensus** (high confidence): Points where multiple providers agree with strong reasoning
- **Divergence**: Where providers meaningfully disagree and why
- **Blind spots**: Important considerations none of them raised
- **Recommendation**: Best approach weighted by reasoning quality, not just vote count

## Step 6: Save Output

Save the complete analysis to `.claude/council-cache/council-TIMESTAMP.md` and notify the user of the saved path.
