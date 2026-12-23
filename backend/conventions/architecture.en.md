# Architecture

Reference: TypeScript, framework-agnostic. If the project uses a framework with DI (NestJS, Spring),
the deviation is documented in the project's `AGENTS.md` and does not change the boundaries between layers.

## 1. Principles

| # | Principle | What it implies in practice |
| --- | --- | --- |
| 1 | **Modularity by domain** | Related code lives together. One module = one business domain or subdomain. |
| 2 | **Separation of responsibilities** | A file has one role: command, query, repo, service, adapter, model. |
| 3 | **High cohesion, low coupling** | Inside the module, imports are free; outside, only through the public contract. |
| 4 | **Passive models** | Entities as `interface`/`type`. No methods and no dependencies. |
| 5 | **Pragmatic CQRS** | Writes and reads are separated. No buses, no eventual projections. |
| 6 | **Services when justified** | Reusable or complex rules live in `services/`. If they are trivial, there is no service. |
| 7 | **Simple adapters** | External libraries are wrapped in functions. No ports or interfaces by convention. |
| 8 | **Events to decouple** | One module announces what happened; another decides whether to react. |
| 9 | **Justified abstractions** | If there is no second use case or second implementation, do not abstract. |
| 10 | **Optimization for agents** | Predictable names, small files, suffix-based searches, localized changes. |

Golden rule: **adding a layer, class or interface requires an ADR** (see `adr.md`). "For consistency" is not a reason.

## 2. Style: modular monolith

Start from a **modular monolith** deployable as a single unit.

- A module can communicate with external services through its adapters.
- A module can be extracted into its own service later, because it already has boundaries and a contract.
- A module **does not** import internal files from another module.
- The database is shared, but each module writes **only its own tables**. If two modules need the same data, an event is published or a query is exposed in the contract.

## 3. Repository organization

```text
src/
├── modules/            # one directory per domain
│   ├── identity/
│   ├── customers/
│   ├── sales/
│   ├── inventory/
│   ├── purchasing/
│   ├── billing/
│   ├── accounting/
│   ├── treasury/
│   └── reporting/
├── platform/           # shared infrastructure, no business rules
│   ├── database/       # connection, transactions, migrations
│   ├── events/         # local bus and event utilities
│   ├── mcp/            # MCP server, registry and transports
│   ├── messaging/      # queues and external messaging
│   ├── configuration/  # environment variables, typed config, composition
│   ├── security/       # authentication, authorization, hashing
│   ├── observability/  # logger, metrics, traces
│   ├── errors/         # AppError and mapping at the edge
│   ├── validation/     # standard validator (if applicable)
│   └── http/           # server, middlewares, health checks, API client
└── main.ts             # startup: config + composition + server
```

Rules:

- `platform/` **does not** contain business rules nor import anything from `modules/`, except public contracts and events.
- `modules/` does not import `platform/` for domain logic: only for effects (DB, events, log, config).
- Anything that is neither part of a module nor platform is debt: review before creating new folders.

### 3.1 What "shared" means

`shared/`, `common/`, `utils/` and `helpers/` do not exist: they are categories without an owner and they get filled with everything.
Shared things have a single place, `platform/`, and a single admission question:

**Does this decide anything about the business?**

- **No** → `platform/`. It is a technical adapter, even if ten modules use it.
- **Yes** → a module with an owner, even if today only one file uses it.

| Need | Where |
| --- | --- |
| Connection, pool, transactions, shared technical tables | `platform/database/` |
| Tables of one aggregate | `modules/<m>/<aggregate>.table.ts` |
| In-process event bus | `platform/events/` |
| MCP server, registry and transports | `platform/mcp/` |
| Tools, resources and prompts of a domain | `modules/<m>/mcp/` |
| Broker, queues, email/SMS/push transport | `platform/messaging/` |
| Who to notify, templates, preferences | `modules/notifications/` |
| Storage used by one module | `modules/<m>/adapters/` |
| Storage used by two or more modules | `platform/storage/` |
| Data or contract from another domain | the owning module's `index.ts` |

**Adapter promotion.** It is born in `modules/<m>/adapters/` and moves up to `platform/<area>/`
only when (1) a second module needs it and (2) it contains no business decisions, only
API and error translation. It keeps the suffix (`platform/messaging/email.adapter.ts`) so that
`grep` keeps working, but it loses access to domain models. If moving it drags along a
business `if`, it was not an adapter: it was a module.

When promoting, the module file is deleted in the same PR. No two copies remain.

## 4. Structure of a module

Example with the `Post` aggregate (folder in plural, files in singular):

```text
modules/posts/
├── commands/
│   ├── create-post.command.ts
│   ├── update-post.command.ts
│   ├── add-photo.command.ts
│   └── delete-post.command.ts
├── queries/
│   ├── get-post.query.ts
│   └── search-posts.query.ts
├── dtos/
│   ├── create-post.dto.ts
│   └── post-response.dto.ts
├── services/
│   └── post-photo.service.ts
├── adapters/
│   └── image-storage.adapter.ts
├── mcp/
│   ├── list-posts.tool.ts
│   ├── post.resource.ts
│   └── summarize-post.prompt.ts
├── listeners/
│   └── notify-post-created.listener.ts
├── post.models.ts
├── post.table.ts           # tables of the aggregate (if there is an ORM)
├── post.events.ts          # all events of the aggregate
├── post.repo.ts
├── post.read-repo.ts
├── post.errors.ts          # all errors of the aggregate
├── post.controller.ts      # handlers + module route registration
├── posts.mcp.ts            # MCP registry: the only thing src/mcp.ts imports
├── index.ts                # public contract: single external entry point
└── AGENTS.md               # module-specific rules
```

- Folders are created **only when there are files** inside. Empty folders are not kept.
- If a module has two aggregates, the scheme is repeated inside the same module (`posts/photos/…`)
  or it is split into two modules. Do not mix both criteria in the same place.
- Maximum two levels inside a module: `modules/<module>/<subdomain>/…`.
  More depth is a sign that there should be separate modules.

### 4.1 Mandatory suffixes

| I'm looking for… | Grep |
| --- | --- |
| A write use case | `*.command.ts` |
| A read use case | `*.query.ts` |
| The contract of an API | `*.dto.ts` |
| A business rule | `*.service.ts` |
| An external integration | `*.adapter.ts` |
| Persistence | `*.repo.ts` / `*.read-repo.ts` |
| HTTP entry | `*.controller.ts` |
| What a module publishes | `*.events.ts` |
| Who reacts | `*.listener.ts` |
| An MCP tool | `*.tool.ts` |
| An MCP resource | `*.resource.ts` |
| An MCP prompt | `*.prompt.ts` |
| A module's MCP registry | `*.mcp.ts` |
| Domain types | `*.models.ts` |
| Aggregate tables (ORM) | `*.table.ts` |
| Module errors | `*.errors.ts` |
| Tests | `*.test.ts` / `*.it.test.ts` |

## 5. Responsibilities

| Component | File | Responsibility | Must not |
| --- | --- | --- | --- |
| Models | `<aggregate>.models.ts` | Aggregate interfaces and dependent entities | Have methods, library imports or imports from other modules |
| Commands | `commands/<action>-<aggregate>.command.ts` | Orchestrate a write use case; validate the case's rules; persist; publish events | Render HTTP, format responses, build SQL |
| Queries | `queries/<action>-<aggregate>.query.ts` | Read use case: filters, pagination, projection | Write, mutate state, call business services |
| DTOs | `dtos/<action>-<aggregate>.dto.ts` | Input/output contracts + validation schema | Contain business logic |
| Services | `services/<topic>.service.ts` | Reusable rules and operations, preferably pure | Know about HTTP or the database |
| Adapters | `adapters/<system>.adapter.ts` | Isolate SDKs, APIs, storage, mail, payments | Contain business rules |
| Repo (write) | `<aggregate>.repo.ts` | Persistence of the aggregate and its dependents | Decide business rules |
| Read repo | `<aggregate>.read-repo.ts` | Optimized queries, filters, projections, pagination | Rebuild complete aggregates unnecessarily |
| Controller | `<aggregate>.controller.ts` | HTTP entry: parse, validate, delegate, map errors | Business logic and direct access to DB/SDKs |
| Events | `<aggregate>.events.ts` | Define the aggregate's events: name and payload | Have logic or group events from another aggregate |
| Errors | `<aggregate>.errors.ts` | Define the aggregate's errors with `code` and message | Have logic or map to HTTP |
| Listeners | `listeners/<reaction>.listener.ts` | React to internal or other modules' events | Replace the reacting module's own rules |
| MCP tools | `mcp/<action>-<aggregate>.tool.ts` | Expose a use case over MCP; forward the credential to the API | Contain rules, import repos or decide permissions |
| MCP resources | `mcp/<aggregate>.resource.ts` | Read-only representation of an entity or document | Write state, read the DB or expose files |
| MCP prompts | `mcp/<action>-<aggregate>.prompt.ts` | Reusable instruction for the agent | Execute tools, contain secrets or rules |
| MCP registry | `<module>.mcp.ts` | List the module's tools, resources and prompts | Import commands, queries, repos or DB |
| Contract | `index.ts` | Module public surface | Export models or internals for convenience |

## 6. Passive models

```ts
// posts/post.models.ts
export interface Post {
  id: string;
  authorId: string;
  title: string;
  status: 'draft' | 'published';
  createdAt: Date;
}

export interface PostPhoto {
  id: string;
  postId: string;
  url: string;
  position: number;
}
```

- No methods (`post.addPhoto()` does not exist).
- No `class`, unless a library requires it.
- Logic is split between the **command** (coordinates the case) and the **service** (reusable rule).
- A model does not know its persistence or its transport.

## 7. Commands and queries

Both are **plain functions**. The input is already validated.

```ts
// commands/create-post.command.ts
export async function createPost(input: CreatePostDto): Promise<PostResponseDto> { … }

// queries/search-posts.query.ts
export async function searchPosts(input: SearchPostsDto): Promise<Page<PostResponseDto>> { … }
```

- One command = one file = one exported function. Same criterion for queries.
- The input arrives validated: a DTO when there is more than one field; a simple value (`postId: string`)
  when it is a single identifier. Format validation still happens at the edge.
- The controller validates and passes **the same instance** to the command or query; it is not rebuilt
  nor validated again. A DTO is not a model: it may have validator decorators.
- They access repos, services and adapters of **their own module** by direct import.
- Explicit dependencies (passing repos/services as parameters) **only** if there is more than one implementation
  or the test requires it. It is not done by convention.
- A command does not call another command of the same module. If they share logic, that logic goes to `services/`.
- A public use case of another module is invoked through its `index.ts` (see §14).
- If the use case depends on who acts, it receives `actor: Actor` as the second parameter (see §11).
- Queries do not go through business services: `controller → query → read-repo`.

## 8. Services

- They exist when there is a rule **reused by more than one command** or **with real complexity**.
- Prefer pure functions: they receive data, return data, do not touch the DB.
- If the service needs to persist, the logic probably belongs to the command or the repo.
- A service is not created per command.

## 9. Adapters and third-party dependencies

```ts
// adapters/image-storage.adapter.ts
export async function uploadImage(file: Buffer, key: string): Promise<string> { … }
export async function deleteImage(key: string): Promise<void> { … }
```

- Every external library (payment SDK, mailer, storage, ORM, HTTP client) is used **behind an adapter**
  or `platform/`.
- The adapter exposes functions with project types. Library types do not leave that file.
- Library errors are translated into project errors.
- Configuration is read from `platform/configuration`, never from `process.env` inside the adapter.
- An adapter can move up to `platform/` when a second module uses it (see §3.1).
- Adding a dependency follows `delivery.md` §5.

## 10. Repositories

Two different files, two purposes:

| Write (`<aggregate>.repo.ts`) | Read (`<aggregate>.read-repo.ts`) |
| --- | --- |
| Insert, update, delete | Filter, project, paginate, aggregate |
| Returns the aggregate or nothing | Returns DTOs ready for the edge |
| Aggregate operations (`addPhoto`) | Screen/report queries (`searchPosts`) |
| Knows the write schema | Knows views, joins and indexes |

- It is not mandatory to load and save the whole aggregate on every change: `addPhoto(photo)` is valid
  if it preserves the aggregate's rules.
- The repo does not decide rules: if an operation is invalid according to the business, the command or the service rejects it.
- ORM types are explicitly mapped to domain models. They are not leaked outside.

## 11. Flow of an operation

Write:

```text
Controller ──► Command ──► Service (rules)
                  │  └──► Adapter (external effects)
                  ├──► Repo ──► DB
                  └──► Event bus ──► Listeners (same or other modules)
```

Read:

```text
Controller ──► Query ──► ReadRepo ──► DTO
```

- The controller validates and maps errors; it does not know rules.
- The command decides **what** to do and in what order; it does not know **how** it is stored.
- The event is published **after** confirming the write.

MCP (proxy):

```text
Agent ──Bearer──► MCP ──Bearer──► API ──► Command/Query ──► ...
```

- MCP does not execute logic: it forwards the credential and translates the result.
- Authorization (identity, scopes, organization, ownership) is resolved by the API.

### Authorization in the API

| What is validated | Where | Result on failure |
| --- | --- | --- |
| Valid token (identity) | `platform/security` middleware, global | 401 |
| Scopes | The controller declares `requireScopes('posts:write')` per route; `platform/security` enforces it | 403 |
| Organization | The repo filters every query by `actor.organizationId` | 404: a foreign resource does not exist |
| Ownership with a business rule (only the author publishes) | Command or service | `forbidden` error → 403 |

- `platform/security` builds the `Actor` (`userId`, `organizationId`, `scopes`) from the token. It
  never comes from the body, the query string or a custom header.
- Use cases that depend on who acts receive the `actor`; those that do not, do not receive it.

## 12. Events and listeners

- The event is defined in the module that produces it: `<aggregate>.events.ts`.
  One file per aggregate, not one file per event.
- The listener lives in the module that reacts: `listeners/<reaction>.listener.ts`.
- The common bus lives in `platform/events/`.
- Each module that reacts to events exports `registerListeners(bus)` in its `index.ts`;
  `platform/configuration/composition.ts` connects all of them at startup.
- A listener must not assume order, synchronous execution, or single delivery.

| Type | Symbol suffix | Scope |
| --- | --- | --- |
| Local | `<Fact>Event` | Inside the process. In-memory, best-effort delivery. |
| Integration | `<Fact>IntegrationEvent` | Crosses processes/services. Requires a versioned contract. |

Both are defined in `<aggregate>.events.ts`; they are distinguished by symbol name, not by file.
Integration events carry `eventId`, `occurredAt` and `version`, and are versioned the same as APIs.

For critical distributed messaging: idempotency by `eventId`, retries with backoff and
**transactional outbox** (outbox table written in the same transaction). It is not implemented until the case exists.

## 13. Consistency and transactions

- One use case = one transaction when it touches more than one table.
- The transaction is opened in the command through the `platform/database` helper and passed to the repo functions.
- Concurrency: the condition goes in the write's `where`, never in a previous `select`. Technique per case
  in [concurrency.md](concurrency.en.md).
- Rules the database can guarantee (unique, FK, check) **are guaranteed in the database**, not in code.
- On failure, it is rolled back and a domain error is returned; no partial state is left.

### Migrations

- One migration per PR, name with timestamp and verb: `20260115_add_photos_table`.
- A migration that has already been applied is never edited. Another one is added.
- Backward compatibility: first add, deploy, migrate data, and only then remove.
- Every destructive migration (drop/rename) requires a separate PR and a rollback plan.
- A real `down` or the explicit decision that there is no rollback.
- Before requesting review, migrations are applied from scratch and integration tests run against that database.

## 14. Boundaries between modules

```ts
// modules/posts/index.ts  → public contract
export { createPost } from './commands/create-post.command';
export type { CreatePostDto } from './dtos/create-post.dto';
export { PostCreatedEvent, type PostCreatedPayload } from './post.events';
```

- Another module imports **only** from `@modules/<module>` (its `index.ts`).
- Forbidden: `@modules/posts/post.repo`, `@modules/posts/commands/…`, deep paths between modules.
- Single exception: `src/mcp.ts` imports `@modules/<module>/<module>.mcp.ts`, so the MCP process
  does not load commands, repos or DB.
- The contract exports the minimum: public commands/queries, DTOs and events. Never internal models or repos.
- If a module needs to read data from another, there are two valid exits: consume an event or use a public query.
  The other module's repo is not imported.

## 15. What is not implemented by default

Full hexagonal architecture, ports and interfaces for each dependency, DI containers,
base classes for commands/handlers, event sourcing, command buses, `domain/application/infrastructure` layers,
microservices per domain, generic repositories, `BaseRepository<T>`, generic `utils/` and `helpers/`,
embedded MCP with direct DB access, service accounts and generic CRUD tools.

They are valid options given a concrete need. They are adopted with an ADR (see `adr.md`) linked from `AGENTS.md`.
