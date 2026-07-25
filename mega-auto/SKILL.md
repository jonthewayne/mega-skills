---
name: mega-auto
description: "Take a single issue / feature description all the way through the lifecycle, unattended: size it → (plan → cross-model plan-review, if it needs a plan) → build → cross-model code-review → open a PR to the integration branch — in a git worktree by default. Auto mode never asks questions (assume-and-note reversible calls; park on a genuine product/security/destructive decision or a non-converging plan). A thin conductor that chains mega-plan + mega-build + mega-review over the shared modules; pick the model per phase with roles (e.g. 'plan with Fable, build with Codex'). Use when the user says 'mega auto', 'run this issue end to end', or points a scheduled loop at a task board (loop is a host-native scheduled task, not part of this skill — see references/loop-runbook.md). Say 'mega auto setup' / 'set up my loop' to interactively configure a board (GitHub Issues / fizzy.do / Linear / other) + the scheduled task."
argument-hint: "[setup | issue text | gh issue #/URL | task id] [size=full|light|auto] [worktree(on by default)|no-worktree] [roles: e.g. planner=claude/claude-fable-5 builder=codex/gpt-5.5/high · or natural language]"
---

# mega-auto — one task → plan → review → build → review → PR, unattended

The pack's only **end-to-end conductor.** Given one task, it runs the whole lifecycle and opens a PR — sizing the
task so a one-line bug skips planning and a real feature gets the full treatment, always ending with an
independent code review. It owns **no new procedure beyond chaining** the existing shared modules; the new parts
are single-task intake, worktree-by-default, task-sizing, the non-interactive gate policy, and role wiring.

> **Reference modules.** Procedures live in this skill's own `references/` — read each as called for. The
> mega-auto-specific ones are `task-sizing.md` (readiness + sizing), `loop-runbook.md` (the non-skill loop),
> `board-adapters.md` (the board interface + defaults), and `setup.md` (the interactive loop configurator);
> everything else (`preflight.md`, `roles.md`, `host-adapter.md`, `plan-selection.md`, `plan-freshness.md`,
> `stack-detect.md`, `plan-review-loop.md`, `convergence-loop.md`, `worktree.md`, `finalize.md`) is the same
> shared set the other skills carry. Self-contained.

## Prerequisites (integration branch + a valid target)

- **Integration branch is configurable, default `dev`; never `main`.** Every worktree branches from / PRs to the
  integration branch, never the protected mainline. A project may designate another name (`develop`, `staging`)
  via config; below, "`dev`" is shorthand for "the configured integration branch (default `dev`)."
- **A repo with no integration branch and no remote can't run the default path** — the worktree + PR flow needs
  both. (A `main`-only, no-remote repo is a valid place to *author* code but not a mega-auto target; create /
  designate an integration branch + remote first.)

## Modes & invocation

- `mega-auto "<task>"` — run one task end-to-end. **Auto mode is the default when loop-dispatched**, and available
  by intent on a hand run ("run this unattended").
- `mega-auto setup` (say "set up my loop") — the **interactive configurator**: interview → wire the board +
  credentials → emit the scheduled task for your host (Codex Automations / Claude Desktop Routines) → **dry-run
  verify**. Stands up the whole loop in one pass; builds no code, commits no secrets. See `references/setup.md`
  (+ `board-adapters.md`).
- `size=full|light|auto` — override task-sizing (default `auto`; see `references/task-sizing.md`).
- **Worktree is ON by default** (each task isolated); `no-worktree` opts out for a one-off in-place run.
- **Roles** select the model per phase — natural language ("plan with Fable, build with Codex on high") or the
  grammar (`planner=claude/claude-fable-5 builder=codex/gpt-5.5/high`); see `references/roles.md`. Reviewers
  auto-default to the opposite CLI of each phase's writer.

## Flow

### 0. Preflight + resolve roles
Run `references/preflight.md` (host, **roles**, demand-driven spawned-launch capability, CE + gstack,
auto-compaction). Resolve all four roles (`planner`, `plan-reviewer`, `builder`, `code-reviewer`) per
`references/roles.md`; enforce `reviewer ≠ writer`; print them.

### 1. Size + resolve the target repo(s)
Run `references/task-sizing.md` → `not-ready` (park) | `light` | `full` (review is **never** skipped; only the
planning ceremony scales; honor `size=`). Resolve which repo(s) the task touches — inferred from the task text (a
`light` task is usually one repo). The **home repo** (where the plan/`-log.md`/work anchors) must be known before
the worktree step; additional repos a `full` plan later reveals are added in stage two. **Resolve the decision-ledger
destination here** (`plan-selection.md` rule) — `full` → the plan's `-log.md` run section; `light`/no-plan →
untracked `.mega/decisions.md` at the tree root — and **initialize it as soon as that destination exists**:
the scratch file right after the worktree is created (step 2; in-place `no-worktree`: immediately), the log
section when the plan's `-log.md` is created (step 3–4). Either way the ledger is live **before any build step**.

### 2. Worktree (default)
Run `references/worktree.md` for the home repo — branch from `dev`, PR to `dev`, **never `main`**. For a `full`
task, planning happens inside the home worktree and may reveal more repos → the **two-stage create**
(`worktree.md` §4a) then adds a worktree per additional repo the plan's `Baseline`/files name. Interactive
stop-and-ask gates are governed by the **non-interactive gate policy** below.

### 3–4. Plan → plan-review  *(full path only)*
Author the plan with the `planner` role via the **host-adapter invocation decision** (`host-adapter.md`). mega-auto
is **unattended**, so a planner/builder whose model/effort differs from the session — even same-CLI — **spawns at
the requested setting** (no thread-switch prompt; that's the interactive path). Then run
`references/plan-review-loop.md` + the convergence discipline with the `plan-reviewer` role until the plan
converges. **Auto mode runs this with no user input** (see below).

### 5. Build
Run the build with the `builder` role **via the host-adapter invocation decision** (`host-adapter.md`) —
unattended, so a builder whose model/effort differs from the session (even same-CLI) **spawns at the requested
setting**. The builder handoff states: a plan's `## Plan review history` appendix is history, not requirements —
build from the sections above it — and, host-native or spawned, **append each spec-silent judgment call to the
run's decision ledger as it is made** (choice · alternative · falsifier; the audit consolidates at §6). Then `references/stack-detect.md` + `references/plan-freshness.md` + the
implementation, tests alongside, in the worktree. (The `light` path enters here directly, using the task text as the spec; having no plan, its "What this changes" plain-language content goes straight into the PR body beside `## Decisions`.) A `light`
task that trips a promotion threshold mid-build **upgrades to full** (`task-sizing.md`).

### 6. Code-review loop  *(always runs)*
Run `references/convergence-loop.md` with the `code-reviewer` role until clean, then the **decision audit**,
then the adversarial pass. This is the non-negotiable gate on unattended code.

### 7. Finalize + PR + dev-log
Run `references/finalize.md` gates (e2e per the gate policy, honesty, doc-currency incl. the **dev-log fragment**).
mega-auto invokes **Gate 4 as `auto pr`** (commit + PR to `dev`) unless the task was parked or hard-failed — the
PR is the deliverable, so unattended runs don't leave it uncommitted. Open a **PR to `dev`** — never a merge.

### 8. Report / task update
Update the source task (issue comment / label). Worktree teardown only on confirmed clean success; otherwise
retain + report the path.

## Auto mode — never asks questions

The plan → plan-review loop is a **model-vs-model** convergence: the `planner` drafts, the cross-model
`plan-reviewer` critiques, the planner revises — autonomously, until the reviewer says clean. **The human is never
in that loop.** Any step that would normally prompt for input (gstack `/autoplan` clarifications, plan questions,
"which approach?") is instead resolved by a **reversible best-effort assumption recorded in the plan** — only the
escalation classes below stop the run. Auto mode's rule: **assume-and-note, or park — never ask.**

**Non-convergence is a first-class outcome, not a hang.** The plan-review loop is bounded (≤3–5 rounds + deadlock
STOP; `convergence-loop.md` / `host-adapter.md`). If it doesn't converge, **park the task** (block-label +
best-so-far plan + the open disagreement written to the task, exit non-zero) — never ship an unconverged plan,
never loop forever. Same if the planner's tooling is degraded (e.g. gstack absent): plan with what's available,
else park.

## Escalation + the non-interactive gate policy

**Never auto-answer** a genuine **product / security / legal / payment / destructive / irreversible /
genuinely-under-specified** decision. Delivery differs by mode:
- **Interactive run:** a live prompt.
- **Headless/unattended:** **never a blocking prompt** (it would hang) — instead **issue comment + `needs-human`
  (or `blocked`) label + exit non-zero**, with a desktop/mobile notification best-effort.

The worktree + finalize modules have interactive stop-and-ask gates; unattended, classify each up front:

| Gate | Unattended behavior |
|------|--------------------|
| No integration branch / would touch `main` | **hard-fail** (invariant; never auto-create/redirect) |
| Backend-mutation risk (shared DB / third-party tenant) | **block-label** (park for a human) |
| Ambiguous worktree reuse | **block-label** |
| Pre-landing secret assertion fails | **hard-fail** |
| Browser e2e unreachable headless (known-UNVERIFIED) | **degrade** to non-image evidence (network/logs/scripted fetches), record it; or defer e2e to an interactive pass |
| Teardown after PR | **auto-safe**: retain by default (report path); teardown only on confirmed clean success |

**mega-auto opens a PR and stops; it never auto-merges** (merge is a separate human/loop policy).

## The loop (a scheduled task, not this skill)

Fanning mega-auto over a task board on a schedule is a **host-native scheduled task** (Codex Desktop), documented
in `references/loop-runbook.md`. The loop does **mechanical claim/skip only** (atomic ref-lock claim, concurrency
cap, stale-lock recovery); all readiness/sizing judgment stays in `task-sizing.md`, called by mega-auto — so the
two never drift. mega-auto is fully usable **by hand** without any loop.

## Guardrails

- **Chains, doesn't reimplement** — every phase is an existing shared-module invocation with the resolved role
  threaded in.
- **Review is never skipped**; sizing only scales the *planning* ceremony.
- **Auto mode never asks** — assume-and-note or park; only the escalation classes stop it, headless via
  comment+label+exit, never a blocking prompt.
- **Never targets `main`; opens PRs, never merges.**
- **Never self-grants permissions** — unattended safety comes from the host posture (Codex sandbox), not from
  widening perms.
- On hard failure / rate-limit, STOP and surface; the `-log.md` makes the run resumable.
- **Long run? Compact at phase boundaries, not mid-task.** When context is getting heavy, compact right after a phase settles (plan approved, review loop converged, e2e green) — the round-by-round detail is already in the `-log.md`, so it's cheap to summarize away there; letting auto-compact fire mid-review-round is the expensive alternative.
- Self-contained — shares the exact `references/` modules as the other skills (copied + kept in sync).
