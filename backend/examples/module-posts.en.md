# Reference example: `posts` module

Minimal, complete implementation of a module following the conventions. It serves as a template:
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
└── index.ts
```

## Models

```ts
// post.models.ts
export interface Post {
  id: string;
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
import { AppError } from '../../platform/errors/app-error';

export class PostNotFoundError extends AppError {
  readonly code = 'POST_NOT_FOUND';
  constructor(id: string) {
    super(`Post ${id} does not exist`, { status: 404 });
  }
}

export class PostAlreadyPublishedError extends AppError {
  readonly code = 'POST_ALREADY_PUBLISHED';
  constructor(id: string) {
    super(`Post ${id} is already published`, { status: 409 });
  }
}
```

## DTOs

```ts
// dtos/create-post.dto.ts
import { z } from 'zod';

export const createPostSchema = z.object({
  authorId: z.string().uuid(),
  title: z.string().min(1).max(200),
});

export type CreatePostDto = z.infer<typeof createPostSchema>;
```

```ts
// dtos/post-response.dto.ts
import type { Post, PostPhoto } from '../post.models';

export interface PostResponseDto {
  id: string;
  authorId: string;
  title: string;
  status: 'draft' | 'published';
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
    photos: photos.map((p) => ({ id: p.id, url: p.url, position: p.position })),
  };
}
```

## Repositories

```ts
// post.repo.ts
import { db } from '../../platform/database/client';
import type { Post, PostPhoto } from './post.models';

export async function findById(id: string): Promise<Post | null> {
  return db.queryOne<Post>(
    `select id, author_id as "authorId", title, status, created_at as "createdAt"
       from posts where id = $1`,
    [id],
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
  await db.query('insert into posts (id, author_id, title, status, created_at) values ($1,$2,$3,$4,$5)', [
    post.id, post.authorId, post.title, post.status, post.createdAt,
  ]);
}

export async function updateStatus(id: string, status: Post['status']): Promise<void> {
  await db.query('update posts set status = $2 where id = $1', [id, status]);
}

export async function addPhoto(photo: PostPhoto): Promise<void> {
  await db.query('insert into post_photos (id, post_id, url, position) values ($1,$2,$3,$4)', [
    photo.id, photo.postId, photo.url, photo.position,
  ]);
}
```

```ts
// post.read-repo.ts
import { db } from '../../platform/database/client';
import type { PostResponseDto } from './dtos/post-response.dto';

export async function getPostView(id: string): Promise<PostResponseDto | null> {
  return db.queryOne<PostResponseDto>(
    `select p.id, p.author_id as "authorId", p.title, p.status,
            coalesce(json_agg(json_build_object('id', ph.id, 'url', ph.url, 'position', ph.position))
                     filter (where ph.id is not null), '[]') as photos
       from posts p
       left join post_photos ph on ph.post_id = p.id
      where p.id = $1
      group by p.id`,
    [id],
  );
}

export async function searchPosts(term: string, limit: number, offset: number): Promise<PostResponseDto[]> {
  return db.queryMany<PostResponseDto>(
    `select id, author_id as "authorId", title, status
       from posts
      where title ilike $1
      order by created_at desc
      limit $2 offset $3`,
    [`%${term}%`, limit, offset],
  );
}
```

## Services

```ts
// services/post-publication.service.ts
import type { Post, PostPhoto } from '../post.models';
import { PostAlreadyPublishedError } from '../post.errors';

export const MAX_PHOTOS = 10;

export function assertCanPublish(post: Post, photos: PostPhoto[]): void {
  if (post.status === 'published') throw new PostAlreadyPublishedError(post.id);
  if (photos.length === 0) throw new Error('A post needs at least one photo');
  if (photos.length > MAX_PHOTOS) throw new Error(`Maximum ${MAX_PHOTOS} photos`);
}
```

Pure function: it does not touch DB or HTTP. The command decides when to call it.

## Adapters

```ts
// adapters/image-storage.adapter.ts
import { S3Client, PutObjectCommand } from '@aws-sdk/client-s3';
import { config } from '../../platform/configuration/config';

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
import type { CreatePostDto } from '../dtos/create-post.dto';
import { toPostResponse, type PostResponseDto } from '../dtos/post-response.dto';
import * as repo from '../post.repo';
import { newId } from '../../platform/configuration/ids';
import { publish } from '../../platform/events/bus';
import { PostCreatedEvent } from '../post.events';

export async function createPost(input: CreatePostDto): Promise<PostResponseDto> {
  const post = {
    id: newId(),
    authorId: input.authorId,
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
import * as repo from '../post.repo';
import { PostNotFoundError } from '../post.errors';
import { assertCanPublish } from '../services/post-publication.service';
import { toPostResponse, type PostResponseDto } from '../dtos/post-response.dto';
import { publish } from '../../platform/events/bus';
import { PostPublishedEvent } from '../post.events';

export async function publishPost(postId: string): Promise<PostResponseDto> {
  const post = await repo.findById(postId);
  if (!post) throw new PostNotFoundError(postId);

  const photos = await repo.findPhotos(postId);
  assertCanPublish(post, photos);                    // rule
  await repo.updateStatus(postId, 'published');      // persistence
  await publish(PostPublishedEvent, { postId, publishedAt: new Date().toISOString() });

  return toPostResponse({ ...post, status: 'published' }, photos);
}
```

## Queries

```ts
// queries/search-posts.query.ts
import * as readRepo from '../post.read-repo';
import type { SearchPostsDto } from '../dtos/search-posts.dto';
import type { PostResponseDto } from '../dtos/post-response.dto';

export async function searchPosts(input: SearchPostsDto): Promise<PostResponseDto[]> {
  return readRepo.searchPosts(input.term, input.limit ?? 20, input.offset ?? 0);
}
```

```ts
// queries/get-post.query.ts
import * as readRepo from '../post.read-repo';
import type { PostResponseDto } from '../dtos/post-response.dto';

export async function getPost(id: string): Promise<PostResponseDto | null> {
  return readRepo.getPostView(id);
}
```

No services: it is a pure read against the read repo.

## Events

One file per aggregate. Integration events share the file and are distinguished by the symbol.

```ts
// post.events.ts
import { defineEvent } from '../../platform/events/define-event';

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

MCP is a proxy: it forwards the bearer to the API and does not access the DB. Primitives are exported
from `mcp/index.ts` and registered in `src/mcp.ts`.

```ts
// mcp/list-posts.tool.ts
import { defineTool } from '../../../platform/mcp/define-tool';
import { ok } from '../../../platform/mcp/result';
import { searchPostsSchema } from '../dtos/search-posts.dto';

export const listPostsTool = defineTool({
  name: 'posts_list',
  title: 'List posts',
  description: 'Lists posts with cursor pagination. Use it to find a post id. Read-only.',
  input: searchPostsSchema,
  requiredScopes: ['posts:read'],
  annotations: { readOnlyHint: true },
  handler: async (input, ctx) => ok(await ctx.api.posts.list(input, ctx.token), { summary: true }),
});
```

```ts
// mcp/post.resource.ts
import { defineResource } from '../../../platform/mcp/define-resource';
import { resourceJson } from '../../../platform/mcp/result';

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
import { definePrompt } from '../../../platform/mcp/define-prompt';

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
// mcp/index.ts
export const postsMcp = {
  tools: [listPostsTool],
  resources: [postResource],
  prompts: [summarizePostPrompt],
};
```

```ts
// src/mcp.ts
import { createMcpServer, registerMcp, startStdio } from './platform/mcp/server';

const server = createMcpServer();
registerMcp(server, postsMcp);
await startStdio(server);
```

- `posts_list` requires `posts:read`; the API validates identity, organization and ownership.
- The handler imports neither `post.repo.ts` nor `post.read-repo.ts`.
- In stdio, logs go to stderr.

## Controller

```ts
// post.controller.ts
import { Router } from 'express';
import { createPostSchema } from './dtos/create-post.dto';
import { createPost } from './commands/create-post.command';
import { publishPost } from './commands/publish-post.command';
import { getPost } from './queries/get-post.query';
import { PostNotFoundError } from './post.errors';

export const postRoutes = Router();

postRoutes.post('/', async (req, res) => {
  const input = createPostSchema.parse(req.body);   // validates and types
  res.status(201).json(await createPost(input));
});

postRoutes.post('/:id/publish', async (req, res, next) => {
  try {
    res.json(await publishPost(req.params.id));
  } catch (error) {
    next(error);                                     // the global handler maps code → HTTP
  }
});

postRoutes.get('/:id', async (req, res) => {
  const post = await getPost(req.params.id);
  if (!post) throw new PostNotFoundError(req.params.id);
  res.json(post);
});
```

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
export { postsMcp } from './mcp';
```

Another module can do `import { createPost } from '../posts'`. Nothing else.
`posts` publishes events but does not consume them, so it does not expose `registerListeners()`.

## Listener in the reacting module

```ts
// modules/notifications/listeners/notify-post-created.listener.ts
import { PostCreatedEvent, type PostCreatedPayload } from '../../posts';

export async function notifyPostCreated(payload: PostCreatedPayload): Promise<void> {
  await sendPush(payload.authorId, 'Your post was created'); // module adapter
}

export function registerListeners(bus: EventBus): void {
  bus.subscribe(PostCreatedEvent, notifyPostCreated);
}
```

## Composition

```ts
// platform/configuration/composition.ts
import type { EventBus } from '../events/bus';
import { registerListeners as registerNotificationListeners } from '../../modules/notifications';

export function compose(bus: EventBus): void {
  registerNotificationListeners(bus);
}
```

```ts
// main.ts
import { config } from './platform/configuration/config';
import { bus } from './platform/events/bus';
import { compose } from './platform/configuration/composition';
import { startServer } from './platform/http/server';

compose(bus);
startServer(config.port);
```

## What the example shows

- One file per use case, with a predictable name.
- Business rule in a pure service; the command only orchestrates.
- Read repo returning a ready DTO, without rebuilding the aggregate.
- Adapter that isolates the SDK: changing it does not touch the rest of the module.
- Controller without logic: validates, delegates, maps errors.
- Small, explicit public contract.
- The event is published in `posts` and consumed in `notifications`, without importing internals.
- MCP is a proxy: it forwards the bearer to the API and does not touch the DB.
