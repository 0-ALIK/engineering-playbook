# Port: NestJS

Translation of the conventions to NestJS. **It does not replace the playbook**: it only states how
they apply in this framework. Everything not mentioned here remains in force as is.

- One file per project. A port is not created per NestJS version.
- If the project uses another framework, its port is written with the same structure.

## Stack

- NestJS
- DTOs: `class-validator` + `class-transformer`
- ORM: `drizzle-orm`
- Events: `@nestjs/event-emitter` (`EventEmitter2`)
- Environment variables: `joi` + `@nestjs/config`
- Tests: `jest` + `supertest`

## 1. Deviations from the playbook

NestJS imposes its own DI container and its own validator. These are the only differences; the
boundaries between layers and modules do not change.

| Topic | Playbook | In NestJS |
| --- | --- | --- |
| Commands and queries | Plain functions | `@Injectable()` classes with `execute()` |
| Composition | Manual `composition.ts` | `@Module({ providers, exports })` |
| Listeners | `registerListeners(bus)` | `@Injectable()` class with `@OnEvent` |
| Services | Pure functions | Pure function if it has no dependencies; `@Injectable()` if it does |
| Container | None | Nest's. No other one is added and it is not used as a service locator |
| Repos and adapters | Functions | `@Injectable()` classes with methods |
| Input DTOs | Plain type + schema | Class with `class-validator` decorators |
| Persistence entities | Domain model | drizzle `<aggregate>.table.ts`, mapped in the repo |
| Config | Standard validator | `joi` over `process.env`; `@nestjs/config` exposes it to Nest libraries |
| Public contract | `index.ts` with functions, DTOs and events | `index.ts` re-exports the `@Module`, DTOs and events; `exports` is the contract at runtime |

What does **not** change: one file per use case, suffixes, module boundaries, minimal public
contract, passive models, pragmatic CQRS, errors with `code`, ban on `utils/` and `shared/`.

### DTO ≠ model

A DTO is not a model: it is a boundary contract. It can be a class with decorators and it is not
reused as a domain entity. `post.models.ts` is still an interface without methods or decorators.

### Prohibited in NestJS

- `@nestjs/cqrs`: `CommandBus`, `QueryBus`, `ICommandHandler`, `@CommandHandler`. It is exactly the
  command bus that the playbook avoids. If it is ever justified, it goes with an ADR.
- `nest g resource`: it generates controller, service, entity and extra DTOs, plus a generic
  `posts.service.ts` that violates the naming. Use `nest g module` and create the files by hand.
- `@Global()` to avoid declaring `imports`: it breaks the boundaries between modules.
- `forwardRef` to cover up a dependency cycle: the cycle is a design error.
- `ModuleRef` as a service locator inside commands or services.
- `@InjectRepository` or the drizzle client injected into a command or controller.
- Decorators on domain models (`@Injectable`, `@ApiProperty`, `@Column`).
- Business logic in `interceptors`, `guards`, `pipes` or `filters`.
- `class-transformer` to build responses: the response is built with an explicit mapper.

## 2. Module structure

```text
modules/posts/
├── commands/
│   └── create-post.command.ts       # @Injectable() class CreatePostCommand
├── queries/
│   └── get-post.query.ts            # @Injectable() class GetPostQuery
├── dtos/
│   ├── create-post.dto.ts           # class-validator
│   └── post-response.dto.ts         # interface + mapper
├── services/
│   └── post-publication.service.ts  # pure function
├── adapters/
│   └── image-storage.adapter.ts     # @Injectable() class
├── listeners/
│   └── notify-post-created.listener.ts
├── post.models.ts
├── post.table.ts                    # drizzle definition (persistence detail)
├── post.events.ts                   # all the events of the aggregate
├── post.repo.ts                     # @Injectable() class PostRepo
├── post.read-repo.ts                # @Injectable() class PostReadRepo
├── post.errors.ts
├── post.controller.ts               # @Controller('posts')
├── posts.module.ts                  # @Module()
├── posts.mcp.ts                     # MCP registry (optional)
├── index.ts                         # public contract
└── AGENTS.md
```

Placement rules:

- `*.controller.ts`, `*.module.ts`, `*.table.ts` are additional suffixes of this port.
- `post.table.ts` contains the module's drizzle tables and their row type
  (`typeof postsTable.$inferSelect`). That type **does not leave the repo**.
- The Nest module is named like the folder: `posts/posts.module.ts`.

## 3. Use cases

```ts
// commands/create-post.command.ts
import { Injectable } from '@nestjs/common';
import type { CreatePostDto } from '../dtos/create-post.dto';
import { toPostResponse, type PostResponseDto } from '../dtos/post-response.dto';
import { PostRepo } from '../post.repo';
import { PostCreatedEvent } from '../post.events';
import { EventBus } from '@platform/events/event-bus';
import { newId } from '@platform/configuration/ids';
import type { Actor } from '@platform/security/actor';

@Injectable()
export class CreatePostCommand {
  constructor(
    private readonly repo: PostRepo,
    private readonly bus: EventBus,
  ) {}

  async execute(input: CreatePostDto, actor: Actor): Promise<PostResponseDto> {
    const post = {
      id: newId(),
      organizationId: actor.organizationId,
      authorId: actor.userId,
      title: input.title,
      status: 'draft' as const,
      createdAt: new Date(),
    };

    await this.repo.insert(post);
    await this.bus.publish(PostCreatedEvent, { postId: post.id, authorId: post.authorId });

    return toPostResponse(post);
  }
}
```

- One use case = one class = one file. Several `execute` methods are not grouped in one class.
- The input arrives already validated by the controller. The command does **not** revalidate or
  create a copy.
- The constructor only receives what the use case needs.
- `EventEmitter2` is not injected directly: `EventBus` from `platform/events` is injected.
- The class knows nothing about HTTP, drizzle or SDKs.

## 4. Controller

```ts
// post.controller.ts
import { Body, Controller, Get, HttpCode, Param, Post } from '@nestjs/common';
import type { Actor } from '@platform/security/actor';
import { CurrentActor, RequireScopes } from '@platform/security/decorators';
import { CreatePostCommand } from './commands/create-post.command';
import { GetPostQuery } from './queries/get-post.query';
import { CreatePostDto } from './dtos/create-post.dto';

@Controller('posts')
export class PostController {
  constructor(
    private readonly createPost: CreatePostCommand,
    private readonly getPost: GetPostQuery,
  ) {}

  @Post()
  @HttpCode(201)
  @RequireScopes('posts:write')
  create(@Body() input: CreatePostDto, @CurrentActor() actor: Actor) {
    return this.createPost.execute(input, actor);
  }

  @Get(':id')
  @RequireScopes('posts:read')
  get(@Param('id') id: string, @CurrentActor() actor: Actor) {
    return this.getPost.execute(id, actor);
  }
}
```

- The DTO is imported as a **value**, not with `import type`: `ValidationPipe` needs the metatype
  to validate. With `import type`, validation does not run and the field arrives unverified.
- The controller validates and passes **the same instance** to the command. It does not rebuild it.
- No `try/catch`: the global filter translates `AppError` and validation errors.
- `@RequireScopes` and `@CurrentActor` come from `platform/security`: the global guard validates the token
  and scopes, and builds the `Actor`. The actor never comes from the body.
- No `@Res()` except for streaming or file download.
- No logic: the controller only delegates.

## 5. Validation with class-validator

Input DTOs are classes with decorators. Validation is global and declarative.

```ts
// dtos/create-post.dto.ts
import { IsString, Length } from 'class-validator';

export class CreatePostDto {
  @IsString()
  @Length(1, 200)
  title!: string;
}
```

```ts
// dtos/add-photo.dto.ts
import { IsInt, IsUrl, Min } from 'class-validator';

export class AddPhotoDto {
  @IsUrl()
  url!: string;

  @IsInt()
  @Min(0)
  position!: number;
}
```

```ts
// dtos/publish-post.dto.ts (nested)
import { Type } from 'class-transformer';
import { IsArray, ValidateNested } from 'class-validator';

export class PublishPostDto {
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => AddPhotoDto)
  photos!: AddPhotoDto[];
}
```

```ts
// main.ts
app.useGlobalPipes(
  new ValidationPipe({
    whitelist: true,             // discards undeclared fields
    forbidNonWhitelisted: true,  // 422 if the client sends extra fields
    transform: true,
    transformOptions: { enableImplicitConversion: false },
    exceptionFactory: toValidationFailedError,
  }),
);
```

- `whitelist` + `forbidNonWhitelisted` prevent an undeclared field from entering the use case.
- `enableImplicitConversion: false`: type conversion is explicit with `@Type()`.
- It requires `experimentalDecorators` and `emitDecoratorMetadata` in `tsconfig.json` (the Nest CLI
  brings them by default). Without `emitDecoratorMetadata`, `ValidationPipe` does not get the metatype.
- `@Type()` is the only exception where `class-transformer` is used.
- Custom validators (document format, currency) go in `platform/validation/` as reusable
  decorators, not inline in the DTO.
- One DTO per operation and per direction. The write one is not reused as a response.

### Output DTOs

They are **interfaces + mapper**, without decorators and without output validation:

```ts
// dtos/post-response.dto.ts
import type { Post, PostPhoto } from '../post.models';

export interface PostResponseDto {
  id: string;
  authorId: string;
  title: string;
  status: 'draft' | 'published';
  photos: { id: string; url: string; position: number }[];
}

export function toPostResponse(post: Post, photos: PostPhoto[] = []): PostResponseDto {
  return {
    id: post.id,
    authorId: post.authorId,
    title: post.title,
    status: post.status,
    photos: photos.map((p) => ({ id: p.id, url: p.url, position: p.position })),
  };
}
```

The explicit mapper prevents accidentally serializing new columns.

## 6. Errors

- `AppError` does not extend `HttpException`: the domain knows nothing about HTTP.
- The `ValidationPipe` `exceptionFactory` turns `class-validator` errors into
  `ValidationFailedError` (`kind: 'invalid'`, `details: [{ field, code }]`). The filter handles a single
  type and responds with the envelope of `http-contract.md` §4; `statusByKind` lives in `platform/errors`.

```ts
// platform/http/all-exceptions.filter.ts
@Catch()
export class AllExceptionsFilter implements ExceptionFilter {
  catch(error: unknown, host: ArgumentsHost) {
    const http = host.switchToHttp();
    const res = http.getResponse();
    const requestId = http.getRequest().id;

    if (error instanceof AppError) {
      return res.status(statusByKind[error.kind]).json({
        error: { code: error.code, message: error.message, requestId, details: error.details, current: error.current },
      });
    }

    // log with requestId and respond with a generic 500
    return res.status(500).json({
      error: { code: 'INTERNAL_ERROR', message: 'Unexpected error', requestId },
    });
  }
}
```

- Module errors live in `<aggregate>.errors.ts` and extend `AppError`.
- `HttpException` is not thrown from commands, services, repos or adapters.
- Validation errors go out as 422 with per-field `details`; never as 500.

## 7. Repositories and drizzle

Tables live with the module that owns them:

```ts
// post.table.ts
import { integer, pgTable, text, timestamp, uuid } from 'drizzle-orm/pg-core';

export const postsTable = pgTable('posts', {
  id: uuid('id').primaryKey(),
  organizationId: uuid('organization_id').notNull(),
  authorId: uuid('author_id').notNull(),
  title: text('title').notNull(),
  status: text('status', { enum: ['draft', 'published'] }).notNull(),
  createdAt: timestamp('created_at', { withTimezone: true }).notNull(),
});

export const postPhotosTable = pgTable('post_photos', {
  id: uuid('id').primaryKey(),
  postId: uuid('post_id').notNull(),
  url: text('url').notNull(),
  position: integer('position').notNull(),
});

export type PostRow = typeof postsTable.$inferSelect;
```

```ts
// post.repo.ts
import { and, eq } from 'drizzle-orm';
import { Injectable } from '@nestjs/common';
import { Database } from '@platform/database/database';
import { postsTable, type PostRow } from './post.table';
import type { Post } from './post.models';

@Injectable()
export class PostRepo {
  constructor(private readonly db: Database) {}

  async findById(id: string, organizationId: string): Promise<Post | null> {
    const [row] = await this.db.client
      .select()
      .from(postsTable)
      .where(and(eq(postsTable.id, id), eq(postsTable.organizationId, organizationId)))
      .limit(1);

    return row ? toPost(row) : null;
  }

  async insert(post: Post): Promise<void> {
    await this.db.client.insert(postsTable).values(post);
  }

  async transitionStatus(
    id: string,
    organizationId: string,
    from: Post['status'],
    to: Post['status'],
  ): Promise<Post | null> {
    const [row] = await this.db.client
      .update(postsTable)
      .set({ status: to })
      .where(
        and(eq(postsTable.id, id), eq(postsTable.organizationId, organizationId), eq(postsTable.status, from)),
      )
      .returning();

    return row ? toPost(row) : null;
  }
}

function toPost(row: PostRow): Post {
  return {
    id: row.id,
    organizationId: row.organizationId,
    authorId: row.authorId,
    title: row.title,
    status: row.status,
    createdAt: row.createdAt,
  };
}
```

- `toPost` is mandatory even if today it is almost identity: it is the point where the drizzle
  type stops being exposed and the columns that go out are controlled.
- The read-repo queries with `select()` and projections, and returns DTOs:

```ts
// post.read-repo.ts
const rows = await this.db.client
  .select({
    id: postsTable.id,
    authorId: postsTable.authorId,
    title: postsTable.title,
    status: postsTable.status,
  })
  .from(postsTable)
  .where(and(eq(postsTable.organizationId, organizationId), ilike(postsTable.title, `%${term}%`)))
  .limit(limit)
  .offset((page - 1) * limit);
```

- Transactions: `this.db.transaction(async (tx) => …)`. The repo methods that take part
  receive `tx` as the last parameter. Third-party `@Transactional` decorators are not used.
- Conditional writes: the condition goes in `.where()` and `.returning()` is used. Without a row, the
  command re-reads and throws `not_found` or `conflict` (see `concurrency.md` §4).
- Uniqueness: `platform/database` exposes `isUniqueViolation(error)` (code `23505`); the repo catches it
  and throws the module's `conflict` error. Never a previous `select` to check it.
- Migrations: generated by `drizzle-kit` in `platform/database/migrations`.
- `drizzle.config.ts` (repo root, tooling) points to the module tables:
  `schema: './src/**/*.table.ts'`. If the drizzle-kit version does not support glob, a
  `drizzle.schema.ts` at the root re-exports them; it is tooling, not runtime.
- `platform/database` does **not** import modules: it exposes `Database` and the client. It only
  hosts shared technical tables (outbox, `idempotency_keys`, migrations), never domain tables.
- The client and the pool are created once in `platform/database/database.module.ts`; never in a repo.

## 8. Events

- All the events of the aggregate live in `post.events.ts` (one per aggregate, not one per event).
- `@nestjs/event-emitter` is imported **only** in `platform/events`.
- The rest of the modules use `EventBus`.
- A listener that fails does **not** make the use case fail: the write was already confirmed.

```ts
// post.events.ts
import { defineEvent } from '@platform/events/define-event';

export interface PostCreatedPayload {
  postId: string;
  authorId: string;
}

export interface PostPublishedPayload {
  postId: string;
  publishedAt: string;
}

export const PostCreatedEvent = defineEvent<PostCreatedPayload>('post.created');
export const PostPublishedEvent = defineEvent<PostPublishedPayload>('post.published');
```

```ts
// platform/events/event-bus.ts
import { Injectable, Logger } from '@nestjs/common';
import { EventEmitter2 } from '@nestjs/event-emitter';

@Injectable()
export class EventBus {
  private readonly logger = new Logger(EventBus.name);

  constructor(private readonly emitter: EventEmitter2) {}

  async publish(event: { name: string }, payload: unknown): Promise<void> {
    try {
      await this.emitter.emitAsync(event.name, payload);
    } catch (error) {
      // best-effort: it is logged and the write is not rolled back
      this.logger.error(`A listener for ${event.name} failed`, error instanceof Error ? error.stack : undefined);
    }
  }
}
```

```ts
// listeners/notify-post-created.listener.ts
import { Injectable } from '@nestjs/common';
import { OnEvent } from '@nestjs/event-emitter';
import { PostCreatedEvent, type PostCreatedPayload } from '../post.events';

@Injectable()
export class NotifyPostCreatedListener {
  constructor(private readonly notifications: NotificationsService) {}

  @OnEvent(PostCreatedEvent.name)
  async handle(payload: PostCreatedPayload): Promise<void> {
    await this.notifications.notifyPostCreated(payload);
  }
}
```

- The listener is a provider of the module that **reacts**, not of the one that publishes.
- `@OnEvent` with the event name, not with loose strings.
- `emitAsync` does not guarantee order between listeners. If order matters, the design is wrong.
- If the effect must be reliable (billing, payment, transactional email), it goes to outbox in
  `platform/messaging`, not to `@OnEvent`.

## 9. Module and public contract

```ts
// posts.module.ts
import { Module } from '@nestjs/common';
import { PostController } from './post.controller';
import { PostRepo } from './post.repo';
import { PostReadRepo } from './post.read-repo';
import { CreatePostCommand } from './commands/create-post.command';
import { GetPostQuery } from './queries/get-post.query';
import { ImageStorageAdapter } from './adapters/image-storage.adapter';
import { NotifyPostCreatedListener } from './listeners/notify-post-created.listener';

@Module({
  controllers: [PostController],
  providers: [
    PostRepo,
    PostReadRepo,
    CreatePostCommand,
    GetPostQuery,
    ImageStorageAdapter,
    NotifyPostCreatedListener,
  ],
  exports: [CreatePostCommand, GetPostQuery],
})
export class PostsModule {}
```

```ts
// index.ts
export { PostsModule } from './posts.module';
export { CreatePostDto } from './dtos/create-post.dto';
export type { PostResponseDto } from './dtos/post-response.dto';
export {
  PostCreatedEvent,
  PostPublishedEvent,
  type PostCreatedPayload,
  type PostPublishedPayload,
} from './post.events';
```

- `exports` is the contract at runtime; `index.ts` is the contract for imports.
- Input DTOs are exported as a **value**: a consuming controller needs them in a decorated
  signature and `export type` would break validation.
- A consumer does `imports: [PostsModule]` and injects `CreatePostCommand`.
- Never `import { PostRepo } from '../posts/post.repo'`.
- A module that needs data from another one consumes an event or a public use case, not its repo.
- No `@Global()`: if a module needs something, it declares it in `imports`.

## 10. Platform

| Area | In NestJS |
| --- | --- |
| `platform/configuration` | `joi` validates `process.env` once; exports a typed `config` and `ConfigurationModule` |
| `platform/database` | Pool, drizzle client, `Database`, migrations |
| `platform/events` | `EventEmitterModule` + `EventBus` |
| `platform/http` | `ValidationPipe`, global filter, health checks |
| `platform/mcp` | Official SDK, `McpService`, registry and transports |
| `platform/observability` | Wrapped Nest `Logger`; no module imports `Logger` directly |
| `platform/security` | Global guard (token and `@RequireScopes`) and `@CurrentActor`; ownership in commands/services |
| `platform/validation` | Reusable `class-validator` decorators |
| `src/app.module.ts` | Composition: imports domain and platform modules |

```ts
// platform/configuration/env.schema.ts
import Joi from 'joi';

export const envSchema = Joi.object({
  NODE_ENV: Joi.string().valid('development', 'test', 'production').required(),
  PORT: Joi.number().port().default(3000),
  DATABASE_URL: Joi.string().uri().required(),
  JWT_SECRET: Joi.string().min(32).required(),
}).unknown(true);
```

```ts
// platform/configuration/config.ts
import { envSchema } from './env.schema';

export function validateEnv(env: Record<string, unknown>) {
  const { error, value } = envSchema.validate(env, { abortEarly: false });
  if (error) throw new Error(`Invalid configuration: ${error.message}`);
  return value;
}

const env = validateEnv(process.env);

export const config = Object.freeze({
  env: env.NODE_ENV,
  port: env.PORT,
  databaseUrl: env.DATABASE_URL,
  jwtSecret: env.JWT_SECRET,
});
```

```ts
// platform/configuration/configuration.module.ts
import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { validateEnv } from './config';

@Module({
  imports: [ConfigModule.forRoot({ ignoreEnvFile: true, validate: validateEnv })],
  exports: [ConfigModule],
})
export class ConfigurationModule {}
```

```ts
// main.ts
import { ValidationPipe } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.module';
import { AllExceptionsFilter } from '@platform/http/all-exceptions.filter';
import { toValidationFailedError } from '@platform/validation/validation-failed.error';
import { config } from '@platform/configuration/config';

async function bootstrap() {
  const app = await NestFactory.create(AppModule);

  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      forbidNonWhitelisted: true,
      transform: true,
      transformOptions: { enableImplicitConversion: false },
      exceptionFactory: toValidationFailedError,
    }),
  );
  app.useGlobalFilters(new AllExceptionsFilter());
  app.setGlobalPrefix('api');

  await app.listen(config.port);
}
```

- `process.env` is read **only** in `platform/configuration`. No module touches it.
- No default value for secrets: if `JWT_SECRET` is missing, the app does not start.
- `config` is immutable and typed; domain modules import that object and do not inject `ConfigService`.
- `@nestjs/config` exists for Nest libraries that ask for `ConfigService` in `forRootAsync` (JWT, queues):
  they import `ConfigurationModule`, without `isGlobal`. It uses the same validation (`validateEnv`).
- The local `.env` is loaded before the process (`node --env-file=.env`); `ConfigModule` reads no files.
- `main.ts` has no business logic and does not register providers by hand.

## 11. Tests

- Unit tests: the class is instantiated with doubles, **without** `Test.createTestingModule`.

```ts
const repo = new FakePostRepo();
const bus = new FakeEventBus();
const command = new CreatePostCommand(repo, bus);
const actor = anActor({ userId: 'u_1' });
const input = plainToInstance(CreatePostDto, { title: 'Hello' });

await command.execute(input, actor);
```

- `plainToInstance` replicates what `ValidationPipe` does; the command does not validate, but the
  test resembles the real case.
- Repo integration: `Test.createTestingModule` + real ephemeral database with the drizzle
  migrations applied from scratch.
- E2E: `Test.createTestingModule({ imports: [AppModule] })` + `supertest`, critical paths only.
- `overrideProvider` only for external adapters in integration.
- A test should not need `AppModule` to test a rule.
- Each output mapper pins its keys: a new column does not leak without changing the test.

```ts
// dtos/post-response.dto.spec.ts
it('exposes only the contract keys', () => {
  const response = toPostResponse(aPost());
  expect(Object.keys(response).sort()).toEqual(['authorId', 'createdAt', 'id', 'photos', 'status', 'title']);
});
```

## 12. MCP

MCP is a separate entry point and a proxy: it imports no domain modules and does not touch the DB.
The official SDK is encapsulated in `platform/mcp`; each module lists its primitives in `<module>.mcp.ts`.

```ts
// platform/mcp/mcp.service.ts
@Injectable()
export class McpService {
  private readonly server = new McpServer({ name: 'app', version: '1.0.0' });

  register(primitives: McpPrimitives): void {
    for (const tool of primitives.tools) {
      this.server.registerTool(tool.name, tool.definition, tool.handler);
    }
    for (const resource of primitives.resources) {
      this.server.registerResource(resource.name, resource.uri, resource.definition, resource.handler);
    }
    for (const prompt of primitives.prompts) {
      this.server.registerPrompt(prompt.name, prompt.definition, prompt.handler);
    }
  }

  async startStdio(): Promise<void> {
    await this.server.connect(new StdioServerTransport());
  }
}
```

```ts
// src/mcp.ts
import { NestFactory } from '@nestjs/core';
import { McpModule } from '@platform/mcp/mcp.module';
import { McpService } from '@platform/mcp/mcp.service';
import { postsMcp } from '@modules/posts/posts.mcp';

const app = await NestFactory.createApplicationContext(McpModule);
const mcp = app.get(McpService);
mcp.register(postsMcp);
await mcp.startStdio();
```

- `McpModule` provides `McpService` and the `ApiClient`; it imports no domain modules.
- `src/mcp.ts` boots only `McpModule`, never `AppModule`: the MCP process does not instantiate repos or
  the database connection.
- `src/mcp.ts` is the composition: it imports each `<module>.mcp.ts` and registers it.
- For HTTP, `StreamableHTTPServerTransport` in an `/mcp` controller; the bearer is read from the header and passed to the tool context.
- Do not use community Nest wrappers for MCP; the official SDK lives in `platform/mcp`.
- Configure Nest's `Logger` to stderr: in stdio, stdout is the protocol.
- Tools use `ctx.api` with `ctx.token`; they inject no repos or `@InjectRepository`.

## 13. Checklist for a new feature

- [ ] Module created with `nest g module` (not `resource`).
- [ ] One file per command/query, with `@Injectable()` and `execute()`.
- [ ] Input DTO as a class with `class-validator`; output DTO as interface + mapper.
- [ ] Global `ValidationPipe` with `whitelist` and `forbidNonWhitelisted`.
- [ ] DTO imported as a value in the controller (not `import type`).
- [ ] Module errors in `<aggregate>.errors.ts`.
- [ ] Drizzle tables in `<aggregate>.table.ts`; the repo maps row → model.
- [ ] Repo and read-repo as separate providers.
- [ ] Writes with the condition in `.where()`; none depends on a previous `select`.
- [ ] External SDK only inside `adapters/`.
- [ ] `exports` and `index.ts` with the minimum.
- [ ] No `@nestjs/cqrs`, `@Global()` or `forwardRef`.
- [ ] Unit test of the use case without starting the container.
- [ ] Endpoints with `@RequireScopes`; the actor comes from `@CurrentActor`, never from the body.
- [ ] If exposed over MCP, the tool forwards the bearer, imports no repos and is registered in `<module>.mcp.ts`.
- [ ] The module's `AGENTS.md` updated.
