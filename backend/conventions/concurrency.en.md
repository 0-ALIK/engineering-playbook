# Concurrency

How to avoid race conditions when two requests write at the same time. Transactions are covered in
[architecture.md §13](architecture.en.md#13-consistency-and-transactions).

## 1. When there is a race

There is a race when a use case **checks and then writes**: it reads, decides in code and writes
without the write repeating the condition. Between the read and the write, another request changes the data.

```ts
// Wrong: two simultaneous requests publish twice and emit two events
const post = await repo.findById(id, organizationId);
if (post.status !== 'draft') throw new PostAlreadyPublishedError(id);
await db.query('update posts set status = $2 where id = $1', [id, 'published']);
```

The check in code is useful to return a clear error. The guarantee comes from the database.

## 2. Technique per case

| Case | Technique | Conflict signal |
| --- | --- | --- |
| State transition | `update … where id and organization_id and status = '<origin>' returning …` | 0 rows |
| Concurrent edit of a resource with `version` | `set version = version + 1 … where version = $n returning …` | 0 rows |
| Uniqueness | `unique` constraint in the migration; the repo translates the violation into a `conflict` error | Violation `23505` |
| Invariant across rows (max N photos, balance) | `select … for update` on the parent row inside the transaction | — |
| Counters | `set total = total + $n`, atomic in the database | — |
| Single task across instances | `pg_try_advisory_lock`; not implemented until the case exists | Lock not acquired |

```sql
-- State transition
update posts set status = 'published'
 where id = $1 and organization_id = $2 and status = 'draft'
returning id, status;

-- Concurrent edit
update projects set name = $3, version = version + 1
 where id = $1 and organization_id = $2 and version = $4
returning id, name, version;
```

- The condition goes in the `where` of the same statement that writes, never in a previous `select`.
- The use case maps the row returned by `returning`, not the copy it read before.
- `unique`, `check` and FKs are declared in the migration; code does not replicate them with queries.

## 3. `version`

- Only resources that more than one user can edit at the same time carry `version`. They are listed
  in the "Concurrency" section of the module's `AGENTS.md`.
- Column `version integer not null default 1`; every write does `version = version + 1`.
- The output DTO includes `version` and the write DTO requires it. If missing, 422.
- State transitions do not use `version`: the condition is the origin state.

## 4. Resolving 0 rows

0 rows does not tell the cause. The use case re-reads with the organization filter:

| Re-read | Response |
| --- | --- |
| Does not exist | The module's `not_found` error (404) |
| Exists | The module's `conflict` error (409) with `current`: the output DTO of the re-read row |

The edge includes `current` in `error.current` (see `http-contract.md` §5). The conflict is not retried
on the server: the client decides.

## 5. Idempotency

`Idempotency-Key` is mandatory only on:

- Operations with an external effect: payments, emails, third-party calls that charge or notify.
- Endpoints a client retries on its own: write MCP tools, mobile offline queue.

| Situation | Response |
| --- | --- |
| New key | Executes and stores the response |
| Repeated key, same body | Returns the stored response without executing |
| Repeated key, different body | 422 `IDEMPOTENCY_KEY_REUSED` |
| Repeated key, first execution in progress | 409 `IDEMPOTENCY_KEY_IN_PROGRESS` |

- Technical table `idempotency_keys` in `platform/database`: `key`, `actor`, body hash, response and
  expiration (24 h). The key is recorded in the same transaction as the write.
- Listeners are idempotent by `eventId` (see [architecture.md §12](architecture.en.md#12-events-and-listeners)).

## 6. Forbidden

- `select` to check uniqueness before an `insert`.
- Reading, modifying in code and writing the whole value (read-modify-write) without `version` or a lock.
- In-memory mutexes or locks to protect database data: they do not work with more than one instance.
- Automatically retrying a write that returned a conflict.
- `select … for update` outside a transaction or on another module's tables.

## 7. Tests

- Every conditional write has an integration test: with a stale origin state or `version` it returns
  a conflict and does not change the row.
- Every `unique` constraint has a test that verifies the translation to `conflict`.
- Every transition that publishes an event has a test with two parallel calls: exactly one
  succeeds and a single event is published.

```ts
it('publishes only once with two simultaneous requests', async () => {
  const post = await givenDraftWithPhoto();
  const results = await Promise.allSettled([publishPost(post.id, author), publishPost(post.id, author)]);
  expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
  expect(bus.published(PostPublishedEvent)).toHaveLength(1);
});
```

## 8. Checklist

- [ ] No write depends on a previous `select` without a condition in the `where`.
- [ ] Resources with `version` are listed in the module's `AGENTS.md`.
- [ ] 0 rows is resolved with a re-read: 404 or 409 with `current`.
- [ ] `unique` violations translated into a module `conflict` error.
- [ ] `Idempotency-Key` on operations with an external effect or clients that retry.
- [ ] Conflict tests and, if there is an event, parallel-call tests.
