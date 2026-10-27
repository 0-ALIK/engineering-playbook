# Routes and navigation

The URL is the navigable state of the application. Applies to web and mobile.

## 1. Path vs query

| What it represents | Where | Example |
| --- | --- | --- |
| Page or resource | Path | `/projects/42/tasks` |
| Tab | Child path | `/projects/42/summary` |
| View variation of a page | Query param | `/users?view=cards` |
| Identity | Path param | `/projects/:id` |
| Modal or overlay | Query param | `/projects/42/tasks?modalTask=7` |
| Shareable filter or sort | Query param | `/projects/42/tasks?status=open&sort=dueDate` |

Rule: **if the user must be able to share or return to that state, it goes in the URL**. If it is ephemeral and adds
no value (scroll, hover), it doesn't.

## 2. Tabs as subroutes

A screen with tabs declares one subroute per tab. The tab is not local state.

```text
/projects/:id              → ProjectPage (layout)
/projects/:id/summary      → ProjectSummaryPage
/projects/:id/tasks        → ProjectTasksPage
/projects/:id/calendar     → ProjectCalendarPage
```

Rules:

- The parent route (`/projects/:id`) loads the aggregate **once** and stores it in the service.
- Each tab is a child route that renders its own page.
- Switching tabs **doesn't** request the aggregate again.
- Each tab can request its own collection the first time it is visited; on return, it is not reloaded.
- If there is a main tab, the parent route redirects to it (`/summary`). The tab's content is not duplicated
  in the parent route.
- The URL always indicates the active tab. The back button changes tabs.

## 3. View variations

A page can have presentation variations that are **not** subpages: same collection, same
permissions and same route; only how it is displayed changes. Example: a user list with a table
view, a cards view or a profile-photos-only view.

```text
/users?view=table           → UsersPage, table
/users?view=cards           → UsersPage, cards
/users?view=profile-photos  → UsersPage, profile photos only
```

Rules:

- The variation goes in the `view` query param; the path doesn't change.
- The value is a `kebab-case` slug (`table`, `cards`, `profile-photos`).
- The default view **doesn't** carry `view`: `/users` and `/users?view=<default>` are not two
  different states.
- The active view is derived from the URL. There is no local `selectedView` in parallel.
- Switching views uses `replace`: the back button leaves the page, it doesn't walk through the
  variations.
- A link with `view` opens that variation directly: it is shareable and works as a deep link.
- The variation combines with filters and sort: `/users?view=cards&status=active&sort=name`.
- When entering a detail and returning, the URL with its `view` is preserved.
- An unknown `view` falls back to the default view and normalizes the URL.
- Mobile: the variation is only declared if the design includes it.

Criteria to decide between a view variation and a subpage:

| What changes | It is | Goes in |
| --- | --- | --- |
| How the same collection is presented | View variation | `?view=` |
| Which data or sections are shown | Tab / subpage | Child path |
| Which resource is opened | Page or modal | Path or `modal<Entity>` |

If the variation changes the resource, the data requested or the permissions, it isn't a view
variation: it's another page.

## 4. Modals and overlays

A modal that opens a resource is identified in the URL with a query param with the `modal` prefix:

```text
/projects/42/tasks?modalTask=7
/projects/42/tasks?modalTask=7&modalUser=3   # only if the design supports two layers
```

Rules:

- Format: `modal<Entity>=<id>`, camelCase (`modalTask`, `modalUser`, `modalInvoice`).
- The open/closed state **is derived from the URL**. There is no local `isOpen` in parallel.
- Opening adds the param; closing removes it. No full navigation or page reload.
- The back button closes the modal.
- The link is shareable and opens the same view with the modal open.
- The modal loads the resource by id if it is not in the local state; if it is, it uses it.
- A modal doesn't change the parent route: the active tab is kept.
- Mobile: it can be presented as a sheet or full screen; the URL doesn't change.

## 5. Load per route

| Route | Requests |
| --- | --- |
| `/projects` | Paginated list of projects |
| `/projects/:id` | Project aggregate (once) |
| `/projects/:id/summary` | Nothing extra: uses the already loaded aggregate |
| `/projects/:id/tasks` | Task collection, the first time |
| `/projects/:id/tasks?modalTask=7` | Task 7, if it is not in the local state |

- The page calls the service's `ensureLoaded()`; the service deduplicates.
- Returning to an already visited route doesn't reload.
- When leaving a route, in-flight requests that no longer apply are cancelled.
- A nonexistent id shows the "not found" state, not a generic error.

## 6. Declaration

Each module declares its routes in `<module>.routes.ts` and exposes them through its `index.ts`:

```ts
export const projectsRoutes: Route[] = [
  { path: 'projects', page: ProjectsPage },
  {
    path: 'projects/:id',
    page: ProjectPage,
    children: [
      { path: '', redirectTo: 'summary' },
      { path: 'summary', page: ProjectSummaryPage },
      { path: 'tasks', page: ProjectTasksPage },
      { path: 'calendar', page: ProjectCalendarPage },
    ],
  },
];
```

- Path names in `kebab-case` and plural for collections.
- Lazy loading per module: module routes load on entry, not at app startup.
- Session and permission guards in `platform/security`, not in each page.

## 7. What is not done

- Tabs managed with an in-memory index and without a subroute.
- Modal managed with a local `isOpen` and without a URL.
- View variations in local state or in the path.
- Creating a subroute for each presentation variation.
- Duplicating the default view in a URL with `view`.
- Reloading the aggregate on each tab.
- Duplicating the default tab's content in the parent route.
- Putting a modal's state in the path.
- Routes with business logic inside the declaration.
- Navigating with loose strings: route constants or module helpers are used.

## 8. Checklist

- [ ] Each tab has its subroute and the active tab is inferred from the URL.
- [ ] View variations use `view` and are derived from the URL.
- [ ] The default view doesn't carry `view`.
- [ ] The parent route loads the aggregate only once.
- [ ] Modals use `modal<Entity>` and close by removing the param.
- [ ] Back works: it closes the modal, changes the tab and returns to the previous page.
- [ ] Deep links open the correct resource.
- [ ] There is no refetch when switching tabs.
