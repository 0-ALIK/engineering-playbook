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

## 2. State

One service per aggregate. State is explicit and minimal:

```ts
interface ProjectsState {
  items: Project[];
  selected: Project | null;
  page: number;
  pageSize: number;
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
| Default pagination | Lists and tables request `page`/`pageSize`. Infinite scroll only in selectors, autocompletes and cases where it improves UX |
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
| Error | Do not touch the collection; set `error` |

Rules:

- **The server response is canonical.** IDs, timestamps, order and backend transformations are
  respected. Fields are not invented nor dates adjusted for convenience.
- **Preserve the active order and filter.** When inserting or replacing, the element stays in the position
  that corresponds to the current order. The whole collection is not reordered.
- **No optimistic update by default.** If used, it is reconciled with the response and reverted
  on error; it is documented in the module.
- **Business errors don't revert the UI.** If the API returns 409, the model is updated with the server's
  state and the user is informed.

## 5. Allowed refetch

Only in these cases, and always from an explicit service action:

1. The data is not in the local state.
2. The user requests an update.
3. The API responds 409 and the local state became inconsistent.
4. The data is marked as invalid by a module rule (for example, its state changed on another
   screen and it was decided to invalidate it).

Every refetch is justified in the code with a named function (`reload`, `revalidate`) and is not hidden
inside an `effect`.

## 6. Errors

- `api/` translates the HTTP error to an `AppError` with `code`, `message` and `status`.
- 401 → `platform/security` closes the session and redirects.
- 403 → the widget shows "no permission"; it is not retried.
- 404 on a route resource → the page's "not found" state.
- 409 → reconcile with the response or ask the user to reload.
- 5xx → error state; no automatic retries.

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
