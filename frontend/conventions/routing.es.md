# Rutas y navegación

La URL es el estado navegable de la aplicación. Aplica a web y mobile.

## 1. Path vs query

| Qué representa | Dónde | Ejemplo |
| --- | --- | --- |
| Página o recurso | Path | `/projects/42/tasks` |
| Tab | Path hijo | `/projects/42/summary` |
| Variación de vista de una página | Query param | `/users?view=cards` |
| Identidad | Path param | `/projects/:id` |
| Modal u overlay | Query param | `/projects/42/tasks?modalTask=7` |
| Filtro u orden compartible | Query param | `/projects/42/tasks?status=open&sort=dueDate` |

Regla: **si el usuario debe poder compartir o volver a ese estado, va en la URL**. Si es efímero y no
aportar valor (scroll, hover), no.

## 2. Tabs como subrutas

Una pantalla con tabs declara una subruta por tab. El tab no es estado local.

```text
/projects/:id              → ProjectPage (layout)
/projects/:id/summary      → ProjectSummaryPage
/projects/:id/tasks        → ProjectTasksPage
/projects/:id/calendar     → ProjectCalendarPage
```

Reglas:

- La ruta padre (`/projects/:id`) carga el agregado **una vez** y lo guarda en el service.
- Cada tab es una ruta hija que renderiza una página propia.
- Cambiar de tab **no** vuelve a pedir el agregado.
- Cada tab puede pedir su propia colección la primera vez que se visita; al volver, no se recarga.
- Si hay un tab principal, la ruta padre redirige a él (`/summary`). No se duplica el contenido del tab
  en la ruta padre.
- La URL siempre indica el tab activo. El botón atrás cambia de tab.

## 3. Variaciones de vista

Una página puede tener variaciones de presentación que **no** son subpáginas: la misma colección,
los mismos permisos y la misma ruta; cambia solo cómo se muestra. Ejemplo: una lista de usuarios
con vista de tabla, de cards o de solo fotos de perfil.

```text
/users?view=table           → UsersPage, tabla
/users?view=cards           → UsersPage, cards
/users?view=profile-photos  → UsersPage, solo fotos de perfil
```

Reglas:

- La variación va en el query param `view`; el path no cambia.
- El valor es un slug en `kebab-case` (`table`, `cards`, `profile-photos`).
- La vista por defecto **no** lleva `view`: `/users` y `/users?view=<default>` no son dos
  estados distintos.
- La vista activa se deriva de la URL. No hay un `selectedView` local en paralelo.
- Cambiar de vista usa `replace`: el botón atrás sale de la página, no recorre las variaciones.
- Un link con `view` abre esa variación directa: es compartible y sirve como deep link.
- La variación se combina con filtros y orden: `/users?view=cards&status=active&sort=name`.
- Al entrar a un detalle y volver, se conserva la URL con su `view`.
- Un `view` desconocido cae en la vista por defecto y normaliza la URL.
- Mobile: solo se declara la variación si el diseño la contempla.

Criterio para decidir entre variación de vista y subpágina:

| Qué cambia | Es | Va en |
| --- | --- | --- |
| Cómo se presenta la misma colección | Variación de vista | `?view=` |
| Qué datos o secciones se muestran | Tab / subpágina | Path hijo |
| Qué recurso se abre | Página o modal | Path o `modal<Entidad>` |

Si la variación cambia el recurso, los datos que se piden o los permisos, no es una variación
de vista: es otra página.

## 4. Modales y overlays

Un modal que abre un recurso se identifica en la URL con un query param con prefijo `modal`:

```text
/projects/42/tasks?modalTask=7
/projects/42/tasks?modalTask=7&modalUser=3   # solo si el diseño admite dos capas
```

Reglas:

- Formato: `modal<Entidad>=<id>`, camelCase (`modalTask`, `modalUser`, `modalInvoice`).
- El estado abierto/cerrado **se deriva de la URL**. No hay un `isOpen` local en paralelo.
- Abrir agrega el param; cerrar lo quita. Sin navegación completa ni recarga de la página.
- El botón atrás cierra el modal.
- El link es compartible y abre la misma vista con el modal abierto.
- El modal carga el recurso por id si no está en el estado local; si ya está, lo usa.
- Un modal no cambia la ruta padre: se mantiene el tab activo.
- Mobile: puede presentarse como sheet o pantalla completa; la URL no cambia.

## 5. Carga por ruta

| Ruta | Pide |
| --- | --- |
| `/projects` | Lista paginada de proyectos |
| `/projects/:id` | Agregado del proyecto (una vez) |
| `/projects/:id/summary` | Nada extra: usa el agregado ya cargado |
| `/projects/:id/tasks` | Colección de tareas, la primera vez |
| `/projects/:id/tasks?modalTask=7` | La tarea 7, si no está en el estado local |

- La página llama a `ensureLoaded()` del service; el service deduplica.
- Volver a una ruta ya visitada no recarga.
- Al salir de una ruta se cancelan las peticiones en vuelo que ya no aplican.
- Un id inexistente muestra el estado "no encontrado", no un error genérico.

## 6. Declaración

Cada módulo declara sus rutas en `<modulo>.routes.ts` y las expone por su `index.ts`:

```ts
export const projectsRoutes: Route[] = [
  { path: 'projects', page: ProjectsPage },
  {
    path: 'projects/:id',
    page: ProjectPage,
    children: [
      { path: '', redirectTo: 'summary' },
      { path: 'summary', page: ProjectSummaryPage },
      { path: 'tasks', page: ProjectTasksPage },
      { path: 'calendar', page: ProjectCalendarPage },
    ],
  },
];
```

- Nombres de path en `kebab-case` y en plural para colecciones.
- Carga diferida por módulo: las rutas del módulo se cargan al entrar, no al arrancar la app.
- Guards de sesión y permisos en `platform/security`, no en cada página.

## 7. Qué no se hace

- Tabs manejados con un índice en memoria y sin subruta.
- Modal manejado con `isOpen` local y sin URL.
- Variaciones de vista en estado local o en el path.
- Crear una subruta por cada variación de presentación.
- Duplicar la vista por defecto en una URL con `view`.
- Recargar el agregado en cada tab.
- Duplicar el contenido del tab por defecto en la ruta padre.
- Poner en el path el estado de un modal.
- Rutas con lógica de negocio dentro de la declaración.
- Navegar con strings sueltos: se usan constantes de ruta o helpers del módulo.

## 8. Checklist

- [ ] Cada tab tiene su subruta y el tab activo se deduce de la URL.
- [ ] Las variaciones de vista usan `view` y se derivan de la URL.
- [ ] La vista por defecto no lleva `view`.
- [ ] La ruta padre carga el agregado una sola vez.
- [ ] Los modales usan `modal<Entidad>` y se cierran quitando el param.
- [ ] El back funciona: cierra modal, cambia de tab y vuelve a la página anterior.
- [ ] Los links profundos abren el recurso correcto.
- [ ] No hay refetch al cambiar de tab.
