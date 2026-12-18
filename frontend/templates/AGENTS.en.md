# AGENTS.md — {{PROJECT_NAME}} (frontend)

{{One line: what the application does and for which platforms (web, mobile or both).}}

This file is the source of truth for agents. If something is not here, it is inferred from
`modules/<module>/AGENTS.md` and the playbook conventions.

## Stack

- Framework: {{Angular 19 | React 19 | React Native}}
- Language: {{TypeScript 5.x}}
- State: {{signals | store per module}}
- HTTP: {{HttpClient | fetch}}
- Navigation: {{Angular Router | React Router | React Navigation}}
- Forms: {{typed forms | react-hook-form}}
- UI: {{own design system | Ionic | ...}}
- Tests: {{vitest | jest}}
- Playbook port: `docs/playbook/ports/{{port}}.md`

## Commands

```bash
{{npm install}}
{{npm run dev}}
{{npm test}}
{{npm run test:e2e}}
{{npm run lint}}
{{npm run build}}
```

Do not invent new commands without adding them here.

## Structure

```text
src/
├── modules/<module>/   # domain: ui/pages, ui/widgets, services, models, api
├── ui/components/      # global design system, no business
├── platform/           # http, config, security, storage, i18n, observability
└── main.ts
```

Current modules:

| Module | Routes | Owner |
| --- | --- | --- |
| `{{projects}}` | `{{/projects, /projects/:id/*}}` | {{...}} |

When creating a module, copy `docs/playbook/templates/module-AGENTS.md` to
`src/modules/<module>/AGENTS.md` and fill in its placeholders.

## Hard rules

1. A change touches **one module**. If it needs two, it is split.
2. Between modules **only** `@modules/<module>` is imported (its `index.ts`).
3. A **page** composes widgets and triggers the GET for its route. No business rules.
4. A **widget** executes business and mutations. It is not a route destination and does not compose other widgets.
5. A **component** does not know business services: it receives data and emits events.
6. Only `api/` does HTTP. Neither pages nor widgets nor components.
7. Business state lives in `services/`, not in components.
8. One component = one file, with inline template and styles.
9. There is no `shared/`, `common/`, `utils/` or `helpers/`.
10. After a mutation **no GET is made**: local state is updated with the response.

## Where the code goes

| I need… | It goes in |
| --- | --- |
| A screen with a route | `modules/<m>/ui/pages/<name>.page.ts` |
| A tabs layout | `modules/<m>/ui/pages/<resource>.page.ts` |
| A table, header, modal with business | `modules/<m>/ui/widgets/<name>.widget.ts` |
| A reusable button, input, badge | `src/ui/components/<name>.component.ts` |
| Call the API | `modules/<m>/api/<aggregate>.api.ts` |
| State and rules of an aggregate | `modules/<m>/services/<aggregate>.service.ts` |
| External integration (maps, camera, push) | `modules/<m>/adapters/<system>.adapter.ts` |
| Domain types | `modules/<m>/models/<aggregate>.model.ts` |
| Raw API shape (if different) | `modules/<m>/api/<aggregate>.dto.ts` |
| Declare the module's routes | `modules/<m>/<module>.routes.ts` |
| HTTP client, session, storage | `platform/<area>/` |

If it does not fit any row, **ask before creating a new folder**.

## Context map

Do not read the whole playbook. For each task, open only what is indicated:

| Task | Read |
| --- | --- |
| Create a module | `docs/playbook/conventions/architecture.md` §2–3 |
| New page | `docs/playbook/conventions/architecture.md` §3 |
| New route or tab | `docs/playbook/conventions/routing.md` §2 |
| View variation | `docs/playbook/conventions/routing.md` §3 |
| Modal or overlay | `docs/playbook/conventions/routing.md` §4 |
| Loading data | `docs/playbook/conventions/data.md` §3 |
| Mutation | `docs/playbook/conventions/data.md` §4–5 |
| Errors, 409 or response shape | `docs/playbook/conventions/http-contract.md` |
| Shared component | `docs/playbook/conventions/architecture.md` §3, §7 |
| Tests | `docs/playbook/conventions/testing.md` |
| Doubts about shape | `docs/playbook/examples/module-projects.md` |
| Framework rules | `docs/playbook/ports/{{port}}.md` |
| Decision outside the default | `docs/playbook/conventions/adr.md` |
| Before a PR | `docs/playbook/conventions/delivery.md` §7 |
| {{Topic moved out of this file}} | `docs/agents/{{topic}}.md` |

Maximum 200 lines. Whatever exceeds it moves to `docs/agents/<topic>.md` with a row in this table.

Rule: from the playbook, open only what this table points to. If the task is not in the table
or the context is not enough, ask instead of reading everything. If the stack has no port, delete the
"Framework rules" row.

## Data and state

- Paginated lists and tables. Infinite scroll only in selectors and autocompletes.
- Catalogs and selectors load when opened.
- `ensureLoaded()` avoids duplicate requests and reloads when returning to a route.
- Local state is the source of truth for the UI.
- `POST` inserts, `PUT`/`PATCH` replace, `DELETE` deletes; always with the server response.
- No automatic refetch. Only justified `reload()`.
- Opening a modal, sorting or filtering does not reload.

Detail: `docs/playbook/conventions/data.md`.
If the project does not vendor the playbook, remove this line and the context map.

## Routes

- Tabs = real subroutes. The parent route loads the aggregate once.
- View variation = query param `?view=<view>`; an unknown value is normalized to the default.
- Modal = query param `?modal<Entity>=<id>`. Opening and closing is reflected in the URL.
- Back closes the modal and changes tab.
- Deep links must open the same state.

Detail: `docs/playbook/conventions/routing.md`.
If the project does not vendor the playbook, remove this line.

## How to work

1. Get oriented with the routine in `docs/playbook/conventions/agents-first.md` §6.
2. Make the minimal change, with its tests. Do not refactor along the way.
3. Run tests and lint. Report what changed, what did not and what is pending.

If the change touches more than one module, `platform/` or the routes contract:
**explain the plan before writing code**.

## Forbidden

- HTTP or business rules in components.
- Duplicating the service state in a component.
- Tabs or modals with local state instead of the URL.
- Reloading data that is already in local state.
- Separating `.html` and `.scss` per component.
- A single global state for the whole app.
- `any`, `console.log`, `TODO` without an owner.

## Closing checklist

The definition of done is in `docs/playbook/conventions/delivery.md` §7. In addition, in this stack:

- [ ] Page, widget or component in the right folder; no HTTP outside `api/`.
- [ ] Mutation with local update, no subsequent GET.
- [ ] Route, tab, view and modal reflected in the URL.
