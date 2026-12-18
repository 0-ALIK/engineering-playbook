# Decisiones de arquitectura (ADR)

Un ADR registra una decisión que se aparta del default del playbook o que cuesta revertir. Es corto:
si no entra en una pantalla, es un diseño, no un ADR.

## 1. Cuándo

| Caso | Dónde se registra |
| --- | --- |
| Adoptar algo que la convención del lado marca como "no por defecto" | ADR |
| Agregar una capa, clase base o interfaz por convención | ADR |
| Cambiar una regla dura del `AGENTS.md` del proyecto | ADR |
| Elegir una dependencia estructural (ORM, framework, store, broker) | ADR |
| Decisión local de un módulo sin efecto fuera de él | "Particularidades" del `AGENTS.md` del módulo |

## 2. Dónde y cómo

- Archivo `docs/adr/NNNN-titulo-en-kebab-case.md`, numeración correlativa:
  `docs/adr/0003-usar-outbox-en-billing.md`.
- Se agrega en el mismo PR que implementa la decisión.
- Un ADR aceptado no se edita: se crea otro que lo reemplaza y el viejo pasa a `Reemplazado por NNNN`.
- El `AGENTS.md` (raíz o módulo) cuyas reglas cambian enlaza el ADR vigente.

## 3. Plantilla

```markdown
# NNNN. {{Título en imperativo}}

- Estado: {{propuesto | aceptado | reemplazado por NNNN}}
- Fecha: {{yyyy-mm-dd}}
- Alcance: {{proyecto | módulo <modulo>}}

## Contexto

{{Qué problema concreto hay y qué regla del playbook no alcanza.}}

## Decisión

{{Qué se hace, en una o dos frases.}}

## Consecuencias

{{Qué se gana, qué se paga y qué cambia en AGENTS.md.}}
```
