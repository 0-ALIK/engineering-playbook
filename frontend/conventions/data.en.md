# Data and state in the frontend

How data is requested, where it lives and how it is updated. Applies to web and mobile.

## 1. Flow

```text
Component ◄── state ◄── Service ◄── Api ◄── HTTP
    │                        │
    └──── action ────────────┘
```

- `api/` speaks HTTP and returns **models**, never raw DTOs.
- `services/` stores the state and applies rules.
- `widgets/` execute actions; `components/` only display and emit.
- A page triggers the initial load of its route.
- The shape of responses, errors and pagination is set by `http-contract.md`.

## 2. State

One service per aggregate. State is explicit and minimal:

```ts
interface ProjectsState {
  items: Project[];
  selected: Project | null;
  page: number;
  limit: number;
  total: number;
  loaded: boolean;
  loading: boolean;
  error: AppError | null;
}
```

Rules:

- **One owner.** Only the aggregate's service writes its state.
- **Derived values are not stored.** `isEmpty`, `hasNextPage`, `selectedName` are computed.
- **State lives in the service, not in the component.** The component can have UI state
  (open, hover, text of an unconfirmed input).
- **Explicit reset.** On logout or tenant change, each service clears its state.
- **Selective persistence.** Only what must survive a restart is persisted (filters, drafts),
  and always in `platform/storage`.
- **No single global store.** Cross-cutting state (session, theme, permissions) goes in `platform/`; business
  state goes in the module.

## 3. Data loading

| Rule | Implementation |
| --- | --- |
| Default pagination | Lists and tables request `page`/`limit` (see `http-contract.md` §3). Infinite scroll only in selectors, autocompletes and cases where it improves UX |
| Lazy loading of catalogs | The selector widget triggers loading when it opens, not the page on mount |
| No redundant requests | The service exposes `loaded` and `inFlight`; if it already loaded or there is an in-flight promise for that resource, it reuses it |
| Local state as source of truth | The UI reads the service's state; it doesn't request again what it already has |
| Stale responses | On route or filter change, the old response is cancelled or discarded; the last request wins |
| Preserve state | Opening a modal, editing, sorting or filtering doesn't reload the screen |
| Load per route | Each page requests only what its route needs; tabs don't repeat the parent's aggregate |

Minimum contract of a loading service:

```ts
ensureLoaded(): Promise<void>   // does nothing if already loaded or in flight
reload(): Promise<void>         // forces it, only for justified refetch
```

Two widgets that call `ensureLoaded()` at the same time share the same request. The in-flight request
is identified by the resource id, not only by the aggregate: requesting project A must not
return project B's promise.

## 4. Mutations

After a successful mutation **no GET is made**. State is updated with the server response.

| Operation | Effect on state |
| --- | --- |
| `POST` | Insert the model returned by the API |
| `PUT` / `PATCH` | Replace the model by id with the response |
| `DELETE` | Remove the model by id |
| Conflict (409) | Replace the model by id with `error.current` |
| Other error | Do not touch the collection; set `error` |

Rules:

- **The server response is canonical.** IDs, timestamps, order and backend transformations are
  respected. Fields are not invented nor dates adjusted for convenience.
- **Preserve the active order and filter.** When inserting or replacing, the element stays in the position
  that corresponds to the current order. The whole collection is not reordered.
- **No optimistic update by default.** If used, it is reconciled with the response and reverted
  on error; it is documented in the module.
- **A conflict uses the server's state.** On a 409 the local copy is replaced with `error.current`
  (see `http-contract.md` §5) and the user is informed. The mutation is not retried on its own.
- **No double submit.** While a mutation is in flight, the control that triggers it is disabled and
  the widget ignores a second gesture (`if (saving) return`).
- **Automatic retry with a key.** If the client retries on its own (offline queue), it generates the
  `Idempotency-Key` once per intent and reuses it (see `http-contract.md` §7).

## 5. Allowed refetch

Only in these cases, and always from an explicit service action:

1. The data is not in the local state.
2. The user requests an update.
3. The API responds 409 without `current`: only that resource is reloaded.
4. The data is marked as invalid by a module rule (for example, its state changed on another
   screen and it was decided to invalidate it).

Every refetch is justified in the code with a named function (`reload`, `revalidate`) and is not hidden
inside an `effect`.

## 6. Errors

- `api/` translates the error body into an `AppError` with `code`, `message`, `status`, `details` and
  `current` (already mapped to a model with the resource's mapper). It never decides by `message`.
- The reaction per status is the table in `http-contract.md` §4.
- 401 is handled by `platform/security`; no widget handles it.
- 404 on the route's resource is shown as the page's "not found" state.

## 7. Pagination, filters and sorting

- If the API paginates, the UI paginates. If the dataset is local and small, it is filtered in memory.
- Pagination, filter and sort state live in the service.
- They are reflected in the URL only if they must be shareable (see [routing.en.md](routing.en.md)).
- Changing filter or sort doesn't reload if the data is local; if it comes from the server, the first
  page is requested with the new filter.
- When returning to a route, the applied page and filter are preserved.

## 8. Checklist

- [ ] The list has pagination; infinite scroll is justified.
- [ ] Catalogs load when the selector opens.
- [ ] `ensureLoaded` doesn't duplicate requests.
- [ ] No mutation triggers a subsequent GET.
- [ ] State is updated with the server response.
- [ ] Order and filter are preserved after inserting or deleting.
- [ ] There is no business state in components.
- [ ] Refetch, if it exists, is justified and named.
- [ ] When navigating away and back, what is already loaded is not reloaded.
