# AGENTS.md — {{PROJECT_NAME}}

{{Una línea: qué hace el sistema y para quién.}}

Este archivo es la fuente de verdad para agentes. Si algo no está acá, se deduce de la estructura
(`modules/<modulo>/AGENTS.md`) y no se inventa.

## Stack

- Lenguaje: {{TypeScript 5.x / versión}}
- Runtime: {{Node 22 / Bun / .NET 9}}
- HTTP: {{Express / Fastify / NestJS / ASP.NET}}
- Base de datos: {{PostgreSQL 16}} + {{ORM/driver}}
- Validación: {{zod | class-validator + joi}}
- Tests: {{vitest | jest}}
- MCP: {{SDK oficial + stdio/HTTP | no aplica}}
- Port del playbook: `docs/playbook/ports/{{port}}.md`
- Otros: {{...}}

## Comandos

```bash
{{npm install}}
{{npm run dev}}              # desarrollo
{{npm test}}                 # unitarios
{{npm run test:integration}}
{{npm run test:e2e}}
{{npm run lint}}             # lint + tipos
{{npm run build}}
{{npm run db:migrate}}       # migraciones
{{npm run mcp}}              # (MCP) servidor MCP (stdio)
{{npm run dev:mcp}}          # (MCP) MCP en desarrollo
```

No inventar comandos nuevos sin agregarlos acá. Si el proyecto no expone MCP, borrar todo lo marcado `(MCP)`.

## Estructura

```text
src/
├── modules/<modulo>/   # un dominio por carpeta; ver AGENTS.md dentro de cada uno
├── platform/           # infraestructura compartida (DB, eventos, config, HTTP, MCP)
├── main.ts             # arranque HTTP y composición
└── mcp.ts              # (MCP) entry point MCP (proxy)
```

Módulos actuales:

| Módulo | Responsabilidad | Dueño |
| --- | --- | --- |
| `{{posts}}` | {{...}} | {{...}} |

Para crear un módulo, copiar `docs/playbook/templates/module-AGENTS.md` a
`src/modules/<modulo>/AGENTS.md` y completar sus placeholders.

## Reglas duras

1. Un cambio toca **un módulo**. Si necesita dos, se parte.
2. Entre módulos se importa **solo** `@modules/<modulo>` (su `index.ts`). Rutas profundas: prohibidas.
3. `platform/` es compartido: solo cambios aditivos y justificados.
4. Nada de lógica de negocio en controllers, repos o adaptadores.
5. Los modelos son interfaces **sin métodos**.
6. Todo input externo se valida en el borde con el schema del DTO.
7. Las librerías de terceros se usan solo donde lo permite `code-conventions.md` §11.
   El actor (usuario, organización, scopes) sale del token, nunca del body.
8. Sin contenedores de DI propios, clases base, buses de comandos ni event sourcing.
   Si el framework impone DI (NestJS), se sigue su port y se documenta acá.
9. Un archivo nuevo lleva sufijo de rol (`*.command.ts`, `*.query.ts`, `*.repo.ts`, `*.tool.ts`, …).
10. No se renombran archivos existentes para "ordenar".
11. (MCP) El MCP es un **proxy**: reenvía el bearer al API y no importa repos ni decide permisos.
12. (MCP) En stdio, stdout es el protocolo: los logs van a stderr.

Detalle y fundamentos: `docs/playbook/conventions/architecture.md`.
Si el proyecto no vendoriza el playbook, quitar esta línea y el mapa de contexto.

## Dónde va el código

| Necesito… | Va en |
| --- | --- |
| Un endpoint | `modules/<m>/<agregado>.controller.ts` |
| Escribir o modificar datos | `modules/<m>/commands/<accion>-<agregado>.command.ts` |
| Leer o listar datos | `modules/<m>/queries/<accion>-<agregado>.query.ts` |
| Regla reutilizable | `modules/<m>/services/<tema>.service.ts` |
| Llamar un API/SDK externo | `modules/<m>/adapters/<sistema>.adapter.ts` |
| Persistir el agregado | `modules/<m>/<agregado>.repo.ts` |
| Consulta optimizada o de pantalla | `modules/<m>/<agregado>.read-repo.ts` |
| Contrato de entrada/salida | `modules/<m>/dtos/<accion>-<agregado>.dto.ts` |
| Avisar que algo pasó | `modules/<m>/<agregado>.events.ts` |
| Reaccionar a un evento | `modules/<m>/listeners/<reaccion>.listener.ts` |
| Tablas del agregado (ORM) | `modules/<m>/<agregado>.table.ts` |
| Tipos del dominio | `modules/<m>/<agregado>.models.ts` |
| Error propio del módulo | `modules/<m>/<agregado>.errors.ts` |
| (MCP) Exponer un caso de uso por MCP | `modules/<m>/mcp/<accion>-<agregado>.tool.ts` |
| (MCP) Exponer una entidad de solo lectura por MCP | `modules/<m>/mcp/<agregado>.resource.ts` |
| (MCP) Instrucción reutilizable MCP | `modules/<m>/mcp/<accion>-<agregado>.prompt.ts` |
| (MCP) Registrar las primitives MCP del módulo | `modules/<m>/<modulo>.mcp.ts` |
| (MCP) Servidor MCP, registry y transportes | `platform/mcp/` |
| Config, DB, log, HTTP base | `platform/<area>/` |
| Algo que usan varios módulos y no decide nada | `platform/<area>/` |
| Transporte de email/SMS/push | `platform/messaging/<canal>.adapter.ts` |

Si no encaja en ninguna fila, **preguntar antes de crear una carpeta nueva**.
No hay `shared/`, `common/`, `utils/` ni `helpers/`: lo compartido es `platform/`.

## Mapa de contexto

No leer el playbook completo. Para cada tarea, abrir solo lo indicado:

| Tarea | Leer |
| --- | --- |
| Crear un módulo | `docs/playbook/conventions/architecture.md` §4–5 |
| Agregar un comando o query | `docs/playbook/conventions/architecture.md` §7 |
| Persistencia, transacciones o migración | `docs/playbook/conventions/architecture.md` §10, §13 |
| Eventos o listeners | `docs/playbook/conventions/architecture.md` §12 |
| Autorización: scopes, organización, ownership | `docs/playbook/conventions/architecture.md` §11 |
| Respuesta, errores o paginación de un endpoint | `docs/playbook/conventions/http-contract.md` |
| DTOs, validación o errores | `docs/playbook/conventions/code-conventions.md` §4–6 |
| (MCP) Tool, resource o prompt MCP | `docs/playbook/conventions/mcp.md` |
| Tests | `docs/playbook/conventions/testing.md` |
| Decisión fuera del default | `docs/playbook/conventions/adr.md` |
| Antes de un PR | `docs/playbook/conventions/delivery.md` §7 |
| Dudas de forma | `docs/playbook/examples/module-posts.md` |
| Reglas del framework | `docs/playbook/ports/{{port}}.md` |

Regla: del playbook se abre solo lo que indica esta tabla. Si la tarea no está en la tabla
o el contexto no alcanza, preguntar en vez de leer todo. Si el stack no tiene port, borrar la fila
"Reglas del framework".

## Convenciones de código

- Archivos `kebab-case` con sufijo; tipos `PascalCase`; funciones `camelCase`.
- Un archivo, un rol, un símbolo principal. Excepción: `<agregado>.events.ts` y
  `<agregado>.errors.ts` agrupan por agregado. ≤ 300 líneas por archivo.
- Comandos y queries son funciones: reciben un DTO, devuelven un DTO. Si el port del framework
  usa clases con `execute()`, se sigue esa forma.
- Repos: funciones con nombre explícito (`insertPost`, `addPhoto`). Sin repositorios genéricos.
- Errores de dominio con `code` estable y `kind`; el status HTTP lo decide `platform/errors`.
- Sin `any`, sin `console.log`.
- Fechas `Date` en el dominio, ISO 8601 en el borde. IDs `string`.

## Cómo trabajar

1. Leer este archivo y el `AGENTS.md` del módulo afectado.
2. Ubicar el archivo por sufijo con `grep`; leer el test más cercano.
3. Hacer el cambio mínimo. No refactorizar de paso.
4. Agregar o ajustar tests en el nivel adecuado.
5. Ejecutar tests y lint.
6. Reportar: qué cambió, qué no, y qué quedó pendiente.

Si el cambio requiere tocar más de un módulo, `platform/` o el esquema de base de datos:
**explicar el plan antes de escribir código**.

## Tests

- Unitarios junto al archivo: `<nombre>.test.ts`.
- Integración en `tests/integration/<modulo>/`; e2e en `tests/e2e/`.
- Cada regla de negocio tiene un test. No se persigue cobertura numérica.
- (MCP) Contrato de tools/resources/prompts y matriz de auth.
- Sin red, sin `sleep`, sin DB de desarrollo en tests.

## Prohibido

- Importar internals de otro módulo.
- Poner reglas de negocio en controllers o repos.
- (MCP) Usar una service account en el MCP o exponer CRUD genérico.
- Agregar dependencias sin justificar en el PR.
- Editar migraciones ya aplicadas o código generado.
- Dejar `TODO` sin dueño, código comentado o `console.log`.
- Crear abstracciones "por si acaso".
- Crear carpetas `utils/`, `helpers/`, `shared/` o `common/` (lo compartido es `platform/`).

## Checklist de cierre

La definición de terminado está en `docs/playbook/conventions/delivery.md` §7. Además, en este stack:

- [ ] Cada ruta declara sus scopes y el actor sale del token.
- [ ] Las respuestas son DTOs de salida con mapper explícito (sin filas ni spread).
- [ ] (MCP) Las primitives nuevas están registradas en `<modulo>.mcp.ts`.
