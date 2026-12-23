# Port: React

Translation of the frontend conventions to React. It does not redefine rules: it states how they are applied.

## Stack

- React 19 + TypeScript
- Navigation: React Router 7 (`createBrowserRouter`)
- State: one store per module with Zustand
- HTTP: `fetch` wrapped in `platform/http`
- Forms: `react-hook-form` (optional)
- Tests: Vitest + Testing Library

## 1. Decisions

| Topic | In React |
| --- | --- |
| Page | `.tsx` component associated with a `<Route>` |
| Widget | `.tsx` component that consumes the module store |
| Component | Pure function with props and callbacks; no store |
| State | Zustand store in `services/<aggregate>.service.ts` + hook |
| API | Functions in `api/` that call `platform/http` |
| Routes | `createBrowserRouter` with nested routes |
| Modal | `useSearchParams` + `modalTask` param |

- Business state does not live in `useState` or Context.
- Redux is not used. Zustand is limited to the module; there is no single app store.
- TanStack Query is not used by default: it duplicates state and refetches on focus/mount. If adopted,
  configure `staleTime: Infinity`, `refetchOnMount: false`, `refetchOnWindowFocus: false` and
  update with `setQueryData` after mutating.

## 2. Structure

Same as [architecture.md](../conventions/architecture.en.md), with `.tsx` files:

```text
modules/projects/
├── ui/pages/projects.page.tsx
├── ui/pages/project.page.tsx
├── ui/pages/project-summary.page.tsx
├── ui/pages/project-tasks.page.tsx
├── ui/widgets/projects-table.widget.tsx
├── ui/widgets/project-header.widget.tsx
├── ui/widgets/task-detail-modal.widget.tsx
├── services/project.service.ts        # store + hook
├── models/project.model.ts
├── api/project.api.ts
├── projects.routes.tsx
└── index.ts
```

## 3. Store (feature service)

`services/project.service.ts` contains the store and exposes a hook. State is not copied into components.

```ts
// services/project.service.ts
import { create } from 'zustand';
import { projectApi } from '../api/project.api';
import type { Project } from '../models/project.model';
import { toAppError, type AppError } from '@platform/http/app-error';

interface ProjectState {
  project: Project | null;
  loading: boolean;
  error: AppError | null;
  ensureLoaded: (id: string) => Promise<Project>;
  rename: (project: Project, name: string) => Promise<void>;
  reset: () => void;
}

const inFlight = new Map<string, Promise<Project>>();

export const useProjectService = create<ProjectState>((set, get) => ({
  project: null,
  loading: false,
  error: null,

  async ensureLoaded(id) {
    const current = get().project;
    if (current?.id === id) return current;

    const pending = inFlight.get(id);
    if (pending) return pending;

    set({ loading: true, error: null });
    const request = projectApi
      .getById(id)
      .then((project) => {
        set({ project });
        return project;
      })
      .catch((error) => {
        set({ error: toAppError(error) });
        throw error;
      })
      .finally(() => {
        set({ loading: false });
        inFlight.delete(id);
      });

    inFlight.set(id, request);
    return request;
  },

  async rename(project, name) {
    try {
      const updated = await projectApi.update(project.id, { name, version: project.version });
      set({ project: updated });          // canonical response, no GET
    } catch (error) {
      const appError = toAppError<Project>(error);
      if (appError.status === 409 && appError.current) set({ project: appError.current });
      else if (appError.status === 409) set({ project: await projectApi.getById(project.id) });
      set({ error: appError });
    }
  },

  reset() {
    set({ project: null, error: null });
  },
}));
```

- `inFlight` lives outside the store: it is coordination, not UI state.
- `ensureLoaded` is idempotent; it survives `StrictMode` double mounting.
- Selectors to avoid unnecessary renders: `useProjectService((s) => s.project)`.

## 4. Page

```tsx
// ui/pages/projects.page.tsx
import { ProjectsTableWidget } from '../widgets/projects-table.widget';

export function ProjectsPage() {
  return <ProjectsTableWidget />;
}
```

```tsx
// ui/pages/project.page.tsx  → layout with tabs
import { useEffect } from 'react';
import { NavLink, Outlet, useParams } from 'react-router-dom';
import { useProjectService } from '../../services/project.service';
import { ProjectHeaderWidget } from '../widgets/project-header.widget';

export function ProjectPage() {
  const { id } = useParams<{ id: string }>();
  const project = useProjectService((s) => s.project);
  const ensureLoaded = useProjectService((s) => s.ensureLoaded);

  useEffect(() => {
    if (id) void ensureLoaded(id);
  }, [id, ensureLoaded]);

  return (
    <>
      {project && <ProjectHeaderWidget project={project} />}
      <nav>
        <NavLink to="summary">Summary</NavLink>
        <NavLink to="tasks">Tasks</NavLink>
      </nav>
      <Outlet />
    </>
  );
}
```

- `useEffect` only triggers `ensureLoaded`; it does not fetch or store the result.
- The page has no business rules.

## 5. Widget

```tsx
// ui/widgets/project-header.widget.tsx
import { useState } from 'react';
import { useProjectService } from '../../services/project.service';
import type { Project } from '../../models/project.model';

export function ProjectHeaderWidget({ project }: { project: Project }) {
  const rename = useProjectService((s) => s.rename);
  const [saving, setSaving] = useState(false);

  async function onRename(name: string) {
    if (saving) return;                                 // no double submit
    setSaving(true);
    try {
      await rename(project, name);
    } finally {
      setSaving(false);
    }
  }

  return <h1 onDoubleClick={() => onRename('New name')}>{project.name}</h1>;
}
```

## 6. Component

```tsx
// src/ui/components/button.component.tsx
type ButtonProps = {
  variant?: 'primary' | 'ghost';
  disabled?: boolean;
  onPress: () => void;
  children: React.ReactNode;
};

export function ButtonComponent({ variant = 'primary', disabled, onPress, children }: ButtonProps) {
  return (
    <button className={variant} disabled={disabled} onClick={onPress}>
      {children}
    </button>
  );
}
```

No store, no API, no rules.

## 7. API

```ts
// api/project.api.ts
import { http } from '@platform/http/client';
import { toAppError } from '@platform/http/app-error';
import type { Project } from '../models/project.model';
import type { ProjectDto } from './project.dto';

function toProject(dto: ProjectDto): Project {
  return {
    id: dto.id,
    name: dto.name,
    status: dto.status,
    version: dto.version,
    updatedAt: new Date(dto.updatedAt),
  };
}

export const projectApi = {
  async getById(id: string): Promise<Project> {
    return toProject(await http.get<ProjectDto>(`/api/projects/${id}`));
  },
  async update(id: string, input: { name: string; version: number }): Promise<Project> {
    try {
      return toProject(await http.patch<ProjectDto>(`/api/projects/${id}`, input));
    } catch (error) {
      throw toAppError(error, toProject);   // 409: error.current is already a Project
    }
  },
};
```

## 8. Routes

```tsx
// projects.routes.tsx
import { Navigate, type RouteObject } from 'react-router-dom';
import { ProjectsPage } from './ui/pages/projects.page';
import { ProjectPage } from './ui/pages/project.page';
import { ProjectSummaryPage } from './ui/pages/project-summary.page';
import { ProjectTasksPage } from './ui/pages/project-tasks.page';

export const projectsRoutes: RouteObject[] = [
  { path: 'projects', element: <ProjectsPage /> },
  {
    path: 'projects/:id',
    element: <ProjectPage />,
    children: [
      { index: true, element: <Navigate to="summary" replace /> },
      { path: 'summary', element: <ProjectSummaryPage /> },
      { path: 'tasks', element: <ProjectTasksPage /> },
    ],
  },
];
```

Lazy per module with `lazy: () => import('./modules/projects')` in the root route.

## 9. Modal via query param

```tsx
// ui/widgets/task-detail-modal.widget.tsx
import { useSearchParams } from 'react-router-dom';
import { useTaskService } from '../../services/task.service';

export function TaskDetailModalWidget() {
  const [params, setParams] = useSearchParams();
  const taskId = params.get('modalTask');
  const task = useTaskService((s) => s.items.find((t) => t.id === taskId));

  function close() {
    setParams((prev) => {
      prev.delete('modalTask');
      return prev;
    }, { replace: true });
  }

  if (!taskId) return null;
  return <ModalComponent open onClose={close}>{task?.title}</ModalComponent>;
}

// Open: setParams(prev => { prev.set('modalTask', id); return prev; })
```

Opening pushes a history entry, so back closes the modal. Closing uses `replace: true` so back does
not reopen it.

### View variation

```tsx
// ui/pages/users.page.tsx (excerpt)
const VIEWS = ['table', 'cards', 'profile-photos'] as const;
type UsersView = (typeof VIEWS)[number];
const DEFAULT_VIEW: UsersView = 'table';

const [params, setParams] = useSearchParams();
const raw = params.get('view') as UsersView;
const view: UsersView = VIEWS.includes(raw) ? raw : DEFAULT_VIEW;

function setView(next: UsersView) {
  setParams((prev) => {
    if (next === DEFAULT_VIEW) prev.delete('view');
    else prev.set('view', next);
    return prev;
  }, { replace: true });
}
```

- The active view is derived from `useSearchParams`; there is no `useState` for the view.
- `replace: true`: back leaves the page, it does not walk through the variations.
- An unknown `view` is normalized with `setView(DEFAULT_VIEW)` in a page `useEffect`.

## 10. Tests

- Store: tested without React (`useProjectService.getState()`), with `projectApi` mocked.
- Widget: Testing Library + real store with fake API.
- Page: render with a test router and `ensureLoaded` spied on.
- E2E: Playwright over routes, tabs and modal by URL.

## 11. Forbidden

- Redux, MobX or a single global store.
- `useEffect` that fetches directly (only `ensureLoaded`).
- Copying store state to `useState` and syncing it with `useEffect`.
- Context for business state.
- Preventive `useMemo`/`useCallback` without measurement.
- `any` in DTOs or models.
- `shared/`, `common/`, `utils/`.

## 12. Checklist

- [ ] Store per module; no business state in components.
- [ ] `ensureLoaded` idempotent and outside a duplicated `useEffect`.
- [ ] Mutations with `set({ ... })` from the response; no GET.
- [ ] Nested routes with an index redirected to the default tab.
- [ ] Modal from `useSearchParams`.
- [ ] API maps DTO → model.
- [ ] Store test without rendering.
