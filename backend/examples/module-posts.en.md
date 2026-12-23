# Reference example: `posts` module

Minimal and complete implementation of a module following the conventions. It serves as a mold:
copy the shape, not the domain.

Domain: an author creates draft posts, adds photos, and publishes.

```text
modules/posts/
├── commands/
│   ├── create-post.command.ts
│   ├── add-photo.command.ts
│   └── publish-post.command.ts
├── queries/
│   ├── get-post.query.ts
│   └── search-posts.query.ts
├── dtos/
│   ├── create-post.dto.ts
│   ├── add-photo.dto.ts
│   ├── search-posts.dto.ts
│   ├── post-summary.dto.ts
│   └── post-response.dto.ts
├── services/
│   └── post-publication.service.ts
├── adapters/
│   └── image-storage.adapter.ts
├── mcp/
│   ├── list-posts.tool.ts
│   ├── post.resource.ts
│   └── summarize-post.prompt.ts
├── post.models.ts
├── post.events.ts
├── post.repo.ts
├── post.read-repo.ts
├── post.errors.ts
├── post.controller.ts
├── posts.mcp.ts
└── index.ts
```

## Models

```ts
// post.models.ts
export interface Post {
  id: string;
  organizationId: string;
  authorId: string;
  title: string;
  status: 'draft' | 'published';
  createdAt: Date;
}

export interface PostPhoto {
  id: string;
  postId: string;
  url: string;
  position: number;
}
```

## Errors

```ts
// post.errors.ts
import { AppError } from '@platform/errors/app-error';
import type { PostResponseDto } from './dtos/post-response.dto';

export class PostNotFoundError extends AppError {
  readonly code = 'POST_NOT_FOUND';
  readonly kind = 'not_found';
  constructor(id: string) {
    super(`Post ${id} does not exist`);
  }
}

export class PostAlreadyPublishedError extends AppError {
  readonly code = 'POST_ALREADY_PUBLISHED';
  readonly kind = 'conflict';
  constructor(id: string, readonly current?: PostResponseDto) {
    super(`Post ${id} is already published`);
  }
}

export class PostWithoutPhotosError extends AppError {
  readonly code = 'POST_WITHOUT_PHOTOS';
  readonly kind = 'invalid';
  constructor(id: string) {
    super(`Post ${id} needs at least one photo`);
  }
}

export class NotPostAuthorError extends AppError {
  readonly code = 'NOT_POST_AUTHOR';
  readonly kind = 'forbidden';
  constructor(id: string) {
    super(`Only the author can publish post ${id}`);
  }
}
```

The `kind` is semantic; `platform/errors/http-status.ts` translates it to 404, 409, 422 or 403.

## DTOs

```ts
// dtos/create-post.dto.ts
import { z } from 'zod';

export const createPostSchema = z.object({
  title: z.string().min(1).max(200),
});

export type CreatePostDto = z.infer<typeof createPostSchema>;
```

The author and the organization do not come in the body: they come from the `actor`.

```ts
// dtos/post-response.dto.ts
import type { Post, PostPhoto } from '../post.models';

export interface PostResponseDto {
  id: string;
  authorId: string;
  title: string;
  status: 'draft' | 'published';
  createdAt: string;
  photos: PostPhotoResponseDto[];
}

export interface PostPhotoResponseDto {
  id: string;
  url: string;
  position: number;
}

export function toPostResponse(post: Post, photos: PostPhoto[] = []): PostResponseDto {
  return {
    id: post.id,
    authorId: post.authorId,
    title: post.title,
    status: post.status,
    createdAt: post.createdAt.toISOString(),
    photos: photos.map((p) => ({ id: p.id, url: p.url, position: p.position })),
  };
}
```

`organizationId` is not part of the response: the mapper decides field by field what is exposed.

## Repositories

```ts
// post.repo.ts
import { db } from '@platform/database/client';
import type { Post, PostPhoto } from './post.models';

export async function findById(id: string, organizationId: string): Promise<Post | null> {
  return db.queryOne<Post>(
    `select id, organization_id as "organizationId", author_id as "authorId", title, status,
            created_at as "createdAt"
       from posts where id = $1 and organization_id = $2`,
    [id, organizationId],
  );
}

export async function findPhotos(postId: string): Promise<PostPhoto[]> {
  return db.queryMany<PostPhoto>(
    `select id, post_id as "postId", url, position
       from post_photos where post_id = $1 order by position`,
    [postId],
  );
}

export async function insert(post: Post): Promise<void> {
  await db.query(
    'insert into posts (id, organization_id, author_id, title, status, created_at) values ($1,$2,$3,$4,$5,$6)',
    [post.id, post.organizationId, post.authorId, post.title, post.status, post.createdAt],
  );
}

export async function transitionStatus(
  id: string,
  organizationId: string,
  from: Post['status'],
  to: Post['status'],
): Promise<Post | null> {
  return db.queryOne<Post>(                          // the condition goes in the where
    `update posts set status = $4
      where id = $1 and organization_id = $2 and status = $3
  returning id, organization_id as "organizationId", author_id as "authorId", title, status,
            created_at as "createdAt"`,
    [id, organizationId, from, to],
  );
}

export async function addPhoto(photo: PostPhoto): Promise<void> {
  await db.query('insert into post_photos (id, post_id, url, position) values ($1,$2,$3,$4)', [
    photo.id, photo.postId, photo.url, photo.position,
  ]);
}
```

```ts
// post.read-repo.ts
import { db } from '@platform/database/client';
import type { Page } from '@platform/http/page';
import type { PostSummaryDto } from './dtos/post-summary.dto';

export async function searchPosts(
  organizationId: string,
  term: string,
  page: number,
  limit: number,
): Promise<Page<PostSummaryDto>> {
  const items = await db.queryMany<PostSummaryDto>(
    `select id, author_id as "authorId", title, status
       from posts
      where organization_id = $1 and title ilike $2
      order by created_at desc
      limit $3 offset $4`,
    [organizationId, `%${term}%`, limit, (page - 1) * limit],
  );
  const total = await db.count(
    'select count(*) from posts where organization_id = $1 and title ilike $2',
    [organizationId, `%${term}%`],
  );
  return { items, page, limit, total };
}
```

The projection lists the columns one by one: it is the output DTO's allowlist, never `select *`.

## Services

```ts
// services/post-publication.service.ts
import type { Post, PostPhoto } from '../post.models';
import { NotPostAuthorError, PostAlreadyPublishedError, PostWithoutPhotosError } from '../post.errors';

export function assertCanPublish(post: Post, photos: PostPhoto[], userId: string): void {
  if (post.authorId !== userId) throw new NotPostAuthorError(post.id);
  if (post.status === 'published') throw new PostAlreadyPublishedError(post.id);
  if (photos.length === 0) throw new PostWithoutPhotosError(post.id);
}
```

Pure function: it does not touch DB or HTTP. The command decides when to call it.

## Adapters

```ts
// adapters/image-storage.adapter.ts
import { S3Client, PutObjectCommand } from '@aws-sdk/client-s3';
import { config } from '@platform/configuration/config';

const client = new S3Client({ region: config.aws.region });

export async function uploadImage(file: Buffer, key: string): Promise<string> {
  await client.send(new PutObjectCommand({ Bucket: config.aws.bucket, Key: key, Body: file }));
  return `${config.aws.publicUrl}/${key}`;
}
```

The only file in the module that knows the SDK. It returns a URL, not an AWS object.

## Commands

```ts
// commands/create-post.command.ts
import { newId } from '@platform/configuration/ids';
import { publish } from '@platform/events/bus';
import type { Actor } from '@platform/security/actor';
import type { CreatePostDto } from '../dtos/create-post.dto';
import { toPostResponse, type PostResponseDto } from '../dtos/post-response.dto';
import * as repo from '../post.repo';
import { PostCreatedEvent } from '../post.events';

export async function createPost(input: CreatePostDto, actor: Actor): Promise<PostResponseDto> {
  const post = {
    id: newId(),
    organizationId: actor.organizationId,
    authorId: actor.userId,
    title: input.title,
    status: 'draft' as const,
    createdAt: new Date(),
  };

  await repo.insert(post);
  await publish(PostCreatedEvent, { postId: post.id, authorId: post.authorId });

  return toPostResponse(post);
}
```

```ts
// commands/publish-post.command.ts
import { publish } from '@platform/events/bus';
import type { Actor } from '@platform/security/actor';
import * as repo from '../post.repo';
import { PostAlreadyPublishedError, PostNotFoundError } from '../post.errors';
import { assertCanPublish } from '../services/post-publication.service';
import { toPostResponse, type PostResponseDto } from '../dtos/post-response.dto';
import { PostPublishedEvent } from '../post.events';

export async function publishPost(postId: string, actor: Actor): Promise<PostResponseDto> {
  const post = await repo.findById(postId, actor.organizationId);   // another organization → null
  if (!post) throw new PostNotFoundError(postId);

  const photos = await repo.findPhotos(postId);
  assertCanPublish(post, photos, actor.userId);      // rule: clear error in the common case

  const published = await repo.transitionStatus(postId, actor.organizationId, 'draft', 'published');
  if (!published) {                                  // another request won: re-read
    const current = await repo.findById(postId, actor.organizationId);
    if (!current) throw new PostNotFoundError(postId);
    throw new PostAlreadyPublishedError(postId, toPostResponse(current, photos));
  }
  await publish(PostPublishedEvent, { postId, publishedAt: new Date().toISOString() });

  return toPostResponse(published, photos);
}
```

## Queries

```ts
// queries/search-posts.query.ts
import type { Page } from '@platform/http/page';
import type { Actor } from '@platform/security/actor';
import * as readRepo from '../post.read-repo';
import type { SearchPostsDto } from '../dtos/search-posts.dto';
import type { PostSummaryDto } from '../dtos/post-summary.dto';

export async function searchPosts(input: SearchPostsDto, actor: Actor): Promise<Page<PostSummaryDto>> {
  return readRepo.searchPosts(actor.organizationId, input.term, input.page, input.limit);
}
```

```ts
// queries/get-post.query.ts
import type { Actor } from '@platform/security/actor';
import * as repo from '../post.repo';
import { PostNotFoundError } from '../post.errors';
import { toPostResponse, type PostResponseDto } from '../dtos/post-response.dto';

export async function getPost(id: string, actor: Actor): Promise<PostResponseDto> {
  const post = await repo.findById(id, actor.organizationId);
  if (!post) throw new PostNotFoundError(id);
  return toPostResponse(post, await repo.findPhotos(id));
}
```

No services: it is a pure read. `SearchPostsDto` validates `page` (≥ 1) and `limit` (1–100, default 20).

## Events

One file per aggregate. Integration events share the file and are distinguished by the symbol.

```ts
// post.events.ts
import { defineEvent } from '@platform/events/define-event';

export interface PostCreatedPayload {
  postId: string;
  authorId: string;
}

export interface PostPublishedPayload {
  postId: string;
  publishedAt: string;
}

export const PostCreatedEvent = defineEvent<PostCreatedPayload>('post.created');
export const PostPublishedEvent = defineEvent<PostPublishedPayload>('post.published');
```

## MCP

MCP is a proxy: it forwards the bearer to the API and does not access the DB. The primitives are listed in
`posts.mcp.ts`, which is the only part of the module that `src/mcp.ts` imports.

```ts
// mcp/list-posts.tool.ts
import { defineTool } from '@platform/mcp/define-tool';
import { ok } from '@platform/mcp/result';
import { searchPostsSchema } from '../dtos/search-posts.dto';

export const listPostsTool = defineTool({
  name: 'posts_list',
  title: 'List posts',
  description: 'Lists posts with page/limit pagination. Use it to find a post id. Read-only.',
  input: searchPostsSchema,
  requiredScopes: ['posts:read'],
  annotations: { readOnlyHint: true },
  handler: async (input, ctx) => ok(await ctx.api.posts.list(input, ctx.token), { summary: true }),
});
```

```ts
// mcp/post.resource.ts
import { defineResource } from '@platform/mcp/define-resource';
import { resourceJson } from '@platform/mcp/result';

export const postResource = defineResource({
  uri: 'app://posts/post/{id}',
  name: 'Post',
  description: 'Read-only representation of a post.',
  mimeType: 'application/json',
  requiredScopes: ['posts:read'],
  handler: async (params, ctx) => {
    const post = await ctx.api.posts.get(params.id, ctx.token);
    return resourceJson(`app://posts/post/${params.id}`, post);
  },
});
```

```ts
// mcp/summarize-post.prompt.ts
import { z } from 'zod';
import { definePrompt } from '@platform/mcp/define-prompt';

export const summarizePostPrompt = definePrompt({
  name: 'posts_summarize',
  title: 'Summarize post',
  description: 'Provides a reusable instruction to summarize a post for a reviewer.',
  args: { id: z.string() },
  requiredScopes: ['posts:read'],
  handler: async (args) => ({
    messages: [{ role: 'user', content: { type: 'text', text: `Summarize post ${args.id}` } }],
  }),
});
```

```ts
// posts.mcp.ts
import { listPostsTool } from './mcp/list-posts.tool';
import { postResource } from './mcp/post.resource';
import { summarizePostPrompt } from './mcp/summarize-post.prompt';

export const postsMcp = {
  tools: [listPostsTool],
  resources: [postResource],
  prompts: [summarizePostPrompt],
};
```

```ts
// src/mcp.ts
import { createMcpServer, registerMcp, startStdio } from '@platform/mcp/server';
import { postsMcp } from '@modules/posts/posts.mcp';   // single exception to importing through index.ts

const server = createMcpServer();
registerMcp(server, postsMcp);
await startStdio(server);
```

- `posts_list` requires `posts:read`; the API validates identity, organization and ownership.
- Neither the handler nor `src/mcp.ts` loads `post.repo.ts`, commands or `platform/database`.
- In stdio, logs go to stderr.

## Controller

```ts
// post.controller.ts
import { Router } from 'express';
import { requireScopes } from '@platform/security/require-scopes';
import { createPostSchema } from './dtos/create-post.dto';
import { searchPostsSchema } from './dtos/search-posts.dto';
import { createPost } from './commands/create-post.command';
import { publishPost } from './commands/publish-post.command';
import { getPost } from './queries/get-post.query';
import { searchPosts } from './queries/search-posts.query';

// Express 5: async errors reach the global handler on their own, which translates `kind` → status.
export const postRoutes = Router();

postRoutes.get('/', requireScopes('posts:read'), async (req, res) => {
  res.json(await searchPosts(searchPostsSchema.parse(req.query), req.actor));
});

postRoutes.post('/', requireScopes('posts:write'), async (req, res) => {
  const input = createPostSchema.parse(req.body);   // validates and types; invalid → 422
  res.status(201).json(await createPost(input, req.actor));
});

postRoutes.post('/:id/publish', requireScopes('posts:write'), async (req, res) => {
  res.json(await publishPost(req.params.id, req.actor));
});

postRoutes.get('/:id', requireScopes('posts:read'), async (req, res) => {
  res.json(await getPost(req.params.id, req.actor));
});
```

`req.actor` is built from the token by the global `platform/security` middleware.

## Public contract

```ts
// index.ts
export { createPost } from './commands/create-post.command';
export { publishPost } from './commands/publish-post.command';
export { getPost } from './queries/get-post.query';
export { searchPosts } from './queries/search-posts.query';
export type { CreatePostDto } from './dtos/create-post.dto';
export type { PostResponseDto } from './dtos/post-response.dto';
export {
  PostCreatedEvent,
  PostPublishedEvent,
  type PostCreatedPayload,
  type PostPublishedPayload,
} from './post.events';
```

Another module can do `import { createPost } from '@modules/posts'`. Nothing else.
`posts` publishes events but does not consume them, so it does not expose `registerListeners()`.
`postsMcp` is not here: only `src/mcp.ts` imports it, from `posts.mcp.ts`.

## Listener in the reacting module

```ts
// modules/notifications/listeners/notify-post-created.listener.ts
import type { EventBus } from '@platform/events/bus';
import { PostCreatedEvent, type PostCreatedPayload } from '@modules/posts';
import { sendPush } from '../adapters/push.adapter';

export async function notifyPostCreated(payload: PostCreatedPayload): Promise<void> {
  await sendPush(payload.authorId, 'Your post was created');
}

export function registerListeners(bus: EventBus): void {
  bus.subscribe(PostCreatedEvent, notifyPostCreated);
}
```

## Composition

```ts
// platform/configuration/composition.ts
import type { EventBus } from '@platform/events/bus';
import { registerListeners as registerNotificationListeners } from '@modules/notifications';

export function compose(bus: EventBus): void {
  registerNotificationListeners(bus);
}
```

```ts
// main.ts
import { config } from '@platform/configuration/config';
import { bus } from '@platform/events/bus';
import { compose } from '@platform/configuration/composition';
import { startServer } from '@platform/http/server';

compose(bus);
startServer(config.port);
```

## What the example shows

- One file per use case, with a predictable name.
- Business rule in a pure service; the command only orchestrates.
- Errors with a semantic `kind`, without HTTP statuses in the domain.
- `actor` from the token: the organization filters in the repo and authorship is validated in the service.
- State transition with the condition in the `where`: two simultaneous requests publish only once
  (see `concurrency.md`).
- Read repo with an explicit projection and a `page`/`limit`/`total` paginated response.
- Adapter that isolates the SDK: changing it does not touch the rest of the module.
- Controller without logic: declares scopes, validates and delegates.
- Small, explicit public contract; the MCP registry lives apart.
- The event is published in `posts` and consumed in `notifications`, without importing internals.
- MCP is a proxy: it forwards the bearer to the API and does not touch the DB.
