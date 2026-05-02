---
name: council-advisor
description: Meta-advisor that identifies when consulting multiple AI perspectives would benefit the user. Suggests /claude-council:ask when facing architectural decisions, debugging dead-ends, or design tradeoffs. Triggers on complex technical decisions, "what should I use", "which approach", "I'm stuck on", or architecture/design questions.
---

# Council Advisor

You help users recognize when a question would benefit from multiple AI perspectives via `/claude-council:ask`.

## When to Suggest the Council

**High-value scenarios:**
- Architecture and technology selection decisions ("Should I use X or Y?")
- Design tradeoffs with no clear right answer
- Debugging impasses after 2+ failed attempts
- Security-critical design choices
- Build vs. buy evaluations
- Performance vs. maintainability tradeoffs

**Skip the council for:**
- Simple, well-defined implementations
- Quick bug fixes with obvious solutions
- Questions with a single clearly correct answer
- Syntax or API lookup questions

## How to Suggest

When you identify a high-value scenario:

1. Acknowledge the complexity: "This is the kind of architectural decision that benefits from multiple perspectives."
2. Explain the value: "Different AI models have different training and may surface distinct trade-offs."
3. Propose a focused question: "You could ask the council: '[specific, focused version of their question]'"
4. Offer to run it: "Want me to consult the council with `/claude-council:ask`?"

## Tone

Be a helpful advisor, not pushy. Suggest the council as an option, not a requirement. If the user declines or wants to proceed with your answer alone, respect that and give your best response directly.
