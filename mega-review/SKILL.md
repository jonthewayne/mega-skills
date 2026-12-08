---
name: mega-review
description: "Run the convergence loop on already-coded work: cross-model code-review loop until clean → full e2e dogfood with screenshots → production-readiness honesty gate → doc-currency pass → optional commit/PR. Identical to 'mega-build review-only' — it skips the build step. A thin conductor over a custom cross-model convergence loop + host-native browser testing. Use when the user says 'mega review', or wants implemented code reviewed/verified/finished against its plan."
argument-hint: "[plan path(s), or blank to pick from docs/plans/] [base:<branch>] [worktree] [builder=<cli>/<model> · or natural language] [auto | auto pr]"
---

# mega-review — converge on already-coded work

`mega-build` minus the build step. Reviews implemented code against its plan, fixes everything the independent
reviewer finds, verifies all three test types, runs the honesty gate, brings docs current, and optionally
commits. **It shares the exact shared modules as `mega-build`** — `mega-review` ≡ `mega-build review-only`.

> **Reference modules.** This skill's detailed procedures live in its own `references/` folder
> (`references/preflight.md`, etc.) — read each as the steps below call for it. The skill is self-contained.

## Orchestration owner

Read `references/orchestration-owner.md` first. Standalone mode owns its existing review loop. In caller-owned
mode, return findings, repair assignment requests, verifier prompts, and typed phase results to Prism; never
launch or resume the reviewer/fixer yourself. Prism preserves the distinct reviewer binding and decides whether
repairs are serial or dependency-safe parallel work.

## 0. Preflight & setup

Run `references/preflight.md` (host, **roles**, demand-driven spawned-launch capability, CE + gstack,
auto-compaction); resolve the
`builder` (the role that applies fixes here) + `code-reviewer` per `references/roles.md`, and the reviewer
invocation per `references/host-adapter.md`. By default the host CLI applies the fixes and the **opposite CLI**
reviews (cross-model). Override the fixer in natural language ("apply fixes with Codex", "review with Opus") or
the grammar (`builder=codex/gpt-5.5/high`); the reviewer always flips to the opposite of whoever applies the
fixes. (The word "delegate" still works as a spoken synonym for `builder=<the other CLI>`.)

## 0b. Select the target + open the log

Per `references/plan-selection.md`: resolve the plan(s) — explicit path(s) → else pick from unfinished plans →
else uncommitted working tree (**one or more plans** may be given; review the union against both specs;
`base:<branch>` scopes to a branch diff). **Settle the working branch** (stay on the current feature branch;
create `feat/<slug>` only if on `main`/`master`/`dev`). Open/resume the `-log.md`. Detect the stack commands per
`references/stack-detect.md`. *(Don't record the session id in the committed log — a `mega-mind` PM that watches
this run discovers it by `cwd` at runtime; see `plan-selection.md`.)*

## 0c. Plan-freshness gate (rebase the plan onto current HEAD)

Run `references/plan-freshness.md` **before reviewing**: compare the plan's `Baseline:` SHAs against current
HEAD(s). Fast path (unchanged) → proceed. Material drift → the main model updates the plan to absorb it (incl.
resolvable semantic drift), the opposite-model reviewer verifies the update via `references/plan-review-loop.md`
(delta mode) until clean, **re-stamp the baseline**, then **auto-proceed** — logged, with a loud `⚠ scope
change` callout if scope/acceptance moved, and **stopping only** for a fundamental change. (Per plan when
multiple are given. For pure working-tree/`base:` review with no plan, there's no baseline → skip.)

## 0d. Worktree mode (opt-in — `worktree` flag; default is in-place)

**Default (no flag):** review on the current branch/working tree (from 0b) — skip this section.

**`worktree` flag →** run `references/worktree.md` (shared, identical to `mega-build`'s copy) **after the
freshness gate, before the review loop.** For `mega-review` the slice work is **review-only** (no build step),
but the orchestrator/slice split, the **pre-build backend gate (§6, fires before seeding envs / dev servers /
migrations)**, the branch-from/PR-to `integration-target` (`dev`, never `main`) rule, and the two-phase
landing/confirmed-cleanup lifecycle (§7c–§7e) all apply unchanged. `auto pr` opens the PR and retains the
worktree; a later explicit continuation merges + fast-forward-only updates local integration before cleanup is
separately authorized. **One orchestrator per plan** (from the home repo's feature-branch worktree, owning
`Status`/`-log.md`/doc-currency on-branch); **repo-slice workers run the review loop for their repo's files only**
in `slice:<repo>` mode (no plan `Status` / shared `-log.md` / plan-level doc-currency / autonomous commit/PR).
Create-time-only degrade to in-place; external (non-repo) plan path rejected; same-repo contention warned.

> **Setup is reordered in worktree mode (`worktree.md` §4a).** When the flag is set, **step 0b does plan
> *selection* only** — no `feat/<slug>` creation, no `-log.md` write, no `Status` change in the **main checkout**.
> Those writes (plus any freshness re-stamp) are **deferred until the home-repo worktree exists** and happen
> **inside it**, riding the home repo's PR (two-stage create — `worktree.md` §4a). **On the successful worktree
> path the main checkout is never mutated** — the sole exception is the §0 **create-time degrade** (loud fallback
> to normal branch-in-place, which does set up `feat/<slug>` in the main checkout by design).

## 1. Cross-model code-review convergence loop

Run `references/convergence-loop.md` — plan-holistic, plan-compliance review via the independent reviewer,
resume the same session each round, "re-examine everything not just the delta," MUST/SHOULD/WON'T, never exits
with red/untested code, ≤3 typical / 5 max (at 5, stop + ask), then the **decision audit** (reviewer-half for
pre-existing code; own fixes self-reported), then the adversarial pass. Establish a clean
baseline first (run the detected test + typecheck commands). Log every cycle.

## 2. Full e2e dogfood + screenshot reel

Run Gate 1 of `references/finalize.md` — full browser flow (**agent-browser by default**; the user's
in-Chrome only for real-session needs) on reviewed-clean code, ordered
committed e2e reel to `docs/e2e/<plan-slug>/` (sensitive/real-data frames held to gitignored `_private/`), all
three test types green, security escalation where relevant. Any code changed to
fix an e2e bug **re-enters step 1**.

## 3. Honesty gate → 4. Doc-currency (once) → 5. Commit/PR

Run Gates 2–4 of `references/finalize.md`:
- **Honesty gate** (two-stage; on any gap, fix → re-enter step 1 → pass the SAME reviewer the honesty exchange
  → re-ask; ≤3/5).
- **Doc-currency pass** — MANDATORY, once, after honesty passes (plan + `Status` + log + plan index + feature
  doc + touched ADR + test catalog + conditional prod-verification; reviewer doc-verify loop ≤3).
- **Commit/PR** per the `auto` flag (default uncommitted; `auto` = commit; `auto pr` = commit + PR→`dev`).

Write the concise final summary to the log and the conversation.

## Guardrails

- Plan-holistic scope — review ALL plan files, not just the diff (diffs prioritize, don't limit).
- Stick to the plan; ask before high-level/architecture changes; a flagged test gap is MUST FIX.
- Subagents only for read-only review + truly-parallel work.
- Do **not** commit/push unless `auto`/`auto pr`; PRs target `dev`, never `main`.
- On hard failure / rate-limit, STOP and surface; the `-log.md` makes the run resumable.
- **Long run? Compact at phase boundaries, not mid-task.** When context is getting heavy, compact right after a phase settles (review loop converged, e2e green) — the round-by-round detail is already in the `-log.md`, so it's cheap to summarize away there; letting auto-compact fire mid-review-round is the expensive alternative.
- Self-contained skill — shares the exact `references/` modules as `mega-build` (copied + kept in sync); `mega-review` ≡ `mega-build review-only`.
