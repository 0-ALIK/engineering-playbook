# Agents-First Conventions

Goal: multiple agents (and people) work in parallel with reduced context, without stepping on each other and without breaking what belongs to others.

This document applies equally to backend and frontend. Each side makes the names concrete (suffixes,
contract file, composition file) in its `architecture.md`. How a change is integrated and closed is in
[delivery.md](delivery.en.md).

## 1. Hard rules

1. **A change touches one module.** If a change needs two modules, it is split into two PRs and the order is explained.
2. **Internals from another module are not imported.** Only its public contract, as defined by the side's convention.
3. **`platform/` only receives additive changes** that do not change existing signatures. Any other change is
   justified in the PR: it is shared code and affects everyone.
4. **Files and suffixes are not renamed** to "tidy up". Names are search indexes.
5. **No opportunistic refactors.** They are reported and done separately.
6. **No preventive abstractions.** Without a second use case, there is no interface.
7. **No dependencies are added without justification** (see [delivery.md §5](delivery.en.md#5-dependencies)).
8. **One file exposes one main symbol.** If it exports five unrelated things, they are several files.
9. **Generated code is not edited** (clients, `dist/`, build artifacts). It is regenerated.
10. **What is not understood is not deleted.** It is investigated and reported.
11. **There is no `shared/` or `common/`.** Cross-cutting code is `platform/`; anything with business rules is a module with an owner.

## 2. Names as a search index

Suffixes make it possible to find everything relevant with a `grep` and they are mandatory. The concrete table
lives in the vendored project's `conventions/architecture.md`.

Common rules:

- Files with a role suffix. The format (`kebab-case`, `snake_case`) is set by the side or the port.
- The file name anticipates the symbol: `project.service.ts` exports `ProjectService`.
- Forbidden: `utils`, `helpers`, `common`, `misc`, `shared`, `manager` and `handler` as a file name
  without a role. The module's public contract file exists **only** as a contract, never as a
  catch-all.

## 3. Size and shape

| Limit | Guide value | Warning sign |
| --- | --- | --- |
| File | ≤ 300 lines | > 400: split by responsibility |
| Function | ≤ 50 lines | > 80: extract rule to a service |
| Parameters | ≤ 4 | more: use a DTO |
| Folder depth in a module | 2 levels | 3+: separate modules |
| Root `AGENTS.md` | maximum 200 lines | more: move detail to `docs/agents/<topic>.md` |
| Module `AGENTS.md` | maximum 150 lines | more: move detail to `docs/agents/<module>-<topic>.md` |

Code limits are guides, not dogma: they are broken with a reason, not for convenience.

The `AGENTS.md` limits are maximums and are checked with `wc -l`. When an `AGENTS.md` grows:

- What an agent needs in every task stays in the file: stack, commands, hard rules, where code goes
  and the context map.
- The detail of a topic (flows, integrations, local decisions) moves to `docs/agents/<topic>.md`.
- Every moved file is added as a row of the context map. A file in `docs/agents/` that is not in the
  map does not exist for the agent.

## 4. One file, one role

- Do not mix two roles in the same file: use case, persistence, contract, or UI.
- Do not mix input and output contracts, unless they are symmetric and trivial.
- Do not mix the domain model with its transport or persistence mapping.

## 5. Contracts between modules

A module exposes in its public contract only what another module may consume:

- Public use cases.
- Input/output contracts.
- Types and events the consumer needs.

A module **does not** expose: persistence, internal services, adapters, or internal UI pieces. What
exactly it exports is set by the side's convention.

Changing the contract is an API change and follows [delivery.md §4](delivery.en.md#4-contracts-and-apis).

## 6. Context: how an agent should orient itself

Expected routine, in order, stopping when it is already enough:

1. Read the root `AGENTS.md` (stack, commands, limits, context map).
2. Read the `AGENTS.md` of the affected module.
3. `grep` by suffix inside the module.
4. Read the file closest to the change and its test.
5. Only then open `platform/` if there is a cross-cutting effect.

A repository is well designed for agents if those five steps are enough and reading the whole repo is **not** necessary.

Reading rule: from the playbook, open only what the root `AGENTS.md` context map points to for the
task. If the task is not in the map or the context is not enough, ask instead of reading everything.

That is why:

- No important logic in giant "central" files.
- No imports through internal barrels that force opening ten files to understand one.
- No implicit configuration: if something is registered, it is visible in the side's composition file.
- Comments only for the non-obvious **why**. The **what** is stated by the code.

## 7. Working in parallel

- **Ownership per module**: two agents do not work on the same module at the same time without agreeing on it.
- Shared files (composition, root routes, dependency manifest) are touched at the end and in a single PR.
- Data schema changes follow the side's persistence convention.
- If two changes need the same new contract, one creates it and the other consumes it in a later PR.

## 8. Warning signs

If any appears, stop and report before continuing:

- A warning sign from the §3 table is exceeded.
- A `utils/`, `helpers/`, `shared/`, or `common/` folder appears inside a module or at the root of `src/`.
- An edge layer (controller, page) imports persistence, SDK, or HTTP directly.
- A persistence or transport layer has business rules.
- A use case imports another use case from the same module.
- A module imports a deep path from another module.
- A test needs to boot the whole application to test a rule.
- A one-line change forces touching five modules.
