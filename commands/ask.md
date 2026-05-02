# Query Council of AI Agents

Consult multiple AI coding agents (Gemini, OpenAI, Grok, Perplexity) to get diverse perspectives on complex technical decisions.

## When to Use

**Recommended for:**
- Architecture and design decisions
- Technology comparisons
- Debugging impasses after multiple failed attempts
- Build-vs-buy evaluations
- Security/performance/maintainability tradeoffs

**Not recommended for:** Simple implementations, quick fixes, or questions with single clear answers.

## Workflow

### Step 1: Gather User Preferences (unless flags already provided)

Ask the user ONE combined question covering:
1. Which providers to use (show only available ones based on configured API keys, with "All providers" as first/recommended option)
2. Verbosity level (standard recommended)

Skip this step if `--providers` and `--verbosity` flags were explicitly passed.

### Step 2: Auto-Context Detection

Unless `--no-context` flag is set, automatically detect and include relevant code files:
- Scan current directory for files matching keywords in the question
- Include up to 5 most relevant files (~10,000 tokens max)
- Mention which files were included

### Step 3: Agent Mode Detection

For complex analyses (2+ signals present: architecture/design keywords, depth request, review/decision language), offer enhanced analysis using Claude subagents:
- Briefly explain the option
- Ask if user wants standard or agent-enhanced mode
- Skip if `--no-agents` flag is set

### Step 4: Execute Query

**Agent-enhanced mode:** Use the `deep-execution` skill.

**Standard mode:** Use the `council-execution` skill.

Pass through all flags:
- `--providers=gemini,openai,grok,perplexity` (comma-separated)
- `--roles=balanced` (or security-focused, architecture, review, or individual role names)
- `--verbosity=standard` (brief, standard, detailed)
- `--debate` (enable two-round debate mode)
- `--file=path` (include file context)
- `--no-cache` (bypass cached responses)
- `--output=path` (save results to file)

### Step 5: Export Option

After displaying results, if user mentioned saving or if `--output` was specified, offer to save the full output as markdown.

## Critical Notes

- Use `--flag=value` syntax (no spaces) for all script parameters
- Place `--` before the prompt to prevent dashes from being parsed as flags
- Update progress throughout execution
- Handle provider failures gracefully — continue with available responses
- Display provider responses VERBATIM from the output file
