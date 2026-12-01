# Code conventions

TypeScript reference. If the project uses another language, the structure is kept and the syntax changes.

## 1. Base style

- Mandatory suffixes: see `architecture.en.md` §4.1. In Go, one package per module: all files in `internal/<module>` and the role in the suffix; see `ports/go.md` §3.
- Files in `kebab-case` with role suffix: `create-post.command.ts`.
- One file per responsibility, with a main symbol. Exception: `<aggregate>.events.ts` and
  `<aggregate>.errors.ts` group by aggregate.
- `kebab-case` for files and folders; `PascalCase` for types; `camelCase` for functions and variables.
- `const` by default. `let` only when reassigned. No `var`.
- Small functions, early return, no `else` after a `return`.
- No mutable global state. Configuration is injected or read from `platform/configuration`.
- No `any`. If unavoidable, `unknown` + validation at the edge.
- Automatic formatting and lint: not discussed in review.

## 2. Imports

Order, separated by group:

```ts
// 1. external
import { z } from 'zod';

// 2. platform
import { db } from '../../platform/database/client';

// 3. same module, relative
import type { Post } from '../post.models';
import { insertPost } from '../post.repo';
```

- Inside the module: relative paths.
- Between modules: only `../../<module>` (the `index.ts`). Never deep paths.
- `import type` for types. Avoids runtime cycles.
- No internal barrels (`commands/index.ts`). One more barrel is one more indirection an agent must open.
- Import cycles: forbidden. If they appear, the responsibility is in the wrong place.

## 3. Models and types

- `interface` for domain object shapes; `type` for unions, aliases and utilities.
- No TypeScript `enum`: use string unions (`'draft' | 'published'`), they serialize and grep better.
- Models do not import anything from the project: only primitive types and other models from the same file/module.
- Dates: `Date` in the domain, ISO 8601 at the edge.
- IDs: `string` (UUID/ULID). Not autoincremental in the public API.
- Explicit optionals: `campo?: string` is not the same as `campo: string | null`. Choose and be consistent
  (recommended: `null` for "absent in the database", `?` for "not sent by the client").

## 4. DTOs and validation

The DTO is the edge contract. Validation happens **on entry**, never in the middle of the use case.

```ts
// dtos/create-post.dto.ts
import { z } from 'zod';

export const createPostSchema = z.object({
  title: z.string().min(1).max(200),
  authorId: z.string().uuid(),
});

export type CreatePostDto = z.infer<typeof createPostSchema>;
```

- Names: `CreatePostDto`, `UpdatePostDto`, `PostResponseDto`, `SearchPostsDto`.
- One DTO per operation and per direction. The write DTO is not reused as a response.
- The schema and the type live in the same file.
- If the project uses a class validator (NestJS + `class-validator`), the DTO is the decorated class
  and the port defines the pipe and the global configuration (see `ports/nestjs.en.md`).
- The controller validates with the schema and passes the already validated type to the command/query.
- The `req`/`res` are never passed inward.
- The response is built with an explicit mapper (`toPostResponse`), not by returning the database row.

## 5. Commands and queries

```ts
// commands/add-photo.command.ts
export async function addPhoto(input: AddPhotoDto): Promise<PostPhotoResponseDto> {
  const post = await findPostOrFail(input.postId);
  const photo = buildPhoto(post, input);        // rule in services/
  await repo.addPhoto(photo);                  // persistence
  await publish(PostPhotoAddedEvent, { postId: post.id, photoId: photo.id });
  return toPostPhotoResponse(photo);
}
```

- They receive and return DTOs (or a scalar when the use case has a single identifier), never HTTP entities.
- They validate the **existence** and the **state** of what they need (404/409), not the format (that was already validated).
- A command can return `void`, a DTO or a typed result. It does not return the complete aggregate.
- Names in imperative: `createPost`, `addPhoto`, `confirmOrder`, `cancelInvoice`.

## 6. Errors

- A domain error has a stable `code` (string) and a readable `message`.
- They live in `platform/errors/app-error.ts` (base) and `<aggregate>.errors.ts` (module-specific).

```ts
// posts/post.errors.ts
export class PostNotFoundError extends AppError {
  readonly code = 'POST_NOT_FOUND';
  constructor(id: string) {
    super(`Post ${id} does not exist`, { status: 404 });
  }
}
```

- The domain throws; the edge translates. The `code → HTTP` mapping lives in `platform/errors` or in the controller.
- HTTP codes are not used in the domain; `throw new Error('something went wrong')` is not used.
- Expected errors: not logged as errors, returned. Unexpected errors: logged with context and a generic 500 is returned.
- No `try/catch` that swallows the exception. If it is caught, something is done with it.

## 7. Nulls and business errors vs. absence

- `null`/`undefined` = the data does not exist.
- `throw` = the operation cannot be completed.
- An empty listing is `[]`, not an error.
- A requested resource that does not exist is 404, not `null` returned to the user.

## 8. Configuration

- `platform/configuration/config.ts` reads the environment **once**, validates and exports a typed object.
- `process.env.X` forbidden outside that file.
- No silent default values for secrets: if missing, it fails at startup.
- Config per environment in `.env.example` (names) and local `.env` (ignored by git).

## 9. Logging and observability

- Single logger in `platform/observability/logger.ts`. `console.log` forbidden.
- Structured log (object, not concatenated string) with `level`, `message` and relevant context.
- Never log secrets, tokens, passwords or complete personal data.
- Every request has a `requestId` that is propagated to logs and errors.
- Metrics and traces: only if the project already has them. OpenTelemetry is not added to a CRUD.

## 10. Persistence

- SQL/ORM only in `*.repo.ts`, `*.read-repo.ts` and migrations in `platform/database`.
- No queries built with string concatenation.
- Every query that filters by user data uses parameters.
- Indexes and constraints are declared in migrations, not in startup code.
- The repo returns project models or DTOs. Never raw driver rows.

## 11. Third-party dependencies

| Allowed to use directly in… | Library |
| --- | --- |
| `platform/*` | DB driver, logger, config, base validator, HTTP server |
| `platform/mcp/*` | MCP SDK and transports |
| `adapters/*` | External SDKs, APIs, storage, mail, payments, queues |
| `dtos/*` | schema validator |
| Controller | HTTP framework and middleware |

Anywhere else: the library is not imported, the project adapter/function is imported.

Rules when adding a dependency:

1. Justify in the PR what it replaces and what native alternative existed.
2. Wrap it if it exposes more than the project needs.
3. Map its errors to your own errors.
4. Pin the exact version or a closed range.
5. Document in the module's `AGENTS.md` if its use has particularities.

## 12. Comments

- Only the **why**: non-obvious decision, workaround with a link to the issue, invariant that is not visible in the type.
- No comments that repeat the code.
- `TODO` requires an owner and context: `// TODO(flavio): ...`. Without an owner, it is deleted.
- Dead code: deleted. Git keeps it.

## 13. Tests

See [testing.en.md](testing.en.md). Summary: `*.test.ts` next to the file, `tests/` for integration and e2e.
