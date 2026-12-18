# AGENTS.md — {{PROJECT_NAME}} (monorepo)

{{One line: what the system does and for whom.}}

This file only orients. The rules of each part live in its `AGENTS.md` and in its copy of the
playbook (`<part>/docs/playbook/`). The rules of one side do not apply to the other.

## Parts

| Folder | Side | Stack | Owner |
| --- | --- | --- | --- |
| `{{apps/api}}` | backend | {{nestjs}} | {{...}} |
| `{{apps/web}}` | frontend | {{react}} | {{...}} |

## Commands

```bash
{{pnpm install}}                 # installs the whole workspace
{{pnpm --filter api dev}}        # backend
{{pnpm --filter web dev}}        # frontend
{{pnpm -r test}}                 # tests of every part
```

Do not invent new commands without adding them here or in the part's `AGENTS.md`.

## Hard rules

1. Before touching a folder, read its `AGENTS.md`.
2. A change touches **one part**. If it needs backend and frontend, it is split into two PRs: first
   the contract in backend, then the consumption in frontend.
3. A part does not import code from another. If types are shared, they are generated from the
   contract (`{{packages/contracts}}`) and not edited by hand.
4. Workspace root files (manifest, lockfile, CI) are touched at the end and in a single PR.
5. Every part syncs the playbook from the same commit (see `<part>/docs/playbook/VERSION.md`).

## Context map

| Task | Read |
| --- | --- |
| Backend change | `{{apps/api}}/AGENTS.md` |
| Frontend change | `{{apps/web}}/AGENTS.md` |
| Endpoint consumed by the frontend | `{{apps/api}}/docs/playbook/conventions/http-contract.md` |
| Change a contract between parts | `{{apps/api}}/docs/playbook/conventions/delivery.md` §4 |
| Branches, commits and PRs | `{{apps/api}}/docs/playbook/conventions/delivery.md` |
| {{Topic moved out of this file}} | `docs/agents/{{topic}}.md` |

Maximum 200 lines. Whatever exceeds it moves to `docs/agents/<topic>.md` with a row in this table.
