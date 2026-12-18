# Plantilla: resource MCP

```ts
// modules/{{modulo}}/mcp/{{agregado}}.resource.ts
import { defineResource } from '@platform/mcp/define-resource';
import { resourceJson } from '@platform/mcp/result';

export const {{agregado}}Resource = defineResource({
  uri: 'app://{{modulo}}/{{agregado}}/{id}',
  name: '{{Titulo}}',
  description: '{{Qué representa y cuándo pedirlo. Solo lectura.}}',
  mimeType: 'application/json',
  requiredScopes: ['{{modulo}}:read'],
  handler: async (params, ctx) => {
    const entity = await ctx.api.{{modulo}}.get(params.id, ctx.token);
    return resourceJson(`app://{{modulo}}/{{agregado}}/${params.id}`, entity);
  },
});
```

- URI estable y sin rutas del filesystem.
- Solo lectura: si modifica estado, es una tool.
- Si el contenido es grande, devolver un resumen o paginar.
- Registrar el resource en `modules/{{modulo}}/{{modulo}}.mcp.ts`.
