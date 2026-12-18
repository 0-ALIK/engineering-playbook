# Arquitectura frontend

Aplica a **web y mobile**. Los principios de modularidad y contexto están en `agents-first.md`;
acá se traducen a una aplicación con UI.

## 1. Principios

| # | Principio | Implica |
| --- | --- | --- |
| 1 | **Módulo por dominio** | `modules/<dominio>/` agrupa páginas, widgets, services, modelos y API del dominio |
| 2 | **UI por rol** | `page` navega, `widget` ejecuta negocio, `component` solo presenta |
| 3 | **Estado con dueño** | Un service por agregado posee el estado; nadie más lo duplica |
| 4 | **HTTP aislado** | Solo `api/` conoce endpoints, DTOs y errores de transporte |
| 5 | **URL como estado navegable** | Página, tab y modal viven en la URL |
| 6 | **Un componente, un archivo** | Template y estilos inline; se extraen widgets, no archivos |
| 7 | **Sin `shared/`** | UI global en `src/ui/components`, infraestructura en `src/platform/` |
| 8 | **Abstracciones justificadas** | Un componente se promueve cuando lo usa un segundo módulo |

## 2. Estructura

```text
src/
├── modules/
│   └── projects/
│       ├── ui/
│       │   ├── pages/
│       │   │   ├── projects.page.ts
│       │   │   ├── project.page.ts            # layout de /projects/:id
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
│   └── components/                            # design system, sin negocio
│       ├── button.component.ts
│       ├── input.component.ts
│       └── modal.component.ts
├── platform/
│   ├── http/                                  # cliente, interceptores, errores
│   ├── configuration/                         # entorno y flags
│   ├── security/                              # sesión, guards, permisos
│   ├── storage/                               # persistencia local
│   ├── i18n/
│   └── observability/                         # logs, métricas, trazas
└── main.ts
```

- Las carpetas se crean solo cuando hay archivos.
- No existe `components/` por módulo por defecto. Si un componente se usa en un solo módulo y no tiene
  negocio, puede vivir en `modules/<m>/ui/components/`; al segundo módulo, se promueve a `src/ui/components/`.
- `src/ui` es el design system: no conoce dominios, no importa `modules/`.
- `platform/` no importa `modules/`.
- Imports con alias: `@platform/*`, `@ui/*` y `@modules/<modulo>`. Dentro del módulo, rutas relativas.

## 3. Roles

| Pieza | Archivo | Rol | Puede | No puede |
| --- | --- | --- | --- | --- |
| Página | `*.page.ts` | Destino de ruta | Componer widgets, disparar la carga inicial (GET) del recurso de la ruta | Reglas de negocio, mutaciones, HTTP directo |
| Widget | `*.widget.ts` | Pieza con negocio | Leer estado, ejecutar acciones y mutaciones, orquestar componentes | Ser destino de ruta, contener layout de página |
| Componente | `*.component.ts` | UI pura | Estado funcional propio (abierto, hover, focus) y emitir eventos | Llamar APIs o services de negocio |
| Service | `*.service.ts` | Negocio + estado del agregado | Estado reactivo, reglas, acciones, sincronización local | HTTP directo |
| API | `*.api.ts` | Transporte | Llamar HTTP, mapear DTO → modelo, traducir errores | Guardar estado, decidir reglas |
| Modelo | `*.model.ts` | Contrato de dominio | Tipos e interfaces | Decoradores de framework, lógica |
| DTO | `api/*.dto.ts` | Forma cruda de la API | Existir solo si difiere del modelo | Importarse fuera de `api/` |
| Adaptador | `adapters/*.adapter.ts` | Integración externa | Mapas, cámara, push, pagos, analytics | Reglas de negocio, estado del agregado |
| Rutas | `*.routes.ts` | Composición de navegación | Declarar rutas, redirects y carga diferida | Lógica |

### Reglas de composición

- Una **página** compone widgets. Puede contener layout, tabs y el estado de la ruta.
- Un **widget** compone componentes. No importa otro widget: si necesita dos piezas con negocio, la
  composición pertenece a la página.
- Un **componente** no conoce services de negocio. Recibe datos y emite eventos.
- Los **services** no se importan entre módulos. Se consumen por el `index.ts` del módulo dueño o se
  promueven a `platform/`.

## 4. Naming

El símbolo se obtiene del archivo quitando los puntos y aplicando `PascalCase`. Excepción: los archivos
`*.routes.ts` exportan en `camelCase` (`projectsRoutes`).

| Elemento | Archivo | Símbolo |
| --- | --- | --- |
| Página | `projects.page.ts` | `ProjectsPage` |
| Página hija | `project-summary.page.ts` | `ProjectSummaryPage` |
| Widget | `projects-table.widget.ts` | `ProjectsTableWidget` |
| Componente | `button.component.ts` | `ButtonComponent` |
| Service | `project.service.ts` | `ProjectService` |
| API | `project.api.ts` | `ProjectApi` |
| Modelo | `project.model.ts` | `Project` |
| DTO | `project.dto.ts` | `ProjectDto` |
| Adaptador | `maps.adapter.ts` | `MapsAdapter` |
| Rutas | `projects.routes.ts` | `projectsRoutes` |

- Archivos en `kebab-case` con sufijo de rol.
- Sin sufijos redundantes en el nombre del archivo (`projects-page.page.ts` está prohibido).
- Un archivo = un componente. Template y estilos inline.
- Prohibido: `utils.ts`, `helpers.ts`, `shared.ts`, `common.ts`, `misc.ts`, `index.ts` como cajón de sastre.

## 5. Tamaño

| Pieza | Guía | Alarma |
| --- | --- | --- |
| Página | ≤ 150 líneas | > 200: extraer widgets |
| Widget | ≤ 250 líneas | > 300: dividir por responsabilidad |
| Componente | ≤ 200 líneas | > 250: extraer subcomponentes |
| Service | ≤ 300 líneas | > 350: separar estado o reglas |
| Template inline | ≤ 150 líneas | más: extraer widgets |

Si un template crece, se extraen **widgets o componentes**, no se parte el archivo en `.html` + `.ts`.

## 6. Límites entre módulos

`modules/<m>/index.ts` exporta:

- `routes` del módulo.
- Modelos y services que otro módulo necesita consumir.
- Nada de páginas, widgets ni componentes internos.

Reglas:

- Otro módulo importa solo desde `@modules/<modulo>`.
- Prohibido importar `@modules/projects/ui/...`, `@modules/projects/services/project.service`.
  Se verifica con `grep -rE "from '@modules/[^/']+/" src`.
- Dos módulos que necesitan compartir estado se coordinan en la página que los compone o mediante un
  service de `platform/`. No se importan services internos ni se duplica el estado.
- Un módulo no conoce la ruta interna de otro: recibe un path o navega por nombre de ruta.

## 7. Promoción

| Pieza | Vive en el módulo | Sube a |
| --- | --- | --- |
| Componente sin negocio usado por 2+ módulos | `ui/components/` del módulo | `src/ui/components/` |
| Adaptador usado por 2+ módulos | `adapters/*.adapter.ts` | `platform/<área>/` |
| Estado compartido por 2+ módulos | Service del módulo dueño | `platform/` o módulo propio |

Promover implica borrar la copia original en el mismo PR. No quedan dos versiones.

## 8. Tests

Los niveles, convenciones y qué no testear están en [testing.md](testing.es.md).
Detalle por framework en `ports/`.

## 9. Qué no se hace

- `shared/`, `common/`, `utils/`, `helpers/`.
- HTTP dentro de componentes o widgets.
- Reglas de negocio en páginas.
- Estado de negocio en componentes.
- Duplicar en un componente el estado que ya expone un service.
- Separar `.ts`, `.html` y `.scss` por componente.
- Clases base de página, widget o componente "por convención".
- Un store global único para toda la aplicación.
- Rutas que cargan datos que la ruta padre ya tiene.
