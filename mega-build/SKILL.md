---
name: mega-build
description: "Build a plan end-to-end, then converge on quality: implement (host-native, tests written alongside) → smoke dogfood → cross-model code-review loop until clean → full e2e dogfood with screenshots → production-readiness honesty gate → doc-currency pass → optional commit/PR. A thin conductor over ce-work + a custom cross-model convergence loop + host-native browser testing. Use when the user says 'mega build', 'build this plan', or wants a plan executed to prod-ready. Pick the model per phase with roles (e.g. 'build with Codex on high', 'review with Opus' — see roles.md); 'auto'/'auto pr' to commit/open a PR."
argument-hint: "[plan path, or blank to pick from docs/plans/] [worktree] [builder=<cli>/<model> · or natural language] [auto | auto pr] [review-only]"
---

# mega-build — build → review → test → docs → ship

A thin conductor that takes a plan from code to prod-ready. The value is the **sequence and the gates**, not
re-implementing build/review/test logic. Build in **one goal-mode thread** (don't fragment implementation
across subagents); reserve subagents for read-only review and genuinely-parallel work.

> **Reference modules.** This skill's detailed procedures live in its own `references/` folder
> (`references/preflight.md`, etc.) — read each as the steps below call for it. The skill is self-contained.

> **`mega-build review-only` ≡ `mega-review`** — skip steps 1 + 1b (build + smoke), run steps 2→6. (Same shared modules; implement once.)

## Orchestration owner

Read `references/orchestration-owner.md` first. Standalone mode keeps the sequence below. In caller-owned mode,
Prism alone dispatches/resumes workers and reviewers, selects serial or dependency-safe parallel waves, owns
integration and worktrees, and persists progress. Mega Build returns unit graphs, bounded prompts, findings,
assignment requests, and typed handoffs; it never self-spawns. The separate-reviewer and until-clean gates still
apply.

## 0. Preflight & setup

Run `references/preflight.md` (host, **roles**, demand-driven spawned-launch capability, CE + gstack,
auto-compaction). Resolve the
`builder` + `code-reviewer` roles per `references/roles.md` (model/effort per phase, natural-language or grammar,
manifest/capability-driven defaults) and the reviewer invocation per `references/host-adapter.md` (cross-model by default; solo
fallback auto-detected and surfaced).

## 0b. Select the target + open the log

Per `references/plan-selection.md`: resolve the plan (explicit path → else pick from unfinished plans → else
uncommitted working tree); **settle the working branch** (stay on the current feature branch; create
`feat/<slug>` only if on `main`/`master`/`dev`); open/resume the `-log.md`; set the plan `Status: In progress`.
Then detect the stack commands per `references/stack-detect.md` (test / typecheck-if-TS / dev URL / browser).
*(Don't record the session id in the committed log — a `mega-mind` PM that watches this run discovers it by
`cwd` at runtime; see `plan-selection.md`.)*

## 0c. Plan-freshness gate (rebase the plan onto current HEAD)

Run `references/plan-freshness.md` **before building**: compare the plan's `Baseline:` SHAs against current
HEAD(s). Fast path (unchanged) → proceed. Material drift (changed files intersect the plan's file list) → the
main model updates the plan to absorb the drift (incl. semantic drift it can resolve), the opposite-model
reviewer verifies the update via `references/plan-review-loop.md` (delta mode) until clean, **re-stamp the
baseline**, then **auto-proceed** — logging it, with a loud `⚠ scope change` callout if scope/acceptance moved,
and **stopping only** for a fundamental change (goal invalidated / work already done elsewhere / unresolvable
conflict / new security-migration-irreversible implications). Don't build off a stale plan.

## 0d. Worktree mode (opt-in — `worktree` flag; default is branch-in-place)

**Default (no flag):** build branch-in-place (`feat/<slug>` in the main checkout, from 0b) — skip this section.

**`worktree` flag →** run `references/worktree.md` **now** (after the freshness gate, before any build). It makes
this run an **orchestrator**: it resolves the workspace root, parses the plan's `Baseline` into per-repo
descriptors (incl. `workspace`, source = `<ROOT>`), resumes-or-creates a **seeded** worktree per target repo
**branched from each repo's `integration-target` (`dev`, never `main`)**, and — **critically — runs the pre-build
backend gate (§6) *before* seeding envs / starting dev servers / running migrations.** It degrades to in-place
`feat/<slug>` **only on a create-time failure**, loudly; a mid-build failure STOPS. Rejects an external
(non-repo) plan path; warns when another active plan already worktrees the same repo.

> **Setup is reordered in worktree mode (`worktree.md` §4a).** When the flag is set, **step 0b does plan
> *selection* only** — it must **not** create `feat/<slug>`, write the `-log.md`, or set `Status` in the **main
> checkout**. Those writes (plus any freshness-gate baseline re-stamp) are **deferred until after the home-repo
> worktree exists** and then happen **inside it**, so they ride the home repo's PR (§4); setup is a **two-stage
> create** (home worktree → freshness refresh there → re-parse → remaining worktrees, `worktree.md` §4a). **On
> the successful worktree path the main checkout is never mutated** — the sole exception is the §0 **create-time
> degrade**, which loudly falls back to normal branch-in-place (that fallback *does* set up `feat/<slug>` in the
> main checkout, by design).

**Two additions to today's single-pipeline skill (be honest that worktree mode extends `mega-build`):**
- **`worktree` (orchestrator) flag** — the run above. **One orchestrator per plan**, operating from the **home
  repo's feature-branch worktree** so its plan/`Status`/`-log.md`/doc-currency writes land **on-branch** (ride
  the PR), not in the main checkout. It owns the plan lifecycle and the single finalize; it coordinates per-repo
  commits/PRs but each repo lands on **its own** `integration-target` via its own PR (`worktree.md` §7).
- **Internal `slice:<repo>` mode** (orchestrator-set, **not** a user-facing flag) — a repo-slice worker that
  builds **only its repo's slice** (implement + tests + convergence loop + e2e for that repo's files), with cwd =
  the repo-worktree path, and **disables the plan-owning steps: no plan `Status`, no shared `-log.md` write, no
  plan-level doc-currency, no autonomous commit/PR** — it returns a summary + its branch state; the orchestrator
  decides commit/PR. A normal (non-slice) run keeps all of those. Per-repo *feature docs* may land in the slice's
  own worktree/PR.

**Default is sequential** (orchestrator drives each slice in turn). **Parallel-across-repos is the opt-in** and
only safe for **file-independent** repos (coupled repos stagger — `worktree.md` §8 / Open questions); the
`mega-mind` PM watches the slice workers via `git --git-common-dir` (`pm-loop.md`). **Cleanup is its own
deliberate step after merge**: `auto pr` opens the PR and retains the worktree; a later explicit landing
continuation merges + fast-forward-only updates local integration, then separately confirms fail-closed cleanup
(`worktree.md` §7c–§7e).

## 1. Build (host-native by default; the `builder` role selects the model)

- **Default:** the **host agent builds in its own thread** — Claude-host → `ce-work`; Codex-host → its own
  build thread. One agent owns the build. **But run the `builder` through the host-adapter invocation decision
  after role resolution** (`host-adapter.md`): if the builder's model/effort differ from this session — even
  same-CLI (you're on `gpt-5.5`, builder is `gpt-5.6`) — **interactive** surfaces a thread-switch, **unattended**
  spawns at the requested setting. Don't assume the current thread's model is the builder's.
- **Goal-mode persistence comes from `/goal`, not self-issued here.** This skill runs the build sequence (and its
  internal convergence + honesty loops iterate on their own); but "keep going to completion across premature
  stops" comes from running it **under `/goal`** (Claude *or* Codex, interactively: `/goal <criteria>` then
  `mega-build …`). Add a **`mega-mind` PM** in a separate thread and it watches this worker from the side —
  re-anchoring it past stops (a nudge that re-reads skill+plan by path), triaging blockers, and pinging you on
  your phone. Run standalone under neither, it executes the sequence but won't self-recover from a premature
  stop — you'd nudge it yourself.
- **Model per phase comes from roles (`roles.md`), not a `delegate` flag.** By default the **`builder`** is the
  host CLI and the **`code-reviewer`** is the opposite CLI (cross-model, automatic). Override in natural language
  ("build with Codex on high", "review with Opus", "review with Sonnet to save tokens") or the grammar
  (`builder=codex/gpt-5.5/high`). The reviewer always flips to the opposite of the builder — you never pick it.
  (The word "delegate" still works as a spoken synonym for `builder=<the other CLI>`.)
  - **When the `builder` resolves to the OTHER CLI**, its build/test runs **dev/local only** (never prod
    creds/DBs). A Codex builder uses sandbox `full-auto` (`-s workspace-write`, filesystem confined to the repo)
    **with network enabled** (live tests + dogfooding hit remote dev services). Invoke current CE through
    `ce-work mode:return-to-caller`, passing the resolved implementation engine and a durable run id; the
    outer Mega/Prism owner retains simplify, review, dogfood, and shipping. Network needs
    `network_access = true` under
    `[sandbox_workspace_write]` in `~/.codex/config.toml` — **check it first; if absent, tell the user and offer
    to set it** (a one-time global Codex setting), don't silently edit global config. Prod safety comes from
    dev-only creds, not network-off. Not `yolo`.

Do gap analysis first (what's already implemented / partial / not started — verify by reading code, don't
assume). A plan's `## Plan review history` appendix is history, not requirements — build from the sections above
it. **While building, append each spec-silent judgment call to the run's decision ledger as it is made**
(choice · alternative · falsifier — the ledger was resolved at 0b; the audit consolidates later). Stick to the plan; adjust implementation details freely, but don't silently drop plan steps or change
architecture/data-model/services without asking. **Write unit + integration tests alongside the code** (per the
repo's testing doc — *test-with*, not mandatory TDD) and **run the suite at checkpoints, green before review.**
No watcher; no separate later "test phase." Log the gap analysis + implementation.

## 1b. Quick smoke dogfood (cheap, before the expensive review)

Open the app in **agent-browser** (the default evidence browser — isolated, never the user's own Chrome;
see `references/preflight.md` §7 for the full driver order); start the dev server if down —
and walk the **core happy path** — just enough to confirm the build isn't fundamentally broken. This kills
"doesn't even work" before spending a full cross-model review. *Not* the full reel — that's step 3.
**Actually start the server and drive the browser** — the mandatory-attempt rule from `references/finalize.md`
Gate 1 applies here too; don't skip the smoke check by assuming it's infeasible.

## 2. Cross-model code-review convergence loop

Run `references/convergence-loop.md` — plan-holistic, plan-compliance review via the independent reviewer,
resume the same session each round, "re-examine everything not just the delta," MUST/SHOULD/WON'T, the loop
never exits with red/untested code, ≤3 typical / 5 max (at 5, stop + ask), then the **decision audit**
(spec-silent judgment calls → ledger → the PR's `## Decisions`), then the adversarial pass. Log every
cycle.

## 3. Full e2e dogfood + screenshot reel

Run Gate 1 of `references/finalize.md` — the starting agent drives the full end-to-end flow in its
host-native browser on reviewed-clean code, saves an ordered e2e reel to the committed `docs/e2e/<plan-slug>/`
(sensitive/real-data frames held to gitignored `_private/`), confirms all three
test types green, and escalates security for auth/payments/migrations/secrets. Any code changed to fix an e2e
bug **re-enters step 2** before sign-off.

## 4. Honesty gate  → 5. Doc-currency (once)  → 6. Commit/PR

Run Gates 2–4 of `references/finalize.md`:
- **Honesty gate** (two-stage; on any gap, fix → re-enter step 2 → pass the SAME reviewer the honesty exchange
  → re-ask; ≤3/5).
- **Doc-currency pass** — MANDATORY, **once**, after honesty passes: plan (`Status: Complete`) + log + plan
  index + feature doc (update existing / create only if warranted) + touched ADR + test catalog + conditional
  "Prod deploy & verification" section; reviewer doc-verify loop (≤3) confirms nothing stale.
- **Commit/PR** per the `auto` flag (default uncommitted; `auto` = commit; `auto pr` = commit + PR→`dev`).

Write the concise final summary to the log and the conversation.

## Guardrails

- One build thread; subagents only for read-only review + truly-parallel work.
- Stick to the plan; ask before changing high-level goals/architecture; document implementation deviations.
- Tests are (almost) always possible — pick the level (unit/integration/e2e); a flagged gap is MUST FIX.
- Do **not** commit/push unless `auto`/`auto pr` is set; PRs target `dev`, never `main`.
- On hard failure / rate-limit, STOP and surface; the `-log.md` makes the run resumable.
- **Long run? Compact at phase boundaries, not mid-task.** When context is getting heavy, compact right after a phase settles (plan approved, review loop converged, e2e green) — the round-by-round detail is already in the `-log.md`, so it's cheap to summarize away there; letting auto-compact fire mid-review-round is the expensive alternative.
- Self-contained skill — all procedures live in its own `references/`; the cross-model loop is shared (copied) with `mega-review`, not a runtime dependency.
