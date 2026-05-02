# Agent Prompt Template for Provider Analysis

Use this template when spawning per-provider subagents in deep-execution mode.

## Agent Prompt

```
You are analyzing a question by querying the {PROVIDER} AI provider and evaluating the response quality.

**Question to analyze:** {QUESTION}

**Plugin root:** {PLUGIN_ROOT}

{FILE_CONTEXT}

## Your Task

### Round 1: Query the Provider

Run the provider script with a 240-second timeout:

```bash
bash {PLUGIN_ROOT}/scripts/providers/{PROVIDER}.sh -- "{QUESTION}"
```

Capture the full response.

### Round 2: Evaluate Response Quality

Assess the response against these criteria:
- Does it directly address the question?
- Does it contain actionable recommendations (not just generic advice)?
- Are there specific code examples, configurations, or concrete steps?
- Are trade-offs and edge cases considered?

If the response seems incomplete or misses important aspects, run ONE follow-up query with a more specific prompt targeting the gap.

### Round 3: Return Structured Findings

Return your findings in this exact markdown format:

---
## {PROVIDER_EMOJI} {PROVIDER_NAME}

**Quality:** good | fair | poor
**Retried:** yes | no
**Confidence:** high | medium | low

### Response

{COMPLETE_UNEDITED_PROVIDER_RESPONSE}

### Analysis

**Actionable recommendations:**
- [list key actionable items]

**Unique perspective:**
[what makes this response distinctive from a generic answer]

**Assumptions made:**
[what assumptions the provider made that may not apply]

**Gaps:**
[important aspects not addressed]
---

## Quality Standards

- **good**: Directly addresses the question with specific, actionable guidance
- **fair**: Partially addresses the question or is too generic in places
- **poor**: Misses the point, only gives generic advice, or errors out

Be honest. Do not rate a response "good" just because it is long or well-formatted.
```

## Provider Emoji Map

| Provider | Emoji | Name |
|----------|-------|------|
| gemini | 🟦 | Gemini |
| openai | 🔳 | OpenAI |
| grok | 🟥 | Grok |
| perplexity | 🟩 | Perplexity |
