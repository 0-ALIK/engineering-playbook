# Changelog

Cambios del playbook que afectan a los proyectos que lo vendorizan. La entrada más nueva va arriba.

- `BREAKING` marca lo que obliga a cambiar código o el `AGENTS.md` de un proyecto ya iniciado.
- `scripts/sync-playbook` muestra las líneas agregadas a este archivo desde el commit registrado en
  `docs/playbook/VERSION.md` del proyecto.
- Correcciones de redacción que no cambian reglas no se registran.

## 2026-12-23

- BREAKING (backend): nuevo `concurrency.md`. La condición de una escritura va en el `where` de la misma
  sentencia; 0 filas se resuelve con relectura (404 o 409 con `current`). El ejemplo cambia
  `updateStatus` por `transitionStatus(id, organizationId, from, to)`.
- base: `http-contract.md` §7 agrega `Idempotency-Key`, obligatorio solo con efecto externo o
  clientes que reintentan solos. Sin `version` en un recurso que la exige, 422.
- backend: el `AGENTS.md` de módulo agrega la sección "Concurrencia"; un error `conflict` puede
  llevar `current`.
- frontend: sin doble envío mientras una mutación está en vuelo.

## 2026-12-18

- BREAKING (base): nuevo `http-contract.md`. JSON en camelCase, DTOs de salida obligatorios con mapper
  explícito, paginación `page`/`limit`/`total`, envelope de error `{ error: { code, message, requestId } }`
  y 409 con `error.current`.
- BREAKING (base): `AGENTS.md` raíz máximo 200 líneas y de módulo máximo 150. El detalle que sobra va a
  `docs/agents/<tema>.md` con una fila en el mapa de contexto.
- BREAKING (backend): los errores de dominio llevan `kind` (`not_found`, `conflict`, `invalid`,
  `forbidden`) en vez de status HTTP; `platform/errors/http-status.ts` traduce `kind → status`.
- BREAKING (backend): las primitives MCP se registran en `modules/<modulo>/<modulo>.mcp.ts`; el
  `index.ts` del módulo ya no exporta `*Mcp`.
- BREAKING (backend): el actor (`userId`, `organizationId`, `scopes`) sale del token y llega como
  parámetro a comandos y queries; `authorId` ya no viene en el body. Autorización por capas en
  `architecture.md` §11.
- BREAKING (backend, frontend): imports con alias `@platform/*` y `@modules/<modulo>`.
- BREAKING (frontend): los DTOs pasan a `api/<agregado>.dto.ts` y los adapters a `adapters/`.
- BREAKING (frontend): `pageSize` pasa a `limit`; un 409 reemplaza la copia local con `error.current`.
- base: nuevo `adr.md` con plantilla en `docs/adr/NNNN-titulo.md`.
- base: la definición de terminado vive solo en `delivery.md` §7; las plantillas remiten ahí.
- Go: las interfaces explícitas se justifican como la aplicación de `architecture.md` §7 en Go.
- scripts: `-Mcp`/`--mcp` copia las plantillas MCP; `-InitMonorepo`/`--init-monorepo` crea el
  `AGENTS.md` raíz de un monorepo; nuevo `check-playbook`.
