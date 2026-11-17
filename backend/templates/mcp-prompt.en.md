# Template: MCP prompt

```ts
// modules/{{module}}/mcp/{{action}}-{{aggregate}}.prompt.ts
import { definePrompt } from '../../platform/mcp/define-prompt';

export const {{symbol}}Prompt = definePrompt({
  name: '{{module}}_{{action}}',
  title: '{{Title}}',
  description: '{{What reusable instruction it provides and what it is for.}}',
  args: {{schema}},
  requiredScopes: ['{{module}}:read'],
  handler: async (args, ctx) => ({
    messages: [
      {
        role: 'user',
        content: {
          type: 'text',
          text: `{{Instruction with ${args}}}`,
        },
      },
    ],
  }),
});
```

- Optional: add it only when it provides a reusable instruction.
- It does not execute tools, has no effects and contains no secrets.
- It does not replace business rules.
