# AGENTS.md — {{PROJECT_NAME}} (frontend)

{{Una línea: qué hace la aplicación y para qué plataformas (web, mobile o ambas).}}

Este archivo es la fuente de verdad para agentes. Si algo no está acá, se deduce de
`modules/<modulo>/AGENTS.md` y de las convenciones del playbook.

## Stack

- Framework: {{Angular 19 | React 19 | React Native}}
- Lenguaje: {{TypeScript 5.x}}
- Estado: {{signals | store por módulo}}
- HTTP: {{HttpClient | fetch}}
- Navegación: {{Angular Router | React Router | React Navigation}}
- Formularios: {{typed forms | react-hook-form}}
- UI: {{design system propio | Ionic | ...}}
- Tests: {{vitest | jest}}
- Port del playbook: `docs/playbook/ports/{{port}}.md`

## Comandos

```bash
{{npm install}}
{{npm run dev}}
{{npm test}}
{{npm run test:e2e}}
{{npm run lint}}
{{npm run build}}
```

No inventar comandos nuevos sin agregarlos acá.

## Estructura

```text
src/
├── modules/<modulo>/   # dominio: ui/pages, ui/widgets, services, models, api
├── ui/components/      # design system global, sin negocio
├── platform/           # http, config, security, storage, i18n, observability
└── main.ts
```

Módulos actuales:

| Módulo | Rutas | Dueño |
| --- | --- | --- |
| `{{projects}}` | `{{/projects, /projects/:id/*}}` | {{...}} |

Para crear un módulo, copiar `docs/playbook/templates/module-AGENTS.md` a
`src/modules/<modulo>/AGENTS.md` y completar sus placeholders.

## Reglas duras

1. Un cambio toca **un módulo**. Si necesita dos, se parte.
2. Entre módulos se importa **solo** `@modules/<modulo>` (su `index.ts`).
3. Una **página** compone widgets y dispara el GET de su ruta. Sin reglas de negocio.
4. Un **widget** ejecuta negocio y mutaciones. No es destino de ruta ni compone otros widgets.
5. Un **componente** no conoce services de negocio: recibe datos y emite eventos.
6. Solo `api/` hace HTTP. Ni páginas ni widgets ni componentes.
7. El estado de negocio vive en `services/`, no en componentes.
8. Un componente = un archivo, con template y estilos inline.
9. No existe `shared/`, `common/`, `utils/` ni `helpers/`.
10. Después de una mutación **no se hace GET**: se actualiza el estado local con la respuesta.

## Dónde va el código

| Necesito… | Va en |
| --- | --- |
| Una pantalla con ruta | `modules/<m>/ui/pages/<nombre>.page.ts` |
| Un layout de tabs | `modules/<m>/ui/pages/<recurso>.page.ts` |
| Una tabla, header, modal con negocio | `modules/<m>/ui/widgets/<nombre>.widget.ts` |
| Un botón, input, badge reutilizable | `src/ui/components/<nombre>.component.ts` |
| Llamar a la API | `modules/<m>/api/<agregado>.api.ts` |
| Estado y reglas de un agregado | `modules/<m>/services/<agregado>.service.ts` |
| Integración externa (mapas, cámara, push) | `modules/<m>/adapters/<sistema>.adapter.ts` |
| Tipos de dominio | `modules/<m>/models/<agregado>.model.ts` |
| Forma cruda de la API (si difiere) | `modules/<m>/api/<agregado>.dto.ts` |
| Declarar rutas del módulo | `modules/<m>/<modulo>.routes.ts` |
| Cliente HTTP, sesión, storage | `platform/<área>/` |

Si no encaja en ninguna fila, **preguntar antes de crear una carpeta nueva**.

## Mapa de contexto

No leer el playbook completo. Para cada tarea, abrir solo lo indicado:

| Tarea | Leer |
| --- | --- |
| Crear un módulo | `docs/playbook/conventions/architecture.md` §2–3 |
| Nueva página | `docs/playbook/conventions/architecture.md` §3 |
| Nueva ruta o tab | `docs/playbook/conventions/routing.md` §2 |
| Variación de vista | `docs/playbook/conventions/routing.md` §3 |
| Modal u overlay | `docs/playbook/conventions/routing.md` §4 |
| Cargar datos | `docs/playbook/conventions/data.md` §3 |
| Mutación | `docs/playbook/conventions/data.md` §4–5 |
| Errores, 409 o forma de respuesta | `docs/playbook/conventions/http-contract.md` |
| Componente compartido | `docs/playbook/conventions/architecture.md` §3, §7 |
| Tests | `docs/playbook/conventions/testing.md` |
| Dudas de forma | `docs/playbook/examples/module-projects.md` |
| Reglas del framework | `docs/playbook/ports/{{port}}.md` |
| Decisión fuera del default | `docs/playbook/conventions/adr.md` |
| Antes de un PR | `docs/playbook/conventions/delivery.md` §7 |
| {{Tema movido de este archivo}} | `docs/agents/{{tema}}.md` |

Máximo 200 líneas. Lo que sobre se mueve a `docs/agents/<tema>.md` con una fila en esta tabla.

Regla: del playbook se abre solo lo que indica esta tabla. Si la tarea no está en la tabla
o el contexto no alcanza, preguntar en vez de leer todo. Si el stack no tiene port, borrar la fila
"Reglas del framework".

## Datos y estado

- Listas y tablas paginadas. Infinite scroll solo en selectores y autocompletados.
- Catálogos y selectores cargan al abrirse.
- `ensureLoaded()` evita peticiones duplicadas y recargas al volver a una ruta.
- El estado local es la fuente de verdad de la UI.
- `POST` inserta, `PUT`/`PATCH` reemplazan, `DELETE` elimina; siempre con la respuesta del servidor.
- Sin refetch automático. Solo `reload()` justificado.
- Abrir un modal, ordenar o filtrar no recarga.

Detalle: `docs/playbook/conventions/data.md`.
Si el proyecto no vendoriza el playbook, quitar esta línea y el mapa de contexto.

## Rutas

- Tabs = subrutas reales. La ruta padre carga el agregado una vez.
- Variación de vista = query param `?view=<vista>`; un valor desconocido se normaliza al default.
- Modal = query param `?modal<Entidad>=<id>`. Abrir y cerrar se refleja en la URL.
- El back cierra el modal y cambia de tab.
- Links profundos deben abrir el mismo estado.

Detalle: `docs/playbook/conventions/routing.md`.
Si el proyecto no vendoriza el playbook, quitar esta línea.

## Cómo trabajar

1. Orientarse con la rutina de `docs/playbook/conventions/agents-first.md` §6.
2. Hacer el cambio mínimo, con sus tests. No refactorizar de paso.
3. Ejecutar tests y lint. Reportar qué cambió, qué no y qué quedó pendiente.

Si el cambio toca más de un módulo, `platform/` o el contrato de rutas:
**explicar el plan antes de escribir código**.

## Prohibido

- HTTP o reglas de negocio en componentes.
- Duplicar en un componente el estado del service.
- Tabs o modales con estado local en vez de URL.
- Recargar datos que ya están en el estado local.
- Separar `.html` y `.scss` por componente.
- Estado global único para toda la app.
- `any`, `console.log`, `TODO` sin dueño.

## Checklist de cierre

La definición de terminado está en `docs/playbook/conventions/delivery.md` §7. Además, en este stack:

- [ ] Página, widget o componente en la carpeta correcta; sin HTTP fuera de `api/`.
- [ ] Mutación con actualización local, sin GET posterior.
- [ ] Ruta, tab, vista y modal reflejados en la URL.
