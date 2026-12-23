# Port: Angular

Traducción de las convenciones frontend a Angular. No redefine reglas: indica cómo se aplican.

## Stack

- Angular 19+ con componentes standalone
- Estado: signals (`signal`, `computed`, `effect` solo para efectos)
- HTTP: `HttpClient` + `firstValueFrom`
- Formularios: typed reactive forms
- Router: Angular Router con `loadChildren` / `loadComponent`
- Tests: `TestBed` + el runner del proyecto

## 1. Decisiones

| Tema | En Angular |
| --- | --- |
| Página | `@Component` standalone, `template` inline |
| Widget | `@Component` standalone que inyecta un feature service |
| Componente | Standalone con `input()` / `output()`; no inyecta services de negocio |
| Estado | Un `@Injectable({ providedIn: 'root' })` por agregado, con signals |
| API | `@Injectable` con `HttpClient`; devuelve modelos |
| Rutas | `Routes` por módulo, cargadas con `loadChildren` |
| Modal | Query param leído con `queryParamMap` y `toSignal` |

## 2. Estructura

Igual que [architecture.md](../conventions/architecture.es.md). Consideraciones Angular:

- Los componentes son `standalone: true` (implícito en 19+). Sin `NgModule` por módulo.
- El módulo expone `projectsRoutes: Routes` en `index.ts`; `app.routes.ts` lo carga con
  `loadChildren: () => import('./modules/projects').then(m => m.projectsRoutes)`.
- `platform/` provee `provideHttpClient`, `provideRouter`, interceptores y guards.

## 3. Página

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
// modules/projects/ui/pages/project.page.ts  → layout con tabs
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
      <a routerLink="summary" routerLinkActive="active">Resumen</a>
      <a routerLink="tasks" routerLinkActive="active">Tareas</a>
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

- La página no tiene reglas ni llamadas HTTP directas.
- La carga inicial va en el constructor (o en un resolver) y el service deduplica.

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
    @if (saving()) { <span>Guardando…</span> }
  `,
})
export class ProjectHeaderWidget {
  private readonly projectService = inject(ProjectService);

  readonly project = input.required<Project>();
  readonly saving = signal(false);

  async rename(name: string): Promise<void> {
    if (this.saving()) return;                         // sin doble envío
    this.saving.set(true);
    try {
      await this.projectService.rename(this.project(), name);
    } finally {
      this.saving.set(false);
    }
  }
}
```

## 5. Componente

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

Sin `inject` de services de negocio. El estado es solo de UI.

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

- `effect()` solo para efectos externos (título, analytics). Nunca para copiar estado.
- `computed()` para derivados; no se guardan en signals.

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
      throw toAppError(error, toProject);   // 409: error.current ya es un Project
    }
  }
}
```

- El interceptor de `platform/http` maneja 401 y errores de red; `toAppError` normaliza el resto.
- El API service no guarda estado.

## 8. Rutas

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

## 9. Modal por query param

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

- Abrir: `queryParams: { modalTask: id }` con `queryParamsHandling: 'merge'`.
- El back cierra el modal porque el param deja de estar.

### Variación de vista

```ts
// ui/pages/users.page.ts (fragmento)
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

- La vista activa es un `computed` sobre `queryParamMap`; no hay signal `selectedView`.
- `replaceUrl: true`: el back sale de la página, no recorre las variaciones.
- Un `view` desconocido se normaliza con `setView(DEFAULT_VIEW)` al iniciar la página.

## 10. Tests

- Service: `TestBed.inject(ProjectService)` con `ProjectApi` falso por provider.
- Widget: `TestBed.createComponent` + service falso; sin HTTP.
- Página: smoke test de composición y carga inicial.
- E2E: tabs y modal navegando por URL.

## 11. Prohibido

- NgRx, Akita o cualquier store global.
- `subscribe()` sin `takeUntilDestroyed` o `async` pipe.
- `ChangeDetectorRef` para forzar renders.
- `HttpClient` fuera de `api/`.
- Lógica de negocio en páginas o componentes.
- `any` en DTOs o modelos.
- `shared/`, `common/`, `utils/`.
- Separar `.html` y `.scss` por componente.

## 12. Checklist

- [ ] Componentes standalone con template inline.
- [ ] Estado en signals del service; sin copias en componentes.
- [ ] Rutas hijas para tabs y redirect al tab por defecto.
- [ ] Modal derivado de `queryParamMap`.
- [ ] `ensureLoaded` en la página, no en cada widget.
- [ ] API service mapea DTO → modelo.
- [ ] Test del service sin `HttpClient` real.
