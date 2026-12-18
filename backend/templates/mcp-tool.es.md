# Plantilla: tool MCP

```ts
// modules/{{modulo}}/mcp/{{accion}}-{{agregado}}.tool.ts
import { defineTool } from '@platform/mcp/define-tool';
import { ok } from '@platform/mcp/result';

export const {{simbolo}}Tool = defineTool({
  name: '{{modulo}}_{{accion}}',
  title: '{{Titulo}}',
  description:
    '{{Qué hace, cuándo usarla y qué devuelve. Indica si es read-only.}}',
  input: {{schema}},
  requiredScopes: ['{{modulo}}:read'],
  annotations: {
    readOnlyHint: {{true|false}},
    destructiveHint: false,
    idempotentHint: {{true|false}},
  },
  handler: async (input, ctx) => {
    const result = await ctx.api.{{modulo}}.{{accion}}(input, ctx.token);
    return ok(result, { summary: true });
  },
});
```

- Reemplazar `{{schema}}` por el schema de entrada.
- Si escribe, ajustar `readOnlyHint`, `idempotentHint` y `requiredScopes`.
- El handler no importa repos, DB ni comandos: solo `ctx.api`.
- Registrar la tool en `modules/{{modulo}}/{{modulo}}.mcp.ts`.
