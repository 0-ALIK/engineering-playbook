# Entrega y cambios

Pensado para que un agente pueda integrar trabajo sin generar conflictos ni PRs imposibles de revisar.

## 1. Ramas

- Trabajo sobre `main`, con ramas cortas: `feat/posts-add-photo`, `fix/billing-rounding`, `chore/upgrade-orm`.
- Una rama vive horas o pocos días. Si dura más, se parte.
- Un módulo por rama cuando sea posible.

## 2. Commits

Formato: `tipo(modulo): resumen en imperativo`.

```text
feat(posts): agregar fotos a un post
fix(billing): corregir redondeo de impuestos
refactor(inventory): extraer regla de reposición a servicio
docs(agents): documentar límites del módulo reporting
chore(deps): actualizar cliente de storage
```

Tipos: `feat`, `fix`, `refactor`, `test`, `docs`, `chore`, `perf`. Sin `wip`, sin `fixes`, sin `varios cambios`.
El cuerpo explica el **por qué** cuando no es obvio.

## 3. Pull requests

- Tamaño objetivo: ≤ 400 líneas de diff (sin lockfiles ni generados). Más que eso, se parte.
- Título con el mismo formato que el commit principal.
- Descripción con: qué cambia, por qué, cómo probarlo, qué **no** se hizo.
- Si toca `platform/`, se explica el impacto en todos los módulos.
- Si cambia un contrato público, se indica quién lo consume y cómo migra.
- Sin commits de "arreglos del review" mezclados: se hace fixup o squash.
- Antes de pedir review se cumple la [definición de terminado](#7-definición-de-terminado).

## 4. Contratos y APIs

Aplica al contrato público de un módulo y a cualquier API expuesta (HTTP, eventos de integración, MCP).

- Aditivo: nuevo campo opcional, nueva función, nuevo endpoint. Mismo PR.
- Ruptura: renombrar, quitar o cambiar tipo. Requiere versión (`v2`, `fieldV2`), período de convivencia,
  migración de los consumidores y aviso en el PR.
- Los contratos versionados indican versión y fecha de retiro de la anterior.
- Un consumidor debe tolerar campos nuevos desconocidos (no romper por un campo extra).
- Nunca se cambia un contrato "de paso" mientras se arregla otra cosa.

## 5. Dependencias

- Una dependencia nueva justifica en el PR: problema, alternativa nativa, código que reemplaza.
- Versión exacta o rango cerrado.
- Actualización de dependencias en PR propio, nunca mezclada con features.
- Lockfile siempre incluido en el PR.

## 6. Feature flags

- Solo para funcionalidad que se despliega antes de estar lista o que se quiere apagar sin deploy.
- La flag se borra junto con el código viejo en cuanto la feature queda estable.
- Una flag sin fecha de borrado es deuda.

## 7. Definición de terminado

Es el único checklist de cierre del playbook. Las plantillas de `AGENTS.md` solo agregan los puntos
propios del stack.

- [ ] Funciona y las reglas nuevas tienen test en el nivel adecuado; los tests pasan en local.
- [ ] Lint y tipos sin errores.
- [ ] El cambio está contenido en un módulo (o la excepción está justificada en el PR).
- [ ] Archivos y símbolos siguen sufijos y naming: otro agente encuentra el cambio con un `grep`.
- [ ] No hay imports a internals de otro módulo.
- [ ] Los contratos están tipados y validados en el borde.
- [ ] No se agregaron dependencias sin justificar.
- [ ] Sin secretos, `.env`, credenciales ni cambios no relacionados en el diff.
- [ ] Sin logs de debug, TODOs sin dueño ni código comentado.
- [ ] El `AGENTS.md` del módulo refleja la realidad (reglas, límites, decisiones).
- [ ] El PR explica **qué**, **por qué** y **qué no** se hizo, y se resume en dos frases.
