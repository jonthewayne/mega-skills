# Shared module: Stack-agnostic detect-and-run

Run **whatever the project uses** — never a fixed command list. Convex/TS are not assumed; they're just one
possible result of detection. Infer from the repo by reading it. Works with zero per-project edits.

## What to resolve

Resolve these for the repo (and, in a nested-repo workspace, **per package**):

1. **Test command(s)** — how this repo runs unit + integration tests.
2. **Typecheck command** — only if the repo is TypeScript.
3. **Dev server + URL** — how to start the app and where it serves (for dogfooding); don't assume `3000`.
4. **Browser/E2E tool** — host-native in-Chrome (see below); don't assume `agent-browser`.

> **The plan's "Testing plan" section is a hint; this live detection is the source of truth.** `mega-plan`
> records the stack (vitest? convex+TS? etc.) in the plan for review, but a command written in a plan can go
> stale. At build/review time, resolve commands by reading the repo (below), **cross-check against the plan's
> Testing section, and if they differ, the repo wins** — note the drift as a finding.

## Detection order

1. **Read `CLAUDE.md` / `AGENTS.md` first.** They usually name the test, typecheck, and dev commands
   explicitly. If they do, use those verbatim — stop here.
2. **Else infer from the repo:**
   - `package.json` scripts → prefer a named `test` / `typecheck` / `dev` script if present.
   - vitest/jest/playwright config (`vitest.config.*`, `jest.config.*`, `playwright.config.*`) → the matching
     runner (`npx vitest run`, `npx jest`, etc.).
   - a `convex/` dir or `convex.json` → Convex tests **plus** `tsc` (Convex repos are TypeScript).
   - a `tsconfig.json` → add `npx tsc --noEmit` as the typecheck step.
   - else by language manifest: `pyproject.toml`/`pytest.ini` → `pytest`; `go.mod` → `go test ./...`;
     `Cargo.toml` → `cargo test`.
3. **Nested-repo workspaces** (multiple packages, each with its own manifest) → detect + run **per package**,
   not from the workspace root.

## Typecheck only if TypeScript

Run a typecheck step **only if `tsconfig.json` is present**. Skip it entirely for plain JS/ESM repos —
running `tsc` there is wrong and will error.

## Browser / dogfood tool

E2E/dogfooding is **host-native in-Chrome**: Claude-in-Chrome when Claude drives, Codex-in-Chrome when Codex
drives. The starting (host) agent owns it and drives the real app with full context. Discover the dev URL from
config; start the dev server if it isn't already up. **Do not** use `/qa` or `ce-dogfood-beta` (they auto-commit
and self-fix, bypassing our commit-default and the cross-model review).

## Worked examples (sanity targets — resolve by reading configs, do not execute as a gate)

- **A plain JS/ESM, nested-repo workspace:** test = the package's real command (e.g. `cd api && npx vitest run`);
  **no** typecheck (not TS); resolve per-package.
- **A TS + Convex repo:** test = its real command (`npm test` / `npx convex …` / `vitest`)
  **plus** `npx tsc --noEmit` because it *is* TypeScript.

The same skill must resolve the right commands for both, unedited, from the configs alone.
