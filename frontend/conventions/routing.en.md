# Routes and navigation

The URL is the navigable state of the application. Applies to web and mobile.

## 1. Path vs query

| What it represents | Where | Example |
| --- | --- | --- |
| Page or resource | Path | `/projects/42/tasks` |
| Tab | Child path | `/projects/42/summary` |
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

## 3. Modals and overlays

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

## 4. Load per route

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

## 5. Declaration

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

## 6. What is not done

- Tabs managed with an in-memory index and without a subroute.
- Modal managed with a local `isOpen` and without a URL.
- Reloading the aggregate on each tab.
- Duplicating the default tab's content in the parent route.
- Putting a modal's state in the path.
- Routes with business logic inside the declaration.
- Navigating with loose strings: route constants or module helpers are used.

## 7. Checklist

- [ ] Each tab has its subroute and the active tab is inferred from the URL.
- [ ] The parent route loads the aggregate only once.
- [ ] Modals use `modal<Entity>` and close by removing the param.
- [ ] Back works: it closes the modal, changes the tab and returns to the previous page.
- [ ] Deep links open the correct resource.
- [ ] There is no refetch when switching tabs.
