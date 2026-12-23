# AGENTS.md — Module {{module}}

{{One sentence: what business problem this module solves and what it does NOT solve.}}

## Before touching

1. Read the root `AGENTS.md` (context map).
2. Read this file.
3. Open only the file closest to the change and its test.

There is no need to read the whole playbook or the rest of the module.

Maximum 150 lines. If it grows, the detail goes to `docs/agents/{{module}}-<topic>.md` with a row in the
context map of the root `AGENTS.md`.

## Main aggregate

- Entity: `{{Post}}` (`{{post.models.ts}}`)
- Identity: `{{id: string (UUID)}}`
- Valid states: {{`draft` → `published`; from `published` it does not go back}}

## Structure

```text
{{module}}/
├── commands/     # write use cases
├── queries/      # read use cases
├── dtos/         # edge contracts
├── services/     # reusable rules
├── adapters/     # external integrations
├── mcp/          # MCP tools, resources and prompts (optional)
├── listeners/    # what it reacts to
├── {{aggregate}}.models.ts
├── {{aggregate}}.table.ts     # if there is an ORM
├── {{aggregate}}.events.ts
├── {{aggregate}}.repo.ts
├── {{aggregate}}.read-repo.ts
├── {{aggregate}}.errors.ts
├── {{aggregate}}.controller.ts
├── {{module}}.mcp.ts           # MCP registry (optional)
└── index.ts      # public contract
```

Only folders that have files exist.

## Public contract (`index.ts`)

Exports only:

- Commands/queries that other modules invoke: {{...}}
- DTOs of those use cases: {{...}}
- Published events: {{...}}
- Listener registration (`registerListeners(bus)`), only if the module reacts to events.

It does not export internal models, repos, services or adapters.

## Depends on

| Module / system | For what | Via (module contract or `platform/`) |
| --- | --- | --- |
| {{billing}} | {{...}} | {{event `InvoicePaidEvent`}} |
| {{image-storage}} | {{upload photos}} | `adapters/image-storage.adapter.ts` |
| {{PostgreSQL}} | {{persistence}} | `platform/database/` |

## MCP

Only if the module exposes MCP; otherwise, delete this section.

| Primitive | File | Name | Scopes |
| --- | --- | --- | --- |
| Tool | `mcp/{{action}}-{{aggregate}}.tool.ts` | `{{module}}_{{action}}` | `{{module}}:read` |
| Resource | `mcp/{{aggregate}}.resource.ts` | `app://{{module}}/{{aggregate}}/{id}` | `{{module}}:read` |
| Prompt | `mcp/{{action}}-{{aggregate}}.prompt.ts` | `{{module}}_{{action}}` | `{{module}}:read` |

- Primitives call the API client with the token; they import no repos or DB.
- They are listed in `{{module}}.mcp.ts` as `{{module}}Mcp`; `src/mcp.ts` imports it. The `index.ts` does not export them.

## Own tables

| Table | Description |
| --- | --- |
| `{{posts}}` | {{...}} |
| `{{post_photos}}` | {{...}} |

Other modules' tables are neither read nor written. If data from another module is needed, an event
is consumed or a public query of the other module is used.

## Concurrency

| Write | Technique (see `docs/playbook/conventions/concurrency.md`) |
| --- | --- |
| {{Publish post}} | {{`update … where status = 'draft'`}} |
| {{Edit post}} | {{`version`}} |
| {{Create with slug}} | {{`unique (organization_id, slug)`}} |

Resources with `version`: {{none}}. Operations with `Idempotency-Key`: {{none}}.

## Business rules

- {{A post is not published without at least one photo.}}
- {{Maximum 10 photos per post.}}
- {{...}}

Every rule has a test in `services/*.service.test.ts` or in the corresponding command.

## Events

| Event | When | Consumers |
| --- | --- | --- |
| {{`PostCreatedEvent`}} | {{when creating a draft post}} | {{notifications, search}} |

## Public errors

| Code | `kind` | When |
| --- | --- | --- |
| `{{POST_NOT_FOUND}}` | `not_found` | {{the id does not exist or belongs to another organization}} |
| `{{POST_ALREADY_PUBLISHED}}` | `conflict` | {{publishing is attempted twice}} |

## Tests

- Unit: {{`npm test src/modules/<module>`}}
- Integration: {{`npm run test:integration -- <module>`}}

## Particularities

{{Local decisions: why an adapter exists, what was left out, known debt with an owner.}}

## Do not do in this module

- {{Query `billing` tables directly.}}
- {{Add notification logic: that lives in `notifications`.}}
- {{Import repos or DB from an MCP tool.}}
- {{...}}
