# AGENTS.md — {{PROJECT_NAME}}

{{One line: what the system does and for whom.}}

This file is the source of truth for agents. If something is not here, it is inferred from the
structure (`modules/<module>/AGENTS.md`) and not invented.

## Stack

- Language: {{TypeScript 5.x / version}}
- Runtime: {{Node 22 / Bun / .NET 9}}
- HTTP: {{Express / Fastify / NestJS / ASP.NET}}
- Database: {{PostgreSQL 16}} + {{ORM/driver}}
- Validation: {{zod | class-validator + joi}}
- Tests: {{vitest | jest}}
- MCP: {{official SDK + stdio/HTTP | not applicable}}
- Playbook port: `docs/playbook/ports/{{port}}.md`
- Others: {{...}}

## Commands

```bash
{{npm install}}
{{npm run dev}}              # development
{{npm test}}                 # unit tests
{{npm run test:integration}}
{{npm run test:e2e}}
{{npm run lint}}             # lint + types
{{npm run build}}
{{npm run db:migrate}}       # migrations
{{npm run mcp}}              # (MCP) MCP server (stdio)
{{npm run dev:mcp}}          # (MCP) MCP in development
```

Do not invent new commands without adding them here. If the project does not expose MCP, delete everything marked `(MCP)`.

## Structure

```text
src/
├── modules/<module>/   # one domain per folder; see AGENTS.md inside each one
├── platform/           # shared infrastructure (DB, events, config, HTTP, MCP)
├── main.ts             # HTTP startup and composition
└── mcp.ts              # (MCP) MCP entry point (proxy)
```

Current modules:

| Module | Responsibility | Owner |
| --- | --- | --- |
| `{{posts}}` | {{...}} | {{...}} |

When creating a module, copy `docs/playbook/templates/module-AGENTS.md` to
`src/modules/<module>/AGENTS.md` and fill in its placeholders.

## Hard rules

1. A change touches **one module**. If it needs two, it is split.
2. Between modules **only** `@modules/<module>` is imported (its `index.ts`). Deep paths: forbidden.
3. `platform/` is shared: additive and justified changes only.
4. No business logic in controllers, repos or adapters.
5. Models are interfaces **without methods**.
6. Every external input is validated at the edge with the DTO schema.
7. Third-party libraries are used only where `code-conventions.md` §11 allows them.
   The actor (user, organization, scopes) comes from the token, never from the body.
8. No custom DI containers, base classes, command buses or event sourcing.
   If the framework imposes DI (NestJS), its port is followed and documented here.
9. A new file carries a role suffix (`*.command.ts`, `*.query.ts`, `*.repo.ts`, `*.tool.ts`, …).
10. Existing files are not renamed to "tidy up".
11. (MCP) MCP is a **proxy**: it forwards the bearer to the API, imports no repos and decides no permissions.
12. (MCP) In stdio, stdout is the protocol: logs go to stderr.

Details and rationale: `docs/playbook/conventions/architecture.md`.
If the project does not vendor the playbook, remove this line and the context map.

## Where the code goes

| I need… | It goes in |
| --- | --- |
| An endpoint | `modules/<m>/<aggregate>.controller.ts` |
| Write or modify data | `modules/<m>/commands/<action>-<aggregate>.command.ts` |
| Read or list data | `modules/<m>/queries/<action>-<aggregate>.query.ts` |
| A reusable rule | `modules/<m>/services/<topic>.service.ts` |
| Call an external API/SDK | `modules/<m>/adapters/<system>.adapter.ts` |
| Persist the aggregate | `modules/<m>/<aggregate>.repo.ts` |
| An optimized or screen query | `modules/<m>/<aggregate>.read-repo.ts` |
| An input/output contract | `modules/<m>/dtos/<action>-<aggregate>.dto.ts` |
| Notify that something happened | `modules/<m>/<aggregate>.events.ts` |
| React to an event | `modules/<m>/listeners/<reaction>.listener.ts` |
| The aggregate's tables (ORM) | `modules/<m>/<aggregate>.table.ts` |
| Domain types | `modules/<m>/<aggregate>.models.ts` |
| The module's own error | `modules/<m>/<aggregate>.errors.ts` |
| (MCP) Expose a use case over MCP | `modules/<m>/mcp/<action>-<aggregate>.tool.ts` |
| (MCP) Expose a read-only entity over MCP | `modules/<m>/mcp/<aggregate>.resource.ts` |
| (MCP) Reusable MCP instruction | `modules/<m>/mcp/<action>-<aggregate>.prompt.ts` |
| (MCP) Register the module's MCP primitives | `modules/<m>/<module>.mcp.ts` |
| (MCP) MCP server, registry and transports | `platform/mcp/` |
| Config, DB, log, base HTTP | `platform/<area>/` |
| Something several modules use and that decides nothing | `platform/<area>/` |
| Email/SMS/push transport | `platform/messaging/<channel>.adapter.ts` |

If it does not fit any row, **ask before creating a new folder**.
There is no `shared/`, `common/`, `utils/` or `helpers/`: what is shared is `platform/`.

## Context map

Do not read the whole playbook. For each task, open only what is indicated:

| Task | Read |
| --- | --- |
| Create a module | `docs/playbook/conventions/architecture.md` §4–5 |
| Add a command or query | `docs/playbook/conventions/architecture.md` §7 |
| Persistence, transactions or migration | `docs/playbook/conventions/architecture.md` §10, §13 |
| Events or listeners | `docs/playbook/conventions/architecture.md` §12 |
| Authorization: scopes, organization, ownership | `docs/playbook/conventions/architecture.md` §11 |
| Endpoint response, errors or pagination | `docs/playbook/conventions/http-contract.md` |
| DTOs, validation or errors | `docs/playbook/conventions/code-conventions.md` §4–6 |
| (MCP) MCP tool, resource or prompt | `docs/playbook/conventions/mcp.md` |
| Tests | `docs/playbook/conventions/testing.md` |
| Decision outside the default | `docs/playbook/conventions/adr.md` |
| Before a PR | `docs/playbook/conventions/delivery.md` §7 |
| Doubts about shape | `docs/playbook/examples/module-posts.md` |
| Framework rules | `docs/playbook/ports/{{port}}.md` |

Rule: from the playbook, open only what this table points to. If the task is not in the table
or the context is not enough, ask instead of reading everything. If the stack has no port, delete the
"Framework rules" row.

## Code conventions

- `kebab-case` files with a suffix; `PascalCase` types; `camelCase` functions.
- One file, one role, one main symbol. Exception: `<aggregate>.events.ts` and
  `<aggregate>.errors.ts` group by aggregate. ≤ 300 lines per file.
- Commands and queries are functions: they receive a DTO, return a DTO. If the framework port
  uses classes with `execute()`, that shape is followed.
- Repos: functions with explicit names (`insertPost`, `addPhoto`). No generic repositories.
- Domain errors with a stable `code` and a `kind`; the HTTP status is decided by `platform/errors`.
- No `any`, no `console.log`.
- `Date` dates in the domain, ISO 8601 at the edge. `string` IDs.

## How to work

1. Read this file and the `AGENTS.md` of the affected module.
2. Locate the file by suffix with `grep`; read the closest test.
3. Make the minimal change. Do not refactor along the way.
4. Add or adjust tests at the right level.
5. Run tests and lint.
6. Report: what changed, what did not, and what is pending.

If the change requires touching more than one module, `platform/` or the database schema:
**explain the plan before writing code**.

## Tests

- Unit tests next to the file: `<name>.test.ts`.
- Integration in `tests/integration/<module>/`; e2e in `tests/e2e/`.
- Every business rule has a test. Numeric coverage is not pursued.
- (MCP) Tools/resources/prompts contract and auth matrix.
- No network, no `sleep`, no development DB in tests.

## Forbidden

- Importing another module's internals.
- Putting business rules in controllers or repos.
- (MCP) Using a service account in MCP or exposing generic CRUD.
- Adding dependencies without justification in the PR.
- Editing migrations already applied or generated code.
- Leaving `TODO` without an owner, commented-out code or `console.log`.
- Creating "just in case" abstractions.
- Creating `utils/`, `helpers/`, `shared/` or `common/` folders (what is shared is `platform/`).

## Closing checklist

The definition of done is in `docs/playbook/conventions/delivery.md` §7. In addition, in this stack:

- [ ] Every route declares its scopes and the actor comes from the token.
- [ ] Responses are output DTOs with an explicit mapper (no rows or spread).
- [ ] (MCP) New primitives are registered in `<module>.mcp.ts`.
