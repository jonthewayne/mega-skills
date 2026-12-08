---
name: mega-auto
description: "Take a single issue / feature description through the initial lifecycle, unattended: size it → (plan → cross-model plan-review, if needed) → build → cross-model code-review → open a PR to the integration branch, retaining its default worktree. Also resumes that recorded PR when the user later says 'merge it', 'merge the Mega Auto PR', 'land this PR', 'merge and clean up', or asks to clean up the retained Mega Auto worktree: explicit landing merges into remote dev, fast-forward-only updates local dev, then separately confirms destructive cleanup (headless merge-only runs report cleanup_pending). Auto build mode never asks questions (assume-and-note reversible calls; park on a genuine product/security/destructive decision or non-convergence). A thin conductor over mega-plan + mega-build + mega-review and shared lifecycle modules; supports per-phase model roles. Say 'mega auto setup' / 'set up my loop' to configure a task-board loop."
argument-hint: "[setup | issue/task | land/merge [PR] | cleanup [PR]] [size=full|light|auto] [worktree(on by default)|no-worktree] [roles]"
---

# mega-auto — one task → reviewed PR; later explicit landing → confirmed cleanup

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

## Orchestration owner

Read `references/orchestration-owner.md` first. Standalone mode keeps the unattended conductor below. In
caller-owned mode, emit the sized unit graph, role assignment requests, bounded prompts, findings, and typed
phase results to Prism. Do not create workers, reviewers, worktrees, scheduled loops, PR side effects, or a
second controller; Prism owns those launches and lifecycle decisions.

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
- `mega-auto land` / a contextual **"merge it," "merge the Mega Auto PR," or "land this PR"** — resume the exact
  recorded PR lifecycle: merge remote integration, confirm it, fast-forward-only update local integration, run
  a read-only cleanup preflight, then offer cleanup. A generic merge phrase activates this mode only when the
  conversation/task carries an unambiguous Mega Auto lifecycle record.
- **"merge and clean up"** — the same landing continuation with cleanup already authorized; do not ask twice.
  A later **"clean it up"** resumes cleanup only, but still reruns every merge/reachability/cleanliness check.
- `size=full|light|auto` — override task-sizing (default `auto`; see `references/task-sizing.md`).
- **Worktree is ON by default** (each task isolated); `no-worktree` opts out for a one-off in-place run.
- **Roles** select the model per phase — natural language ("plan with Fable, build with Codex on high") or the
  grammar (`planner=claude/claude-fable-5 builder=codex/gpt-5.5/high`); see `references/roles.md`. Reviewers
  auto-default to the opposite CLI of each phase's writer.

## Flow

**Route continuation intent first.** If the request is a post-PR merge/land/cleanup continuation, skip the
build flow below and run **Post-PR landing continuation**. Never rerun planning, building, review, or finalization
just to land an already-recorded PR.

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
PR is the deliverable, so unattended runs don't leave it uncommitted. Open a **PR to `dev`** — never merge it
during the initial run. Persist the lifecycle record required by `worktree.md` §5e: PR, repo, reviewed feature
commit, branch, source/integration checkout, retained worktree, integration branch, seed manifest, run-owned
processes, and `cleanup_status: retained`.

### 8. Report / task update
Update the source task (issue comment / label) with the lifecycle-record locator. Report the PR and retained
worktree/branch, then stop. Initial Mega Auto **always retains** them; cleanup belongs only to a later landing
continuation.

## Post-PR landing continuation

Run `references/worktree.md` §7c–§7e exactly:

1. Resolve the exact PR, feature branch/commit, source checkout, retained worktree, integration branch, seed
   manifest, run-owned processes, and cleanup state from the lifecycle record. Reconcile each with Git and the
   PR host; ambiguity preserves everything.
2. Before merging, prove the local integration checkout can later accept a safe fast-forward. Merge the exact PR
   into remote `dev` with a strategy that preserves feature-commit ancestry; never squash/rebase, bypass policy,
   target `main`, or delete the remote branch as a side effect.
3. Re-read the remote PR, fetch `origin/dev`, and prove both `MERGED` state and feature-commit reachability.
4. Update local `dev` using `git pull --ff-only origin dev`; require local `dev == origin/dev` and record its SHA.
5. Run the read-only cleanup preflight. If ready and the request was merge-only:
   - interactive → proactively ask the exact cleanup question from `worktree.md` §7d;
   - unattended/headless → retain both artifacts, record/report `cleanup_pending`, and do not block.
6. Explicit "merge and clean up" or a later affirmative/cleanup request is cleanup authorization, not permission
   to bypass preflight. Stop only processes recorded as started by this run, remove only unchanged seed-manifest
   paths, remove the secondary worktree, then use `git branch -d` (never `-D`).
7. Update the canonical lifecycle record after every state transition. If its repo-side mirror has already
   merged, update the source-task/thread record; never dirty `dev` for bookkeeping.

## Auto mode — never asks questions

The plan → plan-review loop is a **model-vs-model** convergence: the `planner` drafts, the cross-model
`plan-reviewer` critiques, the planner revises — autonomously, until the reviewer says clean. **The human is never
in that loop.** Any step that would normally prompt for input (gstack `/autoplan` clarifications, plan questions,
"which approach?") is instead resolved by a **reversible best-effort assumption recorded in the plan** — only the
escalation classes below stop the run. Auto mode's rule: **assume-and-note, or park — never ask.**

This no-question rule governs initial runs and scheduled/headless continuations. The one interactive exception
is the later post-merge cleanup offer, because it authorizes local deletion; an explicit "merge and clean up"
already supplies that authorization.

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
| Initial run after PR | **retain** worktree + branch; persist the lifecycle record; never merge or clean |
| Headless merge-only continuation | merge + confirm + fast-forward local integration; retain + report `cleanup_pending` |
| Cleanup preflight ambiguity | **fail closed**: `cleanup_blocked`; preserve worktree + branch |

**The initial Mega Auto run opens a PR and stops.** A merge happens only in a later, explicit landing
continuation; cleanup remains separately authorized because it deletes local files.

## The loop (a scheduled task, not this skill)

Fanning mega-auto over a task board on a schedule is a **host-native scheduled task** (Codex Desktop), documented
in `references/loop-runbook.md`. The loop does **mechanical claim/skip only** (atomic ref-lock claim, concurrency
cap, stale-lock recovery); all readiness/sizing judgment stays in `task-sizing.md`, called by mega-auto — so the
two never drift. mega-auto is fully usable **by hand** without any loop.

## Guardrails

- **Chains, doesn't reimplement** — every phase is an existing shared-module invocation with the resolved role
  threaded in.
- **Review is never skipped**; sizing only scales the *planning* ceremony.
- **Initial/headless auto mode never asks** — assume-and-note or park; only the escalation classes stop it,
  headless via comment+label+exit, never a blocking prompt. A later interactive merge-only continuation asks
  once before cleanup unless deletion was already authorized.
- **Never targets `main`.** Initial runs open PRs without merging; only an explicit post-PR continuation merges.
- **Merge authorization is not cleanup authorization.** Only explicit cleanup language/confirmation permits
  removal; headless merge-only runs end `cleanup_pending`.
- **Cleanup fails closed.** Require merged/reachable commits, clean tracked/untracked/stash state, unchanged
  manifest seeds, and exact run-owned process identity; use `git branch -d`, never forced branch deletion.
- **Never self-grants permissions** — unattended safety comes from the host posture (Codex sandbox), not from
  widening perms.
- On hard failure / rate-limit, STOP and surface; the `-log.md` makes the run resumable.
- **Long run? Compact at phase boundaries, not mid-task.** When context is getting heavy, compact right after a phase settles (plan approved, review loop converged, e2e green) — the round-by-round detail is already in the `-log.md`, so it's cheap to summarize away there; letting auto-compact fire mid-review-round is the expensive alternative.
- Self-contained — shares the exact `references/` modules as the other skills (copied + kept in sync).
