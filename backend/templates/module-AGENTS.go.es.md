# AGENTS.md — Módulo {{modulo}} (Go)

{{Una frase: qué problema del negocio resuelve este package y qué NO resuelve.}}

## Antes de tocar

1. Leer el `AGENTS.md` raíz (mapa de contexto).
2. Leer este archivo.
3. Abrir solo el archivo más cercano al cambio y su test.

No hace falta leer el playbook completo ni el resto del módulo.

Máximo 150 líneas. Si crece, el detalle va a `docs/agents/{{modulo}}-<tema>.md` con una fila en el mapa
de contexto del `AGENTS.md` raíz.

## Agregado principal

- Entidad: `{{Agregado}}` (`internal/{{modulo}}/{{agregado}}_models.go`)
- Identidad: `{{id: string (UUID)}}`
- Estados válidos: {{`draft` → `published`; desde `published` no se vuelve}}

## Estructura

```text
internal/{{modulo}}/                 # package {{modulo}}
├── {{agregado}}_models.go
├── {{agregado}}_contract.go
├── {{agregado}}_dto.go
├── {{accion}}_command.go
├── {{accion}}_query.go
├── {{agregado}}_service.go
├── {{agregado}}_repository.go
├── {{agregado}}_read_repository.go
├── {{agregado}}_handler.go
├── {{agregado}}_errors.go
├── {{agregado}}_events.go
├── {{reaccion}}_listener.go
├── {{accion}}_mcp_tool.go
├── {{agregado}}_mcp_resource.go
├── {{accion}}_mcp_prompt.go
└── {{accion}}_test.go
```

Todo el módulo es **un solo package**. No se crean subdirectorios `commands/`, `queries/` ni `dtos/`.

## Contrato público

El package `{{modulo}}` exporta:

- Handlers y `RegisterRoutes(mux *http.ServeMux)`: {{...}}
- Casos de uso: {{CreatePost, GetPost}}
- Modelos, DTOs e interfaces que otro módulo consume: {{...}}
- `RegisterPostListeners(bus)`: {{...}}
- `Register...MCP(server, api)`: {{...}}

Otros módulos importan **solo** `app/internal/{{modulo}}`. No existe un subpaquete al que importar.
Consumen casos de uso, DTOs y eventos; no importan handlers ni repositorios.

## Depende de

| Package / sistema | Para qué | Vía |
| --- | --- | --- |
| `app/internal/{{otro}}` | {{...}} | Contrato del package |
| `{{sistema}}` | {{subir archivos}} | `{{sistema}}_adapter.go` |
| `app/internal/platform/{{area}}` | {{persistencia}} | `platform/{{area}}` |

## Tablas propias

| Tabla | Descripción |
| --- | --- |
| `{{posts}}` | {{...}} |

No se leen ni escriben tablas de otros módulos.

## Concurrencia

| Escritura | Técnica (ver `docs/playbook/conventions/concurrency.md`) |
| --- | --- |
| {{Publicar post}} | {{`update … where status = 'draft'`}} |
| {{Editar post}} | {{`version`}} |
| {{Crear con slug}} | {{`unique (organization_id, slug)`}} |

Recursos con `version`: {{ninguno}}. Operaciones con `Idempotency-Key`: {{ninguna}}.

## MCP

Solo si el módulo expone MCP; si no, borrar esta sección.

| Primitiva | Archivo | Nombre | Scopes |
| --- | --- | --- | --- |
| Tool | `{{accion}}_mcp_tool.go` | `{{modulo}}_{{accion}}` | `{{modulo}}:read` |
| Resource | `{{agregado}}_mcp_resource.go` | `app://{{modulo}}/{{agregado}}/{id}` | `{{modulo}}:read` |
| Prompt | `{{accion}}_mcp_prompt.go` | `{{modulo}}_{{accion}}` | `{{modulo}}:read` |

- Las primitives llaman al API client con el bearer; no importan repos ni DB.
- Se registran en `cmd/mcp/main.go`; el package solo exporta las definiciones.

## Reglas de negocio

- {{Un post no se publica sin al menos una foto.}}
- {{...}}

Cada regla tiene un test table-driven.

## Tests

- Unitarios: {{`go test ./internal/{{modulo}}/...`}}
- Integración: {{`go test -race ./internal/{{modulo}}/...`}}
- Handlers: `httptest` y repositorio falso.

## Particularidades

{{Decisiones locales: por qué el módulo es un package, qué se dejó afuera, deuda con dueño.}}

## No hacer en este módulo

- {{Crear subdirectorios `commands/`, `queries/` o `dtos/` dentro del módulo.}}
- {{Importar `internal/{{modulo}}` desde otro módulo esperando subpaquetes.}}
- {{Poner SQL en un handler o reglas en un repositorio.}}
- {{Importar repos o DB desde una tool MCP.}}
- {{...}}
