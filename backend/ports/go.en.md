# Port: Go

Translation of the conventions to Go. It does not redefine rules: it states how they apply.
Go prioritizes simplicity, the standard library and explicit composition.

## Stack

- Go 1.22+
- HTTP: `net/http` + `http.ServeMux` with path params
- Database: `github.com/jackc/pgx/v5` + `pgxpool`
- Logs: `log/slog`
- IDs: `github.com/google/uuid`
- MCP: `github.com/mark3labs/mcp-go`, wrapped in `platform/mcp`
- Tests: `testing` + `net/http/httptest`
- No ORM, no DI container and no HTTP framework.

## 1. Decisions

| Topic | In Go |
| --- | --- |
| Module | One package per module: `internal/<module>` |
| Commands and queries | Functions in that package, with explicit dependencies through interfaces (see §5) |
| Composition | `cmd/<app>/main.go`; no container |
| DTOs | Structs with manual `Validate()` |
| Domain errors | Types that implement `error` |
| Controller | Handler + `http.ServeMux` |
| Repositories | Structs with `pgxpool` and direct SQL |
| Events | In-memory bus behind an interface |
| Tests | `testing`, table-driven and fakes |
| MCP | Separate binary that proxies to the API |

What does **not** change: one file per use case, boundaries between modules, passive models,
pragmatic CQRS, errors with `code`, the module's public contract and the ban on `shared/`.

### Prohibited in Go

- Subdirectories `commands/`, `queries/`, `dtos/`, `services/` inside the module. Each one would be another package and would create cycles.
- Splitting by technical layer into packages: split by **subdomain**, not by role.
- Gin, Echo, Fiber or any HTTP framework: `net/http` is enough.
- GORM, Ent or any ORM: direct SQL or `sqlc` if type-safety is wanted.
- Wire, `uber/fx` or `dig`: composition is explicit in `main.go`.
- Validation by reflection: manual `Validate()`; `validator/v10` only if the project already uses it.
- `panic` in business code: only in `main` for startup failures.
- `init()` for application logic.
- Mutable global state: dependencies are passed by parameter or struct.
- Goroutines without `context.Context` and without cancellation.

## 2. Structure

```text
cmd/
├── server/
│   └── main.go                  # root composition + HTTP
└── mcp/
    └── main.go                  # MCP proxy (stdio or HTTP)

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
    ├── httpclient/              # API client for the MCP proxy
    ├── errors/                  # AppError and Kind
    ├── httperrors/
    ├── ids/
    └── mcp/                     # SDK wrapper
```

- `internal/<module>` is **a single package**. All its files share visibility.
- The subdirectories of `platform/` are separate packages because they are infrastructure, not domain.
- A large module is split by subdomain (`internal/billing/invoices`), never by layer.
- `internal/` prevents imports external to the module.
- `cmd/` contains only composition and startup.

## 3. Naming

| Looking for… | File |
| --- | --- |
| Models | `<aggregate>_models.go` |
| Contracts and interfaces | `<aggregate>_contract.go` |
| A command | `<action>_command.go` |
| A query | `<action>_query.go` |
| DTOs | `<aggregate>_dto.go` |
| A service | `<aggregate>_service.go` |
| Write repo | `<aggregate>_repository.go` |
| Read repo | `<aggregate>_read_repository.go` |
| HTTP handler | `<aggregate>_handler.go` |
| Errors | `<aggregate>_errors.go` |
| Events | `<aggregate>_events.go` |
| A listener | `<reaction>_listener.go` |
| MCP tool | `<action>_mcp_tool.go` |
| MCP resource | `<aggregate>_mcp_resource.go` |
| MCP prompt | `<action>_mcp_prompt.go` |
| Tests | `*_test.go` |

- Packages in lowercase and one word: `posts`, `httperrors`, `httpclient`.
- Files in `snake_case`.
- Exported in `PascalCase`; private in `camelCase`.
- No `SCREAMING_SNAKE_CASE`: exported constants go in `PascalCase`.
- The suffix is for humans and agents; the compiler does not use it.

## 4. Models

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
    ID             string
    OrganizationID string
    AuthorID       string
    Title          string
    Status         PostStatus
    CreatedAt      time.Time
}

type PostPhoto struct {
    ID       string
    PostID   string
    URL      string
    Position int
}
```

Structs without business methods. The `json` tags live in the DTOs, not in the model.

## 5. Contracts

```go
// internal/posts/post_contract.go
package posts

import "context"

type PostWriter interface {
    Insert(ctx context.Context, post Post) error
}

type PostReader interface {
    FindByID(ctx context.Context, id, organizationID string) (*Post, error)
}

type EventPublisher interface {
    Publish(ctx context.Context, name string, payload any)
}
```

- Small interfaces, in the same package, close to the consumer.
- `PostRepository` implements `PostWriter`; `PostReadRepository` implements `PostReader`.
- Why there are interfaces even with a single implementation: `architecture.md` §7 allows explicit
  dependencies when the test requires it, and in Go it always does. A test cannot replace an import
  (there is no equivalent to `vi.mock`), so the command receives its dependencies as parameters and
  the type of that parameter is a small interface defined by its consumer. It is not a preventive
  abstraction: it is the only way to use an in-memory double.
- Another module is consumed through the package's exported API (public use case constructors, DTOs
  and events); never through its repos.

## 6. DTOs and validation

```go
// internal/posts/post_dto.go
package posts

import (
    "errors"
    "strings"
    "time"
)

type CreatePostInput struct {
    Title string `json:"title"`
}

func (i CreatePostInput) Validate() error {
    var problems []string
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
    AuthorID  string `json:"authorId"`
    Title     string `json:"title"`
    Status    string `json:"status"`
    CreatedAt string `json:"createdAt"`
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

- Explicit and cheap validation, without reflection.
- The output DTO is a separate struct; the mapping is an unexported function.
- The raw database row is never returned.

## 7. Commands and queries

```go
// internal/posts/create_post_command.go
package posts

import (
    "context"
    "fmt"
    "time"

    "app/internal/platform/ids"
    "app/internal/platform/security"
)

type CreatePostDeps struct {
    Repo PostWriter
    Bus  EventPublisher
}

type CreatePostFunc func(ctx context.Context, input CreatePostInput, actor security.Actor) (PostResponse, error)

func NewCreatePost(deps CreatePostDeps) CreatePostFunc {
    return func(ctx context.Context, input CreatePostInput, actor security.Actor) (PostResponse, error) {
        post := Post{
            ID:             ids.New(),
            OrganizationID: actor.OrganizationID,
            AuthorID:       actor.UserID,
            Title:          input.Title,
            Status:         StatusDraft,
            CreatedAt:      time.Now().UTC(),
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

    "app/internal/platform/security"
)

type GetPostDeps struct {
    ReadRepo PostReader
}

type GetPostFunc func(ctx context.Context, id string, actor security.Actor) (PostResponse, error)

func NewGetPost(deps GetPostDeps) GetPostFunc {
    return func(ctx context.Context, id string, actor security.Actor) (PostResponse, error) {
        post, err := deps.ReadRepo.FindByID(ctx, id, actor.OrganizationID)
        if err != nil {
            return PostResponse{}, fmt.Errorf("get post %s: %w", id, err)
        }
        if post == nil {
            return PostResponse{}, PostNotFound(id) // otra organización = no existe
        }
        return toPostResponse(*post), nil
    }
}
```

- `context.Context` always first.
- Dependencies through a small interface defined in the same package.
- The command does not know HTTP, SQL or the concrete bus.
- Queries do not go through business services.

## 8. Handlers

```go
// internal/posts/post_handler.go
package posts

import (
    "encoding/json"
    "net/http"

    "app/internal/platform/httperrors"
    "app/internal/platform/security"
)

type PostHandler struct {
    createPost CreatePostFunc
    getPost    GetPostFunc
}

func NewPostHandler(createPost CreatePostFunc, getPost GetPostFunc) *PostHandler {
    return &PostHandler{createPost: createPost, getPost: getPost}
}

func (h *PostHandler) RegisterRoutes(mux *http.ServeMux) {
    mux.Handle("POST /posts", security.RequireScopes("posts:write", h.create))
    mux.Handle("GET /posts/{id}", security.RequireScopes("posts:read", h.get))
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

    response, err := h.createPost(r.Context(), input, security.ActorFrom(r.Context()))
    if err != nil {
        httperrors.WriteFromError(w, err)
        return
    }
    httperrors.WriteJSON(w, http.StatusCreated, response)
}

func (h *PostHandler) get(w http.ResponseWriter, r *http.Request) {
    response, err := h.getPost(r.Context(), r.PathValue("id"), security.ActorFrom(r.Context()))
    if err != nil {
        httperrors.WriteFromError(w, err)
        return
    }
    httperrors.WriteJSON(w, http.StatusOK, response)
}
```

- Go 1.22+ allows `"GET /posts/{id}"` and `r.PathValue("id")`.
- The handler decodes, validates, delegates and maps errors.
- No business logic or SQL.

## 9. Repositories

```go
// internal/posts/post_repository.go
package posts

import (
    "context"
    "errors"

    "github.com/jackc/pgx/v5"
    "github.com/jackc/pgx/v5/pgconn"
)

// DBTX is implemented by *pgxpool.Pool and pgx.Tx.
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
        `INSERT INTO posts (id, organization_id, author_id, title, status, created_at)
         VALUES ($1, $2, $3, $4, $5, $6)`,
        post.ID, post.OrganizationID, post.AuthorID, post.Title, string(post.Status), post.CreatedAt)
    return err
}

func (r *PostRepository) TransitionStatus(ctx context.Context, id, organizationID string, from, to PostStatus) (*Post, error) {
    var post Post
    err := r.db.QueryRow(ctx,
        `UPDATE posts SET status = $4
          WHERE id = $1 AND organization_id = $2 AND status = $3
      RETURNING id, organization_id, author_id, title, status, created_at`,
        id, organizationID, string(from), string(to)).
        Scan(&post.ID, &post.OrganizationID, &post.AuthorID, &post.Title, &post.Status, &post.CreatedAt)
    if errors.Is(err, pgx.ErrNoRows) {
        return nil, nil // the condition did not hold: the command re-reads
    }
    if err != nil {
        return nil, err
    }
    return &post, nil
}
```

- Parameterized SQL always.
- The repo does not decide business rules.
- Transactions: opened in the command and the `pgx.Tx` is passed to the repo methods.
- Conditional writes: the condition goes in the `WHERE` and `RETURNING` is used. Without a row, the
  command re-reads and returns `NotFound` or `Conflict` (see `concurrency.md` §4).
- Uniqueness: a `*pgconn.PgError` with `Code == "23505"` is translated into a module `Conflict` error
  with `errors.As`. Never a previous `SELECT` to check it.
- `PostReadRepository` implements `PostReader` with projections; it does not rebuild the aggregate.

## 10. Errors

```go
// internal/platform/errors/app_error.go
package apperrors

type Kind string

const (
    NotFound  Kind = "not_found"
    Conflict  Kind = "conflict"
    Invalid   Kind = "invalid"
    Forbidden Kind = "forbidden"
)

type AppError struct {
    Code    string
    Message string
    Kind    Kind
    Err     error
    Current any // resource output DTO on a Conflict; the edge returns it in error.current
}

func (e *AppError) Error() string { return e.Message }
func (e *AppError) Unwrap() error { return e.Err }

func New(code, message string, kind Kind) *AppError {
    return &AppError{Code: code, Message: message, Kind: kind}
}
```

```go
// internal/posts/post_errors.go
package posts

import apperrors "app/internal/platform/errors"

func PostNotFound(id string) error {
    return &apperrors.AppError{
        Code:    "POST_NOT_FOUND",
        Message: "post " + id + " not found",
        Kind:    apperrors.NotFound,
    }
}
```

- The domain returns errors with `code` and `kind`; `platform/httperrors` translates `kind → status`
  and builds the body of `http-contract.md` §4. The domain does not know HTTP statuses.
- The handler maps with `errors.As`; it never compares strings.
- Wrapped with `%w` to preserve the chain.
- Internal details and stack traces are not exposed.

## 11. Events and listeners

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

- The event is defined in the module that produces it.
- The listener lives in the module that reacts.
- It is published after confirming the write.
- No order, no single delivery and no execution guarantee.
- For critical messaging: outbox and a broker, not the in-memory bus.

## 12. Composition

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

- `main.go` is the only place that knows all implementations.
- No global variables.
- `context` and `signal.NotifyContext` for orderly shutdown.
- `http.Server` with timeouts.

## 13. MCP

MCP is a separate binary and a proxy: it does not build repos or open the DB.
`platform/mcp` wraps the SDK; the module only registers primitives. `cmd/mcp` imports the
module package only for its `Register*` functions: it is the Go equivalent of `<module>.mcp.ts`.

```go
// internal/posts/list_posts_mcp_tool.go
package posts

import (
    "context"

    "app/internal/platform/httpclient"
    "app/internal/platform/mcp"
)

func RegisterListPostsTool(server *mcp.Server, api *httpclient.Client) {
    server.Tool("posts_list", "Lists posts with page/limit pagination. Read-only.",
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

- The bearer comes from the session context; in stdio it is configured through the environment and in HTTP through a header.
- The API validates identity, scopes, organization and ownership.
- Resources and prompts are registered in the same module package.
- In stdio, logs go to stderr; stdout is the protocol.
- MCP does not import `internal/posts` from `platform/mcp`; `cmd/mcp` composes.

## 14. Testing

```go
// internal/posts/create_post_command_test.go
package posts

import (
    "context"
    "testing"

    "app/internal/platform/security"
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

    actor := security.Actor{UserID: "u_1", OrganizationID: "o_1"}
    response, err := createPost(context.Background(), CreatePostInput{Title: "Hello"}, actor)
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

- `testing` and table-driven; no assertion framework.
- Fakes implement the package's interfaces.
- `httptest` for handlers; `-race` in CI.
- Repo integration against an ephemeral Postgres.
- MCP contract with a snapshot of tools/resources/prompts and the auth matrix.
- Each output mapper pins the JSON keys: a new field does not leak without changing the test.

```go
// internal/posts/post_response_test.go
func TestPostResponseKeys(t *testing.T) {
    raw, err := json.Marshal(toPostResponse(Post{CreatedAt: time.Now()}))
    if err != nil {
        t.Fatal(err)
    }
    var fields map[string]any
    if err := json.Unmarshal(raw, &fields); err != nil {
        t.Fatal(err)
    }

    got := make([]string, 0, len(fields))
    for key := range fields {
        got = append(got, key)
    }
    slices.Sort(got)
    want := []string{"authorId", "createdAt", "id", "status", "title"}
    if !slices.Equal(got, want) {
        t.Errorf("keys = %v, want %v", got, want)
    }
}
```

## 15. Checklist

- [ ] The whole module is **one package**; there are no subdirectories by layer.
- [ ] `context.Context` as the first parameter in commands, queries, repos and handlers.
- [ ] Explicit dependencies; no global variables.
- [ ] Errors wrapped with `%w` and mapped with `errors.As`.
- [ ] Parameterized SQL; transaction when there is more than one write.
- [ ] Writes with the condition in the `WHERE`; none depends on a previous `SELECT`.
- [ ] Handler without logic: decodes, validates, delegates, maps.
- [ ] Models without transport tags or business methods.
- [ ] Event published after the commit.
- [ ] Tests with fakes; `go test -race ./...`.
- [ ] Clean `gofmt` and `go vet`.
- [ ] MCP: the tool forwards the bearer and does not import repos or DB.

## 16. What is not implemented

- Subpackages by layer (`commands`, `queries`, `dtos`) inside a module.
- ORM, automatic migrations or entities with logic.
- DI container, service locator or `init()` with dependencies.
- HTTP framework, third-party router or magic middleware.
- Validation by reflection.
- Panic/recover as flow control.
- Goroutines without cancellation or limit.
- `shared/`, `helpers/` or `utils` packages.
