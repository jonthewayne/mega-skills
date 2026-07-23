# MEGA-AUTO-PLAN — cross-model plan-review log

Reviewer: **Codex / gpt-5.5, xhigh effort** (opposite model; Claude authored). Writer: Claude / Opus 4.8.
Loop per `plan-review-loop.md` + `convergence-loop.md`.

## Round 1 — 2026-07-07

Codex read the actual pack (`host-adapter.md`, `worktree.md §7`, `finalize.md`, the `-log.md` single-writer
protection) and ran `--help` on both CLIs. High-signal, grounded. Verdict: **not build-ready.** Dispositions:

### MUST-FIX (all accepted)

| # | Finding | Disposition |
|---|---------|-------------|
| M1 | Opposite-CLI **writer path** unspecified (`claude --model` alone isn't a headless author; needs `-p`, cwd, output capture, artifact contract) | **Fixed** — new A3 "writer adapter": exact per-CLI commands, **write-to-disk artifact contract** (never parse stdout), `< /dev/null` + `-s workspace-write` for Codex, the `/goal`-is-interactive-only caveat, and a both-directions dogfood gate. |
| M2 | Role config **contradicts existing `delegate` / reviewer-off-worker** semantics | **Fixed** — A1 reframed: Feature A **generalizes `delegate`**; reviewer = opposite of the **writer** (planner/builder), not the host; `delegate` = sugar for `builder=other CLI`; **enforce reviewer≠writer** unless solo. |
| M3 | "Unattended PR" **collides with interactive worktree/finalize gates** | **Fixed** — new B5 gate-policy table (hard-fail / block-label / degrade / auto-safe per stop-class); dropped the merge claim — plan opens a PR to `dev` and stops, never "merge." |
| M4 | Dev-log **fan-out merge conflict** (N worktrees → one file) | **Fixed** — Feature C rewritten to **per-run fragments** (`docs/dev-log.d/<date>-<slug>.md`) + a rendered rollup view; zero shared-file contention. |
| M5 | Loop idempotency **not atomic** | **Fixed** — L2 now: atomic label transition `ready→in-progress` + re-read confirm (or assignee lock), concurrency cap off the live in-progress count, stale-lock recovery. |
| M6 | Acceptance **contradicts light mode** | **Fixed** — acceptance split into full-path and light-path, each requiring its own dogfood. |

### SHOULD-FIX (all accepted)

- A4 Codex effort key — **now VERIFIED** empirically: `codex exec -c model_reasoning_effort=<level>` (banner
  reflected it); `claude --effort` confirmed via `--help`. "e.g." replaced with proven commands.
- A2 role grammar ambiguity → **one grammar** `role=cli/model/effort` (dropped colon forms); config **file
  deferred to Phase 2** (inline first).
- "byte-for-byte" false → reworded to **"behaviorally preserves"** defaults.
- Shared-module sync missing → Feature C adds the **hash-match acceptance check** for `finalize.md` copies.
- Worktree lifecycle underspecified → B5 + S5 retention policy (retain on non-merge; teardown only on clean
  success).
- Light→full **promotion** missing → B6 promotion rule (thresholds: >1 repo / schema / auth / design needed).
- Eligibility vs sizing **duplicated judgment** → collapsed to **one readiness/sizing module** (B2/B6); the loop
  does mechanical label claim/skip only.
- Escalation **no headless recipient** → B4: headless = issue comment + `needs-human` label + non-zero exit;
  notification best-effort; **never a blocking prompt** headless.
- Loop acceptance not verifiable → changed to **"runbook exists + mock-board dry-run"**; real draining = follow-on.

### CONSIDER

- Role config overbuilt → **accepted**: inline overrides Phase 1, persistent file Phase 2.
- Feature C bundled → **partially**: kept in-plan but marked A/B/C **independently shippable**; loop is follow-on.
- `fizzy.do` proper-noun leak → **accepted**: genericized to "a hosted task board"; GitHub Issues is the only
  named concrete adapter.

## Round 2 — 2026-07-07

Codex re-read the revised plan (and re-checked `host-adapter.md`, plus `git branch` on this repo). **5/6 MUST
closed** (M1, M2, M3, M4, M6). Remaining + new:

| # | Finding | Disposition |
|---|---------|-------------|
| M5 | **Still open** — label-flip + re-read isn't atomic; two racers can both flip `agent-in-progress` and both think they won. Unique run marker must be **mandatory**. | **Fixed (round 3)** — L2 now mandates a real single-winner CAS: atomic remote ref `agent-claim/<task-id>` (or a mandatory-unique-run-id claim comment, earliest-wins); label is visibility-only. |
| NEW-MUST | This repo is **`main`-only, no `dev`, no remote** — Feature B hard-fails no-integration-branch yet requires PR to `dev`, so it can't dogfood its own default path here. | **Fixed (round 3)** — new B0 Prerequisites: integration branch **configurable** (default `dev`, never `main`); the main-only/no-remote skills repo is an **authoring** home but not a valid **dogfood** target — dogfood on a real project with an integration branch + remote. |
| NEW-SHOULD | Dangling `S5` reference (undefined token). | **Fixed (round 3)** — inlined the teardown/retention policy; `S5` token removed. |
| NEW-SHOULD | Dev-log fragment name `<date>-<slug>.md` can collide. | **Fixed (round 3)** — added `<task-id>`/run-nonce to the fragment filename. |

## Round 3 — 2026-07-07

All round-2 items confirmed CLOSED (M5 atomic CAS, no-dev prerequisite, S5, fragment collision). **One new
self-inflicted coherence nit:** B0 made the integration branch configurable but downstream text still hardcoded
"PR to `dev`". **Fixed (round 4)** — B0 declares a shorthand ("`dev`" ≡ "the integration branch, default `dev`")
and the absolute "language everywhere is PR to dev" claim was removed.

## Round 4 — 2026-07-07 — CONVERGED

Codex re-read B0 + all `dev`/integration-branch mentions. Contradiction CLOSED; **no remaining open findings from
rounds 1–3.** Verdict: **build-ready / converged.**

## Summary

4 rounds. Round 1: 6 MUST + 9 SHOULD + 3 CONSIDER (all accepted/actioned; 2 CONSIDER folded, 1 = the fizzy.do
genericization). Round 2: 5/6 MUST closed, M5 + 1 new-MUST + 2 new-SHOULD carried to round 3. Round 3: all closed,
1 coherence nit. Round 4: clean. Plan is build-ready; not yet built. The one true remaining unknown is
**deliberately deferred to build time**: the A3 writer-adapter dogfood (non-host CLI as phase *author*), which is
the first build gate, not a plan defect.

## Post-convergence addendum — 2026-07-07

Additive clarifications from a user requirement (not contradicting any reviewed content), captured after the
converged review:
- **B4a Autonomous planning (auto mode)** — made explicit that the plan → plan-review convergence loop runs
  model-vs-model with **no user input** (default for loop-dispatched runs), and that **non-convergence parks the
  task** (block-label + best-so-far + exit non-zero) rather than hanging or shipping an unconverged plan.
- Matching acceptance criterion added. These strengthen the unattended-safety posture already reviewed in B4/B5.

Second batch of additive clarifications (invocation UX, from user Q):
- **A2** — natural-language front-end ("plan with Fable" / "build with Codex" / "review with Opus" → canonical
  roles), **latest+high default resolution** (bare CLI → latest model, omitted effort → high), explicit
  **planner≠builder independence**, and that roles apply to `mega-plan`/`mega-build`/`mega-review` too.
- **B4a** — auto mode **never asks clarifying questions**: assume-and-note (reversible, recorded) or park; only
  B4 decision-classes escalate.

Third batch (delegate retirement + docs, from user Q):
- **A1** — `delegate` **retired**, not kept as sugar: the role system fully replaces it; NL front-end keeps only
  the *word* "delegate" as a synonym for `builder=<other-cli>`. (`delegate` currently spans ~14 pack files incl.
  4 synced `host-adapter.md` copies — a build-time sweep.)
- **New "Deliverables" section** — docs are first-class: new `mega-auto/SKILL.md`, role docs in each SKILL.md,
  the `delegate` removal sweep, and a **README rewrite written at build time against real behavior** (not ahead of
  the code). Matching acceptance criterion (grep-clean for `delegate`, synced-copy hash-match).
