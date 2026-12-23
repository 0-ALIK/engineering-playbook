# AGENTS.md — Módulo {{modulo}}

{{Una frase: qué problema del negocio resuelve este módulo y qué NO resuelve.}}

## Antes de tocar

1. Leer el `AGENTS.md` raíz (mapa de contexto).
2. Leer este archivo.
3. Abrir solo el archivo más cercano al cambio y su test.

No hace falta leer el playbook completo ni el resto del módulo.

Máximo 150 líneas. Si crece, el detalle va a `docs/agents/{{modulo}}-<tema>.md` con una fila en el mapa
de contexto del `AGENTS.md` raíz.

## Agregado principal

- Entidad: `{{Post}}` (`{{post.models.ts}}`)
- Identidad: `{{id: string (UUID)}}`
- Estados válidos: {{`draft` → `published`; desde `published` no se vuelve}}

## Estructura

```text
{{modulo}}/
├── commands/     # casos de uso de escritura
├── queries/      # casos de uso de lectura
├── dtos/         # contratos del borde
├── services/     # reglas reutilizables
├── adapters/     # integraciones externas
├── mcp/          # tools, resources y prompts MCP (opcional)
├── listeners/    # a lo que reacciona
├── {{agregado}}.models.ts
├── {{agregado}}.table.ts     # si hay ORM
├── {{agregado}}.events.ts
├── {{agregado}}.repo.ts
├── {{agregado}}.read-repo.ts
├── {{agregado}}.errors.ts
├── {{agregado}}.controller.ts
├── {{modulo}}.mcp.ts           # registro MCP (opcional)
└── index.ts      # contrato público
```

Solo existen las carpetas que tienen archivos.

## Contrato público (`index.ts`)

Exporta únicamente:

- Comandos/queries que otros módulos invocan: {{...}}
- DTOs de esos casos de uso: {{...}}
- Eventos publicados: {{...}}
- Registro de listeners (`registerListeners(bus)`), solo si el módulo reacciona a eventos.

No exporta modelos internos, repos, servicios ni adaptadores.

## Depende de

| Módulo / sistema | Para qué | Vía (contrato de módulo o `platform/`) |
| --- | --- | --- |
| {{billing}} | {{...}} | {{evento `InvoicePaidEvent`}} |
| {{image-storage}} | {{subir fotos}} | `adapters/image-storage.adapter.ts` |
| {{PostgreSQL}} | {{persistencia}} | `platform/database/` |

## MCP

Solo si el módulo expone MCP; si no, borrar esta sección.

| Primitiva | Archivo | Nombre | Scopes |
| --- | --- | --- | --- |
| Tool | `mcp/{{accion}}-{{agregado}}.tool.ts` | `{{modulo}}_{{accion}}` | `{{modulo}}:read` |
| Resource | `mcp/{{agregado}}.resource.ts` | `app://{{modulo}}/{{agregado}}/{id}` | `{{modulo}}:read` |
| Prompt | `mcp/{{accion}}-{{agregado}}.prompt.ts` | `{{modulo}}_{{accion}}` | `{{modulo}}:read` |

- Las primitives llaman al API client con el token; no importan repos ni DB.
- Se listan en `{{modulo}}.mcp.ts` como `{{modulo}}Mcp`; lo importa `src/mcp.ts`. El `index.ts` no las exporta.

## Tablas propias

| Tabla | Descripción |
| --- | --- |
| `{{posts}}` | {{...}} |
| `{{post_photos}}` | {{...}} |

No se leen ni escriben tablas de otros módulos. Si hace falta un dato ajeno, se consume un evento
o se usa una query pública del otro módulo.

## Concurrencia

| Escritura | Técnica (ver `docs/playbook/conventions/concurrency.md`) |
| --- | --- |
| {{Publicar post}} | {{`update … where status = 'draft'`}} |
| {{Editar post}} | {{`version`}} |
| {{Crear con slug}} | {{`unique (organization_id, slug)`}} |

Recursos con `version`: {{ninguno}}. Operaciones con `Idempotency-Key`: {{ninguna}}.

## Reglas de negocio

- {{Un post no se publica sin al menos una foto.}}
- {{Máximo 10 fotos por post.}}
- {{...}}

Cada regla tiene test en `services/*.service.test.ts` o en el comando correspondiente.

## Eventos

| Evento | Cuándo | Consumidores |
| --- | --- | --- |
| {{`PostCreatedEvent`}} | {{al crear un post en borrador}} | {{notifications, search}} |

## Errores públicos

| Código | `kind` | Cuándo |
| --- | --- | --- |
| `{{POST_NOT_FOUND}}` | `not_found` | {{el id no existe o es de otra organización}} |
| `{{POST_ALREADY_PUBLISHED}}` | `conflict` | {{se intenta publicar dos veces}} |

## Tests

- Unitarios: {{`npm test src/modules/<modulo>`}}
- Integración: {{`npm run test:integration -- <modulo>`}}

## Particularidades

{{Decisiones locales: por qué existe un adaptador, qué se dejó afuera, deuda conocida con dueño.}}

## No hacer en este módulo

- {{Consultar tablas de `billing` directamente.}}
- {{Agregar lógica de notificación: eso vive en `notifications`.}}
- {{Importar repos o DB desde una tool MCP.}}
- {{...}}
