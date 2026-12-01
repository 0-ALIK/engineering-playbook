# AGENTS.md — Módulo {{module}} (Go)

{{Una frase: qué problema del negocio resuelve este package y qué NO resuelve.}}

## Antes de tocar

1. Leer el `AGENTS.md` raíz (mapa de contexto).
2. Leer este archivo.
3. Abrir solo el archivo más cercano al cambio y su test.

No hace falta leer el playbook completo ni el resto del módulo.

## Agregado principal

- Entidad: `{{Aggregate}}` (`internal/{{module}}/{{aggregate}}_models.go`)
- Identidad: `{{id: string (UUID)}}`
- Estados válidos: {{`draft` → `published`; desde `published` no se vuelve}}

## Estructura

```text
internal/{{module}}/                 # package {{module}}
├── {{aggregate}}_models.go
├── {{aggregate}}_contract.go
├── {{aggregate}}_dto.go
├── {{action}}_command.go
├── {{action}}_query.go
├── {{aggregate}}_service.go
├── {{aggregate}}_repository.go
├── {{aggregate}}_read_repository.go
├── {{aggregate}}_handler.go
├── {{aggregate}}_errors.go
├── {{aggregate}}_events.go
├── {{reaction}}_listener.go
├── {{action}}_mcp_tool.go
├── {{aggregate}}_mcp_resource.go
├── {{action}}_mcp_prompt.go
└── {{action}}_test.go
```

Todo el módulo es **un solo package**. No se crean subdirectorios `commands/`, `queries/` ni `dtos/`.

## Contrato público

El package `{{module}}` exporta:

- Handlers y `RegisterRoutes(mux *http.ServeMux)`: {{...}}
- Casos de uso: {{CreatePost, GetPost}}
- Modelos, DTOs e interfaces que otro módulo consume: {{...}}
- `RegisterPostListeners(bus)`: {{...}}
- `Register...MCP(server, api)`: {{...}}

Otros módulos importan **solo** `app/internal/{{module}}`. No existe un subpaquete al que importar.
Consumen casos de uso, DTOs y eventos; no importan handlers ni repositorios.

## Depende de

| Package / sistema | Para qué | Vía |
| --- | --- | --- |
| `app/internal/{{other}}` | {{...}} | Contrato del package |
| `{{system}}` | {{subir archivos}} | `{{system}}_adapter.go` |
| `app/internal/platform/{{area}}` | {{persistencia}} | `platform/{{area}}` |

## Tablas propias

| Tabla | Descripción |
| --- | --- |
| `{{posts}}` | {{...}} |

No se leen ni escriben tablas de otros módulos.

## MCP

| Primitiva | Archivo | Nombre | Scopes |
| --- | --- | --- | --- |
| Tool | `{{action}}_mcp_tool.go` | `{{module}}_{{action}}` | `{{module}}:read` |
| Resource | `{{aggregate}}_mcp_resource.go` | `app://{{module}}/{{aggregate}}/{id}` | `{{module}}:read` |
| Prompt | `{{action}}_mcp_prompt.go` | `{{module}}_{{action}}` | `{{module}}:read` |

- Las primitives llaman al API client con el bearer; no importan repos ni DB.
- Se registran en `cmd/mcp/main.go`; el package solo exporta las definiciones.

## Reglas de negocio

- {{Un post no se publica sin al menos una foto.}}
- {{...}}

Cada regla tiene un test table-driven.

## Tests

- Unitarios: {{`go test ./internal/{{module}}/...`}}
- Integración: {{`go test -race ./internal/{{module}}/...`}}
- Handlers: `httptest` y repositorio falso.

## Particularidades

{{Decisiones locales: por qué el módulo es un package, qué se dejó afuera, deuda con dueño.}}

## No hacer en este módulo

- {{Crear subdirectorios `commands/`, `queries/` o `dtos/` dentro del módulo.}}
- {{Importar `internal/{{module}}` desde otro módulo esperando subpaquetes.}}
- {{Poner SQL en un handler o reglas en un repositorio.}}
- {{Importar repos o DB desde una tool MCP.}}
- {{...}}
