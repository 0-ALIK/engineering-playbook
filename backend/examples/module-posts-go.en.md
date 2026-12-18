# Example: `posts` module in Go

Reference implementation with one package per module, `net/http`, `pgx` and stdlib.
The whole module lives in `internal/posts` and is composed in `cmd/server/main.go`.

```text
internal/posts/
├── post_models.go
├── post_contract.go
├── post_dto.go
├── create_post_command.go
├── get_post_query.go
├── post_repository.go
├── post_read_repository.go
├── post_handler.go
├── post_errors.go
├── post_events.go
├── notify_post_created_listener.go
├── list_posts_mcp_tool.go
└── create_post_command_test.go
```

There are no `commands/`, `queries/` or `dtos/`: they would be separate packages and would break
the module's encapsulation.

## Models

```go
// post_models.go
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
```

## Contracts

```go
// post_contract.go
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

## DTOs

```go
// post_dto.go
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

## Command

```go
// create_post_command.go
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

## Query

```go
// get_post_query.go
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

## Repositories

```go
// post_repository.go
package posts

import (
    "context"

    "github.com/jackc/pgx/v5"
    "github.com/jackc/pgx/v5/pgconn"
)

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
```

```go
// post_read_repository.go
package posts

import (
    "context"
    "errors"

    "github.com/jackc/pgx/v5"
)

type PostReadRepository struct {
    db DBTX
}

func NewPostReadRepository(db DBTX) *PostReadRepository {
    return &PostReadRepository{db: db}
}

func (r *PostReadRepository) FindByID(ctx context.Context, id, organizationID string) (*Post, error) {
    var post Post
    err := r.db.QueryRow(ctx,
        `SELECT id, organization_id, author_id, title, status, created_at
           FROM posts WHERE id = $1 AND organization_id = $2`,
        id, organizationID).Scan(&post.ID, &post.OrganizationID, &post.AuthorID, &post.Title, &post.Status, &post.CreatedAt)
    if errors.Is(err, pgx.ErrNoRows) {
        return nil, nil
    }
    if err != nil {
        return nil, err
    }
    return &post, nil
}
```

## Handler

```go
// post_handler.go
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

## Errors

```go
// post_errors.go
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

## Events

```go
// post_events.go
package posts

type PostCreatedEvent struct {
    PostID   string
    AuthorID string
}
```

```go
// notify_post_created_listener.go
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

It is published after the commit. No ordering or exactly-once delivery.

## Composition

```go
// cmd/server/main.go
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

    if err := server.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
        slog.Error("server failed", "error", err)
        os.Exit(1)
    }
}
```

## MCP

```go
// list_posts_mcp_tool.go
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

MCP is a separate binary: it forwards the bearer to the API and imports neither the repo nor the DB.

## Tests

```go
// create_post_command_test.go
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

## What the example shows

- A single package for the whole module; no subdirectories per layer.
- Command and query as functions with explicit dependencies.
- Handler with `net/http` and Go 1.22 path params.
- Repository with parameterized SQL and `pgx`.
- DTO with manual validation and explicit mapping.
- Event published after the write.
- Composition in `main.go`, with no global variables.
- MCP proxy that forwards the bearer and does not touch the DB.
