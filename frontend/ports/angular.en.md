# Port: Angular

Translation of the frontend conventions to Angular. It does not redefine rules: it states how they are applied.

## Stack

- Angular 19+ with standalone components
- State: signals (`signal`, `computed`, `effect` only for effects)
- HTTP: `HttpClient` + `firstValueFrom`
- Forms: typed reactive forms
- Router: Angular Router with `loadChildren` / `loadComponent`
- Tests: `TestBed` + the project runner

## 1. Decisions

| Topic | In Angular |
| --- | --- |
| Page | Standalone `@Component`, inline `template` |
| Widget | Standalone `@Component` that injects a feature service |
| Component | Standalone with `input()` / `output()`; does not inject business services |
| State | One `@Injectable({ providedIn: 'root' })` per aggregate, with signals |
| API | `@Injectable` with `HttpClient`; returns models |
| Routes | `Routes` per module, loaded with `loadChildren` |
| Modal | Query param read with `queryParamMap` and `toSignal` |

## 2. Structure

Same as [architecture.md](../conventions/architecture.en.md). Angular considerations:

- Components are `standalone: true` (implicit in 19+). No `NgModule` per module.
- The module exposes `projectsRoutes: Routes` in `index.ts`; `app.routes.ts` loads it with
  `loadChildren: () => import('./modules/projects').then(m => m.projectsRoutes)`.
- `platform/` provides `provideHttpClient`, `provideRouter`, interceptors and guards.

## 3. Page

```ts
// modules/projects/ui/pages/projects.page.ts
import { Component, inject } from '@angular/core';
import { ProjectsTableWidget } from '../widgets/projects-table.widget';

@Component({
  selector: 'app-projects-page',
  standalone: true,
  imports: [ProjectsTableWidget],
  template: `<app-projects-table />`,
})
export class ProjectsPage {}
```

```ts
// modules/projects/ui/pages/project.page.ts  → layout with tabs
import { Component, inject } from '@angular/core';
import { ActivatedRoute, RouterLink, RouterOutlet } from '@angular/router';
import { ProjectService } from '../../services/project.service';
import { ProjectHeaderWidget } from '../widgets/project-header.widget';

@Component({
  selector: 'app-project-page',
  standalone: true,
  imports: [ProjectHeaderWidget, RouterLink, RouterOutlet],
  template: `
    @if (project(); as p) {
      <app-project-header [project]="p" />
    }
    <nav>
      <a routerLink="summary" routerLinkActive="active">Summary</a>
      <a routerLink="tasks" routerLinkActive="active">Tasks</a>
    </nav>
    <router-outlet />
  `,
})
export class ProjectPage {
  private readonly projectService = inject(ProjectService);
  private readonly route = inject(ActivatedRoute);

  readonly project = this.projectService.project;

  constructor() {
    void this.projectService.ensureLoaded(this.route.snapshot.paramMap.get('id')!);
  }
}
```

- The page has no rules or direct HTTP calls.
- The initial load goes in the constructor (or in a resolver) and the service deduplicates it.

## 4. Widget

```ts
// modules/projects/ui/widgets/project-header.widget.ts
import { Component, input, inject, signal } from '@angular/core';
import { ProjectService } from '../../services/project.service';
import type { Project } from '../../models/project.model';

@Component({
  selector: 'app-project-header',
  standalone: true,
  template: `
    <h1>{{ project().name }}</h1>
    @if (saving()) { <span>Saving…</span> }
  `,
})
export class ProjectHeaderWidget {
  private readonly projectService = inject(ProjectService);

  readonly project = input.required<Project>();
  readonly saving = signal(false);

  async rename(name: string): Promise<void> {
    if (this.saving()) return;                         // no double submit
    this.saving.set(true);
    try {
      await this.projectService.rename(this.project(), name);
    } finally {
      this.saving.set(false);
    }
  }
}
```

## 5. Component

```ts
// src/ui/components/button.component.ts
import { Component, input, output } from '@angular/core';

@Component({
  selector: 'app-button',
  standalone: true,
  template: `
    <button [type]="type()" [disabled]="disabled()" (click)="pressed.emit()">
      <ng-content />
    </button>
  `,
})
export class ButtonComponent {
  readonly type = input<'button' | 'submit'>('button');
  readonly disabled = input(false);
  readonly pressed = output<void>();
}
```

Without `inject` of business services. State is UI-only.

## 6. Service

```ts
// modules/projects/services/project.service.ts
import { Injectable, signal } from '@angular/core';
import { ProjectApi } from '../api/project.api';
import type { Project } from '../models/project.model';
import { toAppError, type AppError } from '@platform/http/app-error';

@Injectable({ providedIn: 'root' })
export class ProjectService {
  private readonly api = inject(ProjectApi);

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

  async rename(project: Project, name: string): Promise<void> {
    try {
      this._project.set(await this.api.update(project.id, { name, version: project.version }));
    } catch (error) {
      const appError = toAppError<Project>(error);
      if (appError.status === 409 && appError.current) this._project.set(appError.current);
      else if (appError.status === 409) await this.fetch(project.id);
      this._error.set(appError);
    }
  }

  reset(): void {
    this._project.set(null);
    this._error.set(null);
  }

  private async fetch(id: string): Promise<Project> {
    this._loading.set(true);
    try {
      const project = await this.api.getById(id);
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

- `effect()` only for external effects (title, analytics). Never to copy state.
- `computed()` for derived values; they are not stored in signals.

## 7. API

```ts
// modules/projects/api/project.api.ts
import { inject, Injectable } from '@angular/core';
import { HttpClient } from '@angular/common/http';
import { firstValueFrom } from 'rxjs';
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

@Injectable({ providedIn: 'root' })
export class ProjectApi {
  private readonly http = inject(HttpClient);

  async getById(id: string): Promise<Project> {
    const dto = await firstValueFrom(this.http.get<ProjectDto>(`/api/projects/${id}`));
    return toProject(dto);
  }

  async update(id: string, input: { name: string; version: number }): Promise<Project> {
    try {
      const dto = await firstValueFrom(
        this.http.patch<ProjectDto>(`/api/projects/${id}`, input),
      );
      return toProject(dto);
    } catch (error) {
      throw toAppError(error, toProject);   // 409: error.current is already a Project
    }
  }
}
```

- The `platform/http` interceptor handles 401 and network errors; `toAppError` normalizes the rest.
- The API service does not keep state.

## 8. Routes

```ts
// modules/projects/projects.routes.ts
import type { Routes } from '@angular/router';
import { ProjectsPage } from './ui/pages/projects.page';
import { ProjectPage } from './ui/pages/project.page';
import { ProjectSummaryPage } from './ui/pages/project-summary.page';
import { ProjectTasksPage } from './ui/pages/project-tasks.page';

export const projectsRoutes: Routes = [
  { path: '', component: ProjectsPage },
  {
    path: ':id',
    component: ProjectPage,
    children: [
      { path: '', pathMatch: 'full', redirectTo: 'summary' },
      { path: 'summary', component: ProjectSummaryPage },
      { path: 'tasks', component: ProjectTasksPage },
    ],
  },
];
```

```ts
// app.routes.ts
export const routes: Routes = [
  {
    path: 'projects',
    loadChildren: () => import('./modules/projects').then((m) => m.projectsRoutes),
  },
];
```

## 9. Modal via query param

```ts
import { Component, computed, inject } from '@angular/core';
import { ActivatedRoute, Router } from '@angular/router';
import { toSignal } from '@angular/core/rxjs-interop';
import { map } from 'rxjs';

@Component({ /* ... */ })
export class TaskDetailModalWidget {
  private readonly route = inject(ActivatedRoute);
  private readonly router = inject(Router);
  private readonly taskService = inject(TaskService);

  private readonly params = toSignal(this.route.queryParamMap);
  readonly taskId = computed(() => this.params()?.get('modalTask') ?? null);
  readonly task = computed(() => this.taskService.items().find((t) => t.id === this.taskId()));

  close(): void {
    this.router.navigate([], {
      relativeTo: this.route,
      queryParams: { modalTask: null },
      queryParamsHandling: 'merge',
    });
  }
}
```

- Open: `queryParams: { modalTask: id }` with `queryParamsHandling: 'merge'`.
- Back closes the modal because the param is no longer present.

### View variation

```ts
// ui/pages/users.page.ts (excerpt)
const VIEWS = ['table', 'cards', 'profile-photos'] as const;
type UsersView = (typeof VIEWS)[number];
const DEFAULT_VIEW: UsersView = 'table';

readonly view = computed<UsersView>(() => {
  const value = this.params()?.get('view') as UsersView;
  return VIEWS.includes(value) ? value : DEFAULT_VIEW;
});

setView(view: UsersView): void {
  this.router.navigate([], {
    relativeTo: this.route,
    queryParams: { view: view === DEFAULT_VIEW ? null : view },
    queryParamsHandling: 'merge',
    replaceUrl: true,
  });
}
```

- The active view is a `computed` over `queryParamMap`; there is no `selectedView` signal.
- `replaceUrl: true`: back leaves the page, it does not walk through the variations.
- An unknown `view` is normalized with `setView(DEFAULT_VIEW)` when the page starts.

## 10. Tests

- Service: `TestBed.inject(ProjectService)` with a fake `ProjectApi` via provider.
- Widget: `TestBed.createComponent` + fake service; no HTTP.
- Page: smoke test of composition and initial load.
- E2E: tabs and modal by navigating URLs.

## 11. Forbidden

- NgRx, Akita or any global store.
- `subscribe()` without `takeUntilDestroyed` or the `async` pipe.
- `ChangeDetectorRef` to force renders.
- `HttpClient` outside `api/`.
- Business logic in pages or components.
- `any` in DTOs or models.
- `shared/`, `common/`, `utils/`.
- Splitting `.html` and `.scss` per component.

## 12. Checklist

- [ ] Standalone components with inline template.
- [ ] State in the service's signals; no copies in components.
- [ ] Child routes for tabs and redirect to the default tab.
- [ ] Modal derived from `queryParamMap`.
- [ ] `ensureLoaded` in the page, not in every widget.
- [ ] API service maps DTO → model.
- [ ] Service test without a real `HttpClient`.
