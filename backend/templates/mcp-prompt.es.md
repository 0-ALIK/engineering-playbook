# Plantilla: prompt MCP

```ts
// modules/{{modulo}}/mcp/{{accion}}-{{agregado}}.prompt.ts
import { definePrompt } from '../../platform/mcp/define-prompt';

export const {{simbolo}}Prompt = definePrompt({
  name: '{{modulo}}_{{accion}}',
  title: '{{Titulo}}',
  description: '{{Qué instrucción reutilizable entrega y para qué sirve.}}',
  args: {{schema}},
  requiredScopes: ['{{modulo}}:read'],
  handler: async (args, ctx) => ({
    messages: [
      {
        role: 'user',
        content: {
          type: 'text',
          text: `{{Instrucción con ${args}}}`,
        },
      },
    ],
  }),
});
```

- Opcional: se agrega solo si aporta una instrucción reutilizable.
- No ejecuta tools, no tiene efectos y no contiene secretos.
- No reemplaza reglas de negocio.
