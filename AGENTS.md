# AGENTS.md

Este repositorio contiene **documentación**: un playbook de convenciones para proyectos nuevos.
No hay código de aplicación; `scripts/` solo contiene tooling de sincronización y verificación.

## Reglas para trabajar acá

1. Todo el contenido va en **español neutro**, salvo nombres de código. Cada documento tiene su
   contraparte en inglés con el mismo nombre y sufijo `.en.md`.
2. Un archivo = un tema. No duplicar reglas: se referencian con links relativos.
3. Toda regla debe ser **verificable**. Si no se puede revisar en un PR o con un `grep`, no es una regla.
4. Preferir tablas, listas y ejemplos cortos sobre prosa.
5. Si una convención agrega ceremonia sin beneficio, se borra. El playbook no defiende su propio pasado.
6. Los ejemplos deben ser consistentes entre sí (mismos nombres, mismos sufijos, misma forma de comando).
7. Al agregar un documento nuevo, actualizar la tabla de `README.md`.
8. No agregar secciones "por completitud": cada sección debe responder a un problema real.
9. Ningún documento de `base/`, `backend/`, `frontend/` o `templates/` queda en un solo idioma: siempre `.es.md` y `.en.md`.
10. Antes de commitear, `scripts/check-playbook` pasa sin errores.

## Estructura

```text
README.md                    # índice y cómo arrancar un proyecto
base/                        # se copia a ambos lados
├── agents-first.{es,en}.md  # límites, naming, contexto, paralelismo
├── delivery.{es,en}.md      # ramas, commits, PRs, contratos, definición de terminado
├── http-contract.{es,en}.md # contrato HTTP entre backend y frontend
└── adr.{es,en}.md           # decisiones de arquitectura
backend/
├── conventions/
│   ├── architecture.{es,en}.md      # principios, estructura, responsabilidades, eventos
│   ├── code-conventions.{es,en}.md  # sufijos, código, DTOs, errores, config, terceros
│   ├── concurrency.{es,en}.md       # escrituras condicionales, version, unicidad, idempotencia
│   ├── mcp.{es,en}.md               # MCP proxy, auth, tools, resources, prompts
│   └── testing.{es,en}.md           # niveles, dobles, integración
├── templates/
│   ├── AGENTS.{es,en}.md            # plantilla raíz backend
│   ├── AGENTS.go.{es,en}.md         # plantilla raíz Go
│   ├── module-AGENTS.{es,en}.md     # plantilla por módulo backend
│   ├── module-AGENTS.go.{es,en}.md  # plantilla por módulo Go
│   ├── mcp-tool.{es,en}.md          # plantilla de tool MCP
│   ├── mcp-resource.{es,en}.md      # plantilla de resource MCP
│   └── mcp-prompt.{es,en}.md        # plantilla de prompt MCP
├── examples/
│   ├── module-posts.{es,en}.md      # implementación de referencia backend
│   └── module-posts-go.{es,en}.md   # implementación de referencia Go
└── ports/
    ├── nestjs.{es,en}.md            # traducción a NestJS
    └── go.{es,en}.md                # traducción a Go
frontend/
├── conventions/
│   ├── architecture.{es,en}.md      # módulos, pages, widgets, components, services, api
│   ├── data.{es,en}.md              # consumo de API, estado local, mutaciones
│   ├── routing.{es,en}.md           # tabs, modales por URL, carga por ruta
│   └── testing.{es,en}.md           # niveles de test por pieza
├── templates/
│   ├── AGENTS.{es,en}.md            # plantilla raíz web/mobile
│   └── module-AGENTS.{es,en}.md     # plantilla por módulo frontend
├── examples/
│   └── module-projects.{es,en}.md   # implementación de referencia frontend
└── ports/
    ├── angular.{es,en}.md           # traducción a Angular
    ├── react.{es,en}.md             # traducción a React
    └── react-native.{es,en}.md      # traducción a React Native
templates/
└── AGENTS.monorepo.{es,en}.md   # plantilla raíz de monorepo (--init-monorepo)
scripts/
├── sync-playbook.ps1        # vendoriza un lado y un idioma (Windows)
├── sync-playbook.sh         # vendoriza un lado y un idioma (bash)
├── check-playbook.ps1       # verifica paridad, links, referencias §, límites y voseo (Windows)
└── check-playbook.sh        # ídem (bash)
CHANGELOG.md                 # cambios que afectan a proyectos vendorizados
```

`README.md`, `AGENTS.md` y `CHANGELOG.md` raíz son archivos meta y se mantienen solo en español.

## Criterios de edición

- El español es la fuente. Todo cambio se hace en el `.es.md` y se replica en el `.en.md` en el mismo commit.
- Ambas versiones mantienen la misma composición: mismos headings, orden, tablas, filas y bloques de código.
- Si un cambio afecta a ambos lados, se actualiza `base/`; si es de un lado, no se toca el otro.
- Un port no redefine reglas: solo traduce cómo se aplican y qué está prohibido en ese stack.
- Si cambia una regla del playbook que afecta a un port, el port se actualiza en ambos idiomas.
- Cambios de fondo (principios, estructura de módulo): justificar en el mensaje del commit.
- Correcciones de redacción o ejemplos: directas, en ambos idiomas.
- Si un cambio en `base/` contradice una plantilla, se actualizan ambos en el mismo commit.
- Un documento de un lado no referencia archivos del otro.
- Los `.ps1` de `scripts/` se guardan como UTF-8 **con BOM**: Windows PowerShell 5.1 lo necesita para leer los acentos.
- Un cambio que obliga a un proyecto ya vendorizado a cambiar código o su `AGENTS.md` agrega una entrada
  `BREAKING` en `CHANGELOG.md` en el mismo commit. Otros cambios de reglas se registran sin la marca.
- Una referencia entre documentos de carpetas distintas va en código (`` `http-contract.md` §3 ``), no como
  link: el link relativo no sobrevive a la vendorización.
- Los archivos que escribe el script son UTF-8 sin BOM.
- Los `{{placeholders}}` de las plantillas se mantienen: son intencionales.
