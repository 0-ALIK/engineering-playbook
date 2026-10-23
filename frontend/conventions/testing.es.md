# Testing frontend

Objetivo: proteger estado, reglas y navegación sin renderizar más de lo necesario.

## 1. Niveles

| Nivel | Qué cubre | Dónde | Aislamiento |
| --- | --- | --- | --- |
| Service | Estado, reglas, mutaciones | `*.service.test.ts` | Sin render; API falsa |
| Widget | Interacción y estado visible | `*.widget.test.ts` | Render + service falso |
| Página | Composición y carga inicial | `*.page.test.ts` | Router de prueba |
| E2E | Rutas, tabs y modales por URL | `tests/e2e/` | App real |

Regla: **cada regla de negocio tiene exactamente un test**, en el nivel más barato donde se pueda probar.

## 2. Convenciones

- Un archivo de test por archivo probado.
- Nombres en lenguaje de negocio: `no recarga la lista al cerrar el modal`.
- Arrange / Act / Assert visible; sin helpers que escondan el escenario.
- Datos de prueba con factories en `tests/factories/`.
- Sin red, sin `sleep`, sin timers reales y sin base de datos de desarrollo.
- Cada test corre solo y en cualquier orden.

## 3. Qué no se testea

- Componentes puramente presentacionales, salvo que tengan comportamiento propio.
- Estilos y snapshots masivos.
- Librerías y frameworks.
- Cobertura como objetivo numérico.

## 4. Comandos

Se declaran en el `AGENTS.md` del proyecto. Forma esperada:

```bash
npm test              # unitarios, rápidos, sin navegador
npm run test:e2e
npm run test:watch
```

Detalle por framework en `ports/`.
