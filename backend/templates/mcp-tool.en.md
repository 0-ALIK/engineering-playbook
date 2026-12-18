# Template: MCP tool

```ts
// modules/{{module}}/mcp/{{action}}-{{aggregate}}.tool.ts
import { defineTool } from '@platform/mcp/define-tool';
import { ok } from '@platform/mcp/result';

export const {{symbol}}Tool = defineTool({
  name: '{{module}}_{{action}}',
  title: '{{Title}}',
  description:
    '{{What it does, when to use it and what it returns. State whether it is read-only.}}',
  input: {{schema}},
  requiredScopes: ['{{module}}:read'],
  annotations: {
    readOnlyHint: {{true|false}},
    destructiveHint: false,
    idempotentHint: {{true|false}},
  },
  handler: async (input, ctx) => {
    const result = await ctx.api.{{module}}.{{action}}(input, ctx.token);
    return ok(result, { summary: true });
  },
});
```

- Replace `{{schema}}` with the input schema.
- If it writes, adjust `readOnlyHint`, `idempotentHint` and `requiredScopes`.
- The handler imports no repos, DB or commands: only `ctx.api`.
- Register the tool in `modules/{{module}}/{{module}}.mcp.ts`.
