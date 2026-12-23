# MCP

Cómo exponer el backend por Model Context Protocol. Aplica a tools, resources y prompts.
El MCP es un **borde de entrada**, no una capa de negocio.

## 1. Topología: proxy

```text
Agente ──Bearer──► MCP Server ──mismo Bearer──► API principal
                                                   │
                                                   ├─ identidad
                                                   ├─ scopes
                                                   ├─ organización
                                                   ├─ ownership
                                                   └─ ejecuta o 403/404
```

- El MCP vive en el mismo repo, como entry point separado: `src/mcp.ts`.
- No importa la capa de dominio de los módulos (`commands`, `queries`, `repo`): solo el registro
  `<modulo>.mcp.ts` de cada módulo.
- No accede a la base de datos. Usa `platform/http/api-client`.
- Cada handler reenvía el token del cliente. No existe una service account del MCP.
- El API es el único punto de decisión y enforcement (PDP/PEP).
- El modo embebido —llamar comandos directamente— no es el default: exige autorización compartida
  y le da al MCP acceso a la base.

## 2. Estructura

```text
src/
├── modules/<modulo>/mcp/
│   ├── list-<agregado>.tool.ts
│   ├── <agregado>.resource.ts
│   └── summarize-<agregado>.prompt.ts
├── modules/<modulo>/<modulo>.mcp.ts
├── platform/mcp/
│   ├── define-tool.ts
│   ├── define-resource.ts
│   ├── define-prompt.ts
│   ├── server.ts
│   ├── registry.ts
│   ├── transport.ts
│   ├── auth.ts
│   ├── result.ts
│   ├── errors.ts
│   └── audit.ts
├── platform/http/api-client.ts
└── mcp.ts
```

- `modules/<m>/mcp/` y `<modulo>.mcp.ts` son opcionales: existen solo si el módulo expone primitives.
- `platform/mcp/` no conoce dominios ni importa `modules/`.
- `src/mcp.ts` compone y arranca; no contiene lógica.
- Una tool, resource o prompt por archivo, con sufijo de rol.
- Si el lenguaje organiza el módulo de otra forma (un package por módulo), el port del stack define
  dónde viven las primitives y el registro.

## 3. Autenticación

| Paso | Responsable | Acción |
| --- | --- | --- |
| 1 | API / Identity | El usuario crea una API key o autoriza una integración OAuth y elige scopes |
| 2 | Usuario | Conecta el agente al MCP con esa credencial |
| 3 | Agente → MCP | Envía `Authorization: Bearer <token>` |
| 4 | MCP | Valida presencia y formato, y reenvía el mismo header al API |
| 5 | API | Valida firma/expiración, identidad, scopes, organización y ownership |
| 6 | API | Ejecuta la operación o responde 401/403/404 |
| 7 | MCP | Traduce la respuesta a un resultado MCP o a `isError` |

### Credenciales

| Tipo | Uso | Reglas |
| --- | --- | --- |
| API key | Integraciones simples y agentes locales | Se muestra una vez; se guarda hasheada con prefijo y últimos 4; scopes, organización, expiración y revocación |
| OAuth authorization code + PKCE | Integración autorizada por un usuario | Consentimiento con scopes; access token corto; el refresh token lo guarda el cliente, no el MCP |
| OAuth client credentials | Machine-to-machine | Sin usuario; scopes limitados; auditoría por `client_id` |

La gestión de API keys y grants OAuth vive en el módulo de identidad; el MCP no emite, revoca ni
almacena credenciales.

- Header único: `Authorization: Bearer <token>` para API keys y OAuth.
- Cada primitive declara `requiredScopes`.
- Scopes con formato `recurso:accion`: `projects:read`, `projects:write`, `projects:delete`.
- Sin wildcards por defecto. `projects:*` solo para un rol admin explícito.
- El MCP puede consultar `GET /auth/me` al iniciar la sesión para obtener actor, organización y
  scopes, y filtrar `tools/list`. Eso es UX: el API revalida en cada llamada.

### Reglas de seguridad

- El MCP no decide permisos ni cachea decisiones de autorización.
- Nunca usa una credencial distinta a la del cliente.
- Nunca reintenta con otra credencial después de un 401 o 403.
- No loguea, persiste ni devuelve el token.
- `tenantId`, `userId`, `role` y `organizationId` no son parámetros de tools: salen del token.
- 401 = no autenticado o token inválido/expirado.
- 403 = autenticado sin el scope requerido.
- 404 = recurso inexistente o de otra organización, para no revelar existencia.
- La política de 404 pertenece al API; el MCP solo la propaga.

## 4. Tools

```text
modules/projects/mcp/list-projects.tool.ts
```

```ts
export const listProjectsTool = defineTool({
  name: 'projects_list',
  title: 'List projects',
  description:
    'Lists projects with page/limit pagination. Use it to find a project id before calling projects_get. ' +
    'Read-only. Returns id, name, status and updatedAt.',
  input: listProjectsSchema,
  requiredScopes: ['projects:read'],
  annotations: { readOnlyHint: true },
  handler: async (input, ctx) => {
    const page = await ctx.api.projects.list(input, ctx.token);
    return ok(page, { summary: true });
  },
});
```

- Nombre estable `<modulo>_<accion>` en `snake_case`.
- Descripción para un LLM: qué hace, cuándo usarla, qué devuelve y qué efectos tiene.
- `input` validado en el borde; el handler no revalida.
- El handler llama al API client con `ctx.token`; no importa repos, ORM ni comandos.
- Anotaciones: `readOnlyHint`, `destructiveHint`, `idempotentHint`, `openWorldHint`.
- Una tool de escritura que el cliente puede reintentar recibe `idempotencyKey` en el input y lo
  reenvía al API como header `Idempotency-Key` (ver `http-contract.md` §7).
- Acciones destructivas: `destructiveHint: true`, confirmación explícita y auditoría.
- No se expone CRUD genérico por tabla. Se expone un caso de uso curado.

## 5. Resources

```text
modules/projects/mcp/project.resource.ts
```

- URI estable: `app://<modulo>/<agregado>/{id}`. Nunca `file://` ni rutas internas.
- Solo lectura. Si modifica estado, es una tool.
- Devuelve `contents` con `uri`, `mimeType` y `text`.
- `mimeType`: `application/json` para entidades, `text/markdown` para documentos.
- Requiere scopes como cualquier tool.
- El handler llama al API client; no lee la base directamente.
- Tamaño acotado; si el recurso es grande, se pagina o se devuelve un resumen.

## 6. Prompts

```text
modules/projects/mcp/summarize-project.prompt.ts
```

- Opcionales. Se agregan solo cuando aportan una instrucción reutilizable.
- Nombre estable `<modulo>_<accion>`.
- Declaran argumentos con schema y devuelven `messages`.
- No ejecutan tools, no tienen efectos y no contienen secretos.
- No reemplazan reglas de negocio: son contenido/UX para el agente.
- Se versionan igual que tools y resources.

## 7. Registro

```ts
// modules/projects/projects.mcp.ts
import { listProjectsTool } from './mcp/list-projects.tool';
import { getProjectTool } from './mcp/get-project.tool';
import { projectResource } from './mcp/project.resource';
import { summarizeProjectPrompt } from './mcp/summarize-project.prompt';

export const projectsMcp = {
  tools: [listProjectsTool, getProjectTool],
  resources: [projectResource],
  prompts: [summarizeProjectPrompt],
};
```

- `src/mcp.ts` importa `@modules/projects/projects.mcp`: es la única excepción al import por
  `index.ts`. El `index.ts` del módulo **no** re-exporta `projectsMcp`, porque arrastraría comandos y DB.
- `platform/mcp/registry.ts` valida nombres únicos y registra las tres colecciones.
- `src/mcp.ts` compone los módulos y arranca el transporte.
- Una tool no se registra dos veces, ni con el mismo nombre en módulos distintos.

## 8. Salidas y contexto

El MCP alimenta a un LLM: la salida es contexto y se paga en tokens.

- Resumen por defecto; `detail: 'full'` explícito.
- Listas paginadas con `page`/`limit` del API (`http-contract.md` §3): default 20, máximo 100.
- Fechas ISO 8601, IDs estables, enums cerrados.
- Sin campos internos, binarios, HTML ni Markdown decorativo.
- Textos largos truncados con `truncated: true`.
- Un catálogo de 15 tools cuesta menos que uno de 60: curar, no generar CRUD automático.

## 9. Errores

| API | MCP |
| --- | --- |
| 401 | `isError` con código `AUTH_REQUIRED` |
| 403 | `isError` con código `FORBIDDEN` |
| 404 | `isError` con código `NOT_FOUND` |
| 409 | `isError` con código `CONFLICT` |
| 422 | `isError` con código `VALIDATION_ERROR` |
| 429 | `isError` con código `RATE_LIMITED` |
| 5xx | `isError` con código `UPSTREAM_ERROR` |

- No se devuelven stack traces, SQL, rutas internas ni detalles de autorización.
- Un error esperable no se loguea como excepción; se loguea como resultado.
- El MCP no oculta un 403 como 404: propaga el contrato del API.

## 10. Transporte

- `stdio` por defecto para agentes locales.
- En stdio, **stdout es el protocolo**: los logs van a stderr. Un `console.log` rompe la sesión.
- `Streamable HTTP` opcional para agentes remotos: bearer en cada request, sesiones, health check.
- El API es el authorization/resource server; el MCP no emite tokens.
- Si el cliente HTTP exige metadata OAuth, se publica `/.well-known/oauth-protected-resource`
  apuntando al API.
- Cierre ordenado: cancelar requests en vuelo y cerrar el transporte.

## 11. Observabilidad y auditoría

- Log estructurado por llamada: `tool`, `actor`, `organizationId`, `requestId`, duración, estado.
- Nunca loguear el token, el body completo ni datos personales innecesarios.
- Auditoría en el API y en el MCP: son dos capas distintas.
- Métricas, si el proyecto ya las tiene: llamadas por tool, errores por código, latencia y tokens de salida.
- El `requestId` se propaga al API para correlacionar ambas capas.

## 12. Versionado

- El nombre y el schema de una tool, resource o prompt son un contrato.
- Cambios aditivos: campos opcionales o nuevas primitives.
- Ruptura: nueva versión del nombre (`projects_list_v2`) y período de convivencia.
- Snapshot de `tools/list`, `resources/list` y `prompts/list` en tests de contrato.
- Una primitive deprecada se marca en la descripción y se elimina después de la ventana acordada.

## 13. Testing

- Unitario del handler con un API client falso: verifica input, scope y salida.
- Contrato: nombres únicos, descripciones no vacías, schemas válidos y snapshot.
- Proxy: el handler reenvía exactamente el bearer y no usa otra credencial.
- Matriz de auth: sin token, inválido, expirado, sin scope, organización ajena, recurso ajeno, válido.
- Integración: cliente MCP real con transporte en memoria (`initialize`, `tools/call`).
- Recursos y prompts: lectura/render con scopes correctos.
- stdio: subproceso que arranca, responde `initialize` y no escribe nada más en stdout.

## 14. Checklist

- [ ] La tool llama al API client; no importa repos, DB ni comandos.
- [ ] Tiene nombre único, descripción y scopes.
- [ ] El bearer se reenvía sin transformar.
- [ ] No se loguea ni persiste el token.
- [ ] Las listas paginan y las salidas son compactas.
- [ ] Los errores se mapean a códigos MCP.
- [ ] Hay test de contrato y de auth.
- [ ] `AGENTS.md` del módulo documenta las primitives.

## 15. Qué no se hace

- MCP embebido sin una capa de autorización compartida.
- Service account con permisos amplios.
- Tools que exponen SQL, shell, filesystem o CRUD genérico.
- `tenantId`, `userId` o `role` como parámetros de una tool.
- Cachear decisiones de autorización en el MCP.
- Escribir logs en stdout cuando el transporte es stdio.
- Devolver errores internos, tokens o campos privados.
