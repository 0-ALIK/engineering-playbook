# Frontend architecture

Applies to **web and mobile**. The modularity and context principles are in `agents-first.md`;
here they are translated to an application with UI.

## 1. Principles

| # | Principle | Implies |
| --- | --- | --- |
| 1 | **Module per domain** | `modules/<domain>/` groups the domain's pages, widgets, services, models and API |
| 2 | **UI by role** | `page` navigates, `widget` executes business, `component` only presents |
| 3 | **State with an owner** | One service per aggregate owns the state; nobody else duplicates it |
| 4 | **Isolated HTTP** | Only `api/` knows endpoints, DTOs and transport errors |
| 5 | **URL as navigable state** | Page, tab and modal live in the URL |
| 6 | **One component, one file** | Inline template and styles; widgets are extracted, not files |
| 7 | **No `shared/`** | Global UI in `src/ui/components`, infrastructure in `src/platform/` |
| 8 | **Justified abstractions** | A component is promoted when a second module uses it |

## 2. Structure

```text
src/
├── modules/
│   └── projects/
│       ├── ui/
│       │   ├── pages/
│       │   │   ├── projects.page.ts
│       │   │   ├── project.page.ts            # layout of /projects/:id
│       │   │   ├── project-summary.page.ts
│       │   │   └── project-tasks.page.ts
│       │   └── widgets/
│       │       ├── projects-table.widget.ts
│       │       ├── project-header.widget.ts
│       │       └── task-detail-modal.widget.ts
│       ├── services/
│       │   ├── project.service.ts
│       │   └── task.service.ts
│       ├── adapters/
│       │   └── maps.adapter.ts
│       ├── models/
│       │   ├── project.model.ts
│       │   └── task.model.ts
│       ├── api/
│       │   ├── project.api.ts
│       │   ├── project.dto.ts
│       │   └── task.api.ts
│       ├── projects.routes.ts
│       ├── index.ts
│       └── AGENTS.md
├── ui/
│   └── components/                            # design system, no business
│       ├── button.component.ts
│       ├── input.component.ts
│       └── modal.component.ts
├── platform/
│   ├── http/                                  # client, interceptors, errors
│   ├── configuration/                         # environment and flags
│   ├── security/                              # session, guards, permissions
│   ├── storage/                               # local persistence
│   ├── i18n/
│   └── observability/                         # logs, metrics, traces
└── main.ts
```

- Folders are created only when there are files.
- There is no per-module `components/` by default. If a component is used in a single module and has no
  business logic, it can live in `modules/<m>/ui/components/`; at the second module, it is promoted to `src/ui/components/`.
- `src/ui` is the design system: it doesn't know domains, it doesn't import `modules/`.
- `platform/` doesn't import `modules/`.
- Imports with aliases: `@platform/*`, `@ui/*` and `@modules/<module>`. Inside the module, relative paths.

## 3. Roles

| Piece | File | Role | Can | Cannot |
| --- | --- | --- | --- | --- |
| Page | `*.page.ts` | Route destination | Compose widgets, trigger the initial load (GET) of the route's resource | Business rules, mutations, direct HTTP |
| Widget | `*.widget.ts` | Piece with business logic | Read state, execute actions and mutations, orchestrate components | Be a route destination, contain page layout |
| Component | `*.component.ts` | Pure UI | Own functional state (open, hover, focus) and emit events | Call APIs or business services |
| Service | `*.service.ts` | Business + aggregate state | Reactive state, rules, actions, local synchronization | Direct HTTP |
| API | `*.api.ts` | Transport | Call HTTP, map DTO → model, translate errors | Store state, decide rules |
| Model | `*.model.ts` | Domain contract | Types and interfaces | Framework decorators, logic |
| DTO | `api/*.dto.ts` | Raw API shape | Exist only if it differs from the model | Be imported outside `api/` |
| Adapter | `adapters/*.adapter.ts` | External integration | Maps, camera, push, payments, analytics | Business rules, aggregate state |
| Routes | `*.routes.ts` | Navigation composition | Declare routes, redirects and lazy loading | Logic |

### Composition rules

- A **page** composes widgets. It can contain layout, tabs and the route's state.
- A **widget** composes components. It doesn't import another widget: if it needs two pieces with business
  logic, the composition belongs to the page.
- A **component** doesn't know business services. It receives data and emits events.
- **Services** are not imported between modules. They are consumed through the owning module's `index.ts` or
  promoted to `platform/`.

## 4. Naming

The symbol is obtained from the file by removing the dots and applying `PascalCase`. Exception: `*.routes.ts`
files export in `camelCase` (`projectsRoutes`).

| Element | File | Symbol |
| --- | --- | --- |
| Page | `projects.page.ts` | `ProjectsPage` |
| Child page | `project-summary.page.ts` | `ProjectSummaryPage` |
| Widget | `projects-table.widget.ts` | `ProjectsTableWidget` |
| Component | `button.component.ts` | `ButtonComponent` |
| Service | `project.service.ts` | `ProjectService` |
| API | `project.api.ts` | `ProjectApi` |
| Model | `project.model.ts` | `Project` |
| DTO | `project.dto.ts` | `ProjectDto` |
| Adapter | `maps.adapter.ts` | `MapsAdapter` |
| Routes | `projects.routes.ts` | `projectsRoutes` |

- Files in `kebab-case` with a role suffix.
- No redundant suffixes in the file name (`projects-page.page.ts` is forbidden).
- One file = one component. Inline template and styles.
- Forbidden: `utils.ts`, `helpers.ts`, `shared.ts`, `common.ts`, `misc.ts`, `index.ts` as a catch-all.

## 5. Size

| Piece | Guideline | Alarm |
| --- | --- | --- |
| Page | ≤ 150 lines | > 200: extract widgets |
| Widget | ≤ 250 lines | > 300: split by responsibility |
| Component | ≤ 200 lines | > 250: extract subcomponents |
| Service | ≤ 300 lines | > 350: separate state or rules |
| Inline template | ≤ 150 lines | more: extract widgets |

If a template grows, **widgets or components** are extracted; the file is not split into `.html` + `.ts`.

## 6. Boundaries between modules

`modules/<m>/index.ts` exports:

- The module's `routes`.
- Models and services that another module needs to consume.
- No pages, widgets or internal components.

Rules:

- Another module imports only from `@modules/<module>`.
- Forbidden to import `@modules/projects/ui/...`, `@modules/projects/services/project.service`.
  Checked with `grep -rE "from '@modules/[^/']+/" src`.
- Two modules that need to share state coordinate in the page that composes them or through a
  `platform/` service. Internal services are not imported and state is not duplicated.
- A module doesn't know another module's internal route: it receives a path or navigates by route name.

## 7. Promotion

| Piece | Lives in the module | Moves up to |
| --- | --- | --- |
| Business-free component used by 2+ modules | Module's `ui/components/` | `src/ui/components/` |
| Adapter used by 2+ modules | `adapters/*.adapter.ts` | `platform/<area>/` |
| State shared by 2+ modules | Owning module's service | `platform/` or its own module |

Promoting implies deleting the original copy in the same PR. No two versions remain.

## 8. Tests

Levels, conventions and what not to test are in [testing.en.md](testing.en.md).
Per-framework detail in `ports/`.

## 9. What is not done

- `shared/`, `common/`, `utils/`, `helpers/`.
- HTTP inside components or widgets.
- Business rules in pages.
- Business state in components.
- Duplicating in a component the state a service already exposes.
- Separating `.ts`, `.html` and `.scss` per component.
- Base page, widget or component classes "by convention".
- A single global store for the whole application.
- Routes that load data the parent route already has.
