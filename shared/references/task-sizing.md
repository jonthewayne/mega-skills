# Shared module (mega-auto): Task sizing + readiness (one judgment, one place)

The **single source** of semantic judgment about an incoming task: is it ready to run unattended, and how much
ceremony does it need? Both `mega-auto` (directly) and the loop (`loop-runbook.md`) rely on this — the loop does
**only** mechanical label claim/skip and defers all "is this well-specified / auto-safe / how big" judgment here,
so the two never drift.

## Inputs

A task in any form: inline text, or a fetchable reference (a GitHub issue via `gh issue view <n>`, or a board
task id). Read the task, plus any linked acceptance criteria / labels.

## Output — exactly one verdict

- **`not-ready`** — acceptance criteria are **not derivable even implicitly** (any build would be a guess), or the
  task names a genuine decision class that must not be auto-answered (product / security / legal / payment /
  destructive / irreversible). → **park it** (block-label + a comment saying what's missing); do **not** guess
  scope. (The line: *no* derivable intent → park; intent derivable-but-implicit → `full`; explicit + small →
  `light`.)
- **`light`** — small, well-scoped, unambiguous (a clear bug, a localized change). → build → code-review → PR.
  **No plan phase.** The task description is the spec.
- **`full`** — a feature, cross-cutting change, anything with real design surface or unclear acceptance. → plan →
  plan-review → build → code-review → PR.

Print the verdict + a one-line reason. Honor an explicit `size=full|light|auto` override (default `auto`).

## The invariant (never violate)

**Code-review always runs.** Sizing may drop the *planning* ceremony (`light` skips plan + plan-review); it may
never drop review. Unattended code reaches a PR only after an independent cross-model review pass.

## Sizing heuristics (what pushes `light` → `full`)

Treat a task as **`full`** if any hold; otherwise `light`:
- touches **more than one repo**, or a schema / migration / data model;
- touches **auth, permissions, secrets, payments**, or a public API contract;
- acceptance criteria are **derivable but implicit** (the task implies the goal without stating it) — a plan is
  the cheapest way to pin intent before building;
- proposes a **new abstraction / dependency** or a user-facing UX flow.

## Mid-build promotion (sizing is not a one-way up-front gate)

If a `light` task **crosses a threshold mid-build** — it turns out to touch >1 repo, a schema/migration,
auth/security, or acceptance can't be met without a design decision — **stop, upgrade to `full`**: write a plan,
run the plan-review loop, then resume the build. Record the promotion in the `-log.md`. Never quietly ship a
`light` build that outgrew its size.

## Relationship to the loop

- **Loop (`loop-runbook.md`) = mechanics only:** claim tasks by an explicit ready label, skip everything else. It
  does not judge readiness.
- **This module = all semantic judgment:** readiness + sizing + promotion. A hand-invoked `mega-auto` and a
  loop-dispatched one size **identically**, because both call this module.
