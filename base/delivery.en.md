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

Checklist before requesting review:

- [ ] Tests pass locally (unit + integration if applicable).
- [ ] Lint and types without errors.
- [ ] No secrets, `.env`, or credentials in the diff.
- [ ] No unrelated changes.
- [ ] Module `AGENTS.md` updated if a rule or a limit changed.

## 4. Contracts and APIs

- Additive: new optional field, new function, new endpoint. Same PR.
- Breaking: rename/remove/change type. Requires a version (`v2`, `fieldV2`), a coexistence period, and notice.
- A consumer must tolerate unknown new fields (do not break because of an extra field).
- Versioned contracts state the version and the retirement date of the previous one.
- MCP tool, resource and prompt names and schemas are contracts: additive change or new version + snapshot.

## 5. Dependencies

- Dependency updates in their own PR, never mixed with features.
- A new dependency justifies: the problem, the native alternative, the code it replaces.
- Lockfile always included in the PR.

## 6. Feature flags

- Only for functionality that is deployed before it is ready or that you want to turn off without a deploy.
- The flag is deleted together with the old code as soon as the feature becomes stable.
- A flag without a deletion date is debt.

## 7. Definition of done

A change is done when:

1. It works and is covered by tests at the appropriate level.
2. It respects module limits and the naming.
3. It can be explained in two sentences without opening the diff.
4. Another agent can find the change with a `grep` by the corresponding suffix.
5. The module documentation reflects reality.
