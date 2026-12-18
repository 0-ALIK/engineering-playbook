# Port: React Native

Traducción de las convenciones frontend a React Native. No redefine reglas: indica cómo se aplican
en mobile. La estructura, los services y los modelos son los mismos que en el port de React.

## Stack

- React Native + TypeScript
- Navegación: React Navigation (native stack + tabs)
- Estado: un store por módulo con Zustand
- HTTP: `fetch` envuelto en `platform/http`
- Listas: `FlashList` o `FlatList`
- Almacenamiento: `platform/storage` (MMKV/AsyncStorage)
- Tests: Jest + React Native Testing Library

## 1. Decisiones

| Tema | En React Native |
| --- | --- |
| Página | Pantalla de un navegador (`Stack.Screen` / `Tab.Screen`) |
| Widget | Componente que consume el store del módulo |
| Componente | Función pura con props; sin store |
| Estado | Store de Zustand en `services/<agregado>.service.ts` |
| Rutas | React Navigation + `linking` para deep links |
| Tab | Pantalla de un tab navigator con path propio |
| Modal | Param de ruta `modalTask`; deep link equivalente |

- En native no hay barra de direcciones: **el deep link es la URL**. El param de ruta cumple el rol del
  query param web.
- `Platform.OS` no se usa en páginas, widgets ni services. Se usa en `platform/<área>/`.
- El estado y las reglas se comparten con web; la capa `ui/` es específica de cada plataforma.

## 2. Estructura y código compartido

```text
src/
├── modules/projects/
│   ├── ui/pages/          # pantallas RN
│   ├── ui/widgets/        # widgets RN
│   ├── services/          # compartible con web
│   ├── models/            # compartible con web
│   └── api/               # compartible con web
├── ui/components/         # design system RN
├── platform/
│   ├── storage/           # MMKV/AsyncStorage
│   ├── device/            # cámara, permisos, safe area
│   ├── push/
│   ├── http/
│   └── security/
└── App.tsx
```

Si web y mobile viven en el mismo monorepo, `models/`, `api/` y `services/` van a un paquete compartido
y cada app mantiene su `ui/`. No se duplica lógica de negocio.

## 3. Navegación y deep links

```ts
// navigation/linking.ts
export const linking = {
  prefixes: ['myapp://', 'https://app.example.com'],
  config: {
    screens: {
      Projects: 'projects',
      Project: {
        path: 'projects/:id',
        screens: {
          Summary: 'summary',
          Tasks: 'tasks',
        },
      },
    },
  },
};
```

```tsx
// App.tsx
<NavigationContainer linking={linking}>
  <RootStack.Navigator>
    <RootStack.Screen name="Projects" component={ProjectsPage} />
    <RootStack.Screen name="Project" component={ProjectNavigator} />
  </RootStack.Navigator>
</NavigationContainer>
```

- Cada tab es una pantalla del tab navigator con path propio (`summary`, `tasks`).
- El tab inicial se define con `initialRouteName`; no se duplica su contenido.
- El path padre `projects/:id` carga el agregado una vez.
- Un deep link `myapp://projects/42/tasks` abre el tab de tareas del proyecto 42.

## 4. Modal por param

```tsx
// ui/pages/project-tasks.page.tsx
export function ProjectTasksPage({ route, navigation }: Props) {
  const { id, modalTask } = route.params;

  return (
    <>
      <TasksTableWidget projectId={id} />
      <TaskDetailModalWidget
        taskId={modalTask}
        onClose={() => navigation.setParams({ modalTask: undefined })}
      />
    </>
  );
}

// Abrir desde una fila:
navigation.setParams({ modalTask: task.id });
```

- El modal se deriva de `route.params.modalTask`, no de un `useState`.
- Deep link: `myapp://projects/42/tasks?modalTask=7`.
- El back del sistema cierra el modal (`onRequestClose`), no la pantalla.
- Si el modal se presenta como pantalla (`presentation: 'modal'`), el param sigue siendo la fuente de
  verdad y `goBack()` limpia la ruta.

### Variación de vista

Solo si el diseño mobile la contempla. Es un param de la pantalla, igual que el modal:

```tsx
const view = VIEWS.includes(route.params.view) ? route.params.view : DEFAULT_VIEW;
navigation.setParams({ view: next === DEFAULT_VIEW ? undefined : next });
```

- `setParams` no agrega una entrada al stack: el back sale de la pantalla.
- Deep link: `myapp://users?view=cards`.

## 5. Datos

Se reutilizan las reglas del port de React:

- `ensureLoaded` idempotente; no se recarga al volver a una pantalla.
- No se refetchea al enfocar una pantalla. Si se necesita, es un `reload()` explícito y justificado.
- Las mutaciones actualizan el store con la respuesta; sin GET posterior.
- Sin estado de negocio en `useState`.
- Sin `useEffect` que haga fetch directo.

```tsx
export function ProjectPage({ route }: Props) {
  const { id } = route.params;
  const ensureLoaded = useProjectService((s) => s.ensureLoaded);

  useEffect(() => {
    void ensureLoaded(id);
  }, [id, ensureLoaded]);

  return <ProjectHeaderWidget />;
}
```

## 6. Listas y paginación

- Tablas y listas paginan; se muestra "cargar más" o controles de página.
- Infinite scroll (`onEndReached`) solo en selectores, autocompletados y casos justificados.
- `keyExtractor` estable por id.
- Filas memoizadas (`React.memo`) y props estables.
- Selectores de catálogo cargan al abrirse, no al montar la pantalla.

## 7. Plataforma

| Necesidad | Va en |
| --- | --- |
| Token de sesión | `platform/storage` |
| Cámara, permisos, biometría | `platform/device` |
| Notificaciones push | `platform/push` |
| Cliente HTTP e interceptores | `platform/http` |
| Analítica | `platform/observability` |

Reglas:

- Los widgets no conocen `Platform.OS`; reciben capacidades o usan un adapter.
- Diferencias de UI por plataforma se resuelven en `src/ui/components`, no en la lógica.
- Safe area se aplica en el layout de la pantalla, no en cada widget.
- Área táctil mínima de 44 pt; nada depende solo de `hover`.
- Teclado: el formulario se desplaza y no tapa el campo activo.

## 8. Tests

- Store: igual que React, sin renderizar.
- Widget: RNTL con store real y API falsa.
- Navegación: test de `linking` para `projects/:id/tasks?modalTask=7`.
- E2E: Detox o Maestro sobre tabs y modal.

## 9. Prohibido

- `Platform.OS` en páginas, widgets o services.
- `AsyncStorage` o `MMKV` fuera de `platform/storage`.
- Redux o un store global único.
- Fetch en `useEffect` o en `useFocusEffect` sin `ensureLoaded`.
- Guardar `modalTask` en `useState`.
- Recargar la pantalla al volver del modal.
- `shared/`, `common/`, `utils/`.

## 10. Checklist

- [ ] Tabs como pantallas con path propio y `initialRouteName`.
- [ ] Deep links probados para página, tab y modal.
- [ ] Param de modal como única fuente de verdad.
- [ ] Sin refetch al enfocar o volver.
- [ ] Listas paginadas y filas memoizadas.
- [ ] `Platform.OS` solo en `platform/`.
- [ ] Safe area y área táctil mínima.
- [ ] Store testeado sin UI.
