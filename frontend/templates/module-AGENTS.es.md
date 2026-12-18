# AGENTS.md — Módulo {{modulo}} (frontend)

{{Una frase: qué parte de la UI cubre este módulo y qué NO cubre.}}

## Antes de tocar

1. Leer el `AGENTS.md` raíz (mapa de contexto).
2. Leer este archivo.
3. Abrir solo la página, el widget o el service más cercano al cambio y su test.

No hace falta leer el playbook completo ni el resto del módulo.

Máximo 150 líneas. Si crece, el detalle va a `docs/agents/{{modulo}}-<tema>.md` con una fila en el mapa
de contexto del `AGENTS.md` raíz.

## Agregado principal

- Modelo: `{{Project}}` (`models/{{project}}.model.ts`)
- Service dueño del estado: `services/{{project}}.service.ts`
- Identidad en URL: `{{/projects/:id}}`

## Rutas

| Ruta | Página | Carga |
| --- | --- | --- |
| `{{/projects}}` | `{{ProjectsPage}}` | Lista paginada |
| `{{/projects/:id}}` | `{{ProjectPage}}` (layout) | Agregado, una sola vez |
| `{{/projects/:id/summary}}` | `{{ProjectSummaryPage}}` | Nada extra |
| `{{/projects/:id/tasks}}` | `{{ProjectTasksPage}}` | Tareas, primera visita |
| `{{/projects/:id/tasks?modalTask=:taskId}}` | `{{TaskDetailModalWidget}}` | Tarea, si no está en estado |

## Estructura

```text
{{modulo}}/
├── ui/
│   ├── pages/      # destinos de ruta y layouts
│   └── widgets/    # piezas con negocio
├── services/       # estado y reglas
├── adapters/       # si el módulo usa integraciones externas
├── models/
├── api/            # *.api.ts y *.dto.ts
├── {{modulo}}.routes.ts
└── index.ts
```

Solo existen las carpetas que tienen archivos.

## Contrato público (`index.ts`)

Exporta únicamente:

- `routes` del módulo.
- Modelos y services que otro módulo consume: {{...}}

No exporta páginas, widgets, componentes ni `api/`.

## Estado

| Recurso | Service | Se carga en | Mutaciones |
| --- | --- | --- | --- |
| {{Project}} | `{{ProjectService}}` | `{{/projects/:id}}` | {{rename, archive}} |
| {{Task}} | `{{TaskService}}` | `{{/projects/:id/tasks}}` | {{create, complete, delete}} |

Reglas del módulo:

- {{La lista de tareas se pagina de a 20.}}
- {{El modal de tarea no recarga la lista al cerrar.}}
- {{...}}

## Widgets

| Widget | Responsabilidad | Usa |
| --- | --- | --- |
| `{{ProjectsTableWidget}}` | Lista paginada y navegación al detalle | `ProjectService` |
| `{{ProjectHeaderWidget}}` | Nombre, estado y acciones del proyecto | `ProjectService` |
| `{{TaskDetailModalWidget}}` | Detalle y edición de una tarea desde `modalTask` | `TaskService` |

## API

| Operación | Endpoint |
| --- | --- |
| Listar | `GET {{/api/projects?page=&limit=}}` |
| Detalle | `GET {{/api/projects/:id}}` |
| Actualizar | `PATCH {{/api/projects/:id}}` |
| Tareas | `GET {{/api/projects/:id/tasks}}` |

## Tests

- Service: {{`npm test modules/<modulo>`}}
- Widget: interacción principal con service falso.
- E2E: tabs y modal por URL.

## Particularidades

{{Decisiones locales: por qué un widget no se promovió, qué se dejó afuera, deuda con dueño.}}

## No hacer en este módulo

- {{Importar widgets de otro módulo.}}
- {{Pedir el proyecto en cada tab.}}
- {{...}}
