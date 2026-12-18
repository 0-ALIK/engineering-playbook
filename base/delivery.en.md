# Delivery and changes

Designed so that an agent can integrate work without creating conflicts or PRs that are impossible to review.

## 1. Branches

- Work on `main`, with short-lived branches: `feat/posts-add-photo`, `fix/billing-rounding`, `chore/upgrade-orm`.
- A branch lives hours or a few days. If it lasts longer, it is split.
- One module per branch when possible.

## 2. Commits

Format: `type(module): summary in the imperative`.

```text
feat(posts): add photos to a post
fix(billing): fix tax rounding
refactor(inventory): extract replenishment rule to a service
docs(agents): document reporting module limits
chore(deps): update storage client
```

Types: `feat`, `fix`, `refactor`, `test`, `docs`, `chore`, `perf`. No `wip`, no `fixes`, no `misc changes`.
The body explains the **why** when it is not obvious.

## 3. Pull requests

- Target size: ≤ 400 diff lines (without lockfiles or generated files). Anything larger is split.
- Title with the same format as the main commit.
- Description with: what changes, why, how to test it, what was **not** done.
- If it touches `platform/`, the impact on all modules is explained.
- If it changes a public contract, it states who consumes it and how they migrate.
- No mixed "review fix" commits: use fixup or squash.
- Before requesting review, the [definition of done](#7-definition-of-done) is met.

## 4. Contracts and APIs

Applies to a module's public contract and to any exposed API (HTTP, integration events, MCP).

- Additive: new optional field, new function, new endpoint. Same PR.
- Breaking: rename, remove or change type. Requires a version (`v2`, `fieldV2`), a coexistence period,
  consumer migration and notice in the PR.
- Versioned contracts state the version and the retirement date of the previous one.
- A consumer must tolerate unknown new fields (do not break because of an extra field).
- A contract is never changed "in passing" while fixing something else.

## 5. Dependencies

- A new dependency justifies in the PR: the problem, the native alternative, the code it replaces.
- Exact version or closed range.
- Dependency updates in their own PR, never mixed with features.
- Lockfile always included in the PR.

## 6. Feature flags

- Only for functionality that is deployed before it is ready or that you want to turn off without a deploy.
- The flag is deleted together with the old code as soon as the feature becomes stable.
- A flag without a deletion date is debt.

## 7. Definition of done

This is the playbook's only closing checklist. `AGENTS.md` templates only add the items specific to
the stack.

- [ ] It works and new rules have tests at the appropriate level; tests pass locally.
- [ ] Lint and types without errors.
- [ ] The change is contained in one module (or the exception is justified in the PR).
- [ ] Files and symbols follow suffixes and naming: another agent finds the change with a `grep`.
- [ ] There are no imports of another module's internals.
- [ ] Contracts are typed and validated at the edge.
- [ ] No dependencies were added without justification.
- [ ] No secrets, `.env`, credentials or unrelated changes in the diff.
- [ ] No debug logs, ownerless TODOs or commented-out code.
- [ ] The module `AGENTS.md` reflects reality (rules, limits, decisions).
- [ ] The PR explains **what**, **why**, and **what was not** done, and can be summarized in two sentences.
