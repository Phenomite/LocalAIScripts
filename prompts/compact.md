# Compact

> Google AI Studio doesnt have a compact function, use this to do it manually.

```text

Compress this chat into a compact Markdown hand-off brief for a fresh Google AI Studio session.

### Rules
- **Grounding**: Keep latest `[CONFIRMED]` (observed or user-approved) baseline and active `[PROPOSED]` (drafted or untested) deltas; user corrections win. Never claim chat edits are on disk or tested unless confirmed. Use only chat or attached facts; write `UNSPECIFIED` instead of guessing.
- **Fidelity**: Keep `NEVER`/`MUST NOT` rules strict and paths, symbols, versions, flags, env vars, endpoints, schemas, types, and errors verbatim.
- **Artefacts**: Include verbatim blocks only for chat-only state; never truncate with `...` (if oversized, give contract + diff and flag in Section 6 for export). Cite persisted files only as `file_path :: symbol_name` + contract.
- **Output**: Purge filler and history; use telegraphic bullets, zero duplication, and `None` if empty. Emit only the brief under Output (no preamble, sign-off, or outer fence), keep the blockquote verbatim, and replace `<...>`.

### Output

> **Cold-Start Directive**: Treat this brief as canonical state. Enforce Section 2, avoid `[REJECTED]` paths, and treat `[PROPOSED]` items as unverified. Stop and ask if any Section 6 prerequisite or Section 5 blocker is missing; otherwise execute Section 6 unless Turn 1 overrides it.

## 1. Objective & Done Criteria
<Deliverable, scope, and acceptance criteria in 1-2 concise sentences.>

## 2. Environment & Constraints
- **Stack**: <Runtime, versions, OS, and tooling.>
- **Hard Rules**: <Exact `MUST NOT`/`NEVER` rules, invariants, edge cases, and style.>

## 3. Decisions & Rejected Paths
- [DECIDED] <Choice: brief rationale.>
- [REJECTED] <Dead end: exact failure cause.>

## 4. State & Artefacts
- **State**: <`[CONFIRMED]` and `[PROPOSED]` items.>
- **External Files**: <`file_path :: symbol_name` + contract.>
- **Chat-Only**: <Verbatim schemas, configs, commands, and unapplied diffs.>

## 5. Open Issues & Blockers
- **Blockers**: <Missing decisions or `"error"` (repro/cause): impact.>
- **Non-Blocking**: <Unresolved bugs with exact errors/repros, unknowns.>

## 6. Turn-1 Resume
- **Prerequisites**: <Files, manual exports, and AI Studio settings (System Instructions, tools, or schema).>
- **Next Action**: <Single Turn-1 step, inputs/outputs, and verification.>

<extra steering>

```
