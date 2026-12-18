# Convenciones Agents-First

Objetivo: que varios agentes (y personas) trabajen en paralelo con contexto reducido, sin pisarse y sin romper lo ajeno.

Este documento aplica igual a backend y frontend. Cada lado concreta los nombres (sufijos, archivo de
contrato, archivo de composición) en su `architecture.md`. Cómo se integra y cierra un cambio está en
[delivery.md](delivery.es.md).

## 1. Reglas duras

1. **Un cambio toca un módulo.** Si un cambio necesita dos módulos, se parte en dos PRs y se explica el orden.
2. **No se importan internals de otro módulo.** Solo su contrato público, definido por la convención del lado.
3. **`platform/` solo recibe cambios aditivos** que no cambian firmas existentes. Cualquier otro cambio se
   justifica en el PR: es código compartido y afecta a todos.
4. **No se renombran archivos ni sufijos** para "ordenar". Los nombres son índices de búsqueda.
5. **No se hacen refactors oportunistas.** Se reportan y se hacen aparte.
6. **No se crean abstracciones preventivas.** Sin segundo caso de uso, no hay interfaz.
7. **No se agregan dependencias sin justificar** (ver [delivery.md §5](delivery.es.md#5-dependencias)).
8. **Un archivo expone un símbolo principal.** Si exporta cinco cosas no relacionadas, son varios archivos.
9. **No se edita código generado** (clientes, `dist/`, artefactos de build). Se regenera.
10. **Lo que no se entiende, no se borra.** Se investiga y se reporta.
11. **No existe `shared/` ni `common/`.** Lo transversal es `platform/`; lo que tiene reglas de negocio es un módulo con dueño.

## 2. Nombres como índice de búsqueda

Los sufijos permiten encontrar todo lo relevante con un `grep` y son obligatorios. La tabla concreta
vive en `conventions/architecture.md` del proyecto vendorizado.

Reglas comunes:

- Archivos con sufijo de rol. El formato (`kebab-case`, `snake_case`) lo fija el lado o el port.
- El nombre del archivo anticipa el símbolo: `project.service.ts` exporta `ProjectService`.
- Prohibido: `utils`, `helpers`, `common`, `misc`, `shared`, `manager` y `handler` como nombre de
  archivo sin rol. El archivo de contrato público del módulo existe **solo** como contrato, nunca
  como cajón de sastre.

## 3. Tamaño y forma

| Límite | Valor guía | Señal de alarma |
| --- | --- | --- |
| Archivo | ≤ 300 líneas | > 400: dividir por responsabilidad |
| Función | ≤ 50 líneas | > 80: extraer regla a servicio |
| Parámetros | ≤ 4 | más: usar un DTO |
| Profundidad de carpetas en un módulo | 2 niveles | 3+: módulos separados |
| `AGENTS.md` raíz | máximo 200 líneas | más: mover detalle a `docs/agents/<tema>.md` |
| `AGENTS.md` de módulo | máximo 150 líneas | más: mover detalle a `docs/agents/<modulo>-<tema>.md` |

Los límites de código son guías, no dogmas: se rompen con una razón, no por comodidad.

Los de `AGENTS.md` son máximos y se verifican con `wc -l`. Cuando un `AGENTS.md` crece:

- Se queda en el archivo lo que un agente necesita en toda tarea: stack, comandos, reglas duras,
  dónde va el código y el mapa de contexto.
- El detalle de un tema (flujos, integraciones, decisiones locales) se mueve a `docs/agents/<tema>.md`.
- Cada archivo movido se agrega como fila del mapa de contexto. Un archivo de `docs/agents/` que no
  está en el mapa no existe para el agente.

## 4. Un archivo, un rol

- No mezclar dos roles en el mismo archivo: caso de uso, persistencia, contrato o UI.
- No mezclar contrato de entrada y de salida, salvo que sean simétricos y triviales.
- No mezclar modelo de dominio con su mapeo de transporte o de persistencia.

## 5. Contratos entre módulos

Un módulo expone en su contrato público solo lo que otro módulo puede consumir:

- Casos de uso públicos.
- Contratos de entrada/salida.
- Tipos y eventos que el consumidor necesite.

Un módulo **no** expone: persistencia, services internos, adaptadores ni piezas internas de UI. Qué
exporta exactamente lo fija la convención del lado.

Cambiar el contrato es un cambio de API y sigue [delivery.md §4](delivery.es.md#4-contratos-y-apis).

## 6. Contexto: cómo debe orientarse un agente

Rutina esperada, en orden y deteniéndose cuando ya alcanza:

1. Leer `AGENTS.md` raíz (stack, comandos, límites, mapa de contexto).
2. Leer `AGENTS.md` del módulo afectado.
3. `grep` por sufijo dentro del módulo.
4. Leer el archivo más cercano al cambio y su test.
5. Recién entonces abrir `platform/` si hay un efecto transversal.

Un repositorio está bien diseñado para agentes si esos cinco pasos alcanzan y **no** hace falta leer el repo completo.

Regla de lectura: del playbook se abre solo lo que indica el mapa de contexto del `AGENTS.md` raíz para
la tarea. Si la tarea no está en el mapa o el contexto no alcanza, se pregunta en vez de leer todo.

Por eso:

- Nada de lógica importante en archivos "centrales" gigantes.
- Nada de imports por barrel interno que obliguen a abrir diez archivos para entender uno.
- Nada de configuración implícita: si algo se registra, se ve en el archivo de composición del lado.
- Comentarios solo para el **por qué** no obvio. El **qué** lo dice el código.

## 7. Trabajo en paralelo

- **Propiedad por módulo**: dos agentes no trabajan en el mismo módulo al mismo tiempo sin acordarlo.
- Los archivos compartidos (composición, rutas raíz, manifiesto de dependencias) se tocan al final y en un solo PR.
- Los cambios de esquema de datos siguen la convención de persistencia del lado.
- Si dos cambios necesitan el mismo contrato nuevo, uno lo crea y el otro lo consume en un PR posterior.

## 8. Señales de alarma

Si aparece alguna, detenerse y reportar antes de seguir:

- Se supera una señal de alarma de la tabla de §3.
- Aparece una carpeta `utils/`, `helpers/`, `shared/` o `common/` dentro de un módulo o en la raíz de `src/`.
- Una capa de borde (controller, página) importa persistencia, SDK o HTTP directamente.
- Una capa de persistencia o transporte tiene reglas de negocio.
- Un caso de uso importa otro caso de uso del mismo módulo.
- Un módulo importa una ruta profunda de otro módulo.
- Un test necesita levantar toda la aplicación para probar una regla.
- Un cambio de una línea obliga a tocar cinco módulos.
