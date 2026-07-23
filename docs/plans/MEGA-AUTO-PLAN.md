# MEGA-AUTO — one-shot full-lifecycle conductor + configurable roles

**Status:** **Complete — built + cross-model code-reviewed clean (Codex/gpt-5.5, 3 code-review rounds; converged
2026-07-07).** The plan itself was 4-round plan-reviewed before build (see
[`-plan-review-log.md`](MEGA-AUTO-PLAN-plan-review-log.md)); the build is logged in
[`-log.md`](MEGA-AUTO-PLAN-log.md). Built on `feat/mega-auto` (workspace repo; uncommitted pending user request).
The **A3 writer adapter** and the **loop CAS** were live-dogfooded (build log Gates 0 + 2 — the CAS dry-run caught
and fixed a real bug). · **Deferred, honestly:** a live end-to-end `mega-auto` issue run + a real board-loop drain
need a repo with an integration branch + remote; this main-only / no-remote workspace authors the skills but can't
host that run (B0). · **Owner skill:** new `mega-auto` (+ a cross-cutting
**role/model config** layer and a shared **dev-log** finalize step). · **Baseline:** `workspace:
<stamp-at-build> (main)` — a **skills-authoring** change (new skill + new shared modules + wiring), all under
`skills/`; no `api`/`client`/`db` code. · **Depends on:** the shipped worktree module and the shared preflight /
plan-selection / host-adapter / plan-review-loop / convergence-loop / finalize / stack-detect / plan-freshness
modules.

## Goal

Three additions to the mega-skills pack, plus one deliberate **non**-addition:

1. **Feature A — role/model configuration.** Let each phase's model be chosen explicitly instead of the current
   fixed rule. Today (per `host-adapter.md`) the **writer** is the host model unless `delegate` flips it to "the
   other model," and the **reviewer is always the opposite of the writer.** Feature A **generalizes `delegate`**
   into an explicit per-phase `(CLI, model, effort)` choice — e.g. *plan with Fable, build with Codex-high,
   review the plan with Opus-4.8-high* — while preserving the reviewer-≠-writer invariant. Defaults behaviorally
   preserve today's writer/reviewer choices.

2. **Feature B — the `mega-auto` skill.** Given a single issue / feature description, run the whole lifecycle:
   size → (plan → plan-review, if full) → build → **code-review (always)** → **PR to `dev`** — in a git worktree
   by default. Unattended-capable, but with an explicit **non-interactive gate policy** (below), not a blanket
   "it just runs unattended" claim.

3. **Feature C — a shared running dev log.** A per-project activity journal every run appends to (hand or auto),
   designed **conflict-free under parallel fan-out** (fragment files + rollup, not one shared file N writers race
   on).

4. **The loop is NOT a skill (design decision).** Draining a task board on a schedule belongs to the
   **host-native scheduler** (Codex Desktop scheduled tasks). The pack ships only a short **policy runbook** for
   it. Rationale in §L.

## Why now

- **Codex-as-driver removes the biggest unattended pains** — sandbox posture (`-s workspace-write`) instead of a
  per-command allow-list (no permission-stall), and programmatic nudging (no tap-approval, no remote-control
  toggle to flake off).
- **But the pack can't express the model split the user wants.** `delegate` is a single boolean ("use the other
  model") that never *names* a model or sets effort. Feature A is the foundation everything else rests on.

---

## Feature A — role/model configuration

### A1. Roles (a strict generalization of `delegate`)

Four phases, each an explicit `(CLI, model, effort)` triple:

| Role | Phase | Default |
|------|-------|---------|
| `planner` | authors the plan | host CLI + host default model/effort |
| `plan-reviewer` | critiques the plan | **opposite CLI of the `planner`** (cross-model) |
| `builder` | implements the plan | host CLI + host default model/effort |
| `code-reviewer` | reviews the diff | **opposite CLI of the `builder`** (cross-model) |

Reconciliation with today's `host-adapter.md` (do not contradict it):
- **Reviewer is the opposite of the _writer_, never the host in the abstract.** `plan-reviewer` is opposite the
  `planner`; `code-reviewer` is opposite the `builder`. This preserves "no grading your own homework."
- **`delegate` is retired — the role system replaces it.** Today `delegate` is a lone boolean ("use the other
  model as the worker"), which is exactly `builder=<other-cli>` (and in `mega-review`, `code-fixer=<other-cli>`).
  Keeping both is two overlapping mechanisms and the ambiguity round 1 flagged. The build **removes the `delegate`
  flag across the pack** (see Deliverables) and leaves one mental model: roles. The natural-language front-end
  still understands the *word* "delegate" as sugar for `builder=<other-cli>` so existing habit keeps working —
  but there is a single underlying mechanism, not two.
- **Enforce reviewer ≠ writer** (same CLI *and* model) unless the run is explicitly in **solo** mode (the existing
  same-model-independent-thread fallback). A config that makes them identical is rejected at preflight with a
  clear message.
- Defaults **behaviorally preserve** the current writer/reviewer/model choices (not "byte-identical" — printing
  resolved roles necessarily changes transcripts). A run that sets no roles behaves as the pack does today.

### A2. Config surface (inline first; persistent file deferred)

**Phase 1 ships per-invocation inline overrides only** — the smallest thing that meets the need. One grammar:

```
<role>=<cli>[/<model>[/<effort>]]
```

e.g. `planner=claude/claude-fable-5  builder=codex/gpt-5.5/high  plan-reviewer=claude/claude-opus-4-8/high`.
Slash-separated, left-anchored; `model`/`effort` optional. No colon forms (the earlier `codex:high` was ambiguous
— is `high` a model or an effort?). Invalid role/cli/model → reject at preflight, don't guess.

**Omitted parts resolve to latest + high.** A bare CLI → that CLI's **latest** model (Codex → `gpt-5.5`, Claude →
`claude-opus-4-8`, updated as new models ship); an omitted `effort` → **high**. Reviewers still default to the
**opposite CLI of their phase's writer** (`plan-reviewer`↔`planner`, `code-reviewer`↔`builder`), so cross-model
review is automatic unless pinned otherwise or the other CLI is absent (solo). **Planner and builder are
independent** — choosing a `planner` never implies a `builder`; an unset builder stays at the host default.
Reviewers are the natural token-saving knob (e.g. dial `code-reviewer` down to Sonnet or a lower effort).

**Natural-language front-end (interpreted at preflight).** Users rarely type the canonical grammar; the skill maps
plain phrasing onto it and prints the resolved roles for confirmation: a **model name** identifies its CLI
(Fable/Opus/Sonnet → `claude`; Codex/GPT → `codex`); **"plan with X"** → `planner`, **"build/implement with X"** →
`builder`, **"review … with X"** → the reviewer of the active phase (plan-review when planning, code-review when
building); effort words ("high") → that role's effort. Ambiguous phrasing falls back to the explicit grammar.
**These roles apply to `mega-plan`/`mega-build`/`mega-review`, not just `mega-auto`** — Feature A is cross-cutting.

**A persistent per-project config file is Phase 2** (after the writer adapter is proven — see A3). When added it's
a single named file with a defined search order; until then there is no file to parse. Each resolved role prints
once at preflight for auditability.

### A3. The writer adapter (PROVEN 2026-07-07 — dogfooded both directions)

Today the alternate CLI is only ever a **reviewer**. Feature A needs it as a phase **author**. Dogfooded live
(see `-log.md` Gate 0); the adapter, per CLI, with a **write-to-disk artifact contract**:

- **Author writes to disk; the host re-reads the file — never parse stdout as the artifact.** The author prompt
  names the exact output path; the host reads that path. Stdout is a log.
- **Codex as author** (proven): `codex exec -m <id> -c model_reasoning_effort=<level> -s workspace-write -C <worktree> "<author prompt>" < /dev/null`.
  `-s workspace-write` is **required** to write; `< /dev/null` is **mandatory** (else it blocks on stdin);
  `--skip-git-repo-check` is needed **only** if the dir isn't a git repo (a worktree is → normally omit).
- **Claude as author** (proven): `claude -p --model <id> [--effort <level>] --permission-mode acceptEdits "<author prompt>" < /dev/null`,
  run with **cwd inside the worktree**. `--permission-mode acceptEdits` is **required** — without it `claude -p`
  returns **exit 0 and writes nothing** (silent-empty trap), and it can only write inside its own allowed dir.
- **Verify the artifact, never the exit code.** After authoring, assert the target file **exists and is
  non-empty** before carrying it forward — the Claude silent-empty case exits 0 with no file. This is a hard
  adapter rule.
- **`/goal` caveat (from `host-adapter.md`):** `/goal` attaches to the launching **session**, and **Codex `/goal`
  is interactive-only** — a `codex exec` author/builder has no `/goal` persistence and leans on the conductor's
  own loop (or `mega-mind`). A Codex-authored/built phase must not assume `/goal`-style self-continuation.

### A4. Model + effort flag mapping (VERIFIED 2026-07-07 against the installed CLIs)

- **Claude:** `claude -p --model <id> --effort <level>` — `--effort` confirmed present (works only with
  `--print`). Model ids: `claude-fable-5`, `claude-opus-4-8`, `claude-sonnet-5`, …
- **Codex:** `codex exec -m <id> -c model_reasoning_effort=<level>` — **empirically confirmed**: setting
  `-c model_reasoning_effort=low` made the session banner report `reasoning effort: low`.

Both effort paths are proven, so no degrade case remains for effort. (If a future CLI drops the flag, degrade
loudly — model without effort, and print it.)

---

## Feature B — the `mega-auto` skill

### B1. Shape: a thin conductor, worktree by default

`mega-auto` is the pack's fifth skill and its only end-to-end conductor. It owns no new procedure beyond chaining
the **existing shared modules**, plus: single-task intake, worktree-on-by-default, task-sizing, the
non-interactive gate policy, and Feature-A role wiring.

### B0. Prerequisites (integration branch + a valid dogfood target)

- **Integration branch is configurable, default `dev`; never `main`.** The worktree module's invariant is "branch
  from / PR to the integration branch, never the protected mainline." Most repos call it `dev`; a project may
  designate another name (`develop`, `staging`, …) via config — but a build never lands directly on `main`. For
  brevity, the rest of this plan writes "`dev`" as shorthand for "the integration branch (default `dev`)."
- **A repo with no integration branch and no remote cannot run the default path.** `mega-auto`'s worktree+PR flow
  requires (a) an integration branch to exist and (b) a remote to open a PR against. The skills workspace repo
  here is **`main`-only with no remote**, so it is a valid place to *author* these skills but **not a valid
  dogfood target** for the worktree/PR path. Dogfooding Feature B must happen on a real project that has an
  integration branch + remote (or one must be created/designated first).

### B2. Input + readiness (single source of truth)

One task: inline text, or a fetchable reference (a GitHub issue via `gh`, or later a board task id). **All
semantic judgment — "is this well-specified / auto-safe / how big is it" — lives in one place: the task-sizing /
readiness module (B6), used by both `mega-auto` and the loop.** The loop never re-implements readiness (see S7 in
the review log); it only does mechanical label claim/skip.

### B3. Flow

```
0. Preflight (shared)      host + reviewer detect, posture, notification/browser readiness,
                           + resolve role config (Feature A), enforce reviewer≠writer, print roles.
1. Worktree (default)      worktree module — branch from the integration branch (default `dev`), PR to it,
                           NEVER `main`. Multi-repo → one per touched repo. Interactive gates governed by B5.
2. Size + readiness        task-sizing module (B6) → not-ready (block-label) | `light` | `full`.
                           Overridable (`size=`); default auto. Review is NEVER skipped.
3. Plan          [full]    plan authoring with the `planner` role → plan doc on disk.
4. Plan-review   [full]    plan-review-loop + convergence-loop with the `plan-reviewer` role, until converged.
5. Build                   stack-detect + plan-freshness + build with the `builder` role, in the worktree.
                           (light path enters here directly, using the task description as the spec.)
6. Code-review loop        review the diff with the `code-reviewer` role, until clean. ALWAYS runs.
7. Finalize + PR           finalize gates (per B5), open a PR to `dev`, append a dev-log fragment (Feature C).
8. Report / task update    update the source task; worktree teardown only on confirmed clean success,
                           else retain + report the path (B5 teardown row).
```

Steps 3–4 are **full-path only**; **5–7 always run.**

### B4. Escalation — headless-safe by construction

An interactive run escalates with a live prompt. A **headless/unattended** run must **never** issue a blocking
prompt (it would hang forever with nobody to answer). Headless escalation is defined as: **write an issue/task
comment + apply a `needs-human` (or `blocked`) label + exit non-zero**, with a desktop/mobile notification as
**best-effort only**. The decision classes that escalate are unchanged (product / security / legal / payment /
destructive / irreversible / under-specified); only the *delivery* differs by mode.

### B4a. Autonomous planning (auto mode)

`mega-auto` runs the full lifecycle — **including the plan and the plan-review convergence loop — with no human
input**, escalating only for the genuine decision classes in B4. This is the **default for loop-dispatched runs**
(and available by flag for hand runs). "Make the plan on its own, going back and forth between the models" *is* the
existing convergence loop: the `planner` drafts, the `plan-reviewer` (cross-model by default) critiques, the
planner revises — model-vs-model, autonomously, until the reviewer says clean. The human is never in that loop;
they see only a genuine escalation.

**Auto mode never asks clarifying questions.** Any step that would normally prompt the user for input (gstack
`/autoplan` clarifications, plan-question interludes, "which approach do you prefer?") is instead resolved by a
**reversible best-effort assumption, recorded in the plan** so it's auditable and easy to reverse later. Only the
B4 decision-classes (product / security / legal / payment / destructive / irreversible / genuinely under-specified)
escalate. Auto mode's rule is: **assume-and-note, or park — never ask.**

**Non-convergence is a first-class outcome, not a hang.** The convergence loop has a bounded round budget (≤3–5)
and a deadlock STOP (`convergence-loop.md` / `host-adapter.md`). In auto mode, if the plan does **not** converge
within budget (or two rounds deadlock), `mega-auto` **parks the task** — block-label + the best-so-far plan and the
open disagreement written to the task, exit non-zero. It **never ships an unconverged plan and never loops
forever.** Same rule if the planner's tooling is degraded (e.g. gstack `/autoplan` absent on this host): plan with
what's available, and if it still can't reach a converged plan, park rather than guess.

### B5. Non-interactive gate policy (resolves the "unattended PR" contradiction)

The worktree + finalize modules have **interactive stop-and-ask gates** — no `dev` branch, backend-mutation risk,
ambiguous worktree reuse, teardown confirmation, pre-landing secret assertion, and the browser e2e dogfood. An
unattended run must classify each into one of three behaviors up front:

| Gate | Unattended behavior |
|------|--------------------|
| No integration branch / would touch `main` | **hard-fail** (invariant; never auto-create/redirect) |
| Backend-mutation risk (shared DB / third-party tenant) | **block-label** (park for human) |
| Ambiguous worktree reuse | **block-label** |
| Pre-landing secret assertion fails | **hard-fail** |
| Browser e2e dogfood unreachable headless (known-UNVERIFIED) | **degrade** to non-image evidence (network/logs/scripted fetches) and record it; or defer e2e to an interactive pass |
| Teardown after PR | **auto-safe**: retain the worktree by default (report its path); teardown only on confirmed clean success (PR opened + gates green), and even then secret/dep cleanup only after the worktree module's own checks. Stale worktrees are reported, never force-removed. |

**We do not claim fully-unattended PR merge.** `mega-auto` unattended opens a PR to the integration branch and
stops; whether it *merges* is out of scope here (a human or the loop's separate merge policy owns that). The plan
opens PRs; it never auto-*merges*.

### B6. Task sizing + mid-build promotion (never skip review)

Sizing picks a path up front **and** can promote mid-build:
- **`full`** — plan → plan-review → build → review → PR. Features, cross-cutting, ambiguous, no derivable
  acceptance criteria.
- **`light`** — build → review → PR, task description as spec. Small, well-scoped, unambiguous.
- **`not-ready`** — under-specified → block-label, don't guess scope.
- **Promotion rule:** if a `light` task crosses a threshold **mid-build** — touches >1 repo, a schema/migration,
  auth/security, or acceptance can't be met without a design decision — **stop, upgrade to `full`** (write plan →
  plan-review), then resume the build. Sizing is not a one-way up-front gate.
- **Invariant: code-review always runs.** Sizing only ever drops *planning* ceremony.

Placement: a small **`task-sizing.md`** module (also the readiness single-source of B2), invoked by `mega-auto`,
**not** a separate skill — hand-invocation and loop-dispatch size identically, and the loop calls the same module
rather than duplicating the judgment. Override `size=full|light|auto` (default `auto`); print the decision + a
one-line reason.

### B7. Standalone vs. loop-driven

`mega-auto "<task>"` is fully usable by hand. The loop (§L) only *calls* it; the skill stays independently
testable.

---

## Feature C — the running dev log (shared, fan-out-safe)

A per-project activity journal every run feeds, hand or auto. **The write target is per-run fragments, not one
shared file** (N parallel worktrees prepending to a single `docs/DEV-LOG.md` would guarantee top-of-file merge
conflicts — the review's sharpest catch).

- **Write:** each run writes its own fragment, `docs/dev-log.d/<YYYY-MM-DD>-<task-id>-<slug>.md` (the `<task-id>`
  / run nonce guarantees uniqueness — a bare date+slug can collide on same-day or retried tasks), inside its own
  worktree — no cross-run contention, no shared-file conflict.
- **View:** `docs/DEV-LOG.md` is a **rendered rollup**, newest-first, assembled from the fragments (a trivial
  concat-sorted step) — regenerated after PRs land, or on demand. "Open one thing, newest on top" is preserved as
  a *view*, not a write path.
- **Who writes it:** a **shared finalize step** folded into `finalize.md` — pack-wide, so a plain `mega-build`
  run also drops a fragment. Feature C is independently useful without `mega-auto`.
- **Shared-module sync discipline (required):** `finalize.md` is duplicated across `mega-build`/`mega-review` and
  kept byte-identical. Editing it for Feature C **must** update every copy and verify hashes match
  (`md5 -q <copies> | sort -u | wc -l` == 1) — an explicit acceptance check, not an afterthought.
- Overnight report = that date's fragment cluster; `mega-auto` may prepend a one-line batch header to the rollup.

---

## §L — The loop (deliberately not a skill)

### L1. Decision

A Codex Desktop **scheduled task**, not a portable skill: scheduling is host-native and a skill can't self-schedule;
the loop's logic is thin. The pack ships a short **`loop-runbook.md`** (policy + a scheduled-task prompt
template), not a scheduler.

### L2. Loop policy — mechanical only; atomic claim

The loop does **no semantic judgment** — that's mega-auto's readiness module (S7). The loop is pure mechanics:
- **Intake:** only tasks with an explicit ready marker (label/column, e.g. `ready-for-agent`).
- **Atomic claim — a real CAS, not label-flip-and-hope.** Label transitions are **not** atomic: two fires can
  both flip `ready-for-agent → agent-in-progress` and both believe they won. Use a primitive that admits exactly
  one winner: **atomic remote ref creation** — `git push origin` creating a lock ref `agent-claim/<task-id>`
  succeeds for exactly one racer; the others fail "already exists" and skip. (Fallback where a ref lock isn't
  usable: post a claim comment carrying a **mandatory unique run id**, then re-read all claims and proceed only if
  this run's id is the earliest — first-writer-wins by id+timestamp.) The unique run id is **required, never
  optional**; the label move is only for human visibility, not the lock.
- **Concurrency cap:** enforced against the live `agent-in-progress` count.
- **Stale-lock recovery:** an `agent-in-progress` task with no live run older than T is reclaimable.
- **Dispatch** `mega-auto` per claimed task (one worktree each — the worktree module makes fan-out collision-free).
- **On block-label / escalation from a run:** leave the task labeled `blocked`, continue with the next.

> **Eligibility (loop) vs. readiness+sizing (mega-auto) are one judgment in one place.** The loop only claims/skip
> by label. All "is this well-specified / auto-safe / how big" logic is the mega-auto module, so the two can't
> drift.

### L3. Board adapters

- **GitHub Issues first** — the one concrete, confirmed adapter (`gh` CLI).
- **Other hosted boards** — a later adapter, **gated on that board exposing a queryable API.** The runbook defines
  the adapter interface (list-ready · claim · comment · close) so a new board is a small addition. (No specific
  third-party board is named in the shipped modules — kept generic per the pack's shareability rule.)

---

## Deliverables (code, docs, and the `delegate` sweep)

The change isn't done until the pack documents itself and the retired flag is gone:
- **New `mega-auto/SKILL.md`** + its `references/` (`task-sizing.md`, `loop-runbook.md`).
- **Role config wired** through `mega-plan`/`mega-build`/`mega-review` (Feature A), with each SKILL.md updated to
  document roles + the natural-language invocation + the latest/high defaults + planner≠builder independence.
- **`delegate` removed** across the pack — every reference in the SKILL.md files, `host-adapter.md` (×4 synced
  copies, kept byte-identical), `convergence-loop.md`, `preflight.md`, and the README — replaced by the role
  model; host-adapter's reviewer-resolution table re-expressed in role terms (reviewer = opposite of the *writer*
  of the phase). The NL front-end retains "delegate" only as a spoken synonym for `builder=<other-cli>`.
- **README.md rewritten** to explain: roles + defaults + NL invocation, `mega-auto` + the full lifecycle, auto
  mode (never-asks / park-on-non-converge), the dev log, and the loop (non-skill). **Written to describe real,
  working behavior at build time — never ahead of the code** (documenting unbuilt features would mislead readers
  and anyone who copies the pack).

## Phasing

1. **A3 writer adapter first** — dogfood both directions; it's the load-bearing unknown. Then **Feature A inline
   overrides** (A2 phase 1) through the existing skills. Independently useful by hand.
2. **Feature B** (`mega-auto`) on A — chaining, worktree-default, task-sizing + promotion, the B5 gate policy,
   headless-safe escalation. Dogfood **both** a light task and a full task end-to-end.
3. **Feature C** dev-log (fragments + rollup + `finalize.md` sync) — small, ships with or after B, usable alone.
4. **Follow-on:** the persistent role config file (A2 phase 2), and the loop runbook + a mock-board dry-run. Real
   board draining is beyond this plan.

A, B, and C are **independently shippable**; the loop is explicitly a follow-on.

## Open questions / dependencies

1. **Writer round-trip (A3)** — the one true unknown; dogfood before building. (Flag mapping A4 is now resolved.)
2. **gstack under a Codex host** — `mega-plan` leans on gstack `/autoplan`; confirm it's installed/works for the
   Codex host (preflight checks `~/.codex/skills`), else the `planner` phase degrades.
3. **Unattended browser e2e** — known-UNVERIFIED; B5 already routes it to non-image evidence or an interactive
   deferral.

## Acceptance criteria

- **Feature A / writer adapter:** the A3 adapter is **dogfood-proven both directions** (each returns a usable
  on-disk artifact). Inline role grammar parses; each role resolves to `(CLI, model, effort)`; **reviewer≠writer
  is enforced** (identical → rejected at preflight); defaults behaviorally preserve current writer/reviewer
  choices. A run pinning `planner=claude/claude-fable-5`, `builder=codex/gpt-5.5/high`,
  `plan-reviewer=claude/claude-opus-4-8/high` demonstrably uses the right model per phase (from transcripts).
- **Feature B — full path:** `mega-auto "<feature task>"` runs plan → plan-review → build → code-review → **PR to
  `dev`**, never targets `main`, and block-labels (not blocking-prompts) on a real decision, headless. Dogfooded
  on one real feature task.
- **Feature B — light path:** `mega-auto "<small bug task>"` runs build → code-review → PR to `dev` (no plan
  phase), and a task that trips a promotion threshold mid-build **upgrades to full**. Dogfooded on one real small
  task.
- **Auto-mode planning:** in a loop-dispatched (or `auto`-flagged) run, the plan → plan-review loop converges with
  **zero user input**; on non-convergence within budget the task is **parked** (block-label + best-so-far plan +
  exit non-zero) — never shipped unconverged, never infinite-looped.
- **Feature C:** a completed run writes a fragment under `docs/dev-log.d/`; the rollup `docs/DEV-LOG.md`
  regenerates newest-first with title/date/PR-link/status; **two parallel runs produce zero merge conflict**; and
  all `finalize.md` copies hash-match after the edit.
- **Loop:** `loop-runbook.md` exists and **passes a dry-run against a mock board** (claim is atomic; concurrency
  cap and stale-lock recovery exercised). Draining real issues is the follow-on.
- **Docs + `delegate` sweep:** the README + each SKILL.md describe the shipped role / NL / auto-mode behavior;
  `grep -r delegate skills/mega-skills/` returns **zero** stale flag references (at most the one NL-synonym note);
  all synced `host-adapter.md` / `finalize.md` copies hash-match (`md5 -q … | sort -u | wc -l` == 1).

## Out of scope

- Fully-unattended PR **merge** (this plan opens PRs to `dev`; merge policy is separate).
- The GitHub review-bot loop (tag the hosted bot, loop until mergeable) — **deliberately not adopted**; our
  in-process cross-model review already gives an independent pass before the PR, without CI cost or a remote-bot
  dependency.
- A specific third-party board adapter (until its API is confirmed) and the persistent role config **file**
  (Phase 2).
- Any `api`/`client`/`db` code — skills-authoring only.

## Portability note

Everything skill-facing stays **project-agnostic** (no proper nouns, no hardcoded project/board/service
specifics) — consistent with the pack's shareability rule. Board choice, repo set, and prod-data policy are
per-invocation/per-project config, never baked into the modules.
