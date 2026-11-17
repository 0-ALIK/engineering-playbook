# Convenciones Agents-First

Objetivo: que varios agentes (y personas) trabajen en paralelo con contexto reducido, sin pisarse y sin romper lo ajeno.

## 1. Reglas duras

1. **Un cambio toca un módulo.** Si un cambio necesita dos módulos, se parte en dos PRs y se explica el orden.
2. **No se importan internals de otro módulo.** Solo `modules/<modulo>` (su `index.ts`).
3. **No se modifica `platform/` sin justificación explícita** en el PR. Es código compartido: un cambio afecta a todos.
4. **No se renombran archivos ni sufijos** para "ordenar". Los nombres son índices de búsqueda.
5. **No se hacen refactors oportunistas.** Se reportan y se hacen aparte.
6. **No se crean abstracciones preventivas.** Sin segundo caso de uso, no hay interfaz.
7. **No se agregan dependencias** sin justificación (ver la convención del lado).
8. **Un archivo expone un símbolo principal.** Si exporta cinco cosas no relacionadas, son varios archivos.
9. **No se edita código generado** (clientes, `dist/`, artefactos de build). Se regenera.
10. **Lo que no se entiende, no se borra.** Se investiga y se reporta.
11. **No existe `shared/` ni `common/`.** Lo transversal es `platform/`; lo que tiene reglas de negocio es un módulo con dueño.
12. **El MCP no decide permisos.** Reenvía la credencial del cliente al API; el API valida identidad, scopes, organización y ownership.

## 2. Nombres como índice de búsqueda

Los sufijos permiten encontrar todo lo relevante con un `grep` y son obligatorios. La tabla concreta
vive en `conventions/architecture.md` del proyecto vendorizado.

Reglas comunes:

- Archivos en `kebab-case` con sufijo de rol.
- Tipos e interfaces en `PascalCase`; funciones y variables en `camelCase`.
- El nombre del archivo anticipa el símbolo: `project.service.ts` exporta `ProjectService`.
- Prohibido: `utils.ts`, `helpers.ts`, `common.ts`, `misc.ts`, `shared.ts`, `manager.ts`,
  `handler.ts` e `index.ts` como cajón de sastre. `index.ts` existe **solo** como contrato público
  del módulo.

## 3. Tamaño y forma

| Límite | Valor guía | Señal de alarma |
| --- | --- | --- |
| Archivo | ≤ 300 líneas | > 400: dividir por responsabilidad |
| Función | ≤ 50 líneas | > 80: extraer regla a servicio |
| Parámetros | ≤ 4 | más: usar un DTO |
| Profundidad de carpetas en un módulo | 2 niveles | 3+: módulos separados |
| `AGENTS.md` raíz | ≤ 150 líneas | más: mover detalle a `docs/` |
| `AGENTS.md` de módulo | ≤ 60 líneas | más: el módulo es demasiado grande |

Los límites son guías, no dogmas: se rompen con una razón, no por comodidad.

## 4. Un archivo, un rol

- No mezclar dos roles en el mismo archivo: caso de uso, persistencia, contrato o UI.
- No mezclar contrato de entrada y de salida, salvo que sean simétricos y triviales.
- No mezclar modelo de dominio con su mapeo de transporte o de persistencia.

## 5. Contratos entre módulos

Un módulo expone en `index.ts` solo lo que otro módulo puede consumir:

- Casos de uso públicos.
- Contratos de entrada/salida.
- Tipos y eventos que el consumidor necesite.

Un módulo **no** expone: modelos internos, repositorios, services internos, adaptadores ni piezas de UI.

Cambiar el contrato es un cambio de API:

- Aditivo (agregar campo opcional, nueva función) → mismo PR.
- Ruptura (renombrar, quitar, cambiar tipo) → versión + migración + aviso en el PR.
- Nunca se cambia un contrato "de paso" mientras se arregla otra cosa.

## 6. Contexto: cómo debe orientarse un agente

Rutina esperada, en orden y deteniéndose cuando ya alcanza:

1. Leer `AGENTS.md` raíz (stack, comandos, límites).
2. Leer `AGENTS.md` del módulo afectado.
3. `grep` por sufijo dentro del módulo.
4. Leer el archivo más cercano al cambio y su test.
5. Recién entonces abrir `platform/` si hay un efecto transversal.

Un repositorio está bien diseñado para agentes si esos cinco pasos alcanzan y **no** hace falta leer el repo completo.

Por eso:

- Nada de lógica importante en archivos "centrales" gigantes.
- Nada de imports por barrel interno que obliguen a abrir diez archivos para entender uno.
- Nada de configuración implícita: si algo se registra, se ve en `composition.ts`.
- Comentarios solo para el **por qué** no obvio. El **qué** lo dice el código.

## 7. Trabajo en paralelo

- **Propiedad por módulo**: dos agentes no trabajan en el mismo módulo al mismo tiempo sin acordarlo.
- Un agente puede tocar `platform/` únicamente si su cambio es aditivo y no cambia firmas existentes.
- Los archivos compartidos (composición, rutas raíz, `package.json`) se tocan al final y en un solo PR.
- Los cambios de esquema se rigen por la convención de persistencia del lado (backend).
- Si dos cambios necesitan el mismo contrato nuevo, uno lo crea y el otro lo consume en un PR posterior.

## 8. Señales de alarma

Si aparece alguna, detenerse y reportar antes de seguir:

- Un archivo supera 400 líneas o una función 80.
- Aparece una carpeta `utils/`, `helpers/`, `shared/` o `common/` dentro de un módulo o en la raíz de `src/`.
  Lo compartido va a `platform/`; si tiene reglas de negocio, va a un módulo.
- Una capa de borde (controller, página) importa persistencia, SDK o HTTP directamente.
- Una tool, resource o prompt MCP importa repos, DB o decide permisos.
- Una capa de persistencia o transporte tiene reglas de negocio.
- Un caso de uso importa otro caso de uso.
- Un módulo importa una ruta profunda de otro módulo.
- Un test necesita levantar toda la aplicación para probar una regla.
- Un cambio de una línea obliga a tocar cinco módulos.

## 9. Definition of Done para un agente

- [ ] El cambio está contenido en un módulo (o la excepción está justificada).
- [ ] Archivos y símbolos siguen los sufijos y el naming.
- [ ] No hay imports profundos entre módulos.
- [ ] Los contratos están tipados y validados en el borde.
- [ ] Las reglas nuevas tienen test en el nivel adecuado.
- [ ] No se agregaron dependencias sin justificar.
- [ ] No quedaron `console.log`, TODOs sin dueño ni código comentado.
- [ ] `AGENTS.md` del módulo actualizado si cambió una regla, un límite o una decisión.
- [ ] El PR explica **qué**, **por qué** y **qué no** se hizo.
