# AGENTS.md — {{PROJECT_NAME}} (Go)

{{One line: what the system does and for whom.}}

This file is the source of truth for agents. If something is not here, it is inferred from the
structure (`internal/<module>/AGENTS.md`) and the Go port.

## Stack

- Language: {{Go 1.22+}}
- HTTP: `net/http` + `http.ServeMux`
- Database: {{PostgreSQL 16}} + `pgx/v5`
- Logs: `log/slog`
- IDs: `github.com/google/uuid`
- (MCP) MCP: `github.com/mark3labs/mcp-go`, encapsulated in `platform/mcp`
- Tests: `testing` + `net/http/httptest`
- Playbook port: `docs/playbook/ports/go.md`

## Commands

```bash
go run ./cmd/server          # HTTP API
go run ./cmd/mcp             # (MCP) MCP (stdio)
go test ./...                # unit tests
go test -race ./...          # with race detector
go vet ./...                 # static analysis
gofmt -w .                   # format
go build ./...               # build
```

Do not invent new commands without adding them here. If the project does not expose MCP, delete everything marked `(MCP)`.

## Structure

```text
cmd/
├── server/main.go           # root composition + HTTP
└── mcp/main.go              # (MCP) MCP proxy
internal/
├── <module>/                # one package per domain, flat files
└── platform/                # infrastructure packages (DB, events, config, HTTP, MCP)
```

Current modules:

| Module | Package | Responsibility | Owner |
| --- | --- | --- | --- |
| `{{posts}}` | `internal/{{posts}}` | {{...}} | {{...}} |

## Hard rules

1. A change touches **one package/module**. If it needs two, it is split.
2. Between modules **only** `internal/<module>` is imported. There are no imports to `internal/<module>/commands` or to other per-layer subpackages.
3. **A module is a single package.** No `commands/`, `queries/`, `dtos/`, `services/` or `adapters/` are created as subdirectories.
4. `internal/platform` does not import modules.
5. No DI container, ORM or HTTP framework.
6. `context.Context` is the first parameter of commands, queries, repos and handlers.
7. Errors wrapped with `%w`; no `panic` in business code.
8. Models are structs without business methods or transport tags.
9. Every external input is validated at the edge with `Validate()`.
10. SQL only in repositories; no SQL in handlers or commands.
11. (MCP) MCP is a proxy: it forwards the bearer to the API, builds no repos and does not open the DB.
12. (MCP) In stdio, stdout is the protocol; logs go to stderr.
13. A new file uses `snake_case` and the role suffix.

Details and rationale: `docs/playbook/conventions/architecture.md`.
If the project does not vendor the playbook, remove this line and the context map.

## Where the code goes

| I need… | It goes in |
| --- | --- |
| An HTTP endpoint | `internal/<m>/<aggregate>_handler.go` |
| Write or modify data | `internal/<m>/<action>_command.go` |
| Read or list data | `internal/<m>/<action>_query.go` |
| Interfaces and contracts | `internal/<m>/<aggregate>_contract.go` |
| A reusable rule | `internal/<m>/<aggregate>_service.go` |
| Call an external API/SDK | `internal/<m>/<system>_adapter.go` |
| Persist the aggregate | `internal/<m>/<aggregate>_repository.go` |
| An optimized query | `internal/<m>/<aggregate>_read_repository.go` |
| An input/output contract | `internal/<m>/<aggregate>_dto.go` |
| Notify that something happened | `internal/<m>/<aggregate>_events.go` |
| React to an event | `internal/<m>/<reaction>_listener.go` |
| Domain types | `internal/<m>/<aggregate>_models.go` |
| The module's errors | `internal/<m>/<aggregate>_errors.go` |
| (MCP) MCP tool | `internal/<m>/<action>_mcp_tool.go` |
| (MCP) MCP resource | `internal/<m>/<aggregate>_mcp_resource.go` |
| (MCP) MCP prompt | `internal/<m>/<action>_mcp_prompt.go` |
| DB, events, config, HTTP, MCP | `internal/platform/<area>/` |

If it does not fit any row, **ask before creating a new package**.

## Context map

Do not read the whole playbook. For each task, open only what is indicated:

| Task | Read |
| --- | --- |
| Create a module | `docs/playbook/ports/go.md` §2–3 |
| Add a command or query | `docs/playbook/ports/go.md` §7 |
| HTTP handler, errors or validation | `docs/playbook/ports/go.md` §6, §8, §10 |
| Persistence or transaction | `docs/playbook/ports/go.md` §9 |
| Events or listeners | `docs/playbook/ports/go.md` §11 |
| Authorization: scopes, organization, ownership | `docs/playbook/conventions/architecture.md` §11 |
| Endpoint response, errors or pagination | `docs/playbook/conventions/http-contract.md` |
| (MCP) MCP | `docs/playbook/conventions/mcp.md` + `go.md` §13 |
| Tests | `docs/playbook/ports/go.md` §14 |
| Decision outside the default | `docs/playbook/conventions/adr.md` |
| Before a PR | `docs/playbook/conventions/delivery.md` §7 |
| Doubts about shape | `docs/playbook/examples/module-posts-go.md` |

Rule: from the playbook, open only what this table points to. If the task is not in the table
or the context is not enough, ask instead of reading everything.

## How to work

1. Read this file and the `AGENTS.md` of the affected module.
2. Locate the file by suffix and read its test.
3. Make the minimal change. Do not refactor along the way.
4. Add table-driven tests.
5. Run `gofmt`, `go vet` and `go test -race ./...`.
6. Report what changed, what did not and what is pending.

If the change touches more than one module, `internal/platform` or a package's contract:
**explain the plan before writing code**.

## Tests

- Unit tests next to the file: `<name>_test.go`.
- Repo integration in `internal/<m>/` with an ephemeral Postgres.
- Handlers with `httptest`.
- Every business rule has a test. Numeric coverage is not pursued.
- No network, no `sleep`, no development DB.
- `go test -race ./...` in CI.

## Forbidden

- Importing another module's internal subpackages.
- Creating per-layer packages inside a module.
- Putting business rules in handlers or repos.
- (MCP) Using a service account in MCP or exposing generic CRUD.
- Adding dependencies without justification in the PR.
- `panic`, `init()` with logic or mutable global variables.
- `shared/`, `helpers/` or `utils` packages.
- Leaving `TODO` without an owner, commented-out code or debug `fmt.Println`.

## Closing checklist

The definition of done is in `docs/playbook/conventions/delivery.md` §7. In addition, in Go:

- [ ] The module is still a single package, with no per-layer subdirectories.
- [ ] `context.Context` first where it corresponds.
- [ ] Errors wrapped and mapped with `errors.As`.
- [ ] No imports to other modules' subpackages.
- [ ] Parameterized SQL and a transaction if there is more than one write.
- [ ] Every route declares its scopes and the actor comes from `security.ActorFrom`.
- [ ] `gofmt`, `go vet` and `go test -race ./...` clean.
