# MCP

How to expose the backend over Model Context Protocol. Applies to tools, resources and prompts.
MCP is an **input boundary**, not a business layer.

## 1. Topology: proxy

```text
Agent ──Bearer──► MCP Server ──same Bearer──► Main API
                                                 │
                                                 ├─ identity
                                                 ├─ scopes
                                                 ├─ organization
                                                 ├─ ownership
                                                 └─ executes or 403/404
```

- MCP lives in the same repo, as a separate entry point: `src/mcp.ts`.
- It does not import the modules' domain layer (`commands`, `queries`, `repo`): only each module's
  `<module>.mcp.ts` registry.
- It does not access the database. It uses `platform/http/api-client`.
- Every handler forwards the client's token. There is no MCP service account.
- The API is the only decision and enforcement point (PDP/PEP).
- Embedded mode —calling commands directly— is not the default: it requires shared authorization
  and gives MCP database access.

## 2. Structure

```text
src/
├── modules/<module>/mcp/
│   ├── list-<aggregate>.tool.ts
│   ├── <aggregate>.resource.ts
│   └── summarize-<aggregate>.prompt.ts
├── modules/<module>/<module>.mcp.ts
├── platform/mcp/
│   ├── define-tool.ts
│   ├── define-resource.ts
│   ├── define-prompt.ts
│   ├── server.ts
│   ├── registry.ts
│   ├── transport.ts
│   ├── auth.ts
│   ├── result.ts
│   ├── errors.ts
│   └── audit.ts
├── platform/http/api-client.ts
└── mcp.ts
```

- `modules/<m>/mcp/` and `<module>.mcp.ts` are optional: they exist only if the module exposes primitives.
- `platform/mcp/` does not know domains and does not import `modules/`.
- `src/mcp.ts` composes and starts; it contains no logic.
- One tool, resource or prompt per file, with a role suffix.
- If the language organizes the module differently (one package per module), the stack's port defines
  where the primitives and the registry live.

## 3. Authentication

| Step | Owner | Action |
| --- | --- | --- |
| 1 | API / Identity | The user creates an API key or authorizes an OAuth integration and chooses scopes |
| 2 | User | Connects the agent to MCP with that credential |
| 3 | Agent → MCP | Sends `Authorization: Bearer <token>` |
| 4 | MCP | Validates presence and format, and forwards the same header to the API |
| 5 | API | Validates signature/expiration, identity, scopes, organization and ownership |
| 6 | API | Executes the operation or responds 401/403/404 |
| 7 | MCP | Translates the response into an MCP result or `isError` |

### Credentials

| Type | Use | Rules |
| --- | --- | --- |
| API key | Simple integrations and local agents | Shown once; stored hashed with prefix and last 4; scopes, organization, expiration and revocation |
| OAuth authorization code + PKCE | User-authorized integration | Scope consent; short access token; refresh token stored by the client, not by MCP |
| OAuth client credentials | Machine-to-machine | No user; limited scopes; audit by `client_id` |

API key and OAuth grant management lives in the identity module; MCP does not issue, revoke or
store credentials.

- Single header: `Authorization: Bearer <token>` for API keys and OAuth.
- Every primitive declares `requiredScopes`.
- Scopes use `resource:action`: `projects:read`, `projects:write`, `projects:delete`.
- No wildcards by default. `projects:*` only for an explicit admin role.
- MCP may call `GET /auth/me` at session start to get actor, organization and scopes, and filter
  `tools/list`. That is UX: the API revalidates on every call.

### Security rules

- MCP does not decide permissions or cache authorization decisions.
- It never uses a credential other than the client's.
- It never retries with another credential after a 401 or 403.
- It does not log, persist or return the token.
- `tenantId`, `userId`, `role` and `organizationId` are not tool parameters: they come from the token.
- 401 = unauthenticated or invalid/expired token.
- 403 = authenticated without the required scope.
- 404 = resource does not exist or belongs to another organization, to avoid revealing existence.
- The 404 policy belongs to the API; MCP only propagates it.

## 4. Tools

```text
modules/projects/mcp/list-projects.tool.ts
```

```ts
export const listProjectsTool = defineTool({
  name: 'projects_list',
  title: 'List projects',
  description:
    'Lists projects with page/limit pagination. Use it to find a project id before calling projects_get. ' +
    'Read-only. Returns id, name, status and updatedAt.',
  input: listProjectsSchema,
  requiredScopes: ['projects:read'],
  annotations: { readOnlyHint: true },
  handler: async (input, ctx) => {
    const page = await ctx.api.projects.list(input, ctx.token);
    return ok(page, { summary: true });
  },
});
```

- Stable name `<module>_<action>` in `snake_case`.
- Description for an LLM: what it does, when to use it, what it returns and what effects it has.
- `input` validated at the boundary; the handler does not revalidate.
- The handler calls the API client with `ctx.token`; it imports no repos, ORM or commands.
- Annotations: `readOnlyHint`, `destructiveHint`, `idempotentHint`, `openWorldHint`.
- A write tool the client may retry receives `idempotencyKey` in its input and forwards it to the
  API as the `Idempotency-Key` header (see `http-contract.md` §7).
- Destructive actions: `destructiveHint: true`, explicit confirmation and audit.
- No generic CRUD per table. Expose a curated use case.

## 5. Resources

```text
modules/projects/mcp/project.resource.ts
```

- Stable URI: `app://<module>/<aggregate>/{id}`. Never `file://` or internal paths.
- Read-only. If it changes state, it is a tool.
- Returns `contents` with `uri`, `mimeType` and `text`.
- `mimeType`: `application/json` for entities, `text/markdown` for documents.
- Requires scopes like any tool.
- The handler calls the API client; it does not read the database directly.
- Bounded size; if the resource is large, paginate it or return a summary.

## 6. Prompts

```text
modules/projects/mcp/summarize-project.prompt.ts
```

- Optional. They are added only when they provide a reusable instruction.
- Stable name `<module>_<action>`.
- They declare arguments with a schema and return `messages`.
- They do not execute tools, have no effects and contain no secrets.
- They do not replace business rules: they are content/UX for the agent.
- They are versioned like tools and resources.

## 7. Registration

```ts
// modules/projects/projects.mcp.ts
import { listProjectsTool } from './mcp/list-projects.tool';
import { getProjectTool } from './mcp/get-project.tool';
import { projectResource } from './mcp/project.resource';
import { summarizeProjectPrompt } from './mcp/summarize-project.prompt';

export const projectsMcp = {
  tools: [listProjectsTool, getProjectTool],
  resources: [projectResource],
  prompts: [summarizeProjectPrompt],
};
```

- `src/mcp.ts` imports `@modules/projects/projects.mcp`: it is the only exception to importing through
  `index.ts`. The module's `index.ts` does **not** re-export `projectsMcp`, because it would drag in commands and DB.
- `platform/mcp/registry.ts` validates unique names and registers all three collections.
- `src/mcp.ts` composes the modules and starts the transport.
- A tool is not registered twice, nor with the same name in different modules.

## 8. Output and context

MCP feeds an LLM: output is context and is paid in tokens.

- Summary by default; explicit `detail: 'full'`.
- Lists paginated with the API's `page`/`limit` (`http-contract.md` §3): default 20, maximum 100.
- ISO 8601 dates, stable IDs, closed enums.
- No internal fields, binaries, HTML or decorative Markdown.
- Long texts truncated with `truncated: true`.
- A catalog of 15 tools costs less than one of 60: curate, do not generate automatic CRUD.

## 9. Errors

| API | MCP |
| --- | --- |
| 401 | `isError` with `AUTH_REQUIRED` code |
| 403 | `isError` with `FORBIDDEN` code |
| 404 | `isError` with `NOT_FOUND` code |
| 409 | `isError` with `CONFLICT` code |
| 422 | `isError` with `VALIDATION_ERROR` code |
| 429 | `isError` with `RATE_LIMITED` code |
| 5xx | `isError` with `UPSTREAM_ERROR` code |

- No stack traces, SQL, internal paths or authorization details are returned.
- An expected error is not logged as an exception; it is logged as a result.
- MCP does not hide a 403 as a 404: it propagates the API contract.

## 10. Transport

- `stdio` by default for local agents.
- In stdio, **stdout is the protocol**: logs go to stderr. A `console.log` breaks the session.
- `Streamable HTTP` optional for remote agents: bearer on every request, sessions, health check.
- The API is the authorization/resource server; MCP does not issue tokens.
- If the HTTP client requires OAuth metadata, publish `/.well-known/oauth-protected-resource`
  pointing to the API.
- Graceful shutdown: cancel in-flight requests and close the transport.

## 11. Observability and audit

- Structured log per call: `tool`, `actor`, `organizationId`, `requestId`, duration, status.
- Never log the token, the full body or unnecessary personal data.
- Audit at the API and at MCP: they are two different layers.
- Metrics, if the project already has them: calls per tool, errors by code, latency and output tokens.
- The `requestId` is propagated to the API to correlate both layers.

## 12. Versioning

- The name and schema of a tool, resource or prompt are a contract.
- Additive changes: optional fields or new primitives.
- Breaking change: a new version of the name (`projects_list_v2`) and a coexistence period.
- Snapshot of `tools/list`, `resources/list` and `prompts/list` in contract tests.
- A deprecated primitive is marked in the description and removed after the agreed window.

## 13. Testing

- Handler unit test with a fake API client: verifies input, scope and output.
- Contract: unique names, non-empty descriptions, valid schemas and snapshot.
- Proxy: the handler forwards exactly the bearer and uses no other credential.
- Auth matrix: no token, invalid, expired, missing scope, foreign organization, foreign resource, valid.
- Integration: real MCP client with in-memory transport (`initialize`, `tools/call`).
- Resources and prompts: read/render with correct scopes.
- stdio: subprocess that starts, responds to `initialize` and writes nothing else to stdout.

## 14. Checklist

- [ ] The tool calls the API client; it imports no repos, DB or commands.
- [ ] It has a unique name, description and scopes.
- [ ] The bearer is forwarded unchanged.
- [ ] The token is not logged or persisted.
- [ ] Lists paginate and outputs are compact.
- [ ] Errors are mapped to MCP codes.
- [ ] There is a contract test and an auth test.
- [ ] The module's `AGENTS.md` documents the primitives.

## 15. What is not done

- Embedded MCP without a shared authorization layer.
- A service account with broad permissions.
- Tools that expose SQL, shell, filesystem or generic CRUD.
- `tenantId`, `userId` or `role` as tool parameters.
- Caching authorization decisions in MCP.
- Writing logs to stdout when the transport is stdio.
- Returning internal errors, tokens or private fields.
