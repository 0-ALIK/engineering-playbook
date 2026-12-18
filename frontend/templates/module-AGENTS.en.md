# AGENTS.md — Module {{module}} (frontend)

{{One sentence: which part of the UI this module covers and what it does NOT cover.}}

## Before touching

1. Read the root `AGENTS.md` (context map).
2. Read this file.
3. Open only the page, widget or service closest to the change and its test.

There is no need to read the whole playbook or the rest of the module.

Maximum 150 lines. If it grows, the detail goes to `docs/agents/{{module}}-<topic>.md` with a row in the
context map of the root `AGENTS.md`.

## Main aggregate

- Model: `{{Project}}` (`models/{{project}}.model.ts`)
- Service that owns the state: `services/{{project}}.service.ts`
- Identity in URL: `{{/projects/:id}}`

## Routes

| Route | Page | Load |
| --- | --- | --- |
| `{{/projects}}` | `{{ProjectsPage}}` | Paginated list |
| `{{/projects/:id}}` | `{{ProjectPage}}` (layout) | Aggregate, only once |
| `{{/projects/:id/summary}}` | `{{ProjectSummaryPage}}` | Nothing extra |
| `{{/projects/:id/tasks}}` | `{{ProjectTasksPage}}` | Tasks, first visit |
| `{{/projects/:id/tasks?modalTask=:taskId}}` | `{{TaskDetailModalWidget}}` | Task, if not in state |

## Structure

```text
{{module}}/
├── ui/
│   ├── pages/      # route destinations and layouts
│   └── widgets/    # pieces with business
├── services/       # state and rules
├── adapters/       # if the module uses external integrations
├── models/
├── api/            # *.api.ts and *.dto.ts
├── {{module}}.routes.ts
└── index.ts
```

Only folders that have files exist.

## Public contract (`index.ts`)

Exports only:

- The module's `routes`.
- Models and services that another module consumes: {{...}}

It does not export pages, widgets, components or `api/`.

## State

| Resource | Service | Loads in | Mutations |
| --- | --- | --- | --- |
| {{Project}} | `{{ProjectService}}` | `{{/projects/:id}}` | {{rename, archive}} |
| {{Task}} | `{{TaskService}}` | `{{/projects/:id/tasks}}` | {{create, complete, delete}} |

Module rules:

- {{The task list is paginated 20 at a time.}}
- {{The task modal does not reload the list when closed.}}
- {{...}}

## Widgets

| Widget | Responsibility | Uses |
| --- | --- | --- |
| `{{ProjectsTableWidget}}` | Paginated list and navigation to the detail | `ProjectService` |
| `{{ProjectHeaderWidget}}` | Project name, status and actions | `ProjectService` |
| `{{TaskDetailModalWidget}}` | Detail and editing of a task from `modalTask` | `TaskService` |

## API

| Operation | Endpoint |
| --- | --- |
| List | `GET {{/api/projects?page=&limit=}}` |
| Detail | `GET {{/api/projects/:id}}` |
| Update | `PATCH {{/api/projects/:id}}` |
| Tasks | `GET {{/api/projects/:id/tasks}}` |

## Tests

- Service: {{`npm test modules/<module>`}}
- Widget: main interaction with a fake service.
- E2E: tabs and modal by URL.

## Particularities

{{Local decisions: why a widget was not promoted, what was left out, debt with an owner.}}

## Do not do in this module

- {{Import widgets from another module.}}
- {{Request the project in every tab.}}
- {{...}}
