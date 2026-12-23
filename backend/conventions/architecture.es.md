# Arquitectura

Referencia: TypeScript, framework-agnóstico. Si el proyecto usa un framework con DI (NestJS, Spring),
la desviación se documenta en el `AGENTS.md` del proyecto y no cambia los límites entre capas.

## 1. Principios

| # | Principio | Implica en la práctica |
| --- | --- | --- |
| 1 | **Modularidad por dominio** | El código relacionado vive junto. Un módulo = un dominio o subdominio del negocio. |
| 2 | **Separación de responsabilidades** | Un archivo tiene un rol: comando, query, repo, servicio, adaptador, modelo. |
| 3 | **Alta cohesión, bajo acoplamiento** | Dentro del módulo se importa libremente; fuera, solo por el contrato público. |
| 4 | **Modelos pasivos** | Entidades como `interface`/`type`. Sin métodos y sin dependencias. |
| 5 | **CQRS pragmático** | Se separan escrituras y lecturas. Sin buses, sin proyecciones eventuales. |
| 6 | **Servicios cuando se justifican** | Reglas reutilizables o complejas viven en `services/`. Si son triviales, no hay servicio. |
| 7 | **Adaptadores simples** | Las librerías externas se envuelven en funciones. Sin puertos ni interfaces por convención. |
| 8 | **Eventos para desacoplar** | Un módulo avisa lo que pasó; otro decide si reacciona. |
| 9 | **Abstracciones justificadas** | Si no hay segundo caso de uso o segunda implementación, no se abstrae. |
| 10 | **Optimización para agentes** | Nombres predecibles, archivos chicos, búsquedas por sufijo, cambios localizados. |

Regla de oro: **agregar una capa, clase o interfaz requiere un ADR** (ver `adr.md`). "Por consistencia" no es una razón.

## 2. Estilo: monolito modular

Se parte de un **monolito modular** desplegable como una unidad.

- Un módulo puede comunicarse con servicios externos vía sus adaptadores.
- Un módulo puede extraerse a servicio propio más adelante, porque ya tiene límites y contrato.
- Un módulo **no** importa archivos internos de otro módulo.
- La base de datos es compartida, pero cada módulo escribe **solo sus tablas**. Si dos módulos necesitan el mismo dato, se publica un evento o se expone una consulta en el contrato.

## 3. Organización del repositorio

```text
src/
├── modules/            # un directorio por dominio
│   ├── identity/
│   ├── customers/
│   ├── sales/
│   ├── inventory/
│   ├── purchasing/
│   ├── billing/
│   ├── accounting/
│   ├── treasury/
│   └── reporting/
├── platform/           # infraestructura compartida, sin reglas de negocio
│   ├── database/       # conexión, transacciones, migraciones
│   ├── events/         # bus local y utilidades de eventos
│   ├── mcp/            # servidor MCP, registry y transportes
│   ├── messaging/      # colas y mensajería externa
│   ├── configuration/  # variables de entorno, config tipada, composición
│   ├── security/       # autenticación, autorización, hashing
│   ├── observability/  # logger, métricas, trazas
│   ├── errors/         # AppError y mapeo en el borde
│   ├── validation/     # validador estándar (si aplica)
│   └── http/           # servidor, middlewares, health checks, API client
└── main.ts             # arranque: config + composición + servidor
```

Reglas:

- `platform/` **no** contiene reglas de negocio ni importa nada de `modules/`, salvo contratos y eventos públicos.
- `modules/` no importa `platform/` para lógica de dominio: solo para efectos (DB, eventos, log, config).
- Todo lo que no sea de un módulo ni de plataforma es deuda: revisar antes de crear carpetas nuevas.

### 3.1 Qué significa "compartido"

`shared/`, `common/`, `utils/` y `helpers/` no existen: son categorías sin dueño y se llenan de todo.
Lo compartido tiene un solo lugar, `platform/`, y una sola pregunta de admisión:

**¿Esto decide algo del negocio?**

- **No** → `platform/`. Es un adaptador técnico, aunque lo usen diez módulos.
- **Sí** → un módulo con dueño, aunque hoy lo use un solo archivo.

| Necesidad | Dónde |
| --- | --- |
| Conexión, pool, transacciones, tablas técnicas compartidas | `platform/database/` |
| Tablas de un agregado | `modules/<m>/<agregado>.table.ts` |
| Bus de eventos in-process | `platform/events/` |
| Servidor MCP, registry y transportes | `platform/mcp/` |
| Tools, resources y prompts de un dominio | `modules/<m>/mcp/` |
| Broker, colas, transporte de email/SMS/push | `platform/messaging/` |
| A quién notificar, plantillas, preferencias | `modules/notifications/` |
| Storage usado por un módulo | `modules/<m>/adapters/` |
| Storage usado por dos o más módulos | `platform/storage/` |
| Dato o contrato de otro dominio | `index.ts` del módulo dueño |

**Promoción de un adaptador.** Nace en `modules/<m>/adapters/` y sube a `platform/<área>/`
solo cuando (1) lo necesita un segundo módulo y (2) no contiene decisiones de negocio, solo
traducción de API y errores. Conserva el sufijo (`platform/messaging/email.adapter.ts`) para que
el `grep` siga funcionando, pero pierde acceso a modelos de dominio. Si al moverlo arrastra un
`if` de negocio, no era un adaptador: era un módulo.

Al promover, el archivo del módulo se borra en el mismo PR. No quedan dos copias.

## 4. Estructura de un módulo

Ejemplo con el agregado `Post` (carpeta en plural, archivos en singular):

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
├── post.table.ts           # tablas del agregado (si hay ORM)
├── post.events.ts          # todos los eventos del agregado
├── post.repo.ts
├── post.read-repo.ts
├── post.errors.ts          # todos los errores del agregado
├── post.controller.ts      # handlers + registro de rutas del módulo
├── posts.mcp.ts            # registro MCP: lo único que importa src/mcp.ts
├── index.ts                # contrato público: único punto de entrada externo
└── AGENTS.md               # reglas específicas del módulo
```

- Las carpetas se crean **solo cuando hay archivos** dentro. No se mantienen carpetas vacías.
- Si un módulo tiene dos agregados, se repite el esquema dentro del mismo módulo (`posts/photos/…`)
  o se parte en dos módulos. No mezclar ambos criterios en el mismo lugar.
- Máximo dos niveles dentro de un módulo: `modules/<modulo>/<subdominio>/…`.
  Más profundidad es señal de que hay módulos por separado.

### 4.1 Sufijos obligatorios

| Busco… | Grep |
| --- | --- |
| Un caso de uso de escritura | `*.command.ts` |
| Un caso de uso de lectura | `*.query.ts` |
| El contrato de una API | `*.dto.ts` |
| Una regla de negocio | `*.service.ts` |
| Una integración externa | `*.adapter.ts` |
| Persistencia | `*.repo.ts` / `*.read-repo.ts` |
| Entrada HTTP | `*.controller.ts` |
| Qué publica un módulo | `*.events.ts` |
| Quién reacciona | `*.listener.ts` |
| Una tool MCP | `*.tool.ts` |
| Un resource MCP | `*.resource.ts` |
| Un prompt MCP | `*.prompt.ts` |
| El registro MCP de un módulo | `*.mcp.ts` |
| Tipos del dominio | `*.models.ts` |
| Tablas del agregado (ORM) | `*.table.ts` |
| Errores del módulo | `*.errors.ts` |
| Tests | `*.test.ts` / `*.it.test.ts` |

## 5. Responsabilidades

| Componente | Archivo | Responsabilidad | No debe |
| --- | --- | --- | --- |
| Modelos | `<agregado>.models.ts` | Interfaces del agregado y entidades dependientes | Tener métodos, imports de librerías o de otros módulos |
| Comandos | `commands/<accion>-<agregado>.command.ts` | Orquestar un caso de uso de escritura; validar reglas del caso; persistir; publicar eventos | Renderizar HTTP, formatear respuestas, construir SQL |
| Queries | `queries/<accion>-<agregado>.query.ts` | Caso de uso de lectura: filtros, paginación, proyección | Escribir, mutar estado, llamar servicios de negocio |
| DTOs | `dtos/<accion>-<agregado>.dto.ts` | Contratos de entrada/salida + schema de validación | Contener lógica de negocio |
| Servicios | `services/<tema>.service.ts` | Reglas y operaciones reutilizables, preferentemente puras | Conocer HTTP o la base de datos |
| Adaptadores | `adapters/<sistema>.adapter.ts` | Aislar SDKs, APIs, storage, mail, pagos | Contener reglas de negocio |
| Repo (escritura) | `<agregado>.repo.ts` | Persistencia del agregado y sus dependientes | Decidir reglas de negocio |
| Read repo | `<agregado>.read-repo.ts` | Consultas optimizadas, filtros, proyecciones, paginación | Reconstruir agregados completos sin necesidad |
| Controlador | `<agregado>.controller.ts` | Entrada HTTP: parsear, validar, delegar, mapear errores | Lógica de negocio y acceso directo a DB/SDKs |
| Eventos | `<agregado>.events.ts` | Definir los eventos del agregado: nombre y payload | Tener lógica o agrupar eventos de otro agregado |
| Errores | `<agregado>.errors.ts` | Definir los errores del agregado con `code` y mensaje | Tener lógica o mapear a HTTP |
| Listeners | `listeners/<reaccion>.listener.ts` | Reaccionar a eventos internos o de otros módulos | Reemplazar reglas propias del módulo que reacciona |
| Tools MCP | `mcp/<accion>-<agregado>.tool.ts` | Exponer un caso de uso por MCP; reenviar la credencial al API | Contener reglas, importar repos o decidir permisos |
| Resources MCP | `mcp/<agregado>.resource.ts` | Representación de solo lectura de una entidad o documento | Escribir estado, leer la DB o exponer archivos |
| Prompts MCP | `mcp/<accion>-<agregado>.prompt.ts` | Instrucción reutilizable para el agente | Ejecutar tools, contener secretos o reglas |
| Registro MCP | `<modulo>.mcp.ts` | Listar las tools, resources y prompts del módulo | Importar comandos, queries, repos o DB |
| Contrato | `index.ts` | Superficie pública del módulo | Exportar modelos o internals por comodidad |

## 6. Modelos pasivos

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

- Sin métodos (`post.addPhoto()` no existe).
- Sin `class`, salvo que una librería lo exija.
- La lógica se reparte entre el **comando** (coordina el caso) y el **servicio** (regla reutilizable).
- Un modelo no conoce su persistencia ni su transporte.

## 7. Comandos y queries

Ambos son **funciones planas**. El input ya viene validado.

```ts
// commands/create-post.command.ts
export async function createPost(input: CreatePostDto): Promise<PostResponseDto> { … }

// queries/search-posts.query.ts
export async function searchPosts(input: SearchPostsDto): Promise<Page<PostResponseDto>> { … }
```

- Un comando = un archivo = una función exportada. Mismo criterio para queries.
- El input llega validado: un DTO cuando hay más de un campo; un valor simple (`postId: string`)
  cuando es un único identificador. La validación de formato ocurre en el borde igual.
- El controller valida y pasa **la misma instancia** al comando o query; no se reconstruye ni se
  vuelve a validar. Un DTO no es un modelo: puede tener decoradores del validador.
- Acceden a repos, servicios y adaptadores del **propio módulo** por import directo.
- Dependencias explícitas (pasar repos/servicios por parámetro) **solo** si hay más de una implementación
  o la prueba lo exige. No se hace por convención.
- Un comando no llama a otro comando del mismo módulo. Si comparten lógica, esa lógica va a `services/`.
- Un caso de uso público de otro módulo se invoca por su `index.ts` (ver §14).
- Si el caso de uso depende de quién actúa, recibe `actor: Actor` como segundo parámetro (ver §11).
- Las queries no pasan por servicios de negocio: `controller → query → read-repo`.

## 8. Servicios

- Existen cuando hay una regla **reutilizada por más de un comando** o **con complejidad real**.
- Preferir funciones puras: reciben datos, devuelven datos, no tocan DB.
- Si el servicio necesita persistir, probablemente la lógica pertenece al comando o al repo.
- No se crea un servicio por comando.

## 9. Adaptadores y dependencias de terceros

```ts
// adapters/image-storage.adapter.ts
export async function uploadImage(file: Buffer, key: string): Promise<string> { … }
export async function deleteImage(key: string): Promise<void> { … }
```

- Toda librería externa (SDK de pago, mailer, storage, ORM, HTTP client) se usa **detrás de un adaptador**
  o de `platform/`.
- El adaptador expone funciones con tipos del proyecto. Los tipos de la librería no salen de ese archivo.
- Los errores de la librería se traducen a errores del proyecto.
- La configuración se lee de `platform/configuration`, nunca de `process.env` dentro del adaptador.
- Un adaptador puede subir a `platform/` cuando lo usa un segundo módulo (ver §3.1).
- Agregar una dependencia sigue `delivery.md` §5.

## 10. Repositorios

Dos archivos distintos, dos propósitos:

| Escritura (`<agregado>.repo.ts`) | Lectura (`<agregado>.read-repo.ts`) |
| --- | --- |
| Insertar, actualizar, borrar | Filtrar, proyectar, paginar, agregar |
| Devuelve el agregado o nada | Devuelve DTOs listos para el borde |
| Operaciones del agregado (`addPhoto`) | Consultas de pantalla/reporte (`searchPosts`) |
| Conoce el esquema de escritura | Conoce vistas, joins e índices |

- No es obligatorio cargar y guardar todo el agregado en cada cambio: `addPhoto(photo)` es válido
  si preserva las reglas del agregado.
- El repo no decide reglas: si una operación es inválida según el negocio, la rechaza el comando o el servicio.
- Los tipos del ORM se mapean explícitamente a modelos del dominio. No se filtran hacia afuera.

## 11. Flujo de una operación

Escritura:

```text
Controller ──► Command ──► Service (reglas)
                  │  └──► Adapter (efectos externos)
                  ├──► Repo ──► DB
                  └──► Event bus ──► Listeners (mismo u otros módulos)
```

Lectura:

```text
Controller ──► Query ──► ReadRepo ──► DTO
```

- El controller valida y mapea errores; no conoce reglas.
- El comando decide **qué** hacer y en qué orden; no sabe **cómo** se guarda.
- El evento se publica **después** de confirmar la escritura.

MCP (proxy):

```text
Agente ──Bearer──► MCP ──Bearer──► API ──► Command/Query ──► ...
```

- El MCP no ejecuta lógica: reenvía la credencial y traduce el resultado.
- La autorización (identidad, scopes, organización, ownership) se resuelve en el API.

### Autorización en el API

| Qué se valida | Dónde | Resultado si falla |
| --- | --- | --- |
| Token válido (identidad) | Middleware de `platform/security`, global | 401 |
| Scopes | El controller declara `requireScopes('posts:write')` por ruta; lo aplica `platform/security` | 403 |
| Organización | El repo filtra toda consulta por `actor.organizationId` | 404: un recurso ajeno no existe |
| Ownership con regla de negocio (solo el autor publica) | Comando o servicio | Error `forbidden` → 403 |

- `platform/security` arma el `Actor` (`userId`, `organizationId`, `scopes`) desde el token. Nunca
  sale del body, de la query ni de un header propio.
- Los casos de uso que dependen de quién actúa reciben el `actor`; los que no, no lo reciben.

## 12. Eventos y listeners

- El evento se define en el módulo que lo produce: `<agregado>.events.ts`.
  Un archivo por agregado, no un archivo por evento.
- El listener vive en el módulo que reacciona: `listeners/<reaccion>.listener.ts`.
- El bus común vive en `platform/events/`.
- Cada módulo que reacciona a eventos exporta `registerListeners(bus)` en su `index.ts`;
  `platform/configuration/composition.ts` conecta todos al arrancar.
- Un listener no debe asumir orden, ni ejecución sincrónica, ni entrega única.

| Tipo | Sufijo del símbolo | Alcance |
| --- | --- | --- |
| Local | `<Hecho>Event` | Dentro del proceso. Entrega en memoria, best-effort. |
| Integración | `<Hecho>IntegrationEvent` | Cruza procesos/servicios. Requiere contrato versionado. |

Ambos se definen en `<agregado>.events.ts`; se distinguen por el nombre del símbolo, no por el archivo.
Los eventos de integración llevan `eventId`, `occurredAt` y `version`, y se versionan igual que las APIs.

Para mensajería distribuida crítica: idempotencia por `eventId`, reintentos con backoff y
**transactional outbox** (tabla de salida escrita en la misma transacción). No se implementa hasta que exista el caso.

## 13. Consistencia y transacciones

- Un caso de uso = una transacción cuando toca más de una tabla.
- La transacción se abre en el comando mediante el helper de `platform/database` y se pasa a las funciones del repo.
- Concurrencia: la condición va en el `where` de la escritura, nunca en un `select` previo. Técnica por caso
  en [concurrency.md](concurrency.es.md).
- Reglas que la base puede garantizar (único, FK, check) **se garantizan en la base**, no en código.
- Ante fallo, se revierte y se devuelve un error de dominio; no se deja estado parcial.

### Migraciones

- Una migración por PR, nombre con timestamp y verbo: `20260115_add_photos_table`.
- Nunca se edita una migración ya aplicada. Se agrega otra.
- Compatibilidad hacia atrás: primero agregar, desplegar, migrar datos, y recién después quitar.
- Toda migración destructiva (drop/rename) requiere PR separado y plan de rollback.
- Un `down` real o la decisión explícita de que no hay rollback.
- Antes de pedir review, las migraciones se aplican desde cero y los tests de integración corren sobre esa base.

## 14. Límites entre módulos

```ts
// modules/posts/index.ts  → contrato público
export { createPost } from './commands/create-post.command';
export type { CreatePostDto } from './dtos/create-post.dto';
export { PostCreatedEvent, type PostCreatedPayload } from './post.events';
```

- Otro módulo importa **solo** desde `@modules/<modulo>` (su `index.ts`).
- Prohibido: `@modules/posts/post.repo`, `@modules/posts/commands/…`, rutas profundas entre módulos.
- Única excepción: `src/mcp.ts` importa `@modules/<modulo>/<modulo>.mcp.ts`, para que el proceso MCP
  no cargue comandos, repos ni DB.
- El contrato exporta lo mínimo: comandos/queries públicos, DTOs y eventos. Nunca modelos internos ni repos.
- Si un módulo necesita leer datos de otro, hay dos salidas válidas: consumir un evento o usar una query pública.
  No se importa el repo ajeno.

## 15. Qué no se implementa por defecto

Arquitectura hexagonal completa, puertos e interfaces por cada dependencia, contenedores de DI,
clases base para comandos/handlers, event sourcing, buses de comandos, capas `domain/application/infrastructure`,
microservicios por dominio, repositorios genéricos, `BaseRepository<T>`, `utils/` y `helpers/` genéricos,
MCP embebido con acceso directo a DB, service accounts y tools CRUD genéricas.

Son opciones válidas ante una necesidad concreta. Se adoptan con un ADR (ver `adr.md`) enlazado desde el `AGENTS.md`.
