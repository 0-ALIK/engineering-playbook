# Engineering Playbook

Convenciones para proyectos nuevos, optimizadas para **desarrollo agéntico**: módulos con límites claros, archivos pequeños, nombres predecibles y contexto reducido.

La base está separada en **backend** y **frontend**. Cada proyecto vendoriza solo su lado; un monorepo puede tener los dos, cada uno con su propio `docs/playbook`.

La métrica principal no es cuántas capas existen, sino **cuánto contexto necesita un agente para hacer un cambio correcto**.

## Contenido

### Base (se copia a ambos lados)

| Documento | Qué define | Leer cuando |
| --- | --- | --- |
| [base/agents-first.md](base/agents-first.es.md) | Límites entre módulos, contratos, naming, presupuesto de contexto, trabajo en paralelo | Se trabaja con agentes o en paralelo |
| [base/delivery.md](base/delivery.es.md) | Ramas, commits, PRs, contratos, dependencias y definición de terminado | Se integra o se cierra un cambio |
| [base/http-contract.md](base/http-contract.es.md) | Formato JSON, DTOs de salida, paginación, errores, 409 y mutaciones | Se crea o se consume un endpoint |
| [base/adr.md](base/adr.es.md) | Cuándo y cómo registrar una decisión de arquitectura | Se adopta algo fuera del default |

### Backend

| Documento | Qué define | Leer cuando |
| --- | --- | --- |
| [backend/conventions/architecture.md](backend/conventions/architecture.es.md) | Principios, organización, estructura de módulo, responsabilidades, eventos, migraciones | Se crea un módulo o se decide dónde va algo |
| [backend/conventions/code-conventions.md](backend/conventions/code-conventions.es.md) | Sufijos, tipos, DTOs, errores, configuración, terceros | Se escribe código nuevo |
| [backend/conventions/concurrency.md](backend/conventions/concurrency.es.md) | Condiciones de carrera: escrituras condicionales, `version`, unicidad e idempotencia | Una escritura depende de un estado previo o puede repetirse |
| [backend/conventions/testing.md](backend/conventions/testing.es.md) | Niveles, dobles, integración y cobertura | Se agrega o cambia comportamiento |
| [backend/conventions/mcp.md](backend/conventions/mcp.es.md) | MCP proxy, auth, tools, resources, prompts, transporte y testing | Se expone el backend por MCP |
| [backend/templates/AGENTS.md](backend/templates/AGENTS.es.md) | Plantilla de `AGENTS.md` raíz | Se inicia un proyecto backend |
| [backend/templates/AGENTS.go.md](backend/templates/AGENTS.go.es.md) | Plantilla de `AGENTS.md` raíz para Go | Se inicia un proyecto Go |
| [backend/templates/module-AGENTS.md](backend/templates/module-AGENTS.es.md) | Plantilla por módulo | Se crea un módulo backend |
| [backend/templates/module-AGENTS.go.md](backend/templates/module-AGENTS.go.es.md) | Plantilla por módulo Go | Se crea un módulo Go |
| [backend/templates/mcp-tool.md](backend/templates/mcp-tool.es.md) | Plantilla de tool MCP | Se expone un caso de uso por MCP |
| [backend/templates/mcp-resource.md](backend/templates/mcp-resource.es.md) | Plantilla de resource MCP | Se expone una entidad de solo lectura |
| [backend/templates/mcp-prompt.md](backend/templates/mcp-prompt.es.md) | Plantilla de prompt MCP | Se agrega una instrucción reutilizable |
| [backend/examples/module-posts.md](backend/examples/module-posts.es.md) | Implementación de referencia | Hay dudas sobre la forma concreta |
| [backend/examples/module-posts-go.md](backend/examples/module-posts-go.es.md) | Implementación de referencia en Go | El proyecto usa Go |
| [backend/ports/nestjs.md](backend/ports/nestjs.es.md) | Traducción a NestJS | El proyecto usa NestJS |
| [backend/ports/go.md](backend/ports/go.es.md) | Traducción a Go: un package por módulo, archivos planos por sufijo | El proyecto usa Go |

### Frontend

| Documento | Qué define | Leer cuando |
| --- | --- | --- |
| [frontend/conventions/architecture.md](frontend/conventions/architecture.es.md) | Módulos, páginas, widgets, componentes, services, API y límites | Se crea una pantalla o se decide dónde va una pieza |
| [frontend/conventions/data.md](frontend/conventions/data.es.md) | Consumo de API, estado local, mutaciones, paginación y refetch | Se leen o modifican datos |
| [frontend/conventions/routing.md](frontend/conventions/routing.es.md) | Tabs como subrutas, variaciones de vista y modales por query param, carga por ruta | Se agrega una ruta, una variación de vista o un modal |
| [frontend/conventions/testing.md](frontend/conventions/testing.es.md) | Niveles de test por pieza | Se agrega o cambia comportamiento |
| [frontend/templates/AGENTS.md](frontend/templates/AGENTS.es.md) | Plantilla de `AGENTS.md` raíz | Se inicia una app web o mobile |
| [frontend/templates/module-AGENTS.md](frontend/templates/module-AGENTS.es.md) | Plantilla por módulo | Se crea un módulo frontend |
| [frontend/examples/module-projects.md](frontend/examples/module-projects.es.md) | Módulo con lista, tabs y modal por URL | Hay dudas sobre la forma concreta |
| [frontend/ports/angular.md](frontend/ports/angular.es.md) | Traducción a Angular | El proyecto usa Angular |
| [frontend/ports/react.md](frontend/ports/react.es.md) | Traducción a React | El proyecto usa React |
| [frontend/ports/react-native.md](frontend/ports/react-native.es.md) | Traducción a React Native | El proyecto es mobile con React Native |

### Raíz

| Documento | Qué define | Leer cuando |
| --- | --- | --- |
| [templates/AGENTS.monorepo.md](templates/AGENTS.monorepo.es.md) | Plantilla de `AGENTS.md` raíz de un monorepo | Un repo tiene backend y frontend |
| [CHANGELOG.md](CHANGELOG.md) | Cambios que afectan a proyectos ya vendorizados | Se resincroniza un proyecto |

Cada documento tiene una contraparte inglesa con el mismo nombre y sufijo `.en.md`
(`architecture.es.md` / `architecture.en.md`). Las tablas enlazan la versión española; el contenido
y la composición de ambas versiones son equivalentes.

## Arrancar un proyecto nuevo

### Backend

1. Crear la estructura mínima:

   ```text
   src/
   ├── modules/
   ├── platform/
   ├── main.ts
   └── mcp.ts      # solo si el proyecto expone MCP
   ```

2. Vendorizar. El script crea `AGENTS.md` si no existe, copia base + backend y sella la versión.
   `-Mcp` agrega las plantillas de tool, resource y prompt; sin esa opción no se copian:

   ```powershell
   powershell -File <playbook>\scripts\sync-playbook.ps1 -Target <proyecto> -Stack nestjs -Lang es -Init -Mcp
   ```

3. Completar los `{{placeholders}}` de `AGENTS.md`.
4. Crear el primer módulo copiando `docs/playbook/templates/module-AGENTS.md` como `src/modules/<modulo>/AGENTS.md`.

### Frontend

1. Crear la estructura mínima:

   ```text
   src/
   ├── modules/
   ├── ui/
   │   └── components/
   ├── platform/
   └── main.ts
   ```

2. Vendorizar con el stack del proyecto:

   ```bash
   bash <playbook>/scripts/sync-playbook.sh --target ~/proyecto --stack angular --lang es --init
   ```

3. Completar los `{{placeholders}}` de `AGENTS.md`.
4. Crear el primer módulo copiando `docs/playbook/templates/module-AGENTS.md` como `src/modules/<modulo>/AGENTS.md`.

### Monorepo

Cada app vendoriza su propio lado. No se mezclan convenciones en un solo `docs/`.

```text
repo/
├── AGENTS.md                  # plantilla de monorepo: partes, comandos y mapa a cada app
├── backend/
│   ├── AGENTS.md              # generado
│   └── docs/playbook/         # base + backend
└── frontend/
    ├── AGENTS.md              # generado
    └── docs/playbook/         # base + frontend
```

El `AGENTS.md` raíz se crea una vez con `-InitMonorepo` (`--init-monorepo` en bash), que solo copia la
plantilla. Después se corre el script una vez por app, con `-Target` apuntando a cada una:

```bash
bash <playbook>/scripts/sync-playbook.sh --target ~/repo --init-monorepo
bash <playbook>/scripts/sync-playbook.sh --target ~/repo/backend --stack nestjs --init
bash <playbook>/scripts/sync-playbook.sh --target ~/repo/frontend --stack react --init
```

## Cómo lo consumen los agentes

`README.md` es para personas. El archivo que un agente carga siempre es `AGENTS.md`; por eso el mapa
de contexto y las reglas duras viven ahí, y el detalle queda en archivos que se leen solo cuando la
tarea lo pide.

| Capa | Qué se carga | Cuándo | Costo aproximado |
| --- | --- | --- | --- |
| L0 | `AGENTS.md` raíz | Siempre | ~1.5k tokens |
| L1 | `modules/<m>/AGENTS.md` | Al trabajar en ese módulo | ~800 tokens |
| L2 | Una convención | Solo la que indica el mapa | 1–4k tokens |
| L3 | Un ejemplo o port | Para copiar una forma concreta | 2–6k tokens |
| L4 | Código y tests | Al implementar | variable |

- Del playbook, el agente abre solo lo que indica el mapa de contexto para la tarea. Si la tarea no
  está en el mapa o no alcanza, pregunta.
- No se lee el playbook completo ni los ports de stacks que el proyecto no usa.
- No hace falta RAG: la base por lado es chica, está indexada por sufijos y se navega con `grep` y
  links con anchor. RAG solo se justificaría con cientos de documentos o varios equipos.

### Vendorizar en cada proyecto

```text
docs/playbook/
├── VERSION.md              # lado, stack, idioma, origen, commit y fecha
├── conventions/            # base común + convenciones del lado
├── ports/<stack>.md        # solo el stack del proyecto
├── examples/<ejemplo>.md   # el ejemplo del lado
└── templates/
    ├── module-AGENTS.md    # plantilla para el AGENTS.md de cada módulo
    └── mcp-*.md            # solo con -Mcp / --mcp
```

Desde el repositorio del playbook:

```powershell
powershell -File scripts\sync-playbook.ps1 -Target C:\ruta\proyecto -Stack angular -Lang en -Init
```

```bash
bash scripts/sync-playbook.sh --target ~/proyecto --stack angular --lang en --init
```

El script elige el lado según el stack (`nestjs`, `go` → backend; `angular`, `react`, `react-native` →
frontend) y el idioma según `-Lang`/`--lang` (`es` por defecto). Copia solo los `*.es.md` o `*.en.md`
del lado, y en el destino **quita el sufijo de idioma**: `architecture.es.md` → `architecture.md`.
También reescribe los links internos para que apunten a los archivos sin sufijo. Copia
`templates/module-AGENTS.<idioma>.md` como `templates/module-AGENTS.md` y escribe `VERSION.md`
con el idioma y avisa si `AGENTS.md` conserva `{{placeholders}}`.

Al resincronizar, el script lee el commit de `VERSION.md` y muestra las líneas agregadas a
[CHANGELOG.md](CHANGELOG.md) desde ese commit. Si alguna dice `BREAKING`, avisa: hay que revisar el
código o el `AGENTS.md` del proyecto. `-Mcp`/`--mcp` copia las plantillas MCP solo con `nestjs`; con
`go` avisa y remite a `ports/go.md` §13.

No se copia el `AGENTS.md` de este repositorio (son reglas para editar el playbook), ni los ports de
otros stacks, ni ejemplos de otro lado. El playbook vendorizado no se edita a mano: se resincroniza.

Si un `AGENTS.md` quedó con acentos rotos o se quiere regenerar la plantilla, se usa `-Init -Force` en
PowerShell o `--init --force` en bash. Reemplaza el archivo completo: se pierden los placeholders ya
completados. El script escribe UTF-8 sin BOM; el `.ps1` va con BOM para que Windows PowerShell 5.1
interprete bien los acentos.

## Reglas del playbook

Las reglas para editar este repositorio están en [AGENTS.md](AGENTS.md). Antes de commitear se corre
el check, que verifica paridad ES/EN, links, referencias `§`, límites de plantillas y voseo:

```bash
bash scripts/check-playbook.sh
```

```powershell
powershell -File scripts\check-playbook.ps1
```
