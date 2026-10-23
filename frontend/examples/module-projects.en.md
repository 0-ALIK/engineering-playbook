# Example: `projects` module (frontend)

Reference implementation of the module with a list, tab layout, and modal by URL. The code uses
Angular-style syntax (`signals`, `inject`) to fix the shape; the concrete equivalent in React and
React Native is in `ports/`. The rules do not change between frameworks.

```text
modules/projects/
├── ui/
│   ├── pages/
│   │   ├── projects.page.ts
│   │   ├── project.page.ts
│   │   ├── project-summary.page.ts
│   │   └── project-tasks.page.ts
│   └── widgets/
│       ├── projects-table.widget.ts
│       ├── project-header.widget.ts
│       └── task-detail-modal.widget.ts
├── services/
│   ├── project.service.ts
│   └── task.service.ts
├── models/
│   ├── project.model.ts
│   ├── task.model.ts
│   └── project.dto.ts          # only because the API uses snake_case
├── api/
│   ├── project.api.ts
│   └── task.api.ts
├── projects.routes.ts
├── index.ts
└── AGENTS.md
```

## Models and DTO

```ts
// models/project.model.ts
export interface Project {
  id: string;
  name: string;
  status: 'active' | 'archived';
  updatedAt: Date;
}

// models/task.model.ts
export interface Task {
  id: string;
  projectId: string;
  title: string;
  done: boolean;
  dueDate: Date | null;
}
```

```ts
// models/project.dto.ts
// The API returns snake_case and ISO dates: it is mapped in api/, not in the UI.
export interface ProjectDto {
  id: string;
  name: string;
  status: 'active' | 'archived';
  updated_at: string;
}
```

## API

```ts
// api/project.api.ts
import { http } from '../../../platform/http/client';
import type { Project } from '../models/project.model';
import type { ProjectDto } from '../models/project.dto';

function toProject(dto: ProjectDto): Project {
  return {
    id: dto.id,
    name: dto.name,
    status: dto.status,
    updatedAt: new Date(dto.updated_at),
  };
}

export const projectApi = {
  async list(page: number, pageSize: number) {
    const { data, total } = await http.get<{ data: ProjectDto[]; total: number }>(
      '/api/projects',
      { page, pageSize },
    );
    return { items: data.map(toProject), total };
  },

  async getById(id: string): Promise<Project> {
    return toProject(await http.get<ProjectDto>(`/api/projects/${id}`));
  },

  async update(id: string, input: { name: string }): Promise<Project> {
    return toProject(await http.patch<ProjectDto>(`/api/projects/${id}`, input));
  },
};
```

`api/` translates DTO → model and HTTP errors → `AppError`. It does not hold state.

## Project service

```ts
// services/project.service.ts
// Pseudocode: signals in Angular, store with selectors in React (see ports/).
class ProjectService {
  private readonly _project = signal<Project | null>(null);
  private readonly _loading = signal(false);
  private readonly _error = signal<AppError | null>(null);
  private readonly inFlight = new Map<string, Promise<Project>>();

  readonly project = this._project.asReadonly();
  readonly loading = this._loading.asReadonly();
  readonly error = this._error.asReadonly();

  async ensureLoaded(id: string): Promise<Project> {
    const current = this._project();
    if (current?.id === id) return current;

    const pending = this.inFlight.get(id);
    if (pending) return pending;

    const request = this.fetch(id).finally(() => this.inFlight.delete(id));
    this.inFlight.set(id, request);
    return request;
  }

  async rename(id: string, name: string): Promise<void> {
    const updated = await projectApi.update(id, { name });
    this._project.set(updated);          // replaces with the response, no GET
  }

  private async fetch(id: string): Promise<Project> {
    this._loading.set(true);
    try {
      const project = await projectApi.getById(id);
      this._project.set(project);
      return project;
    } catch (error) {
      this._error.set(toAppError(error));
      throw error;
    } finally {
      this._loading.set(false);
    }
  }
}
```

## Task service (collection)

```ts
// services/task.service.ts
class TaskService {
  private readonly _items = signal<Task[]>([]);
  private readonly _page = signal(1);
  private readonly _total = signal(0);
  private readonly _loadedFor = signal<string | null>(null);
  private readonly inFlight = new Map<string, Promise<void>>();

  readonly items = this._items.asReadonly();
  readonly hasNext = computed(() => this._items().length < this._total());

  async ensureLoaded(projectId: string): Promise<void> {
    if (this._loadedFor() === projectId) return;

    const pending = this.inFlight.get(projectId);
    if (pending) return pending;

    const request = this.loadFirstPage(projectId).finally(() => this.inFlight.delete(projectId));
    this.inFlight.set(projectId, request);
    return request;
  }

  async create(projectId: string, input: { title: string }): Promise<void> {
    const created = await taskApi.create(projectId, input);
    this._items.update((items) => insertSorted(items, created));  // preserves order
    this._total.update((total) => total + 1);
  }

  async complete(task: Task): Promise<void> {
    const updated = await taskApi.complete(task.id);
    this._items.update((items) => items.map((t) => (t.id === updated.id ? updated : t)));
  }

  async remove(task: Task): Promise<void> {
    await taskApi.remove(task.id);
    this._items.update((items) => items.filter((t) => t.id !== task.id));
    this._total.update((total) => total - 1);
  }

  private async loadFirstPage(projectId: string): Promise<void> {
    const { items, total } = await taskApi.list(projectId, 1, 20);
    this._items.set(items);
    this._total.set(total);
    this._page.set(1);
    this._loadedFor.set(projectId);
  }
}
```

## Routes

```ts
// projects.routes.ts
export const projectsRoutes: Route[] = [
  { path: 'projects', page: ProjectsPage },
  {
    path: 'projects/:id',
    page: ProjectPage,
    children: [
      { path: '', redirectTo: 'summary' },
      { path: 'summary', page: ProjectSummaryPage },
      { path: 'tasks', page: ProjectTasksPage },
    ],
  },
];
```

## Pages

```ts
// ui/pages/projects.page.ts
class ProjectsPage {
  // Paginated list. The widget handles the table, pagination, and navigation.
  template = `<projects-table />`;
}
```

```ts
// ui/pages/project.page.ts  → aggregate layout
class ProjectPage {
  private readonly projectService = inject(ProjectService);
  private readonly route = inject(ActivatedRoute);

  readonly project = this.projectService.project;
  readonly tabs = [
    { path: 'summary', label: 'Summary' },
    { path: 'tasks', label: 'Tasks' },
  ];

  constructor() {
    const id = this.route.snapshot.paramMap.get('id')!;
    void this.projectService.ensureLoaded(id);     // only once
  }

  template = `
    @if (project(); as p) {
      <project-header [project]="p" />
    }
    <nav-tabs [tabs]="tabs" />
    <router-outlet />
  `;
}
```

```ts
// ui/pages/project-summary.page.ts
class ProjectSummaryPage {
  private readonly projectService = inject(ProjectService);

  // Requests nothing: uses the aggregate loaded by the layout.
  readonly project = this.projectService.project;

  template = `
    @if (project(); as p) {
      <project-summary [project]="p" />
    }
  `;
}
```

```ts
// ui/pages/project-tasks.page.ts
class ProjectTasksPage {
  private readonly taskService = inject(TaskService);
  private readonly route = inject(ActivatedRoute);

  constructor() {
    const projectId = this.route.snapshot.parent!.paramMap.get('id')!;
    this.taskService.ensureLoaded(projectId);     // only on the first visit
  }

  template = `
    <tasks-table [items]="taskService.items()" />
    <task-detail-modal />
  `;
}
```

## Widgets

```ts
// ui/widgets/project-header.widget.ts
class ProjectHeaderWidget {
  private readonly projectService = inject(ProjectService);
  readonly project = input.required<Project>();
  readonly saving = signal(false);

  async onRename(name: string) {
    this.saving.set(true);
    try { await this.projectService.rename(this.project().id, name); }
    finally { this.saving.set(false); }
  }

  template = `<h1 (dblclick)="edit()">{{ project().name }}</h1>`;
}
```

```ts
// ui/widgets/task-detail-modal.widget.ts
class TaskDetailModalWidget {
  private readonly taskService = inject(TaskService);
  private readonly router = inject(Router);
  private readonly route = inject(ActivatedRoute);

  // The open/closed state is derived from the URL.
  readonly taskId = computed(() => this.route.snapshot.queryParamMap.get('modalTask'));
  readonly task = computed(() =>
    this.taskService.items().find((t) => t.id === this.taskId()) ?? null,
  );

  close() {
    this.router.navigate([], {
      relativeTo: this.route,
      queryParams: { modalTask: null },
      queryParamsHandling: 'merge',
    });
  }

  template = `
    <modal [open]="!!taskId()" (closed)="close()">
      @if (task(); as t) { <task-detail [task]="t" /> }
    </modal>
  `;
}
```

Opening from the table: navigate to `/projects/:id/tasks?modalTask=:taskId`. Closing removes the param. The back
button closes the modal.

## Public contract

```ts
// index.ts
export { projectsRoutes } from './projects.routes';
export type { Project } from './models/project.model';
export type { Task } from './models/task.model';
export { ProjectService } from './services/project.service';
export { TaskService } from './services/task.service';
```

## What the example shows

- The parent route loads the aggregate once; tabs do not repeat it.
- Each tab loads its own collection and does not reload it on return.
- Mutations update state and do not perform GET.
- The modal lives in the URL and is derived, not stored in a boolean.
- `api/` maps DTO → model; the UI never sees snake_case.
- Page composes widgets; widget composes components.
