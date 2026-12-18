# Port: React Native

Translation of the frontend conventions to React Native. It does not redefine rules: it states how they
are applied on mobile. The structure, services and models are the same as in the React port.

## Stack

- React Native + TypeScript
- Navigation: React Navigation (native stack + tabs)
- State: one store per module with Zustand
- HTTP: `fetch` wrapped in `platform/http`
- Lists: `FlashList` or `FlatList`
- Storage: `platform/storage` (MMKV/AsyncStorage)
- Tests: Jest + React Native Testing Library

## 1. Decisions

| Topic | In React Native |
| --- | --- |
| Page | A navigator screen (`Stack.Screen` / `Tab.Screen`) |
| Widget | Component that consumes the module store |
| Component | Pure function with props; no store |
| State | Zustand store in `services/<aggregate>.service.ts` |
| Routes | React Navigation + `linking` for deep links |
| Tab | Tab navigator screen with its own path |
| Modal | `modalTask` route param; equivalent deep link |

- On native there is no address bar: **the deep link is the URL**. The route param plays the role of the
  web query param.
- `Platform.OS` is not used in pages, widgets or services. It is used in `platform/<area>/`.
- State and rules are shared with web; the `ui/` layer is specific to each platform.

## 2. Structure and shared code

```text
src/
├── modules/projects/
│   ├── ui/pages/          # RN screens
│   ├── ui/widgets/        # RN widgets
│   ├── services/          # shareable with web
│   ├── models/            # shareable with web
│   └── api/               # shareable with web
├── ui/components/         # RN design system
├── platform/
│   ├── storage/           # MMKV/AsyncStorage
│   ├── device/            # camera, permissions, safe area
│   ├── push/
│   ├── http/
│   └── security/
└── App.tsx
```

If web and mobile live in the same monorepo, `models/`, `api/` and `services/` go to a shared package
and each app keeps its `ui/`. Business logic is not duplicated.

## 3. Navigation and deep links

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

- Each tab is a tab navigator screen with its own path (`summary`, `tasks`).
- The initial tab is defined with `initialRouteName`; its content is not duplicated.
- The parent path `projects/:id` loads the aggregate once.
- A deep link `myapp://projects/42/tasks` opens the tasks tab of project 42.

## 4. Modal via param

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

// Open from a row:
navigation.setParams({ modalTask: task.id });
```

- The modal is derived from `route.params.modalTask`, not from a `useState`.
- Deep link: `myapp://projects/42/tasks?modalTask=7`.
- The system back closes the modal (`onRequestClose`), not the screen.
- If the modal is presented as a screen (`presentation: 'modal'`), the param is still the source of
  truth and `goBack()` clears the route.

### View variation

Only if the mobile design includes it. It is a screen param, like the modal:

```tsx
const view = VIEWS.includes(route.params.view) ? route.params.view : DEFAULT_VIEW;
navigation.setParams({ view: next === DEFAULT_VIEW ? undefined : next });
```

- `setParams` does not push onto the stack: back leaves the screen.
- Deep link: `myapp://users?view=cards`.

## 5. Data

The rules of the React port are reused:

- `ensureLoaded` idempotent; it is not reloaded when returning to a screen.
- No refetch on screen focus. If needed, it is an explicit, justified `reload()`.
- Mutations update the store with the response; no subsequent GET.
- No business state in `useState`.
- No `useEffect` that fetches directly.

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

## 6. Lists and pagination

- Tables and lists paginate; a "load more" or page controls are shown.
- Infinite scroll (`onEndReached`) only in selectors, autocompletes and justified cases.
- Stable `keyExtractor` by id.
- Memoized rows (`React.memo`) and stable props.
- Catalog selectors load when opened, not when the screen mounts.

## 7. Platform

| Need | Goes in |
| --- | --- |
| Session token | `platform/storage` |
| Camera, permissions, biometrics | `platform/device` |
| Push notifications | `platform/push` |
| HTTP client and interceptors | `platform/http` |
| Analytics | `platform/observability` |

Rules:

- Widgets do not know about `Platform.OS`; they receive capabilities or use an adapter.
- UI differences per platform are resolved in `src/ui/components`, not in the logic.
- Safe area is applied in the screen layout, not in each widget.
- Minimum touch area of 44 pt; nothing depends only on `hover`.
- Keyboard: the form scrolls and does not cover the active field.

## 8. Tests

- Store: same as React, without rendering.
- Widget: RNTL with real store and fake API.
- Navigation: `linking` test for `projects/:id/tasks?modalTask=7`.
- E2E: Detox or Maestro over tabs and modal.

## 9. Forbidden

- `Platform.OS` in pages, widgets or services.
- `AsyncStorage` or `MMKV` outside `platform/storage`.
- Redux or a single global store.
- Fetch in `useEffect` or in `useFocusEffect` without `ensureLoaded`.
- Storing `modalTask` in `useState`.
- Reloading the screen when returning from the modal.
- `shared/`, `common/`, `utils/`.

## 10. Checklist

- [ ] Tabs as screens with their own path and `initialRouteName`.
- [ ] Deep links tested for page, tab and modal.
- [ ] Modal param as the single source of truth.
- [ ] No refetch on focus or return.
- [ ] Paginated lists and memoized rows.
- [ ] `Platform.OS` only in `platform/`.
- [ ] Safe area and minimum touch area.
- [ ] Store tested without UI.
