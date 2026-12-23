# Port: React

Traducción de las convenciones frontend a React. No redefine reglas: indica cómo se aplican.

## Stack

- React 19 + TypeScript
- Navegación: React Router 7 (`createBrowserRouter`)
- Estado: un store por módulo con Zustand
- HTTP: `fetch` envuelto en `platform/http`
- Formularios: `react-hook-form` (opcional)
- Tests: Vitest + Testing Library

## 1. Decisiones

| Tema | En React |
| --- | --- |
| Página | Componente `.tsx` asociado a una `<Route>` |
| Widget | Componente `.tsx` que consume el store del módulo |
| Componente | Función pura con props y callbacks; sin store |
| Estado | Store de Zustand en `services/<agregado>.service.ts` + hook |
| API | Funciones en `api/` que llaman a `platform/http` |
| Rutas | `createBrowserRouter` con rutas anidadas |
| Modal | `useSearchParams` + param `modalTask` |

- El estado de negocio no vive en `useState` ni en Context.
- No se usa Redux. Zustand se limita al módulo; no hay un store único de la app.
- TanStack Query no se usa por defecto: duplica estado y refetchea por foco/montaje. Si se adopta, se
  configura `staleTime: Infinity`, `refetchOnMount: false`, `refetchOnWindowFocus: false` y se
  actualiza con `setQueryData` después de mutar.

## 2. Estructura

Igual que [architecture.md](../conventions/architecture.es.md), con archivos `.tsx`:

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

`services/project.service.ts` contiene el store y expone un hook. El estado no se copia en componentes.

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
      set({ project: updated });          // respuesta canónica, sin GET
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

- `inFlight` va fuera del store: es coordinación, no estado de UI.
- `ensureLoaded` es idempotente; sobrevive al doble montaje de `StrictMode`.
- Selectores para evitar renders innecesarios: `useProjectService((s) => s.project)`.

## 4. Página

```tsx
// ui/pages/projects.page.tsx
import { ProjectsTableWidget } from '../widgets/projects-table.widget';

export function ProjectsPage() {
  return <ProjectsTableWidget />;
}
```

```tsx
// ui/pages/project.page.tsx  → layout con tabs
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
        <NavLink to="summary">Resumen</NavLink>
        <NavLink to="tasks">Tareas</NavLink>
      </nav>
      <Outlet />
    </>
  );
}
```

- `useEffect` solo dispara `ensureLoaded`; no hace fetch ni guarda el resultado.
- La página no tiene reglas de negocio.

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
    if (saving) return;                                 // sin doble envío
    setSaving(true);
    try {
      await rename(project, name);
    } finally {
      setSaving(false);
    }
  }

  return <h1 onDoubleClick={() => onRename('Nuevo nombre')}>{project.name}</h1>;
}
```

## 6. Componente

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

Sin store, sin API, sin reglas.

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
      throw toAppError(error, toProject);   // 409: error.current ya es un Project
    }
  },
};
```

## 8. Rutas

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

Lazy por módulo con `lazy: () => import('./modules/projects')` en la ruta raíz.

## 9. Modal por query param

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

// Abrir: setParams(prev => { prev.set('modalTask', id); return prev; })
```

Abrir agrega una entrada al historial, así el back cierra el modal. Cerrar usa `replace: true` para
que el back no lo vuelva a abrir.

### Variación de vista

```tsx
// ui/pages/users.page.tsx (fragmento)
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

- La vista activa se deriva de `useSearchParams`; no hay `useState` para la vista.
- `replace: true`: el back sale de la página, no recorre las variaciones.
- Un `view` desconocido se normaliza con `setView(DEFAULT_VIEW)` en un `useEffect` de la página.

## 10. Tests

- Store: se prueba sin React (`useProjectService.getState()`), con `projectApi` mockeado.
- Widget: Testing Library + store real con API falsa.
- Página: render con router de prueba y `ensureLoaded` espiado.
- E2E: Playwright sobre rutas, tabs y modal por URL.

## 11. Prohibido

- Redux, MobX o un store global único.
- `useEffect` que hace fetch directo (solo `ensureLoaded`).
- Copiar estado del store a `useState` y sincronizarlo con `useEffect`.
- Context para estado de negocio.
- `useMemo`/`useCallback` preventivos sin medición.
- `any` en DTOs o modelos.
- `shared/`, `common/`, `utils/`.

## 12. Checklist

- [ ] Store por módulo; sin estado de negocio en componentes.
- [ ] `ensureLoaded` idempotente y fuera de `useEffect` duplicado.
- [ ] Mutaciones con `set({ ... })` desde la respuesta; sin GET.
- [ ] Rutas anidadas con índice redirigido al tab por defecto.
- [ ] Modal desde `useSearchParams`.
- [ ] API mapea DTO → modelo.
- [ ] Test del store sin renderizar.
