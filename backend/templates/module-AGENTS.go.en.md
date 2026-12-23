# AGENTS.md — Module {{module}} (Go)

{{One sentence: what business problem this package solves and what it does NOT solve.}}

## Before touching

1. Read the root `AGENTS.md` (context map).
2. Read this file.
3. Open only the file closest to the change and its test.

There is no need to read the whole playbook or the rest of the module.

Maximum 150 lines. If it grows, the detail goes to `docs/agents/{{module}}-<topic>.md` with a row in the
context map of the root `AGENTS.md`.

## Main aggregate

- Entity: `{{Aggregate}}` (`internal/{{module}}/{{aggregate}}_models.go`)
- Identity: `{{id: string (UUID)}}`
- Valid states: {{`draft` → `published`; from `published` it does not go back}}

## Structure

```text
internal/{{module}}/                 # package {{module}}
├── {{aggregate}}_models.go
├── {{aggregate}}_contract.go
├── {{aggregate}}_dto.go
├── {{action}}_command.go
├── {{action}}_query.go
├── {{aggregate}}_service.go
├── {{aggregate}}_repository.go
├── {{aggregate}}_read_repository.go
├── {{aggregate}}_handler.go
├── {{aggregate}}_errors.go
├── {{aggregate}}_events.go
├── {{reaction}}_listener.go
├── {{action}}_mcp_tool.go
├── {{aggregate}}_mcp_resource.go
├── {{action}}_mcp_prompt.go
└── {{action}}_test.go
```

The whole module is **a single package**. Subdirectories `commands/`, `queries/` or `dtos/` are not created.

## Public contract

The `{{module}}` package exports:

- Handlers and `RegisterRoutes(mux *http.ServeMux)`: {{...}}
- Use cases: {{CreatePost, GetPost}}
- Models, DTOs and interfaces that another module consumes: {{...}}
- `RegisterPostListeners(bus)`: {{...}}
- `Register...MCP(server, api)`: {{...}}

Other modules import **only** `app/internal/{{module}}`. There is no subpackage to import from.
They consume use cases, DTOs and events; they do not import handlers or repositories.

## Depends on

| Package / system | For what | Via |
| --- | --- | --- |
| `app/internal/{{other}}` | {{...}} | Package contract |
| `{{system}}` | {{upload files}} | `{{system}}_adapter.go` |
| `app/internal/platform/{{area}}` | {{persistence}} | `platform/{{area}}` |

## Own tables

| Table | Description |
| --- | --- |
| `{{posts}}` | {{...}} |

Other modules' tables are neither read nor written.

## Concurrency

| Write | Technique (see `docs/playbook/conventions/concurrency.md`) |
| --- | --- |
| {{Publish post}} | {{`update … where status = 'draft'`}} |
| {{Edit post}} | {{`version`}} |
| {{Create with slug}} | {{`unique (organization_id, slug)`}} |

Resources with `version`: {{none}}. Operations with `Idempotency-Key`: {{none}}.

## MCP

Only if the module exposes MCP; otherwise, delete this section.

| Primitive | File | Name | Scopes |
| --- | --- | --- | --- |
| Tool | `{{action}}_mcp_tool.go` | `{{module}}_{{action}}` | `{{module}}:read` |
| Resource | `{{aggregate}}_mcp_resource.go` | `app://{{module}}/{{aggregate}}/{id}` | `{{module}}:read` |
| Prompt | `{{action}}_mcp_prompt.go` | `{{module}}_{{action}}` | `{{module}}:read` |

- Primitives call the API client with the bearer; they import no repos or DB.
- They are registered in `cmd/mcp/main.go`; the package only exports the definitions.

## Business rules

- {{A post is not published without at least one photo.}}
- {{...}}

Every rule has a table-driven test.

## Tests

- Unit: {{`go test ./internal/{{module}}/...`}}
- Integration: {{`go test -race ./internal/{{module}}/...`}}
- Handlers: `httptest` and a fake repository.

## Particularities

{{Local decisions: why the module is a package, what was left out, debt with an owner.}}

## Do not do in this module

- {{Creating `commands/`, `queries/` or `dtos/` subdirectories inside the module.}}
- {{Importing `internal/{{module}}` from another module expecting subpackages.}}
- {{Putting SQL in a handler or rules in a repository.}}
- {{Importing repos or DB from an MCP tool.}}
- {{...}}
