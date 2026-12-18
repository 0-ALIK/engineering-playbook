# AGENTS.md — {{PROJECT_NAME}} (monorepo)

{{Una línea: qué hace el sistema y para quién.}}

Este archivo solo orienta. Las reglas de cada parte viven en su `AGENTS.md` y en su copia del
playbook (`<parte>/docs/playbook/`). Las reglas de un lado no aplican al otro.

## Partes

| Carpeta | Lado | Stack | Dueño |
| --- | --- | --- | --- |
| `{{apps/api}}` | backend | {{nestjs}} | {{...}} |
| `{{apps/web}}` | frontend | {{react}} | {{...}} |

## Comandos

```bash
{{pnpm install}}                 # instala todo el workspace
{{pnpm --filter api dev}}        # backend
{{pnpm --filter web dev}}        # frontend
{{pnpm -r test}}                 # tests de todas las partes
```

No inventar comandos nuevos sin agregarlos acá o en el `AGENTS.md` de la parte.

## Reglas duras

1. Antes de tocar una carpeta, leer su `AGENTS.md`.
2. Un cambio toca **una parte**. Si necesita backend y frontend, se parte en dos PRs: primero el
   contrato en backend, después el consumo en frontend.
3. Una parte no importa código de otra. Si se comparten tipos, son generados desde el contrato
   (`{{packages/contracts}}`) y no se editan a mano.
4. Los archivos raíz del workspace (manifiesto, lockfile, CI) se tocan al final y en un solo PR.
5. Todas las partes sincronizan el playbook desde el mismo commit (ver `<parte>/docs/playbook/VERSION.md`).

## Mapa de contexto

| Tarea | Leer |
| --- | --- |
| Cambio en backend | `{{apps/api}}/AGENTS.md` |
| Cambio en frontend | `{{apps/web}}/AGENTS.md` |
| Endpoint que consume el frontend | `{{apps/api}}/docs/playbook/conventions/http-contract.md` |
| Cambiar un contrato entre partes | `{{apps/api}}/docs/playbook/conventions/delivery.md` §4 |
| Ramas, commits y PRs | `{{apps/api}}/docs/playbook/conventions/delivery.md` |
| {{Tema movido de este archivo}} | `docs/agents/{{tema}}.md` |

Máximo 200 líneas. Lo que sobre se mueve a `docs/agents/<tema>.md` con una fila en esta tabla.
