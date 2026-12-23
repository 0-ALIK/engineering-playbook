# HTTP contract

What backend and frontend agree on about the API. The backend implements it and the frontend assumes it.
Changing this contract follows [delivery.md §4](delivery.en.md#4-contracts-and-apis).

## 1. Format

| Topic | Rule | Example |
| --- | --- | --- |
| Body | JSON with `camelCase` fields | `{ "authorId": "u_1" }` |
| Dates | ISO 8601 in UTC, as a string | `"2026-01-15T10:30:00Z"` |
| IDs | `string` (UUID/ULID). Never auto-increment | `"01HX3…"` |
| Enums | Closed strings, never numbers | `"status": "draft"` |
| No value | The field is present with `null`; it is not omitted | `"dueDate": null` |
| Empty lists | `[]`, never `null` or 404 | `"items": []` |

## 2. Mandatory output DTOs

Every response is a **declared output DTO**, built with an explicit field-by-field mapper.

```ts
export function toPostResponse(post: Post): PostResponseDto {
  return { id: post.id, title: post.title, status: post.status, createdAt: post.createdAt.toISOString() };
}
```

- Forbidden: responding with database rows, ORM entities, domain models or a spread
  (`{ ...row }`). A new column does not appear in the API without changing the DTO.
- A read-repo may return the DTO directly if the projection lists every column; never `select *`.
- Never exposed: hashes, tokens, secrets, keys of other systems, or internal audit or soft-delete
  fields.
- Every mapper has a test that pins the response keys. If a new key appears, the test fails.

## 3. Pagination

Request: `GET /api/projects?page=1&limit=20`.

```json
{ "items": [], "page": 1, "limit": 20, "total": 134 }
```

- `page` starts at 1. `limit` defaults to 20, maximum 100; an out-of-range value is 422.
- Every collection that can grow is paginated. Only bounded catalogs declared in the module
  `AGENTS.md` go without pagination.
- Sorting: `sort=<field>` ascending, `sort=-<field>` descending. Filters use the field name:
  `?status=open&sort=-dueDate`.

## 4. Errors

```json
{
  "error": {
    "code": "POST_NOT_FOUND",
    "message": "Post p_1 does not exist",
    "requestId": "req_7f3a"
  }
}
```

- `code` is stable, in `SCREAMING_SNAKE_CASE`, and documented in the module `AGENTS.md`. The
  client decides by `code` and status, never by `message`.
- 422 adds `details`: `[{ "field": "title", "code": "TOO_LONG" }]`.
- Stack traces, SQL, internal paths and authorization details are never returned.

| Status | When | What the frontend does |
| --- | --- | --- |
| 400 | Malformed request (invalid JSON) | Generic error |
| 401 | No authentication, invalid or expired token | Ends the session and redirects |
| 403 | Authenticated without the scope or permission | Shows "no permission"; does not retry |
| 404 | Does not exist or belongs to another organization | "Not found" state |
| 409 | Version or state conflict | Replaces its copy with `current` (see §5) |
| 422 | Invalid input | Per-field errors with `details` |
| 429 | Request limit | Informs; does not retry in a loop |
| 5xx | Unexpected error | Error state; no automatic retry |

## 5. Conflicts (409)

A 409 means the client's copy is stale: another user changed the resource or its state no longer
allows the operation.

- Every write on a resource with a `version` sends the `version` the client has. If missing, 422.
  Which resources carry `version` is declared in the backend module's `AGENTS.md`.
- If the use case already loaded the resource, the 409 includes it in `error.current` with the
  resource's same output DTO.
- If the resource no longer exists, the response is 404, not 409.
- The client replaces its copy with `current` and informs the user. If `current` is missing, it
  reloads only that resource.

## 6. Mutations

| Method | Success | Body |
| --- | --- | --- |
| `POST` | 201 | DTO of the created resource |
| `PUT` / `PATCH` | 200 | DTO of the updated resource |
| `DELETE` | 204 | No body |

The response body is the source of truth: the client does not issue a GET afterwards.

## 7. Headers

- `Authorization: Bearer <token>` on every authenticated request.
- Every response includes `X-Request-Id`; the error repeats it in `requestId`.
- `Idempotency-Key: <uuid>` on writes with an external effect or that the client retries on its own. The
  client generates the key once per intent and reuses it on every retry.

| Repeated key | Response |
| --- | --- |
| Same body | The original response, without executing again |
| Different body | 422 `IDEMPOTENCY_KEY_REUSED` |
| First execution in progress | 409 `IDEMPOTENCY_KEY_IN_PROGRESS`, without `current`; the client retries later with the same key |
