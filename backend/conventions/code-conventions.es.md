# Convenciones de código

Referencia TypeScript. Si el proyecto usa otro lenguaje, se mantiene la estructura y cambia la sintaxis.

## 1. Estilo base

- Sufijos obligatorios: ver `architecture.md` §4.1. En Go, un package por módulo: todos los archivos en `internal/<modulo>` y el rol por sufijo; ver `ports/go.md` §3.
- Archivos en `kebab-case` con sufijo de rol: `create-post.command.ts`.
- Un archivo por responsabilidad, con un símbolo principal. Excepción: `<agregado>.events.ts` y
  `<agregado>.errors.ts` agrupan por agregado.
- `kebab-case` para archivos y carpetas; `PascalCase` para tipos; `camelCase` para funciones y variables.
- `const` por defecto. `let` solo cuando se reasigna. Nada de `var`.
- Funciones pequeñas, retorno temprano, sin `else` después de un `return`.
- Sin estado global mutable. La configuración se inyecta o se lee de `platform/configuration`.
- Sin `any`. Si es inevitable, `unknown` + validación en el borde.
- Formateo y lint automáticos: no se discuten en review.

## 2. Imports

Orden, separados por grupo:

```ts
// 1. externos
import { z } from 'zod';

// 2. plataforma
import { db } from '../../platform/database/client';

// 3. mismo módulo, relativos
import type { Post } from '../post.models';
import { insertPost } from '../post.repo';
```

- Dentro del módulo: rutas relativas.
- Entre módulos: solo `../../<modulo>` (el `index.ts`). Nunca rutas profundas.
- `import type` para tipos. Evita ciclos en runtime.
- Sin barrels internos (`commands/index.ts`). Un barrel más es una indirección más que un agente debe abrir.
- Ciclos de imports: prohibidos. Si aparecen, la responsabilidad está mal ubicada.

## 3. Modelos y tipos

- `interface` para formas de objetos del dominio; `type` para uniones, alias y utilidades.
- Sin `enum` de TypeScript: usar uniones de strings (`'draft' | 'published'`), se serializan y se grepean mejor.
- Los modelos no importan nada del proyecto: solo tipos primitivos y otros modelos del mismo archivo/módulo.
- Fechas: `Date` en el dominio, ISO 8601 en el borde.
- IDs: `string` (UUID/ULID). No autoincrementales en la API pública.
- Opcionales explícitos: `campo?: string` no es lo mismo que `campo: string | null`. Elegir y ser consistente
  (recomendado: `null` para "ausente en base", `?` para "no enviado por el cliente").

## 4. DTOs y validación

El DTO es el contrato del borde. La validación ocurre **al entrar**, nunca a mitad del caso de uso.

```ts
// dtos/create-post.dto.ts
import { z } from 'zod';

export const createPostSchema = z.object({
  title: z.string().min(1).max(200),
  authorId: z.string().uuid(),
});

export type CreatePostDto = z.infer<typeof createPostSchema>;
```

- Nombres: `CreatePostDto`, `UpdatePostDto`, `PostResponseDto`, `SearchPostsDto`.
- Un DTO por operación y por dirección. No se reutiliza el DTO de escritura como respuesta.
- El schema y el tipo viven en el mismo archivo.
- Si el proyecto usa un validador de clases (NestJS + `class-validator`), el DTO es la clase
  decorada y el port define el pipe y la configuración global (ver `ports/nestjs.md`).
- El controller valida con el schema y pasa el tipo ya validado al comando/query.
- Nunca se pasa el `req`/`res` hacia adentro.
- La respuesta se arma con un mapper explícito (`toPostResponse`), no devolviendo la fila de la base.

## 5. Comandos y queries

```ts
// commands/add-photo.command.ts
export async function addPhoto(input: AddPhotoDto): Promise<PostPhotoResponseDto> {
  const post = await findPostOrFail(input.postId);
  const photo = buildPhoto(post, input);        // regla en services/
  await repo.addPhoto(photo);                  // persistencia
  await publish(PostPhotoAddedEvent, { postId: post.id, photoId: photo.id });
  return toPostPhotoResponse(photo);
}
```

- Reciben y devuelven DTOs (o un escalar cuando el caso de uso tiene un único identificador), nunca entidades HTTP.
- Validan la **existencia** y el **estado** de lo que necesitan (404/409), no el formato (eso ya se validó).
- Un comando puede devolver `void`, un DTO o un resultado tipado. No devuelve el agregado completo.
- Nombres en imperativo: `createPost`, `addPhoto`, `confirmOrder`, `cancelInvoice`.

## 6. Errores

- Un error de dominio tiene `code` estable (string) y `message` legible.
- Viven en `platform/errors/app-error.ts` (base) y `<agregado>.errors.ts` (propios del módulo).

```ts
// posts/post.errors.ts
export class PostNotFoundError extends AppError {
  readonly code = 'POST_NOT_FOUND';
  constructor(id: string) {
    super(`Post ${id} no existe`, { status: 404 });
  }
}
```

- El dominio lanza; el borde traduce. El mapeo `code → HTTP` vive en `platform/errors` o en el controller.
- No se usan códigos HTTP en el dominio; no se usa `throw new Error('algo salió mal')`.
- Errores esperables: no se loguean como error, se devuelven. Errores inesperados: se loguean con contexto y se devuelve 500 genérico.
- Sin `try/catch` que trague la excepción. Si se captura, se hace algo con ella.

## 7. Nulos y errores de negocio vs. ausencia

- `null`/`undefined` = el dato no existe.
- `throw` = la operación no puede completarse.
- Un listado vacío es `[]`, no un error.
- Un recurso pedido que no existe es 404, no `null` devuelto al usuario.

## 8. Configuración

- `platform/configuration/config.ts` lee el entorno **una vez**, valida y exporta un objeto tipado.
- Prohibido `process.env.X` fuera de ese archivo.
- Sin valores por defecto silenciosos para secretos: si falta, falla al arrancar.
- Config por ambiente en `.env.example` (nombres) y `.env` local (ignorado por git).

## 9. Logging y observabilidad

- Logger único en `platform/observability/logger.ts`. Prohibido `console.log`.
- Log estructurado (objeto, no string concatenado) con `level`, `message` y contexto relevante.
- Nunca loguear secretos, tokens, contraseñas ni datos personales completos.
- Cada request tiene un `requestId` que se propaga a logs y errores.
- Métricas y trazas: solo si el proyecto ya las tiene. No se agrega OpenTelemetry a un CRUD.

## 10. Persistencia

- SQL/ORM solo en `*.repo.ts`, `*.read-repo.ts` y migraciones de `platform/database`.
- Sin consultas armadas con concatenación de strings.
- Toda consulta que filtre por datos del usuario usa parámetros.
- Índices y constraints se declaran en migraciones, no en el código de arranque.
- El repo devuelve modelos o DTOs del proyecto. Nunca filas crudas del driver.

## 11. Dependencias de terceros

| Se permite usar directo en… | Librería |
| --- | --- |
| `platform/*` | driver de DB, logger, config, validador base, servidor HTTP |
| `platform/mcp/*` | SDK de MCP y transportes |
| `adapters/*` | SDKs externos, APIs, storage, mail, pagos, colas |
| `dtos/*` | validador de schema |
| Controller | framework HTTP y middleware |

En cualquier otro lugar: no se importa la librería, se importa el adaptador/función del proyecto.

Reglas al agregar una dependencia:

1. Justificar en el PR qué reemplaza y qué alternativa nativa existía.
2. Envolverla si expone más de lo que el proyecto necesita.
3. Mapear sus errores a errores propios.
4. Fijar la versión exacta o rango cerrado.
5. Documentar en el `AGENTS.md` del módulo si su uso tiene particularidades.

## 12. Comentarios

- Solo el **por qué**: decisión no obvia, workaround con link al issue, invariante que no se ve en el tipo.
- Nada de comentarios que repiten el código.
- `TODO` requiere dueño y contexto: `// TODO(flavio): ...`. Sin dueño, se borra.
- Código muerto: se borra. Git lo guarda.

## 13. Tests

Ver [testing.md](testing.es.md). Resumen: `*.test.ts` junto al archivo, `tests/` para integración y e2e.
