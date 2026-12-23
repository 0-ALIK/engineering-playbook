# Datos y estado en frontend

Cómo se piden datos, dónde viven y cómo se actualizan. Aplica a web y mobile.

## 1. Flujo

```text
Componente ◄── estado ◄── Service ◄── Api ◄── HTTP
    │                        │
    └──── acción ────────────┘
```

- `api/` habla HTTP y devuelve **modelos**, nunca DTOs crudos.
- `services/` guarda el estado y aplica reglas.
- `widgets/` ejecutan acciones; `components/` solo muestran y emiten.
- Una página dispara la carga inicial de su ruta.
- La forma de respuestas, errores y paginación la fija `http-contract.md`.

## 2. Estado

Un service por agregado. El estado es explícito y mínimo:

```ts
interface ProjectsState {
  items: Project[];
  selected: Project | null;
  page: number;
  limit: number;
  total: number;
  loaded: boolean;
  loading: boolean;
  error: AppError | null;
}
```

Reglas:

- **Un dueño.** Solo el service del agregado escribe su estado.
- **Derivados no se guardan.** `isEmpty`, `hasNextPage`, `selectedName` se calculan.
- **El estado vive en el service, no en el componente.** El componente puede tener estado de UI
  (abierto, hover, texto de un input sin confirmar).
- **Reset explícito.** Al cerrar sesión o cambiar de tenant, cada service limpia su estado.
- **Persistencia selectiva.** Solo se persiste lo que debe sobrevivir a un reinicio (filtros, borradores),
  y siempre en `platform/storage`.
- **Sin store global único.** El estado transversal (sesión, tema, permisos) va en `platform/`; el de
  negocio, en el módulo.

## 3. Carga de datos

| Regla | Implementación |
| --- | --- |
| Paginación por defecto | Listas y tablas piden `page`/`limit` (ver `http-contract.md` §3). Infinite scroll solo en selectores, autocompletados y casos donde mejore la UX |
| Lazy loading de catálogos | El widget del selector dispara la carga al abrirse, no la página al montar |
| Sin peticiones redundantes | El service expone `loaded` e `inFlight`; si ya cargó o hay una promesa en vuelo para ese recurso, la reutiliza |
| Estado local como fuente de verdad | La UI lee el estado del service; no vuelve a pedir lo que ya tiene |
| Respuestas obsoletas | Al cambiar de ruta o filtro se cancela o descarta la respuesta vieja; gana la última solicitud |
| Preservar estado | Abrir un modal, editar, ordenar o filtrar no recarga la pantalla |
| Carga por ruta | Cada página pide solo lo que su ruta necesita; los tabs no repiten el agregado del padre |

Contrato mínimo de un service de carga:

```ts
ensureLoaded(): Promise<void>   // no hace nada si ya está cargado o en vuelo
reload(): Promise<void>         // fuerza, solo para refetch justificado
```

Dos widgets que llaman `ensureLoaded()` al mismo tiempo comparten la misma petición. La petición en
vuelo se identifica por el id del recurso, no solo por el agregado: pedir el proyecto A no debe
devolver la promesa del proyecto B.

## 4. Mutaciones

Después de una mutación exitosa **no se hace GET**. Se actualiza el estado con la respuesta del servidor.

| Operación | Efecto en el estado |
| --- | --- |
| `POST` | Insertar el modelo devuelto por la API |
| `PUT` / `PATCH` | Reemplazar el modelo por id con la respuesta |
| `DELETE` | Quitar el modelo por id |
| Conflicto (409) | Reemplazar el modelo por id con `error.current` |
| Otro error | No tocar la colección; setear `error` |

Reglas:

- **La respuesta del servidor es canónica.** Se respetan IDs, timestamps, orden y transformaciones del
  backend. No se inventan campos ni se ajustan fechas por conveniencia.
- **Preservar orden y filtro activos.** Al insertar o reemplazar, el elemento queda en la posición que
  corresponde según el orden vigente. No se reordena toda la colección.
- **Sin actualización optimista por defecto.** Si se usa, se reconcilia con la respuesta y se revierte
  ante error; se documenta en el módulo.
- **Un conflicto usa el estado del servidor.** Ante un 409 se reemplaza la copia local con
  `error.current` (ver `http-contract.md` §5) y se informa al usuario. No se reintenta la mutación sola.
- **Sin doble envío.** Mientras una mutación está en vuelo, el control que la dispara se deshabilita y
  el widget ignora un segundo gesto (`if (saving) return`).
- **Reintento automático con key.** Si el cliente reintenta solo (cola offline), genera la
  `Idempotency-Key` una vez por intención y la reutiliza (ver `http-contract.md` §7).

## 5. Refetch permitido

Solo en estos casos, y siempre desde una acción explícita del service:

1. El dato no está en el estado local.
2. El usuario pide actualizar.
3. La API responde 409 sin `current`: se recarga solo ese recurso.
4. El dato está marcado como inválido por una regla del módulo (por ejemplo, cambió de estado en otra
   pantalla y se decidió invalidar).

Todo refetch se justifica en el código con una función nombrada (`reload`, `revalidate`) y no se esconde
dentro de un `effect`.

## 6. Errores

- `api/` traduce el cuerpo de error a un `AppError` con `code`, `message`, `status`, `details` y
  `current` (ya mapeado a modelo con el mapper del recurso). Nunca decide por `message`.
- La reacción por status es la tabla de `http-contract.md` §4.
- 401 lo resuelve `platform/security`; ningún widget lo maneja.
- 404 en el recurso de la ruta se muestra como estado "no encontrado" de la página.

## 7. Paginación, filtros y orden

- Si la API pagina, la UI pagina. Si el dataset es local y pequeño, se filtra en memoria.
- El estado de paginación, filtro y orden vive en el service.
- Se reflejan en la URL solo si deben ser compartibles (ver [routing.md](routing.es.md)).
- Cambiar filtro u orden no recarga si los datos son locales; si son del servidor, se pide la primera
  página con el nuevo filtro.
- Al volver a una ruta, se conserva la página y el filtro aplicados.

## 8. Checklist

- [ ] La lista tiene paginación; el infinite scroll está justificado.
- [ ] Los catálogos se cargan al abrir el selector.
- [ ] `ensureLoaded` no duplica peticiones.
- [ ] Ninguna mutación dispara un GET posterior.
- [ ] El estado se actualiza con la respuesta del servidor.
- [ ] El orden y el filtro se preservan tras insertar o eliminar.
- [ ] No hay estado de negocio en componentes.
- [ ] El refetch, si existe, está justificado y nombrado.
- [ ] Al navegar y volver, no se recarga lo que ya está cargado.
