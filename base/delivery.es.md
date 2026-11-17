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

Checklist antes de pedir review:

- [ ] Tests pasan en local (unit + integración si aplica).
- [ ] Lint y tipos sin errores.
- [ ] Sin secretos, `.env` ni credenciales en el diff.
- [ ] Sin cambios no relacionados.
- [ ] `AGENTS.md` del módulo actualizado si cambió una regla o un límite.

## 4. Contratos y APIs

- Aditivo: nuevo campo opcional, nueva función, nuevo endpoint. Mismo PR.
- Ruptura: renombrar/quitar/cambiar tipo. Requiere versión (`v2`, `fieldV2`), período de convivencia y aviso.
- Un consumidor debe tolerar campos nuevos desconocidos (no romper por un campo extra).
- Los contratos versionados indican versión y fecha de retiro de la anterior.
- Los nombres y schemas de tools, resources y prompts MCP son contratos: cambio aditivo o versión nueva + snapshot.

## 5. Dependencias

- Actualización de dependencias en PR propio, nunca mezclada con features.
- Una dependencia nueva justifica: problema, alternativa nativa, código que reemplaza.
- Lockfile siempre incluido en el PR.

## 6. Feature flags

- Solo para funcionalidad que se despliega antes de estar lista o que se quiere apagar sin deploy.
- La flag se borra junto con el código viejo en cuanto la feature queda estable.
- Una flag sin fecha de borrado es deuda.

## 7. Definición de terminado

Un cambio está terminado cuando:

1. Funciona y está cubierto por tests en el nivel adecuado.
2. Respeta los límites de módulo y el naming.
3. Se puede explicar en dos frases sin abrir el diff.
4. Otro agente puede encontrar el cambio con un `grep` por el sufijo correspondiente.
5. La documentación del módulo refleja la realidad.
