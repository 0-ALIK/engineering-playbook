# Contrato HTTP

Lo que backend y frontend acuerdan sobre la API. El backend lo implementa y el frontend lo asume.
Cambiar este contrato sigue [delivery.md §4](delivery.es.md#4-contratos-y-apis).

## 1. Formato

| Tema | Regla | Ejemplo |
| --- | --- | --- |
| Cuerpo | JSON con campos en `camelCase` | `{ "authorId": "u_1" }` |
| Fechas | ISO 8601 en UTC, como string | `"2026-01-15T10:30:00Z"` |
| IDs | `string` (UUID/ULID). Nunca autoincrementales | `"01HX3…"` |
| Enums | Strings cerrados, nunca números | `"status": "draft"` |
| Sin valor | El campo está presente con `null`; no se omite | `"dueDate": null` |
| Listas vacías | `[]`, nunca `null` ni 404 | `"items": []` |

## 2. DTOs de salida obligatorios

Toda respuesta es un **DTO de salida declarado**, armado con un mapper explícito campo por campo.

```ts
export function toPostResponse(post: Post): PostResponseDto {
  return { id: post.id, title: post.title, status: post.status, createdAt: post.createdAt.toISOString() };
}
```

- Prohibido responder filas de la base, entidades del ORM, modelos de dominio o un spread
  (`{ ...row }`). Una columna nueva no aparece en la API sin cambiar el DTO.
- Un read-repo puede devolver el DTO directo si la proyección lista cada columna; nunca `select *`.
- Nunca salen: hashes, tokens, secretos, claves de otros sistemas ni campos internos de auditoría o
  borrado lógico.
- Cada mapper tiene un test que fija las claves de la respuesta. Si aparece una clave nueva, el test falla.

## 3. Paginación

Request: `GET /api/projects?page=1&limit=20`.

```json
{ "items": [], "page": 1, "limit": 20, "total": 134 }
```

- `page` empieza en 1. `limit` por defecto 20, máximo 100; un valor fuera de rango es 422.
- Toda colección que puede crecer pagina. Sin paginación solo catálogos acotados y declarados en el
  `AGENTS.md` del módulo.
- Orden: `sort=<campo>` ascendente, `sort=-<campo>` descendente. Filtros con el nombre del campo:
  `?status=open&sort=-dueDate`.

## 4. Errores

```json
{
  "error": {
    "code": "POST_NOT_FOUND",
    "message": "Post p_1 no existe",
    "requestId": "req_7f3a"
  }
}
```

- `code` es estable, en `SCREAMING_SNAKE_CASE`, y se documenta en el `AGENTS.md` del módulo. El
  cliente decide por `code` y status, nunca por `message`.
- 422 agrega `details`: `[{ "field": "title", "code": "TOO_LONG" }]`.
- Nunca se devuelven stack traces, SQL, rutas internas ni detalles de autorización.

| Status | Cuándo | Qué hace el frontend |
| --- | --- | --- |
| 400 | Request malformado (JSON inválido) | Error genérico |
| 401 | Sin autenticación, token inválido o expirado | Cierra sesión y redirige |
| 403 | Autenticado sin el scope o permiso | Muestra "sin permiso"; no reintenta |
| 404 | No existe o pertenece a otra organización | Estado "no encontrado" |
| 409 | Conflicto de versión o de estado | Reemplaza su copia con `current` (ver §5) |
| 422 | Input inválido | Errores por campo con `details` |
| 429 | Límite de requests | Informa; no reintenta en bucle |
| 5xx | Error inesperado | Estado de error; sin reintento automático |

## 5. Conflictos (409)

El 409 indica que la copia del cliente quedó desactualizada: otro usuario cambió el recurso o el
estado ya no admite la operación.

- Toda escritura sobre un recurso con `version` envía la `version` que el cliente tiene. Si falta, 422.
  Qué recursos llevan `version` lo declara el `AGENTS.md` del módulo del backend.
- Si el caso de uso ya cargó el recurso, el 409 lo incluye en `error.current` con el mismo DTO de
  salida del recurso.
- Si el recurso ya no existe, la respuesta es 404, no 409.
- El cliente reemplaza su copia con `current` e informa al usuario. Si `current` no viene, recarga
  solo ese recurso.

## 6. Mutaciones

| Método | Éxito | Cuerpo |
| --- | --- | --- |
| `POST` | 201 | DTO del recurso creado |
| `PUT` / `PATCH` | 200 | DTO del recurso actualizado |
| `DELETE` | 204 | Sin cuerpo |

El cuerpo de la respuesta es la fuente de verdad: el cliente no hace un GET después.

## 7. Encabezados

- `Authorization: Bearer <token>` en toda request autenticada.
- Cada respuesta incluye `X-Request-Id`; el error lo repite en `requestId`.
- `Idempotency-Key: <uuid>` en escrituras con efecto externo o que el cliente reintenta solo. El cliente
  genera la key una vez por intención y la reutiliza en cada reintento.

| Key repetida | Respuesta |
| --- | --- |
| Mismo body | La respuesta original, sin ejecutar de nuevo |
| Otro body | 422 `IDEMPOTENCY_KEY_REUSED` |
| Primera ejecución en curso | 409 `IDEMPOTENCY_KEY_IN_PROGRESS`, sin `current`; el cliente reintenta luego con la misma key |
