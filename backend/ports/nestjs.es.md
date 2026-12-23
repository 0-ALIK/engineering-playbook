# Port: NestJS

Traducción de las convenciones a NestJS. **No reemplaza el playbook**: solo indica cómo se aplica
en este framework. Todo lo que no se menciona acá sigue vigente tal cual.

- Un archivo por proyecto. No se crea un port por versión de NestJS.
- Si el proyecto usa otro framework, se escribe su port con la misma estructura.

## Stack

- NestJS
- DTOs: `class-validator` + `class-transformer`
- ORM: `drizzle-orm`
- Eventos: `@nestjs/event-emitter` (`EventEmitter2`)
- Variables de entorno: `joi` + `@nestjs/config`
- Tests: `jest` + `supertest`

## 1. Desviaciones respecto del playbook

NestJS impone su propio contenedor de DI y su validador. Estas son las únicas diferencias; los
límites entre capas y módulos no cambian.

| Tema | Playbook | En NestJS |
| --- | --- | --- |
| Comandos y queries | Funciones planas | Clases `@Injectable()` con `execute()` |
| Composición | `composition.ts` manual | `@Module({ providers, exports })` |
| Listeners | `registerListeners(bus)` | Clase `@Injectable()` con `@OnEvent` |
| Servicios | Funciones puras | Función pura si no tiene dependencias; `@Injectable()` si las tiene |
| Contenedor | No hay | El de Nest. No se agrega otro ni se usa como service locator |
| Repos y adaptadores | Funciones | Clases `@Injectable()` con métodos |
| DTOs de entrada | Tipo plano + schema | Clase con decoradores de `class-validator` |
| Entidades de persistencia | Modelo del dominio | `<agregado>.table.ts` de drizzle, mapeada en el repo |
| Config | Validador estándar | `joi` sobre `process.env`; `@nestjs/config` lo expone a librerías de Nest |
| Contrato público | `index.ts` con funciones, DTOs y eventos | `index.ts` re-exporta el `@Module`, DTOs y eventos; `exports` es el contrato en runtime |

Lo que **no** cambia: un archivo por caso de uso, sufijos, límites de módulo, contrato público
mínimo, modelos pasivos, CQRS pragmático, errores con `code`, prohibición de `utils/` y `shared/`.

### DTO ≠ modelo

Un DTO no es un modelo: es un contrato de borde. Puede ser una clase con decoradores y no se
reutiliza como entidad de dominio. `post.models.ts` sigue siendo una interfaz sin métodos ni
decoradores.

### Prohibido en NestJS

- `@nestjs/cqrs`: `CommandBus`, `QueryBus`, `ICommandHandler`, `@CommandHandler`. Es justo el
  bus de comandos que el playbook evita. Si algún día se justifica, va con ADR.
- `nest g resource`: genera controller, service, entity y DTOs de más, y un `posts.service.ts`
  genérico que viola el naming. Usar `nest g module` y crear los archivos a mano.
- `@Global()` para evitar declarar `imports`: rompe los límites entre módulos.
- `forwardRef` para tapar un ciclo de dependencias: el ciclo es un error de diseño.
- `ModuleRef` como service locator dentro de comandos o servicios.
- `@InjectRepository` o el cliente de drizzle inyectado en un comando o controller.
- Decoradores en modelos de dominio (`@Injectable`, `@ApiProperty`, `@Column`).
- Lógica de negocio en `interceptors`, `guards`, `pipes` o `filters`.
- `class-transformer` para armar respuestas: la respuesta se arma con un mapper explícito.

## 2. Estructura de un módulo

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
│   └── post-publication.service.ts  # función pura
├── adapters/
│   └── image-storage.adapter.ts     # @Injectable() class
├── listeners/
│   └── notify-post-created.listener.ts
├── post.models.ts
├── post.table.ts                    # definición drizzle (detalle de persistencia)
├── post.events.ts                   # todos los eventos del agregado
├── post.repo.ts                     # @Injectable() class PostRepo
├── post.read-repo.ts                # @Injectable() class PostReadRepo
├── post.errors.ts
├── post.controller.ts               # @Controller('posts')
├── posts.module.ts                  # @Module()
├── posts.mcp.ts                     # registro MCP (opcional)
├── index.ts                         # contrato público
└── AGENTS.md
```

Reglas de ubicación:

- `*.controller.ts`, `*.module.ts`, `*.table.ts` son sufijos adicionales de este port.
- `post.table.ts` contiene las tablas de drizzle del módulo y su tipo de fila
  (`typeof postsTable.$inferSelect`). Ese tipo **no sale del repo**.
- El módulo de Nest se llama igual que la carpeta: `posts/posts.module.ts`.

## 3. Casos de uso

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

- Un caso de uso = una clase = un archivo. No se agrupan varios `execute` en una clase.
- El input ya viene validado por el controller. El comando **no** revalida ni crea una copia.
- El constructor solo recibe lo que necesita el caso de uso.
- No se inyecta `EventEmitter2` directo: se inyecta `EventBus` de `platform/events`.
- La clase no conoce HTTP, ni drizzle, ni SDKs.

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

- El DTO se importa como **valor**, no con `import type`: `ValidationPipe` necesita el metatype
  para validar. Con `import type`, la validación no corre y el campo llega sin verificar.
- El controller valida y pasa **la misma instancia** al comando. No la reconstruye.
- Sin `try/catch`: el filtro global traduce `AppError` y los errores de validación.
- `@RequireScopes` y `@CurrentActor` vienen de `platform/security`: el guard global valida token y
  scopes, y arma el `Actor`. El actor nunca sale del body.
- Sin `@Res()` salvo streaming o descarga de archivo.
- Sin lógica: el controller solo delega.

## 5. Validación con class-validator

Los DTOs de entrada son clases con decoradores. La validación es global y declarativa.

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
// dtos/publish-post.dto.ts (anidado)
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
    whitelist: true,             // descarta campos no declarados
    forbidNonWhitelisted: true,  // 422 si el cliente manda campos de más
    transform: true,
    transformOptions: { enableImplicitConversion: false },
    exceptionFactory: toValidationFailedError,
  }),
);
```

- `whitelist` + `forbidNonWhitelisted` evitan que un campo no declarado entre al caso de uso.
- `enableImplicitConversion: false`: la conversión de tipos es explícita con `@Type()`.
- Requiere `experimentalDecorators` y `emitDecoratorMetadata` en `tsconfig.json` (Nest CLI los
  trae por defecto). Sin `emitDecoratorMetadata`, el `ValidationPipe` no obtiene el metatype.
- `@Type()` es la única excepción donde se usa `class-transformer`.
- Validadores propios (formato de documento, moneda) van en `platform/validation/` como
  decoradores reutilizables, no inline en el DTO.
- Un DTO por operación y por dirección. No se reutiliza el de escritura como respuesta.

### DTOs de salida

Son **interfaces + mapper**, sin decoradores y sin validación de salida:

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

El mapper explícito evita serializar columnas nuevas por accidente.

## 6. Errores

- `AppError` no extiende `HttpException`: el dominio no conoce HTTP.
- El `exceptionFactory` del `ValidationPipe` convierte los errores de `class-validator` en
  `ValidationFailedError` (`kind: 'invalid'`, `details: [{ field, code }]`). El filtro maneja un solo
  tipo y responde el sobre de `http-contract.md` §4; `statusByKind` vive en `platform/errors`.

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

    // loguear con requestId y responder 500 genérico
    return res.status(500).json({
      error: { code: 'INTERNAL_ERROR', message: 'Error inesperado', requestId },
    });
  }
}
```

- Los errores del módulo viven en `<agregado>.errors.ts` y extienden `AppError`.
- No se lanzan `HttpException` desde comandos, servicios, repos ni adaptadores.
- Los errores de validación salen como 422 con `details` por campo; nunca como 500.

## 7. Repositorios y drizzle

Las tablas viven con el módulo que las posee:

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

- `toPost` es obligatorio aunque hoy sea casi identidad: es el punto donde se deja de exponer
  el tipo de drizzle y se controla qué columnas salen.
- El read-repo consulta con `select()` y proyecciones, y devuelve DTOs:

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

- Transacciones: `this.db.transaction(async (tx) => …)`. Los métodos del repo que participan
  reciben `tx` como último parámetro. No se usan decoradores `@Transactional` de terceros.
- Escrituras condicionales: la condición va en `.where()` y se usa `.returning()`. Sin fila, el
  comando relee y lanza `not_found` o `conflict` (ver `concurrency.md` §4).
- Unicidad: `platform/database` expone `isUniqueViolation(error)` (código `23505`); el repo la captura
  y lanza el error `conflict` del módulo. Nunca un `select` previo para comprobarla.
- Migraciones: generadas por `drizzle-kit` en `platform/database/migrations`.
- `drizzle.config.ts` (raíz del repo, tooling) apunta a las tablas de los módulos:
  `schema: './src/**/*.table.ts'`. Si la versión de drizzle-kit no soporta glob, un
  `drizzle.schema.ts` en la raíz las re-exporta; es tooling, no runtime.
- `platform/database` **no** importa módulos: expone `Database` y el cliente. Solo aloja tablas
  técnicas compartidas (outbox, `idempotency_keys`, migraciones), nunca tablas de dominio.
- El cliente y el pool se crean una vez en `platform/database/database.module.ts`; nunca en un repo.

## 8. Eventos

- Todos los eventos del agregado viven en `post.events.ts` (uno por agregado, no uno por evento).
- `@nestjs/event-emitter` se importa **solo** en `platform/events`.
- El resto de los módulos usa `EventBus`.
- Un listener que falla **no** hace fallar el caso de uso: la escritura ya se confirmó.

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
      // best-effort: se loguea y no se revierte la escritura
      this.logger.error(`Fallo un listener de ${event.name}`, error instanceof Error ? error.stack : undefined);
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

- El listener es provider del módulo que **reacciona**, no del que publica.
- `@OnEvent` con el nombre del evento, no con strings sueltos.
- `emitAsync` no garantiza orden entre listeners. Si el orden importa, el diseño está mal.
- Si el efecto debe ser confiable (facturación, pago, email transaccional), va a outbox en
  `platform/messaging`, no a `@OnEvent`.

## 9. Módulo y contrato público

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

- `exports` es el contrato en runtime; `index.ts` es el contrato de imports.
- Los DTOs de entrada se exportan como **valor**: un controller consumidor los necesita en una
  firma decorada y `export type` rompería la validación.
- Un consumidor hace `imports: [PostsModule]` e inyecta `CreatePostCommand`.
- Nunca `import { PostRepo } from '../posts/post.repo'`.
- Un módulo que necesita datos de otro consume un evento o un caso de uso público, no su repo.
- Sin `@Global()`: si un módulo necesita algo, lo declara en `imports`.

## 10. Plataforma

| Área | En NestJS |
| --- | --- |
| `platform/configuration` | `joi` valida `process.env` una vez; exporta `config` tipado y `ConfigurationModule` |
| `platform/database` | Pool, cliente drizzle, `Database`, migraciones |
| `platform/events` | `EventEmitterModule` + `EventBus` |
| `platform/http` | `ValidationPipe`, filtro global, health checks |
| `platform/mcp` | SDK oficial, `McpService`, registry y transportes |
| `platform/observability` | `Logger` de Nest envuelto; ningún módulo importa `Logger` directo |
| `platform/security` | Guard global (token y `@RequireScopes`) y `@CurrentActor`; ownership en comandos/servicios |
| `platform/validation` | Decoradores de `class-validator` reutilizables |
| `src/app.module.ts` | Composición: importa módulos de dominio y de plataforma |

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
  if (error) throw new Error(`Configuración inválida: ${error.message}`);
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

- `process.env` se lee **solo** en `platform/configuration`. Ningún módulo lo toca.
- Sin valor por defecto para secretos: si falta `JWT_SECRET`, la app no arranca.
- `config` es inmutable y tipado; los módulos de dominio importan ese objeto y no inyectan `ConfigService`.
- `@nestjs/config` existe para librerías de Nest que piden `ConfigService` en `forRootAsync` (JWT, colas):
  importan `ConfigurationModule`, sin `isGlobal`. Usa la misma validación (`validateEnv`).
- El `.env` local se carga antes del proceso (`node --env-file=.env`); `ConfigModule` no lee archivos.
- `main.ts` no tiene lógica de negocio ni registra providers a mano.

## 11. Tests

- Unitarios: se instancia la clase con dobles, **sin** `Test.createTestingModule`.

```ts
const repo = new FakePostRepo();
const bus = new FakeEventBus();
const command = new CreatePostCommand(repo, bus);
const actor = anActor({ userId: 'u_1' });
const input = plainToInstance(CreatePostDto, { title: 'Hola' });

await command.execute(input, actor);
```

- `plainToInstance` replica lo que hace el `ValidationPipe`; el comando no valida, pero el test
  se parece al caso real.
- Integración de repos: `Test.createTestingModule` + base real efímera con las migraciones de
  drizzle aplicadas desde cero.
- E2E: `Test.createTestingModule({ imports: [AppModule] })` + `supertest`, solo caminos críticos.
- `overrideProvider` únicamente para adaptadores externos en integración.
- Un test no debe necesitar el `AppModule` para probar una regla.
- Cada mapper de salida fija sus claves: una columna nueva no sale sin cambiar el test.

```ts
// dtos/post-response.dto.spec.ts
it('expone solo las claves del contrato', () => {
  const response = toPostResponse(aPost());
  expect(Object.keys(response).sort()).toEqual(['authorId', 'createdAt', 'id', 'photos', 'status', 'title']);
});
```

## 12. MCP

El MCP es un entry point separado y un proxy: no importa módulos de dominio ni toca la DB.
El SDK oficial se encapsula en `platform/mcp`; cada módulo lista sus primitives en `<modulo>.mcp.ts`.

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

- `McpModule` provee `McpService` y el `ApiClient`; no importa módulos de dominio.
- `src/mcp.ts` levanta solo `McpModule`, nunca `AppModule`: el proceso MCP no instancia repos ni la
  conexión a la base.
- `src/mcp.ts` es la composición: importa cada `<modulo>.mcp.ts` y lo registra.
- Para HTTP, `StreamableHTTPServerTransport` en un controller `/mcp`; el bearer se lee del header y se pasa al contexto de la tool.
- No se usan wrappers comunitarios de Nest para MCP; el SDK oficial vive en `platform/mcp`.
- El `Logger` de Nest se configura a stderr: en stdio, stdout es el protocolo.
- Las tools usan `ctx.api` con `ctx.token`; no inyectan repos ni `@InjectRepository`.

## 13. Checklist para una feature nueva

- [ ] Módulo creado con `nest g module` (no `resource`).
- [ ] Un archivo por comando/query, con `@Injectable()` y `execute()`.
- [ ] DTO de entrada como clase con `class-validator`; DTO de salida como interface + mapper.
- [ ] `ValidationPipe` global con `whitelist` y `forbidNonWhitelisted`.
- [ ] DTO importado como valor en el controller (no `import type`).
- [ ] Errores del módulo en `<agregado>.errors.ts`.
- [ ] Tablas drizzle en `<agregado>.table.ts`; el repo mapea fila → modelo.
- [ ] Repo y read-repo como providers separados.
- [ ] Escrituras con la condición en `.where()`; ninguna depende de un `select` previo.
- [ ] SDK externo solo dentro de `adapters/`.
- [ ] `exports` y `index.ts` con lo mínimo.
- [ ] Sin `@nestjs/cqrs`, `@Global()` ni `forwardRef`.
- [ ] Test unitario del caso de uso sin levantar el contenedor.
- [ ] Endpoints con `@RequireScopes`; el actor sale de `@CurrentActor`, nunca del body.
- [ ] Si se expone por MCP, la tool reenvía el bearer, no importa repos y se registra en `<modulo>.mcp.ts`.
- [ ] `AGENTS.md` del módulo actualizado.
