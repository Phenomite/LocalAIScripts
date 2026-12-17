# Compact

> Google AI Studio doesnt have a compact function, use this to do it manually.

```text

Act as a state-compression engine. Summarize our entire conversation so far into a dense, lossless, comprehensive handoff brief so I can seamlessly resume this exact work in a fresh context window.

Exclude all conversational filler, pleasantries, historical prose and dead ends that were abandoned. Structure the output strictly using the following sections:

1. **Core Objective**: The ultimate goal, target deliverable, and definition of "done" (1–2 sentences).
2. **Established Context & Constraints**: Hard rules, tech stack, tone/style guidelines, edge cases, and non-negotiable requirements we agreed upon.
3. **Current State & Artifacts**: Exact progress made so far. Include final versions of key code snippets, schemas, outlines, or decisions already locked in.
4. **Open Questions & Blockers**: Unresolved issues, bugs, or missing inputs that still need to be addressed.
5. **Immediate Next Step**: The exact, single action we need to execute on the very next turn.

Keep the formatting ultra-compact using bullet points and technical shorthand where possible (that you would understand). Prioritize exact variable names, file paths, and specific values over general descriptions.

<extra steering>

```
