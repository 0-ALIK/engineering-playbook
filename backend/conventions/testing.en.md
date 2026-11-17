# Testing

Objective: tests that protect business rules and real edges, without turning the suite into a second project.

## 1. What is tested and at what level

| Level | What it covers | Where | Isolation |
| --- | --- | --- | --- |
| Domain unit | Services, rules, calculations, state machines | `*.service.test.ts` next to the file | No DB, no network, no framework |
| Use case unit | Commands and queries with fake repos/adapters | `*.command.test.ts` / `*.query.test.ts` | In-memory doubles |
| Integration | Repos and queries against a real DB | `tests/integration/<module>/` | Ephemeral DB (container or SQLite) |
| E2E | Controller + validation + HTTP errors | `tests/e2e/` | App running, few cases |

Rule: **every business rule has exactly one test**, at the cheapest level where it can be tested.
The same rule is not tested at three levels.

## 2. Pragmatic pyramid

```text
        e2e        ← few: critical paths and HTTP contracts
     integration   ← repos, queries, migrations
   unit of cases   ← commands/queries with doubles
  unit of rules    ← services and calculations (the majority)
```

- The base is wide because it is cheap and fast.
- Integration exists for what doubles cannot guarantee: SQL, constraints, transactions.
- E2E only for what nobody else covers: authentication, error mapping, serialization.

## 3. Conventions

- One test file per tested file: `create-post.command.test.ts`.
- Test names in business language: `rejects publishing a post without photos`.
- One `describe` per unit, one `it` per behavior. No unrelated multi-assertion tests.
- Arrange / Act / Assert visible. No magic helpers that hide the scenario.
- Test data with factories in `tests/factories/` (`aPost({ status: 'draft' })`), not repeated giant objects.
- Each test must be able to run alone and in any order.
- No `sleep`, no real dates, no network, no randomness without a seed.

## 4. Doubles

- Prefer **in-memory** doubles that implement the real repo functions (same name, same signature).
- Mocking another module is forbidden: if a foreign module must be mocked, the design is wrong.
- Mock only the external edge: adapters, clock, ID generator, event bus.
- The double must not replicate the real logic. If it replicates it, the test proves nothing.

```ts
// tests/factories/post.factory.ts
export function aPost(overrides: Partial<Post> = {}): Post {
  return {
    id: 'p_1',
    authorId: 'u_1',
    title: 'Hello',
    status: 'draft',
    createdAt: new Date('2026-01-01T00:00:00Z'),
    ...overrides,
  };
}
```

## 5. Integration

- The test DB is created and destroyed per run; the development DB is never used.
- Migrations are applied from scratch: that is how a broken migration is detected.
- Each test runs in a transaction that is rolled back, or with data isolated by ID.
- Constraints and transactions are tested for real: unique, FK, rollback.

## 6. What is not tested

- Getters, setters and trivial mappers without logic.
- Third-party libraries and frameworks.
- Infrastructure configuration (that is verified by deploying).
- Coverage as a numeric goal. 95% with fragile tests is worth less than 60% with the critical paths.

## 7. Coverage

- Coverage is looked at by **business rule covered**, not by line percentage.
- Suggested minimum gate: every new command and service has at least one happy-path test and one error test.
- Edges (validation, error mapping) are covered in E2E, they are not duplicated.

## 8. Commands

They are declared in the project's `AGENTS.md`. Expected form:

```bash
npm test              # unit, fast, no infrastructure
npm run test:integration
npm run test:e2e
npm run test:watch
```

## 9. MCP

- Handler unit test with a fake API client: input, scope and output.
- Contract: snapshot of `tools/list`, `resources/list` and `prompts/list`; unique names and non-empty descriptions.
- Proxy: the handler forwards exactly the bearer and uses no other credential.
- Auth matrix: no token, invalid, expired, missing scope, foreign organization, foreign resource, valid.
- Integration: real MCP client with in-memory transport (`initialize`, `tools/call`).
- stdio: subprocess that starts, responds to `initialize` and writes nothing else to stdout.
