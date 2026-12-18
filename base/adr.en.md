# Architecture decisions (ADR)

An ADR records a decision that departs from the playbook's default or is costly to revert. It is short:
if it does not fit on one screen, it is a design, not an ADR.

## 1. When

| Case | Where it is recorded |
| --- | --- |
| Adopting something the side's convention marks as "not by default" | ADR |
| Adding a layer, base class or interface by convention | ADR |
| Changing a hard rule of the project's `AGENTS.md` | ADR |
| Choosing a structural dependency (ORM, framework, store, broker) | ADR |
| Local decision of a module with no effect outside it | "Particularities" of the module `AGENTS.md` |

## 2. Where and how

- File `docs/adr/NNNN-title-in-kebab-case.md`, sequential numbering:
  `docs/adr/0003-use-outbox-in-billing.md`.
- It is added in the same PR that implements the decision.
- An accepted ADR is not edited: a new one replaces it and the old one becomes `Superseded by NNNN`.
- The `AGENTS.md` (root or module) whose rules change links the current ADR.

## 3. Template

```markdown
# NNNN. {{Title in the imperative}}

- Status: {{proposed | accepted | superseded by NNNN}}
- Date: {{yyyy-mm-dd}}
- Scope: {{project | module <module>}}

## Context

{{What concrete problem exists and which playbook rule falls short.}}

## Decision

{{What is done, in one or two sentences.}}

## Consequences

{{What is gained, what is paid and what changes in AGENTS.md.}}
```
