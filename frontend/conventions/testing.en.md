# Frontend testing

Goal: protect state, rules and navigation without rendering more than necessary.

## 1. Levels

| Level | What it covers | Where | Isolation |
| --- | --- | --- | --- |
| Service | State, rules, mutations | `*.service.test.ts` | No render; fake API |
| Widget | Interaction and visible state | `*.widget.test.ts` | Render + fake service |
| Page | Composition and initial load | `*.page.test.ts` | Test router |
| E2E | Routes, tabs and modals by URL | `tests/e2e/` | Real app |

Rule: **each business rule has exactly one test**, at the cheapest level where it can be tested.

## 2. Conventions

- One test file per tested file.
- Names in business language: `does not reload the list when closing the modal`.
- Arrange / Act / Assert visible; no helpers that hide the scenario.
- Test data with factories in `tests/factories/`.
- No network, no `sleep`, no real timers and no development database.
- Each test runs alone and in any order.

## 3. What is not tested

- Purely presentational components, unless they have their own behavior.
- Styles and massive snapshots.
- Libraries and frameworks.
- Coverage as a numeric goal.

## 4. Commands

They are declared in the project's `AGENTS.md`. Expected form:

```bash
npm test              # unit tests, fast, no browser
npm run test:e2e
npm run test:watch
```

Per-framework detail in `ports/`.
