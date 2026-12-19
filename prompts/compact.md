# Compact

> Google AI Studio doesnt have a compact function, use this to do it manually.

```text

Act as a lossless state-compression engine. Compress our entire conversation into a dense, machine-optimized handoff brief so a fresh context window can resume this exact work with zero drift or regression.

### Compression Rules
- **Temporal Resolution**: Treat the latest confirmed state as canonical. Purge conversational filler, historical narrative, and superseded specs.
- **Strict Constraint Fidelity**: Preserve hard rules, versions, and negative constraints (`NEVER`, `MUST NOT`) at full severity—never soften a prohibition into a preference.
- **Zero Lossy Paraphrasing**: Keep exact identifiers, file paths, CLI flags, env vars, schemas, types, and error strings verbatim.
- **Epistemic Honesty**: Tag state explicitly as `[VERIFIED]` (tested/confirmed) or `[UNVERIFIED]` (proposed/untested). Never list planned work as completed.
- **Artifact Strategy**: Preserve exact final schemas, interfaces, configs, and modified snippets verbatim. For untouched files I will re-attach externally, cite only `file_path :: symbol_name` and their contracts.
- **Clean Extraction**: Output ONLY the structured Markdown brief below (zero preamble, zero sign-off, and do not wrap the entire output in an outer code block).

### Output Format

> **Cold-Start Directive**: Treat this brief as canonical prior state. Enforce all constraints strictly, do not re-suggest `[REJECTED]` paths, and execute Section 6 next.

## 1. Core Objective & DoD
- Target deliverable, ultimate goal, and definition of "done" (1–2 sentences).

## 2. Environment & Hard Constraints
- Exact tech stack/versions, runtime/OS, style/format rules, edge cases, and non-negotiable prohibitions (`MUST NOT` / `NEVER`).

## 3. Decisions & Rejected Paths
- **[DECIDED]**: Locked architectural/logic choices + 1-line rationale.
- **[REJECTED]**: Abandoned approaches/dead ends + exact failure cause (prevent the next session from re-suggesting them).

## 4. Current State & Artifacts
- Status split explicitly into `[VERIFIED]` vs `[UNVERIFIED]`.
- Exact file paths modified, locked API/data schemas, CLI commands, and final verbatim code/config blocks not stored externally.

## 5. Open Questions & Blockers
- Unresolved bugs (with exact error messages/codes), missing inputs, and unconfirmed assumptions.

## 6. Immediate Next Step
- The single, exact action to execute in Turn 1 of the next session.

<extra steering>

```
