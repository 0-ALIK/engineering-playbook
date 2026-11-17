# Testing

Objetivo: pruebas que protegen reglas de negocio y bordes reales, sin convertir la suite en un segundo proyecto.

## 1. Qué se prueba y en qué nivel

| Nivel | Qué cubre | Dónde | Aislamiento |
| --- | --- | --- | --- |
| Unitario de dominio | Servicios, reglas, cálculos, máquinas de estado | `*.service.test.ts` junto al archivo | Sin DB, sin red, sin framework |
| Unitario de caso de uso | Comandos y queries con repos/adaptadores falsos | `*.command.test.ts` / `*.query.test.ts` | Dobles en memoria |
| Integración | Repos y queries contra una DB real | `tests/integration/<modulo>/` | DB efímera (contenedor o SQLite) |
| E2E | Controller + validación + errores HTTP | `tests/e2e/` | App levantada, pocos casos |

Regla: **cada regla de negocio tiene exactamente un test**, en el nivel más barato donde se pueda probar.
No se prueba la misma regla en tres niveles.

## 2. Pirámide pragmática

```text
        e2e        ← pocos: caminos críticos y contratos HTTP
     integración   ← repos, queries, migraciones
   unit de casos   ← comandos/queries con dobles
  unit de reglas   ← servicios y cálculos (la mayoría)
```

- La base es amplia porque es barata y rápida.
- La integración existe para lo que los dobles no pueden garantizar: SQL, constraints, transacciones.
- E2E solo para lo que nadie más cubre: autenticación, mapeo de errores, serialización.

## 3. Convenciones

- Un archivo de test por archivo probado: `create-post.command.test.ts`.
- Nombres de test en lenguaje de negocio: `rechaza publicar un post sin fotos`.
- Un `describe` por unidad, un `it` por comportamiento. Sin tests multi-aserción sin relación.
- Arrange / Act / Assert visible. Sin helpers mágicos que escondan el escenario.
- Datos de prueba con factories en `tests/factories/` (`aPost({ status: 'draft' })`), no objetos gigantes repetidos.
- Cada test debe poder correr solo y en cualquier orden.
- Sin `sleep`, sin fechas reales, sin red, sin aleatoriedad sin semilla.

## 4. Dobles

- Preferir dobles **en memoria** que implementen las funciones del repo real (mismo nombre, misma firma).
- Prohibido mockear el módulo de otro módulo: si hay que mockear un módulo ajeno, el diseño está mal.
- Mockear solo el borde externo: adaptadores, reloj, generador de IDs, bus de eventos.
- El doble no debe replicar la lógica del real. Si la replica, el test no prueba nada.

```ts
// tests/factories/post.factory.ts
export function aPost(overrides: Partial<Post> = {}): Post {
  return {
    id: 'p_1',
    authorId: 'u_1',
    title: 'Hola',
    status: 'draft',
    createdAt: new Date('2026-01-01T00:00:00Z'),
    ...overrides,
  };
}
```

## 5. Integración

- La DB de test se crea y se destruye por corrida; nunca se usa la DB de desarrollo.
- Las migraciones se aplican desde cero: así se detecta una migración rota.
- Cada test corre en una transacción que se revierte, o con datos aislados por ID.
- Se prueban constraints y transacciones de verdad: único, FK, rollback.

## 6. Qué no se testea

- Getters, setters y mappers triviales sin lógica.
- Librerías de terceros y frameworks.
- Configuración de infraestructura (eso se verifica desplegando).
- Cobertura como objetivo numérico. Un 95% con tests frágiles vale menos que un 60% con los caminos críticos.

## 7. Cobertura

- La cobertura se mira por **regla de negocio cubierta**, no por porcentaje de líneas.
- Puerta mínima sugerida: todo comando y servicio nuevo tiene al menos un test de camino feliz y uno de error.
- Los bordes (validación, mapeo de errores) se cubren en E2E, no se duplican.

## 8. Comandos

Se declaran en el `AGENTS.md` del proyecto. Forma esperada:

```bash
npm test              # unitarios, rápidos, sin infraestructura
npm run test:integration
npm run test:e2e
npm run test:watch
```

## 9. MCP

- Unitario del handler con un API client falso: input, scope y salida.
- Contrato: snapshot de `tools/list`, `resources/list` y `prompts/list`; nombres únicos y descripciones no vacías.
- Proxy: el handler reenvía exactamente el bearer y no usa otra credencial.
- Matriz de auth: sin token, inválido, expirado, sin scope, organización ajena, recurso ajeno, válido.
- Integración: cliente MCP real con transporte en memoria (`initialize`, `tools/call`).
- stdio: subproceso que arranca, responde `initialize` y no escribe nada más en stdout.
