# Template: MCP resource

```ts
// modules/{{module}}/mcp/{{aggregate}}.resource.ts
import { defineResource } from '@platform/mcp/define-resource';
import { resourceJson } from '@platform/mcp/result';

export const {{aggregate}}Resource = defineResource({
  uri: 'app://{{module}}/{{aggregate}}/{id}',
  name: '{{Title}}',
  description: '{{What it represents and when to request it. Read-only.}}',
  mimeType: 'application/json',
  requiredScopes: ['{{module}}:read'],
  handler: async (params, ctx) => {
    const entity = await ctx.api.{{module}}.get(params.id, ctx.token);
    return resourceJson(`app://{{module}}/{{aggregate}}/${params.id}`, entity);
  },
});
```

- Stable URI and no filesystem paths.
- Read-only: if it changes state, it is a tool.
- If the content is large, return a summary or paginate.
- Register the resource in `modules/{{module}}/{{module}}.mcp.ts`.
