# AGENTS.md — {{PROJECT_NAME}} (Go)

{{Una línea: qué hace el sistema y para quién.}}

Este archivo es la fuente de verdad para agentes. Si algo no está acá, se deduce de la estructura
(`internal/<modulo>/AGENTS.md`) y del port de Go.

## Stack

- Lenguaje: {{Go 1.22+}}
- HTTP: `net/http` + `http.ServeMux`
- Base de datos: {{PostgreSQL 16}} + `pgx/v5`
- Logs: `log/slog`
- IDs: `github.com/google/uuid`
- (MCP) MCP: `github.com/mark3labs/mcp-go`, encapsulado en `platform/mcp`
- Tests: `testing` + `net/http/httptest`
- Port del playbook: `docs/playbook/ports/go.md`

## Comandos

```bash
go run ./cmd/server          # API HTTP
go run ./cmd/mcp             # (MCP) MCP (stdio)
go test ./...                # unitarios
go test -race ./...          # con detector de carreras
go vet ./...                 # análisis estático
gofmt -w .                   # formato
go build ./...               # build
```

No inventar comandos nuevos sin agregarlos acá. Si el proyecto no expone MCP, borrar todo lo marcado `(MCP)`.

## Estructura

```text
cmd/
├── server/main.go           # composición raíz + HTTP
└── mcp/main.go              # (MCP) MCP proxy
internal/
├── <modulo>/                # un package por dominio, archivos planos
└── platform/                # packages de infraestructura (DB, eventos, config, HTTP, MCP)
```

Módulos actuales:

| Módulo | Package | Responsabilidad | Dueño |
| --- | --- | --- | --- |
| `{{posts}}` | `internal/{{posts}}` | {{...}} | {{...}} |

## Reglas duras

1. Un cambio toca **un package/módulo**. Si necesita dos, se parte.
2. Entre módulos se importa **solo** `internal/<modulo>`. No existen imports a `internal/<modulo>/commands` ni a otros subpaquetes por capa.
3. **Un módulo es un solo package.** No se crean `commands/`, `queries/`, `dtos/`, `services/` ni `adapters/` como subdirectorios.
4. `internal/platform` no importa módulos.
5. Sin DI container, ORM ni framework HTTP.
6. `context.Context` es el primer parámetro de comandos, queries, repos y handlers.
7. Errores envueltos con `%w`; sin `panic` en código de negocio.
8. Los modelos son structs sin métodos de negocio ni tags de transporte.
9. Todo input externo se valida en el borde con `Validate()`.
10. SQL solo en repositorios; nada de SQL en handlers o comandos.
11. (MCP) El MCP es un proxy: reenvía el bearer al API, no construye repos ni abre la DB.
12. (MCP) En stdio, stdout es el protocolo; los logs van a stderr.
13. Un archivo nuevo usa `snake_case` y el sufijo de rol.

Detalle y fundamentos: `docs/playbook/conventions/architecture.md`.
Si el proyecto no vendoriza el playbook, quitar esta línea y el mapa de contexto.

## Dónde va el código

| Necesito… | Va en |
| --- | --- |
| Un endpoint HTTP | `internal/<m>/<agregado>_handler.go` |
| Escribir o modificar datos | `internal/<m>/<accion>_command.go` |
| Leer o listar datos | `internal/<m>/<accion>_query.go` |
| Interfaces y contratos | `internal/<m>/<agregado>_contract.go` |
| Regla reutilizable | `internal/<m>/<agregado>_service.go` |
| Llamar un API/SDK externo | `internal/<m>/<sistema>_adapter.go` |
| Persistir el agregado | `internal/<m>/<agregado>_repository.go` |
| Consulta optimizada | `internal/<m>/<agregado>_read_repository.go` |
| Contrato de entrada/salida | `internal/<m>/<agregado>_dto.go` |
| Avisar que algo pasó | `internal/<m>/<agregado>_events.go` |
| Reaccionar a un evento | `internal/<m>/<reaccion>_listener.go` |
| Tipos del dominio | `internal/<m>/<agregado>_models.go` |
| Errores del módulo | `internal/<m>/<agregado>_errors.go` |
| (MCP) Tool MCP | `internal/<m>/<accion>_mcp_tool.go` |
| (MCP) Resource MCP | `internal/<m>/<agregado>_mcp_resource.go` |
| (MCP) Prompt MCP | `internal/<m>/<accion>_mcp_prompt.go` |
| DB, eventos, config, HTTP, MCP | `internal/platform/<area>/` |

Si no encaja en ninguna fila, **preguntar antes de crear un package nuevo**.

## Mapa de contexto

No leer el playbook completo. Para cada tarea, abrir solo lo indicado:

| Tarea | Leer |
| --- | --- |
| Crear un módulo | `docs/playbook/ports/go.md` §2–3 |
| Agregar un comando o query | `docs/playbook/ports/go.md` §7 |
| Handler HTTP, errores o validación | `docs/playbook/ports/go.md` §6, §8, §10 |
| Persistencia o transacción | `docs/playbook/ports/go.md` §9 |
| Eventos o listeners | `docs/playbook/ports/go.md` §11 |
| Autorización: scopes, organización, ownership | `docs/playbook/conventions/architecture.md` §11 |
| Respuesta, errores o paginación de un endpoint | `docs/playbook/conventions/http-contract.md` |
| (MCP) MCP | `docs/playbook/conventions/mcp.md` + `go.md` §13 |
| Tests | `docs/playbook/ports/go.md` §14 |
| Decisión fuera del default | `docs/playbook/conventions/adr.md` |
| Antes de un PR | `docs/playbook/conventions/delivery.md` §7 |
| Dudas de forma | `docs/playbook/examples/module-posts-go.md` |

Regla: del playbook se abre solo lo que indica esta tabla. Si la tarea no está en la tabla
o el contexto no alcanza, preguntar en vez de leer todo.

## Cómo trabajar

1. Leer este archivo y el `AGENTS.md` del módulo afectado.
2. Ubicar el archivo por sufijo y leer su test.
3. Hacer el cambio mínimo. No refactorizar de paso.
4. Agregar tests table-driven.
5. Ejecutar `gofmt`, `go vet` y `go test -race ./...`.
6. Reportar qué cambió, qué no y qué quedó pendiente.

Si el cambio toca más de un módulo, `internal/platform` o el contrato de un package:
**explicar el plan antes de escribir código**.

## Tests

- Unitarios junto al archivo: `<nombre>_test.go`.
- Integración de repos en `internal/<m>/` con Postgres efímero.
- Handlers con `httptest`.
- Cada regla de negocio tiene un test. No se persigue cobertura numérica.
- Sin red, sin `sleep`, sin DB de desarrollo.
- `go test -race ./...` en CI.

## Prohibido

- Importar subpaquetes internos de otro módulo.
- Crear packages por capa dentro de un módulo.
- Poner reglas de negocio en handlers o repos.
- (MCP) Usar una service account en el MCP o exponer CRUD genérico.
- Agregar dependencias sin justificar en el PR.
- `panic`, `init()` con lógica o variables globales mutables.
- `shared/`, `helpers/` o packages `utils`.
- Dejar `TODO` sin dueño, código comentado o `fmt.Println` de debug.

## Checklist de cierre

La definición de terminado está en `docs/playbook/conventions/delivery.md` §7. Además, en Go:

- [ ] El módulo sigue siendo un solo package, sin subdirectorios por capa.
- [ ] `context.Context` primero donde corresponde.
- [ ] Errores envueltos y mapeados con `errors.As`.
- [ ] Sin imports a subpaquetes de otros módulos.
- [ ] SQL parametrizado y transacción si hay más de una escritura.
- [ ] Cada ruta declara sus scopes y el actor sale de `security.ActorFrom`.
- [ ] `gofmt`, `go vet` y `go test -race ./...` limpios.
