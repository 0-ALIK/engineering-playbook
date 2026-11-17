# Agents-First Conventions

Goal: multiple agents (and people) work in parallel with reduced context, without stepping on each other and without breaking what belongs to others.

## 1. Hard rules

1. **A change touches one module.** If a change needs two modules, it is split into two PRs and the order is explained.
2. **Internals from another module are not imported.** Only `modules/<module>` (its `index.ts`).
3. **`platform/` is not modified without explicit justification** in the PR. It is shared code: a change affects everyone.
4. **Files and suffixes are not renamed** to "tidy up". Names are search indexes.
5. **No opportunistic refactors.** They are reported and done separately.
6. **No preventive abstractions.** Without a second use case, there is no interface.
7. **No dependencies are added** without justification (see the side's convention).
8. **One file exposes one main symbol.** If it exports five unrelated things, they are several files.
9. **Generated code is not edited** (clients, `dist/`, build artifacts). It is regenerated.
10. **What is not understood is not deleted.** It is investigated and reported.
11. **There is no `shared/` or `common/`.** Cross-cutting code is `platform/`; anything with business rules is a module with an owner.
12. **MCP does not decide permissions.** It forwards the client's credential to the API; the API validates identity, scopes, organization and ownership.

## 2. Names as a search index

Suffixes make it possible to find everything relevant with a `grep` and they are mandatory. The concrete table
lives in the vendored project's `conventions/architecture.md`.

Common rules:

- Files in `kebab-case` with a role suffix.
- Types and interfaces in `PascalCase`; functions and variables in `camelCase`.
- The file name anticipates the symbol: `project.service.ts` exports `ProjectService`.
- Forbidden: `utils.ts`, `helpers.ts`, `common.ts`, `misc.ts`, `shared.ts`, `manager.ts`,
  `handler.ts` and `index.ts` as a catch-all. `index.ts` exists **only** as the module's public
  contract.

## 3. Size and shape

| Limit | Guide value | Warning sign |
| --- | --- | --- |
| File | ≤ 300 lines | > 400: split by responsibility |
| Function | ≤ 50 lines | > 80: extract rule to a service |
| Parameters | ≤ 4 | more: use a DTO |
| Folder depth in a module | 2 levels | 3+: separate modules |
| Root `AGENTS.md` | ≤ 150 lines | more: move detail to `docs/` |
| Module `AGENTS.md` | ≤ 60 lines | more: the module is too large |

Limits are guides, not dogma: they are broken with a reason, not for convenience.

## 4. One file, one role

- Do not mix two roles in the same file: use case, persistence, contract, or UI.
- Do not mix input and output contracts, unless they are symmetric and trivial.
- Do not mix the domain model with its transport or persistence mapping.

## 5. Contracts between modules

A module exposes in `index.ts` only what another module may consume:

- Public use cases.
- Input/output contracts.
- Types and events the consumer needs.

A module **does not** expose: internal models, repositories, internal services, adapters, or UI pieces.

Changing the contract is an API change:

- Additive (add an optional field, a new function) → same PR.
- Breaking (rename, remove, change type) → version + migration + notice in the PR.
- A contract is never changed "in passing" while fixing something else.

## 6. Context: how an agent should orient itself

Expected routine, in order, stopping when it is already enough:

1. Read the root `AGENTS.md` (stack, commands, limits).
2. Read the `AGENTS.md` of the affected module.
3. `grep` by suffix inside the module.
4. Read the file closest to the change and its test.
5. Only then open `platform/` if there is a cross-cutting effect.

A repository is well designed for agents if those five steps are enough and reading the whole repo is **not** necessary.

That is why:

- No important logic in giant "central" files.
- No imports through internal barrels that force opening ten files to understand one.
- No implicit configuration: if something is registered, it is visible in `composition.ts`.
- Comments only for the non-obvious **why**. The **what** is stated by the code.

## 7. Working in parallel

- **Ownership per module**: two agents do not work on the same module at the same time without agreeing on it.
- An agent may touch `platform/` only if its change is additive and does not change existing signatures.
- Shared files (composition, root routes, `package.json`) are touched at the end and in a single PR.
- Schema changes follow the side's persistence convention (backend).
- If two changes need the same new contract, one creates it and the other consumes it in a later PR.

## 8. Warning signs

If any appears, stop and report before continuing:

- A file exceeds 400 lines or a function exceeds 80.
- A `utils/`, `helpers/`, `shared/`, or `common/` folder appears inside a module or at the root of `src/`.
  Shared code goes to `platform/`; if it has business rules, it goes to a module.
- An edge layer (controller, page) imports persistence, SDK, or HTTP directly.
- An MCP tool, resource or prompt imports repos, DB or decides permissions.
- A persistence or transport layer has business rules.
- A use case imports another use case.
- A module imports a deep path from another module.
- A test needs to boot the whole application to test a rule.
- A one-line change forces touching five modules.

## 9. Definition of Done for an agent

- [ ] The change is contained in one module (or the exception is justified).
- [ ] Files and symbols follow the suffixes and the naming.
- [ ] There are no deep imports between modules.
- [ ] Contracts are typed and validated at the edge.
- [ ] New rules have tests at the appropriate level.
- [ ] No dependencies were added without justification.
- [ ] No `console.log`, ownerless TODOs, or commented-out code were left behind.
- [ ] Module `AGENTS.md` updated if a rule, a limit, or a decision changed.
- [ ] The PR explains **what**, **why**, and **what was not** done.
