# Port: Go

Traducción de las convenciones a Go. No redefine reglas: indica cómo se aplican.
Go prioriza simplicidad, biblioteca estándar y composición explícita.

## Stack

- Go 1.22+
- HTTP: `net/http` + `http.ServeMux` con path params
- Base de datos: `github.com/jackc/pgx/v5` + `pgxpool`
- Logs: `log/slog`
- IDs: `github.com/google/uuid`
- MCP: `github.com/mark3labs/mcp-go`, encapsulado en `platform/mcp`
- Tests: `testing` + `net/http/httptest`
- Sin ORM, sin DI container y sin framework HTTP.

## 1. Decisiones

| Tema | En Go |
| --- | --- |
| Módulo | Un package por módulo: `internal/<modulo>` |
| Comandos y queries | Funciones en ese package, con dependencias explícitas |
| Composición | `cmd/<app>/main.go`; sin contenedor |
| DTOs | Structs con `Validate()` manual |
| Errores de dominio | Tipos que implementan `error` |
| Controller | Handler + `http.ServeMux` |
| Repositorios | Structs con `pgxpool` y SQL directo |
| Eventos | Bus in-memory detrás de una interfaz |
| Tests | `testing`, table-driven y fakes |
| MCP | Binario separado que hace proxy al API |

Lo que **no** cambia: un archivo por caso de uso, límites entre módulos, modelos pasivos,
CQRS pragmático, errores con `code`, contrato público del módulo y prohibición de `shared/`.

### Prohibido en Go

- Subdirectorios `commands/`, `queries/`, `dtos/`, `services/` dentro del módulo. Cada uno sería otro package y generaría ciclos.
- Separar por capa técnica en packages: se separa por **subdominio**, no por rol.
- Gin, Echo, Fiber o cualquier framework HTTP: `net/http` alcanza.
- GORM, Ent o cualquier ORM: SQL directo o `sqlc` si se busca type-safety.
- Wire, `uber/fx` o `dig`: la composición es explícita en `main.go`.
- Validación por reflection: `Validate()` manual; `validator/v10` solo si el proyecto ya lo usa.
- `panic` en código de negocio: solo en `main` para fallos de arranque.
- `init()` para lógica de aplicación.
- Estado global mutable: las dependencias se pasan por parámetro o struct.
- Goroutines sin `context.Context` y sin cancelación.

## 2. Estructura

```text
cmd/
├── server/
│   └── main.go                  # composición raíz + HTTP
└── mcp/
    └── main.go                  # MCP proxy (stdio o HTTP)

internal/
├── posts/                       # package posts
│   ├── post_models.go
│   ├── post_contract.go
│   ├── create_post_command.go
│   ├── publish_post_command.go
│   ├── get_post_query.go
│   ├── search_posts_query.go
│   ├── post_dto.go
│   ├── post_service.go
│   ├── post_repository.go
│   ├── post_read_repository.go
│   ├── post_handler.go
│   ├── post_errors.go
│   ├── post_events.go
│   ├── notify_post_created_listener.go
│   ├── list_posts_mcp_tool.go
│   ├── post_mcp_resource.go
│   ├── summarize_post_mcp_prompt.go
│   └── create_post_command_test.go
└── platform/
    ├── database/
    ├── events/
    ├── configuration/
    ├── security/
    ├── observability/
    ├── httpclient/              # cliente del API para el proxy MCP
    ├── httperrors/
    ├── ids/
    └── mcp/                     # wrapper del SDK
```

- `internal/<modulo>` es **un solo package**. Todos sus archivos comparten visibilidad.
- Los subdirectorios de `platform/` sí son packages separados porque son infraestructura, no dominio.
- Un módulo grande se parte por subdominio (`internal/billing/invoices`), nunca por capa.
- `internal/` impide imports externos al módulo.
- `cmd/` contiene solo composición y arranque.

## 3. Nombres

| Busco… | Archivo |
| --- | --- |
| Modelos | `<agregado>_models.go` |
| Contratos e interfaces | `<agregado>_contract.go` |
| Un comando | `<accion>_command.go` |
| Una query | `<accion>_query.go` |
| DTOs | `<agregado>_dto.go` |
| Un servicio | `<agregado>_service.go` |
| Repo de escritura | `<agregado>_repository.go` |
| Read repo | `<agregado>_read_repository.go` |
| Handler HTTP | `<agregado>_handler.go` |
| Errores | `<agregado>_errors.go` |
| Eventos | `<agregado>_events.go` |
| Un listener | `<reaccion>_listener.go` |
| Tool MCP | `<accion>_mcp_tool.go` |
| Resource MCP | `<agregado>_mcp_resource.go` |
| Prompt MCP | `<accion>_mcp_prompt.go` |
| Tests | `*_test.go` |

- Packages en minúsculas y una palabra: `posts`, `httperrors`, `httpclient`.
- Archivos en `snake_case`.
- Exportado en `PascalCase`; privado en `camelCase`.
- Sin `SCREAMING_SNAKE_CASE`: las constantes exportadas van en `PascalCase`.
- El sufijo es para humanos y agentes; el compilador no lo usa.

## 4. Modelos

```go
// internal/posts/post_models.go
package posts

import "time"

type PostStatus string

const (
    StatusDraft     PostStatus = "draft"
    StatusPublished PostStatus = "published"
)

type Post struct {
    ID        string
    AuthorID  string
    Title     string
    Status    PostStatus
    CreatedAt time.Time
}

type PostPhoto struct {
    ID       string
    PostID   string
    URL      string
    Position int
}
```

Structs sin métodos de negocio. Los tags `json` viven en los DTOs, no en el modelo.

## 5. Contratos

```go
// internal/posts/post_contract.go
package posts

import "context"

type PostWriter interface {
    Insert(ctx context.Context, post Post) error
}

type PostReader interface {
    FindByID(ctx context.Context, id string) (*Post, error)
}

type EventPublisher interface {
    Publish(ctx context.Context, name string, payload any)
}
```

- Interfaces pequeñas, en el mismo package, cerca del consumidor.
- `PostRepository` implementa `PostWriter`; `PostReadRepository` implementa `PostReader`.
- El módulo no importa otros módulos; solo `platform/` para efectos.

## 6. DTOs y validación

```go
// internal/posts/post_dto.go
package posts

import (
    "errors"
    "strings"
    "time"
)

type CreatePostInput struct {
    AuthorID string `json:"author_id"`
    Title    string `json:"title"`
}

func (i CreatePostInput) Validate() error {
    var problems []string
    if strings.TrimSpace(i.AuthorID) == "" {
        problems = append(problems, "author_id is required")
    }
    if strings.TrimSpace(i.Title) == "" {
        problems = append(problems, "title is required")
    }
    if len(i.Title) > 200 {
        problems = append(problems, "title must be at most 200 characters")
    }
    if len(problems) > 0 {
        return errors.New(strings.Join(problems, "; "))
    }
    return nil
}

type PostResponse struct {
    ID        string `json:"id"`
    AuthorID  string `json:"author_id"`
    Title     string `json:"title"`
    Status    string `json:"status"`
    CreatedAt string `json:"created_at"`
}

func toPostResponse(post Post) PostResponse {
    return PostResponse{
        ID:        post.ID,
        AuthorID:  post.AuthorID,
        Title:     post.Title,
        Status:    string(post.Status),
        CreatedAt: post.CreatedAt.UTC().Format(time.RFC3339),
    }
}
```

- Validación explícita y barata, sin reflection.
- El DTO de salida es un struct aparte; el mapeo es una función no exportada.
- Nunca se devuelve la fila cruda de la base.

## 7. Comandos y queries

```go
// internal/posts/create_post_command.go
package posts

import (
    "context"
    "fmt"
    "time"

    "app/internal/platform/ids"
)

type CreatePostDeps struct {
    Repo PostWriter
    Bus  EventPublisher
}

type CreatePostFunc func(ctx context.Context, input CreatePostInput) (PostResponse, error)

func NewCreatePost(deps CreatePostDeps) CreatePostFunc {
    return func(ctx context.Context, input CreatePostInput) (PostResponse, error) {
        post := Post{
            ID:        ids.New(),
            AuthorID:  input.AuthorID,
            Title:     input.Title,
            Status:    StatusDraft,
            CreatedAt: time.Now().UTC(),
        }

        if err := deps.Repo.Insert(ctx, post); err != nil {
            return PostResponse{}, fmt.Errorf("insert post: %w", err)
        }

        deps.Bus.Publish(ctx, "post.created", PostCreatedEvent{
            PostID:   post.ID,
            AuthorID: post.AuthorID,
        })

        return toPostResponse(post), nil
    }
}
```

```go
// internal/posts/get_post_query.go
package posts

import (
    "context"
    "fmt"
)

type GetPostDeps struct {
    ReadRepo PostReader
}

type GetPostFunc func(ctx context.Context, id string) (PostResponse, error)

func NewGetPost(deps GetPostDeps) GetPostFunc {
    return func(ctx context.Context, id string) (PostResponse, error) {
        post, err := deps.ReadRepo.FindByID(ctx, id)
        if err != nil {
            return PostResponse{}, fmt.Errorf("get post %s: %w", id, err)
        }
        return toPostResponse(*post), nil
    }
}
```

- `context.Context` siempre primero.
- Dependencias por interfaz pequeña definida en el mismo package.
- El comando no conoce HTTP, SQL ni el bus concreto.
- Las queries no pasan por servicios de negocio.

## 8. Handlers

```go
// internal/posts/post_handler.go
package posts

import (
    "encoding/json"
    "net/http"

    "app/internal/platform/httperrors"
)

type PostHandler struct {
    createPost CreatePostFunc
    getPost    GetPostFunc
}

func NewPostHandler(createPost CreatePostFunc, getPost GetPostFunc) *PostHandler {
    return &PostHandler{createPost: createPost, getPost: getPost}
}

func (h *PostHandler) RegisterRoutes(mux *http.ServeMux) {
    mux.HandleFunc("POST /posts", h.create)
    mux.HandleFunc("GET /posts/{id}", h.get)
}

func (h *PostHandler) create(w http.ResponseWriter, r *http.Request) {
    var input CreatePostInput
    if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1<<20)).Decode(&input); err != nil {
        httperrors.Write(w, http.StatusBadRequest, "INVALID_JSON", "invalid JSON body")
        return
    }
    if err := input.Validate(); err != nil {
        httperrors.Write(w, http.StatusUnprocessableEntity, "VALIDATION_ERROR", err.Error())
        return
    }

    response, err := h.createPost(r.Context(), input)
    if err != nil {
        httperrors.WriteFromError(w, err)
        return
    }
    httperrors.WriteJSON(w, http.StatusCreated, response)
}

func (h *PostHandler) get(w http.ResponseWriter, r *http.Request) {
    response, err := h.getPost(r.Context(), r.PathValue("id"))
    if err != nil {
        httperrors.WriteFromError(w, err)
        return
    }
    httperrors.WriteJSON(w, http.StatusOK, response)
}
```

- Go 1.22+ permite `"GET /posts/{id}"` y `r.PathValue("id")`.
- El handler decodifica, valida, delega y mapea errores.
- Sin lógica de negocio ni SQL.

## 9. Repositorios

```go
// internal/posts/post_repository.go
package posts

import (
    "context"

    "github.com/jackc/pgx/v5"
    "github.com/jackc/pgx/v5/pgconn"
)

// DBTX lo implementan *pgxpool.Pool y pgx.Tx.
type DBTX interface {
    Exec(ctx context.Context, sql string, args ...any) (pgconn.CommandTag, error)
    QueryRow(ctx context.Context, sql string, args ...any) pgx.Row
    Query(ctx context.Context, sql string, args ...any) (pgx.Rows, error)
}

type PostRepository struct {
    db DBTX
}

func NewPostRepository(db DBTX) *PostRepository {
    return &PostRepository{db: db}
}

func (r *PostRepository) Insert(ctx context.Context, post Post) error {
    _, err := r.db.Exec(ctx,
        `INSERT INTO posts (id, author_id, title, status, created_at)
         VALUES ($1, $2, $3, $4, $5)`,
        post.ID, post.AuthorID, post.Title, string(post.Status), post.CreatedAt)
    return err
}
```

- SQL parametrizado siempre.
- El repo no decide reglas de negocio.
- Transacciones: se abre en el comando y se pasa el `pgx.Tx` a los métodos del repo.
- `PostReadRepository` implementa `PostReader` con proyecciones; no reconstruye el agregado.

## 10. Errores

```go
// internal/platform/errors/app_error.go
package apperrors

type AppError struct {
    Code    string
    Message string
    Status  int
    Err     error
}

func (e *AppError) Error() string { return e.Message }
func (e *AppError) Unwrap() error { return e.Err }

func New(code, message string, status int) *AppError {
    return &AppError{Code: code, Message: message, Status: status}
}
```

```go
// internal/posts/post_errors.go
package posts

import apperrors "app/internal/platform/errors"

func PostNotFound(id string) error {
    return &apperrors.AppError{
        Code:    "POST_NOT_FOUND",
        Message: "post not found",
        Status:  404,
    }
}
```

- El dominio devuelve errores con `code` y `status`.
- El handler mapea con `errors.As`; nunca compara strings.
- Se envuelve con `%w` para conservar la cadena.
- No se exponen detalles internos ni stack traces.

## 11. Eventos y listeners

```go
// internal/posts/post_events.go
package posts

type PostCreatedEvent struct {
    PostID   string
    AuthorID string
}
```

```go
// internal/posts/notify_post_created_listener.go
package posts

import (
    "context"
    "log/slog"

    "app/internal/platform/events"
)

func NotifyPostCreated(ctx context.Context, payload any) {
    created, ok := payload.(PostCreatedEvent)
    if !ok {
        return
    }
    slog.Info("post created", "post_id", created.PostID, "author_id", created.AuthorID)
}

func RegisterPostListeners(bus events.Bus) {
    bus.Subscribe("post.created", NotifyPostCreated)
}
```

- El evento se define en el módulo que lo produce.
- El listener vive en el módulo que reacciona.
- Se publica después de confirmar la escritura.
- Sin orden, sin entrega única y sin garantía de ejecución.
- Para mensajería crítica: outbox y un broker, no el bus in-memory.

## 12. Composición

```go
// cmd/server/main.go
package main

import (
    "context"
    "errors"
    "log/slog"
    "net/http"
    "os"
    "os/signal"
    "syscall"
    "time"

    "app/internal/platform/configuration"
    "app/internal/platform/database"
    "app/internal/platform/events"
    "app/internal/posts"
)

func main() {
    ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
    defer stop()

    cfg := configuration.Load()
    db, err := database.Connect(ctx, cfg.DatabaseURL)
    if err != nil {
        slog.Error("database connection failed", "error", err)
        os.Exit(1)
    }
    defer db.Close()

    bus := events.NewInMemoryBus()
    posts.RegisterPostListeners(bus)

    repo := posts.NewPostRepository(db)
    createPost := posts.NewCreatePost(posts.CreatePostDeps{Repo: repo, Bus: bus})
    getPost := posts.NewGetPost(posts.GetPostDeps{ReadRepo: posts.NewPostReadRepository(db)})

    mux := http.NewServeMux()
    posts.NewPostHandler(createPost, getPost).RegisterRoutes(mux)

    server := &http.Server{
        Addr:              ":" + cfg.Port,
        Handler:           mux,
        ReadHeaderTimeout: 5 * time.Second,
    }

    go func() {
        <-ctx.Done()
        shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
        defer cancel()
        _ = server.Shutdown(shutdownCtx)
    }()

    slog.Info("server started", "port", cfg.Port)
    if err := server.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
        slog.Error("server failed", "error", err)
        os.Exit(1)
    }
}
```

- `main.go` es el único lugar que conoce todas las implementaciones.
- Sin variables globales.
- `context` y `signal.NotifyContext` para apagado ordenado.
- `http.Server` con timeouts.

## 13. MCP

El MCP es un binario separado y un proxy: no importa el dominio ni toca la DB.
`platform/mcp` encapsula el SDK; el módulo solo registra primitives.

```go
// internal/posts/list_posts_mcp_tool.go
package posts

import (
    "context"

    "app/internal/platform/httpclient"
    "app/internal/platform/mcp"
)

func RegisterListPostsTool(server *mcp.Server, api *httpclient.Client) {
    server.Tool("posts_list", "Lists posts with cursor pagination. Read-only.",
        func(ctx context.Context, args map[string]any) (any, error) {
            return api.Get(ctx, "/posts", args)
        },
    )
}
```

```go
// cmd/mcp/main.go
func main() {
    api := httpclient.New(os.Getenv("API_URL"))
    server := mcp.NewServer("app", "1.0.0")

    posts.RegisterListPostsTool(server, api)
    posts.RegisterPostResource(server, api)
    posts.RegisterSummarizePostPrompt(server)

    if err := server.ServeStdio(); err != nil {
        log.Fatal(err)
    }
}
```

- El bearer sale del contexto de la sesión; en stdio se configura por entorno y en HTTP por header.
- El API valida identidad, scopes, organización y ownership.
- Resources y prompts se registran en el mismo package del módulo.
- En stdio, los logs van a stderr; stdout es el protocolo.
- El MCP no importa `internal/posts` desde `platform/mcp`; `cmd/mcp` compone.

## 14. Testing

```go
// internal/posts/create_post_command_test.go
package posts

import (
    "context"
    "testing"
)

type fakeRepo struct{ inserted []Post }

func (f *fakeRepo) Insert(ctx context.Context, post Post) error {
    f.inserted = append(f.inserted, post)
    return nil
}

type fakeBus struct{ published []any }

func (f *fakeBus) Publish(ctx context.Context, name string, payload any) {
    f.published = append(f.published, payload)
}

func TestCreatePost(t *testing.T) {
    t.Parallel()

    repo := &fakeRepo{}
    bus := &fakeBus{}
    createPost := NewCreatePost(CreatePostDeps{Repo: repo, Bus: bus})

    response, err := createPost(context.Background(), CreatePostInput{
        AuthorID: "550e8400-e29b-41d4-a716-446655440000",
        Title:    "Hello",
    })
    if err != nil {
        t.Fatalf("unexpected error: %v", err)
    }
    if response.Title != "Hello" {
        t.Errorf("title = %q, want %q", response.Title, "Hello")
    }
    if len(repo.inserted) != 1 {
        t.Errorf("inserted = %d, want 1", len(repo.inserted))
    }
}
```

- `testing` y table-driven; sin framework de assertions.
- Los fakes implementan las interfaces del package.
- `httptest` para handlers; `-race` en CI.
- Integración de repos contra Postgres efímero.
- Contrato MCP con snapshot de tools/resources/prompts y matriz de auth.

## 15. Checklist

- [ ] Todo el módulo es **un package**; no hay subdirectorios por capa.
- [ ] `context.Context` como primer parámetro en comandos, queries, repos y handlers.
- [ ] Dependencias explícitas; sin variables globales.
- [ ] Errores envueltos con `%w` y mapeados con `errors.As`.
- [ ] SQL parametrizado; transacción cuando hay más de una escritura.
- [ ] Handler sin lógica: decodifica, valida, delega, mapea.
- [ ] Modelos sin tags de transporte ni métodos de negocio.
- [ ] Evento publicado después del commit.
- [ ] Tests con fakes; `go test -race ./...`.
- [ ] `gofmt` y `go vet` limpios.
- [ ] MCP: tool reenvía el bearer y no importa repos ni DB.

## 16. Qué no se implementa

- Subpackages por capa (`commands`, `queries`, `dtos`) dentro de un módulo.
- ORM, migraciones automáticas o entidades con lógica.
- DI container, service locator o `init()` con dependencias.
- Framework HTTP, router de terceros o middleware mágico.
- Validación por reflection.
- Panic/recover como control de flujo.
- Goroutines sin cancelación ni límite.
- `shared/`, `helpers/` o packages `utils`.
