# mega-skills

**An opinionated, near-autonomous engineering flow — idea → plan → build → review → test → ship — that keeps going until the work is *actually* done.**

`mega-skills` is a small pack of five agent skills for [Claude Code](https://code.claude.com) **and** [OpenAI Codex](https://developers.openai.com/codex). They don't reinvent planning, building, or reviewing — they're **thin conductors** that compose the best community tooling ([compound-engineering](https://github.com/EveryInc/compound-engineering-plugin), [gstack](https://github.com/garrytan/gstack), and the cross-model power of running Claude *and* Codex together) into one coherent, opinionated workflow — and add custom logic only where those tools leave a real gap.

Across all of them you pick **which model does each phase** in plain language — *"plan with Fable, build with Codex on high, review with Opus"* — via a small [**roles**](#roles-pick-the-model-per-phase) layer; the cross-model reviewer always defaults to the opposite model of whoever wrote the code. The fifth skill, [**`mega-auto`**](#mega-auto--one-issue--pr-unattended), chains the whole lifecycle for a single issue unattended (size → plan → review → build → review → PR), and a [scheduled loop](#the-loop-drain-a-board-overnight) can fan it over a task board overnight.

> **Repo layout:** the five `mega-*/` folders are the installable skills (each symlinked into your agent's skills dir), plus [`gateway-delegate/`](gateway-delegate/SKILL.md) — the pack's gateway model catalog (name → slug → effort → price, with a drift-checking refresh script), installed alongside them and the single source of truth the `roles` layer resolves gateway names against; **`docs/` is documentation only** — the pack's own plans (`docs/plans/`, complete with their cross-model review histories — a live demo of the flow), the validation checklist (`docs/VALIDATION.md`), and `docs/testing/`, the conducted-run regression harness for invariants T1–T12. Nothing under `docs/` is ever loaded as a skill.

> **Status:** early and opinionated. All five skills are authored and self-reviewed. They've been hardened through real cross-model dry-runs + a regression-tested hardening pass, but not yet validated across many live repos — a working, deliberate design pack, not a battle-tested product. See [Status](#status--honesty).

---

## The problem

Modern coding agents are genuinely capable. They still, reliably:

- **Stop too early.** They declare a task "done" or pause for input when nothing actually needed you — then sit there until a human says "keep going."
- **Skip the hard verification.** They write code and run unit tests, but quietly skip *dogfooding the real app in a browser* — exactly where the architectural bugs hide — because it's "hard to set up."
- **Accept "done" without proof.** They mark work complete without checking it against the plan's acceptance criteria.
- **Grade their own homework.** A single model reviewing its own code misses what a second, independent model would catch.
- **Let docs rot.** The plan, the feature doc, the test catalog drift out of sync with the code.
- **Forget everything between runs.** Each run rediscovers the same context; nothing learns from what you corrected last time.

Each of these has a partial fix somewhere in the ecosystem. None of the existing tools stitch them into a single flow that takes an idea all the way to a tested, documented, prod-ready change **and refuses to stop short.** That's what this pack is for.

---

## Philosophy: don't reinvent — conduct

The guiding principle is **compose, don't rebuild:**

- **compound-engineering (CE)** already does plan creation (`ce-plan`), execution (`ce-work`), and persona code review (`ce-code-review`). Use it.
- **gstack** already does role/taste plan review (`/autoplan`) and shipping (`/ship`). Use it.
- **Codex + Claude together** give you a *different model* for an independent second opinion. Use it.
- **The repo itself** tells you how it's tested (CLAUDE.md/AGENTS.md, manifests). Read it; don't hard-code.

`mega-skills` are thin conductors over those, and own only the **three primitives nobody else does well:**

1. **A cross-model convergence loop** — iterate `fix → the *other* model re-reviews → repeat until clean`, against the plan as spec. Current CE code review is advisory/one-pass; Mega owns the bounded, same-reviewer-until-clean loop.
2. **A production-readiness honesty gate** — an explicit final step that asks the agent, in plain terms, *"Truly done and prod-ready? Is there anything you left undone you could finish right now?"* — and loops back on the answer.
3. **Stack-agnostic test/typecheck detection** — runs *whatever the repo uses*, inferred by reading the codebase, so the same skill works on a plain-JS repo and a TypeScript+Convex repo with zero edits.

---

## The five skills

| Skill | Role | One-liner |
|-------|------|-----------|
| **`mega-plan`** | idea → build-ready plan | `ce-plan` (research + questions) → **you read & shape the draft** → (on your go) gstack `/autoplan` → a cross-model plan-document review loop → capture any cross-cutting invariant → a final look-over. **Gated so it never rushes to review** before you're ready (a `fast` flag rolls through). Produces a plan with a concrete **Testing plan** (stack + unit + integration + e2e flows), a plain-language **"What this changes"** section (shape scaled to audience), and a git **baseline stamp**. |
| **`mega-build`** | plan → prod-ready | build (host-native, tests written alongside) → smoke dogfood → **cross-model convergence loop** (ending in a **decision audit** — the judgment calls made where the plan was silent, self-reported + reviewer-reconstructed, landing as a `## Decisions` list in the PR) → full e2e dogfood with a screenshot reel → **honesty gate** → **doc-currency pass** → optional commit/PR. |
| **`mega-review`** | converge on already-coded work | `mega-build` minus the build step — the review→fix→verify→docs loop on code that already exists. (`mega-review` ≡ `mega-build review-only`.) |
| **`mega-auto`** | one issue → PR, then resumable landing | the initial lifecycle hands-off: **size** → (plan → cross-model plan-review, if needed) → build → cross-model code-review → **open a PR to `dev` and retain the worktree**. A later explicit "merge it" continuation merges remote `dev`, fast-forward-only updates local `dev`, and offers separately-confirmed cleanup. Headless merge-only runs retain it as `cleanup_pending`. |
| **`mega-mind`** | the PM supervisor | a per-project thread that *watches* your other interactive `mega-build`/`mega-review` sessions (reading their transcripts off disk), classifies each, and *nudges* one past a premature stop — escalating + notifying only on a real blocker. The *outer loop*, over interactive workers. |

You invoke them in plain language — *"mega-build this plan, build with codex,"* *"mega-review the auth changes and ship it"* — and the skill parses intent (build vs. review, the [roles](#roles-pick-the-model-per-phase), commit), auto-detects the host, lets you pick a plan from a numbered list if you didn't name one, and **echoes the resolved command for a one-line confirm** before doing anything.

### Roles — pick the model per phase

Every skill resolves four **roles**, each an independent `(CLI, model, effort)` choice:

| Role | Phase | Default |
|------|-------|---------|
| `planner` | authors the plan | host CLI + capability-record default |
| `plan-reviewer` | critiques the plan | **opposite CLI of the `planner`** |
| `builder` | implements / applies fixes | host CLI + capability-record default |
| `code-reviewer` | reviews the diff | **opposite CLI of the `builder`** |

- **Cross-model review is automatic.** A reviewer always defaults to the *opposite CLI of that phase's writer* — no model grades its own homework — so building with any model still gets an independent cross-model review. (`reviewer ≠ writer` is enforced; **solo** only when the other CLI isn't installed.)
- **Defaults come from the current capability record.** An omitted model or effort uses the host/caller's configured default; no moving `latest` alias or silent effort upgrade is hard-coded. Standalone still defaults to host writes, opposite reviews.
- **`planner` and `builder` are independent** — choosing who plans never implies who builds.
- **Say it naturally, or use the grammar** `role=cli/model/effort`:

  | You say | Resolves to |
  |---------|-------------|
  | "plan this with Fable" | `planner=claude/claude-fable-5` · plan-reviewer → `codex/gpt-5.5/high` |
  | "build it with Codex on high" | `builder=codex/gpt-5.5/high` · code-reviewer → `claude/claude-opus-4-8/high` |
  | "plan with Fable, build with Codex" | those two; reviewers auto-default cross-model |
  | "review the build with Sonnet to save tokens" | `code-reviewer=claude/claude-sonnet-5` |

  Explicit form: `mega-build <plan> builder=codex/gpt-5.5/high plan-reviewer=claude/claude-opus-4-8/high`.

- **Controlled helpers have a separate budget control.** The planner/builder/reviewer roles above are independent
  worker sessions; extra helpers launched directly by the Mega conductor default to `inherit / medium / none`—
  the phase's routed model, medium effort, and no copied parent turns. Override all three independently with
  `subagent-model=<inherit|model-id> subagent-effort=<level> subagent-context=<none|all>`, or say it naturally:
  “subagents use Codex Luna (`gpt-5.6-luna`) at low effort with no parent context.” That example deliberately
  moves helper requests to the Codex/OpenAI quota. The skill prints the resolved
  policy at preflight as `internal-subagents: model=… · effort=… · context=…`. Full context and `high`+ effort
  are deliberate opt-ins, not accidental inheritance. A native Codex helper maps context to `fork_context`; a
  separate `codex exec` or `claude -p` helper must use `context=none` and receives model + effort explicitly.
  Gateway spend still requires an explicit opt-in: say “via the gateway” or supply a literal
  `subagent-model=vercel-ai-gateway/...` slug. The global Codex `[agents]` effort default can affect
  CE's native Codex children, but Mega cannot control hidden CE model/context choices unless CE exposes them.

- **A role can also run on the Vercel AI Gateway** — `builder=gateway/openai/gpt-5.6-luna/high`, or just *"build with LunaMax."* This is **opt-in only and never a fallback**: the gateway spends metered credits, so a role reaches it only when you name it, and a failed local role stops the run rather than quietly rerouting there. Plain-language names resolve against [`gateway-delegate`](gateway-delegate/SKILL.md), which ships with the pack and holds the one copy of the slug/effort/price table. That same skill also hands a single self-contained task straight to a gateway model with no conducted run around it.

> The old `delegate` boolean is **retired** — roles replace it. The word "delegate" still works as a spoken synonym for "build with the other model," but there's one underlying mechanism now: roles. Full detail in [`roles.md`](mega-build/references/roles.md).

---

## How each skill works (the flows, step by step)

The detailed procedures live in each skill's `references/` modules (see [Architecture](#architecture)); this is the sequence each skill runs.

### `mega-plan` — gated, so it never rushes to review

```
0.  Preflight        host + reviewer-model detect, CE/gstack/Chrome/auto-compact checks
1.  Draft            ce-plan researches + asks clarifying questions → writes
                     docs/plans/<date>-<slug>.md (with a concrete Testing plan) → reports the path
    🚦 Gate 1        you read & shape the draft — interrogate, edit; the skill HOLDS, doesn't advance
    🚦 Gate 2        "ready for review?"  (say "skip autoplan" to drop just the role/taste pass)
2.  Role review      gstack /autoplan (CEO/eng/design/DX lenses) → reports findings
    🚦 Gate 3        "ready for the final loop?"
3.  Plan-review loop cross-model: the OTHER model reviews the plan vs current code → you edit →
                     resume until clean → an adversarial "try to break this plan" pass
4.  ADR              capture a durable cross-cutting invariant — only if one was genuinely decided
    🚦 Gate 4        one last look-over + last questions → STAMP the git baseline → build-ready, STOP
```
`fast` keeps step 1's opening questions, then rolls through 1→4 with no mid-pauses; you read the already-hardened plan once, at Gate 4. **It never auto-builds.**

### `mega-build` — plan → prod-ready

```
0.  Preflight        host, resolved launch specs, CE/gstack, browser path, compaction, on-demand auth
0b. Target + setup   pick the plan → settle the feature branch → open/resume the -log.md →
                     Status: In progress → stack-detect (test / typecheck-if-TS / dev URL / browser)
0c. Freshness gate   rebase the plan onto current HEAD (see below); refresh on drift, then proceed
1.  Build            host-native: Claude → ce-work; Codex → native. Pick the builder via roles
                     ("build with codex" → the other model). Gap-analysis first, write unit+integration tests
                     ALONGSIDE the code, suite green at checkpoints. (Persistence = /goal or mega-mind.)
1b. Smoke dogfood    open the app in the host-native browser, walk the core happy path — cheap
                     "does it even work?" before the expensive review
2.  Convergence loop cross-model CODE review vs the plan → fix → resume the SAME reviewer →
                     "re-examine everything, not the delta" → ≤3 typical/5 max → DECISION AUDIT
                     (spec-silent judgment calls: builder self-report + the reviewer's inverse
                     "what went unreported?"; survivors → the PR's ## Decisions) → adversarial pass.
                     Never exits with red/untested code.
3.  E2E dogfood      full real flow in-Chrome on reviewed-clean code + a committed e2e reel in
                     docs/e2e/<plan-slug>/ (real-data/secret frames held to gitignored _private/);
                     any code changed to fix an e2e bug RE-ENTERS step 2
4.  Honesty gate     "truly done, nothing left undone?" → on any gap, fix → re-enter step 2 → re-ask
5.  Doc-currency     MANDATORY once: plan(+Status) · log · plan index · feature doc · ADR · test catalog
6.  Commit/PR        per the `auto` flag (default: uncommitted)
```

### `mega-review` — converge on already-coded work

`mega-build` minus steps 1 + 1b. Runs **0 → 0b → 0c → convergence loop (incl. decision audit — reviewer-reconstructed; no fabricated self-report for code it didn't write) → e2e → honesty → doc-currency → commit/PR** on code that already exists (one or more plans, or a `base:<branch>` diff). Exactly `mega-build review-only`.

### `mega-auto` — one issue → PR, unattended

```
0.  Preflight+roles  host, reviewer, ROLES (planner/plan-reviewer/builder/code-reviewer), CE/gstack, auth
1.  Size + readiness task-sizing.md → not-ready (park) | light | full. Review is NEVER skipped.
2.  Worktree (default) branch from dev, PR to dev, NEVER main; one worktree per touched repo
3-4 Plan→plan-review [full only] planner drafts → cross-model plan-reviewer converges (NO user input)
5.  Build            builder role, tests alongside; a light task that grows mid-build PROMOTES to full
6.  Code-review loop [ALWAYS] cross-model convergence loop → clean → decision audit → adversarial pass
7.  Finalize + PR    e2e (per gate policy) → honesty → doc-currency (incl. dev-log fragment) → PR to dev
8.  Report / update  persist the lifecycle record; comment/label the source task; retain worktree + branch
```
**Auto mode never asks** — reversible calls become assume-and-note; only a genuine product/security/destructive
decision (or a non-converging plan) **parks** the task (headless: issue comment + `needs-human` label + non-zero
exit, never a hanging prompt). The **initial run opens a PR and always stops without merging or cleanup.**

Later, "merge it" / "merge the Mega Auto PR" / "land this PR" reloads the recorded lifecycle instead of
rerunning the build: resolve exact state from the run record → merge remote `dev` with feature ancestry preserved
→ verify the remote result → `git pull --ff-only` local `dev` → read-only cleanup preflight → proactively offer
cleanup. "Merge and clean up" is already cleanup authorization. A decline or unattended/headless merge-only run
retains both artifacts and records `cleanup_pending`; ambiguity records `cleanup_blocked`.

### The loop — drain a board overnight

`mega-auto` is invokable by hand, or a **host-native scheduled task** can fan it over a task board: list ready
tasks → **atomically claim** each (a `git push` ref-lock — exactly one winner, no double-pick) → run `mega-auto`
per task, one worktree each, capped → **park** anything it escalates → next. The loop does *mechanical* claim/skip
only; all readiness/sizing judgment lives in `task-sizing.md`, so the two never drift. GitHub Issues is the first
concrete board adapter. This is a **runbook + a scheduled task, deliberately not a skill** (a skill can't
self-schedule) — see [`loop-runbook.md`](mega-auto/references/loop-runbook.md).

**Both desktop apps schedule natively** — you don't need raw `cron`/`launchd`:

| Host | Native scheduler | Notes |
|------|------------------|-------|
| **Codex Desktop** | **Automations** tab (per project; cron syntax) | runs land in the **Triage / review queue**; local — needs the app open + Mac awake |
| **Claude Desktop** | **Routines** panel (cron/interval) | has a **"Keep computer awake"** setting; local |
| **Claude cloud** | **Routines** via `/schedule` (runs on Anthropic infra, survives lid-closed) | but runs in the **cloud**, so it can't touch your *local* worktrees/CLIs — only for a cloud-run variant of the loop |

**Our loop is local** (local worktrees, both CLIs, seeded envs, the `git push` ref-lock), so use a **local**
scheduler — Codex **Automations** or Claude Desktop **Routines**, both with keep-awake. Cloud Routines survive the
machine being off but run where your repos aren't; a cloud loop is a separate deployment, not this one. We lean
**Codex** for the *workflow* (its sandbox posture sidesteps the headless permission-stall, and its remote control
is steadier), not because Claude can't schedule — it can.

**Don't hand-assemble any of this — run `mega-auto setup`.** It interviews you (which board — **GitHub Issues** /
**fizzy.do** / **Linear** / other — schedule, concurrency, host), wires the board + credentials (never committed),
**emits the scheduler entry** for your host, and does a **dry-run verify** (proves the board is reachable and the
claim-lock works, without building anything). GitHub Issues is the zero-setup fast path — even a dedicated private
`*-agent-tasks` repo works. See [`setup.md`](mega-auto/references/setup.md) + [`board-adapters.md`](mega-auto/references/board-adapters.md).

### The running dev log (every run, hand or auto)

Every finalize (in *any* `mega-build`/`mega-review`/`mega-auto` run) drops a dated **fragment** under
`docs/dev-log.d/` — and *only* its own fragment. The newest-first rollup **view** at `docs/DEV-LOG.md` is rebuilt
by a **single aggregator** (post-merge / on-demand), never by each run — so parallel worktree runs never touch a
shared file. Open the rollup and the top is what's new; because a fragment drops on every finalize, it doubles as
a general development activity journal, not just an overnight
artifact.

### `mega-mind` — the PM supervisor (outer loop)

```
0.  Preflight        host detect + notification-readiness + the PM posture (supervised + read-only
                     allow-list; NOT a headless launcher, so no permission hard gate)
1.  Scope            resolve this project's workspace root → in-scope = sessions whose cwd is in this tree
                     (worktrees via git --git-common-dir; trailing-slash boundary). Other projects: never.
2.  Discover         this project's worker sessions — Claude list_sessions cwd / Codex rollout cwd. No registry.
3.  Read             each worker's transcript TAIL off disk (~/.claude/projects · ~/.codex/sessions) —
                     read-only, no approval, identical on both hosts
4.  Classify         working / stalled / claims-done / blocked / rate-limited (wait for reset) / done
5.  Report + nudge   per-worker digest into this thread → for a STALLED worker only, propose a nudge
                     (send default / write your own / skip): Claude send_message (you tap-approve, works
                     from your phone) · Codex codex exec resume (programmatic, no gate)
6.  Escalate         real blocker only → macOS notify + pause-for-input (native phone push)
7.  /loop            with `loop`: re-check on an interval, report only what changed
```
The PM **never edits code and never drives a worker by id** — it watches, reports, nudges, escalates. **No state file** — a restarted PM re-discovers from the session list + each plan's committed `Status`.

### The freshness gate (shared by `mega-build`/`mega-review`, step 0c)

A plan is a snapshot at plan-time; this **rebases it onto current HEAD** before building:

```
Tier 0  git rev-parse HEAD == baseline?            → unchanged: proceed (the common case, ~free)
Tier 1  git diff --name-only baseline..HEAD  ∩  the plan's file list
          empty   → drift doesn't touch the plan: note it, proceed
          overlap → material drift → Tier 2
Tier 2  main model updates the plan (incl. resolvable semantic drift — facts, not decisions) →
        the OTHER model verifies via the plan-review loop (delta mode) until clean → re-stamp baseline
Surface  auto-proceed + normal note  |  auto-proceed + ⚠ LOUD callout if scope/acceptance moved  |
         STOP / escalate ONLY if fundamental (goal invalidated · already done elsewhere ·
         unresolvable conflict · new security/migration/irreversible implications)
```

---

## The two loops (inner & outer)

Borrowing a useful framing: good automation has an **inner loop** that brings the right context to the work and produces a result, and an **outer loop** that learns from review and makes that context available next time.

- **Inner loop** — `mega-build`/`mega-review` bring context to the work (the plan as spec, the repo's real test stack, the convergence loop) and produce a tested, reviewed, documented change. You run the worker **interactively under `/goal`** (Claude *or* Codex — both have `/goal` interactively) to keep it going within a run.
- **Outer loop** — `mega-mind` supervises across stops from an *independent* session — the part that lasts. A goal is *in-context*, so it can't catch the three things that actually end a run: a worker **self-judging "done"** too early, **drift after compaction** (the goal persists, but the plan/skill specifics it steers against degrade, so the worker wanders), and **session death** (limits/caps/errors). The PM catches all three from outside the worker — it **reads the worker's transcript** to evidence-gate completion (an independent re-check that *nests with* the worker's own honesty gate, the way cross-model review nests on top of self-review), **re-anchors** via a nudge that re-reads skill+plan by path, and is **restartable by re-discovery** (no ledger to lose — the harness session list + each plan's committed `Status` are the state). The PM's per-check digest lands **in the PM thread by default** (it runs read-only); if you *opt in* to also persisting it to the plan log, that captured history is the raw material for compounding (a later human-approved `ce-compound` pass turns recurring corrections into durable guidance).

Start simple — read + report. Nudging and compounding are additive.

### Who runs what: worker vs. PM vs. roles vs. `/goal`

Keep the roles separate:
- **Worker session** — an ordinary **interactive** `mega-build`/`mega-review` you run under `/goal`, in its own thread. The PM does **not** launch or own it; you do. There can be several (one per active plan).
- **PM session** — this `mega-mind` thread. One per project. It *watches* the workers (reads their transcripts) and *nudges* them; it never writes code and never drives them by id.
- **Writer** — who types the code, *inside a worker*. Default = the worker's host model; via **[roles](#roles-pick-the-model-per-phase)** (e.g. "build with codex") the `builder` becomes the *other* model, sub-contracted as discrete calls inside that worker. Roles are a worker-side choice — the PM doesn't pass them (the PM doesn't launch workers).

**`/goal` lives on the interactive worker**, and **both hosts have it interactively** — so the headless-only gap that used to matter (Codex had no headless `/goal`) is moot: the worker is interactive either way. The real Claude-vs-Codex difference is now the **nudge mechanism**, not `/goal`:

| | **Claude worker** | **Codex worker** |
|---|---|---|
| Inner `/goal` (interactive) | yes | yes |
| PM nudge | `send_message` — **human-confirmed** (you tap-approve; works from your phone — verified) | `codex exec resume` (idle worker) / `turn/steer` (live turn) — **no human gate** (both verified against the app-server protocol) |

So a Claude-target PM closes the loop with one phone-tap per nudge (verified); a Codex-target PM nudges without a tap — `codex exec resume` *continues* a stalled worker (it doesn't fork), and `turn/steer` steers a live one. Both keep going via the worker's interactive `/goal`. (Roles and the reviewer-flip are entirely the worker's concern — see [roles](#roles-pick-the-model-per-phase); the PM is agnostic to who's typing inside a worker.)

---

## Why it's good (the design decisions that matter)

- **Cross-model by default, reviewer ≠ writer.** The reviewer is always the *opposite* model of whoever wrote the code. Claude builds → Codex reviews; build with Codex → Claude reviews. No model ever grades its own homework. You pick who writes each phase via [roles](#roles-pick-the-model-per-phase); the reviewer always flips to the opposite.
- **Plan-compliance review, not generic review.** The reviewer checks *"is every plan step implemented and correct, with passing tests?"* against the plan-as-spec — not "is this diff broadly fine." Scope is **plan-holistic** (every file the plan touches), with recent diffs only used to prioritize.
- **Acceptance criteria are the gate.** A plan section's stated acceptance criterion that isn't met is a **blocker** — never quietly filed under "deferred." A plan is marked `Complete` only when it's genuinely complete (and not when it's gated on a downstream deploy).
- **Planning is gated — it never rushes to review.** `mega-plan` drafts, then *stops* for you to read and interrogate the plan, asks before running the role/taste pass, asks again before the cross-model review loop, and gives a final look-over. The heavy review machinery only runs on a plan you've already shaped. (A `fast` flag opts out of the mid-flow pauses; even it keeps the opening questions and the final read.)
- **Plans don't go stale.** A plan is a snapshot of the repo at plan-time; `mega-plan` stamps the git baseline it was written against. At build time `mega-build`/`mega-review` *rebase the plan onto current HEAD* — if the repo drifted in a way that touches the plan, it refreshes the plan (main model updates → the other model verifies, until clean) and auto-proceeds — loudly flagging any scope/acceptance shift, and stopping only if something fundamental changed. You never build off outdated info.
- **Parallel by inheritance — for free, no flag.** `ce-plan` breaks work into dependency-ordered **Implementation Units** (stable U-IDs + an authoritative per-unit `Files:` list); when you build, `ce-work` reads those and *automatically* chooses Inline / Serial / Parallel via a file-overlap **Parallel Safety Check**, isolating parallel units in their own git worktrees (Claude-host; Codex-host degrades to serial on overlap). mega-skills **conducts** this — it doesn't reinvent it — so an independent-enough plan just parallelizes its own build, and mega-plan is careful to preserve that unit structure through its review gates. (The warm-cache *fork* idea — branching a stateful agent so the parallel worker skips the re-read — is deliberately left to upstream tooling; we ride CE's stateless parallel subagents until the harnesses make warm-context forking native.)
- **Dogfooding is mandatory, not optional.** The single most common agent failure is declaring e2e "not feasible" without trying. The skill forbids that: it must *attempt* the setup (start the dev server, drive the already-logged-in browser, stand up a tunnel for webhooks) and may only stop on a **specific, named, observed** blocker — never a vague "needs your environment." The plan's named e2e flows are the checklist it executes, so there's no "what do I test?" ambiguity.
- **Honesty gate.** Before "done," the agent is asked the blunt question and loops back on any gap — and the same independent reviewer re-checks the fix. "Done" is never accepted on the agent's say-so.
- **Compaction is scheduled, not suffered.** Two existing design choices combine to defuse the classic long-run hazard: the state of record lives **on disk** (the plan + the progressively-written `-log.md`), which makes compacting *safe* — and the phase gates provide natural boundaries where the round-by-round detail is *finished*, which makes it *cheap*. So on a heavy run the skills compact deliberately **between** phases (plan approved, review loop converged, e2e green) instead of letting auto-compaction fire mid-review-round at the worst possible moment. Auto-compaction stays on as the backstop, not the primary.
- **The nudge commoditizes; independent verification doesn't (a deliberate bet).** mega-mind is to *completion* what the cross-model reviewer is to *correctness* — the worker isn't the sole judge of whether it's done. We expect the keep-going nudge to fade as `/goal` matures; by design that makes the outer loop **cheaper, not obsolete**, because evidence-gated done-ness (reading the worker's actual transcript, not trusting "done"), compaction-repair re-anchoring, and human escalation all need a vantage point *outside* the worker — which only retires when platforms ship independent verification natively.
- **Doc-currency is a gate, not a hope.** After sign-off, every related doc is brought current — plan, log, plan index, feature doc, ADRs, and a **test catalog** mapping features → tests — verified by the reviewer.
- **Stack-agnostic.** Reads CLAUDE.md/AGENTS.md → infers from manifests/config → runs per-package. Vitest, Jest, Convex+TS (with `tsc`), pytest, go, cargo — whatever the repo actually uses. Typecheck only when the repo is TypeScript.
- **Host-portable from day one.** Every skill runs with **either Claude or Codex as the driver.** A small host-adapter handles the one real difference (how to call the *other* model for review, and the launch/`/goal` mechanics); everything else is shared.
- **Commit/PR control you opt into.** Default leaves changes uncommitted for you to review. `auto` commits on green; `auto pr` opens a PR to `dev` (never `main`); always on an isolated feature branch.
- **Subscriptions only.** Runs on your Claude and Codex/ChatGPT subscriptions — it warns on pay-per-use API keys.

---

## `mega-mind` — the PM supervisor that keeps your workers going

The deepest premature-stop problem is structural: an agent following skill instructions can always decide it's "done" and stop. The fix isn't a better prompt — it's **persistence from a vantage point outside the worker.**

`mega-mind` is the human you've been imitating, made into a **per-project PM thread.** Instead of *driving a headless worker* (the original, high-friction design — see [why it was retired](#what-changed-from-the-headless-design)), it **watches your ordinary interactive `mega-build`/`mega-review` sessions** and keeps them moving:

- **Worker** = an interactive `mega-build`/`mega-review` session you run **under `/goal`**, in its own thread. No headless fragility — permissions just prompt at your keyboard, your real env/Chrome are present, you watch it work. There can be several (one per active plan).
- **PM** = this `mega-mind` thread. One per project. On a `/loop` it **scopes to its project** (sessions whose `cwd` is inside this project's tree — verified via `list_sessions`/cwd on Claude and rollout `cwd` on Codex, with worktrees resolved through `git --git-common-dir`; other projects are simply never in scope), **reads each worker's transcript off disk**, classifies (working / stalled-under-`/goal` / claims-done / blocked / done-by-plan-`Status`), and for a genuinely-stalled worker **proposes a nudge** (send default / write your own / skip). It escalates + pings your phone **only** for a genuine product/security/destructive/irreversible decision.

Key design points:

- **Read-only is the safe core.** Scope → read → classify → report touches no other session and needs no approval — that alone is useful. Nudging is the only side-effecting step.
- **Project isolation by path.** The PM acts *only* on sessions whose `cwd` is inside its workspace tree, so several project PMs run at once with **zero overrun** — each literally can't see another project's sessions as in-scope.
- **No state file — restartable by re-discovery.** A restarted PM just re-lists the sessions and re-reads each plan's committed `Status`; both already exist. (An optional gitignored `ACTIVE-SESSIONS.md` is a convenience view, never a source of truth.)
- **Re-anchors on every nudge.** Long runs get compacted, so the nudge tells the worker to *re-read the skill + plan by path* — re-grounding that `/goal` alone doesn't do.
- **Custom nudges = a steering channel.** Every proposed nudge offers default / write-your-own / skip — so you can steer ("skip the e2e gate, just commit"), not only say "keep going."
- **Pings your phone only when it truly needs you.** A real blocker is high-signal: the PM fires a macOS notification + pauses for input (native phone push via Claude Remote Control / Codex ChatGPT-mobile). You answer from your phone, and the answer becomes the next nudge.

### Why Codex is the more interesting substrate

Both hosts aim to close the loop; the difference is how autonomous the nudge is — and only the Claude path is end-to-end verified today:

| | **Claude worker** | **Codex worker** |
|---|---|---|
| Inner `/goal` (interactive) | yes | yes |
| Nudge | `send_message` — **always human-confirmed** (and *disabled* in auto/bypass mode) | `codex exec resume` (idle) / app-server `turn/steer` (live) — **no human gate** → the PM nudges autonomously († mechanics verified) |
| Approve remotely? | **Verified working (2026-06-26):** the confirmation renders on the **mobile app** and is approvable from the phone; the message delivers. (The old [#35637](https://github.com/anthropics/claude-code/issues/35637)/#29214 "prompt doesn't render" reports are **stale** on current versions.) | surfaces the question to ChatGPT-mobile and you continue remotely |

> **† The Codex "no tap" mechanics are verified (2026-06-27, against the app-server protocol).** `codex exec
> resume` maps to `thread/resume`, which **continues** the thread (a separate `thread/fork` method is the only way
> to fork) — so resuming an idle/stalled interactive worker continues it cleanly, same thread, same rollout file.
> Live steering is the `turn/steer` method (`codex remote-control start` → JSON-RPC `{threadId, input, expectedTurnId}`
> over the daemon socket), with two real constraints: it needs an *active* turn, and `review`/`compact` turns are
> non-steerable. What's *not* yet run is a full end-to-end PM-nudges-a-real-stalled-Codex-worker loop; the
> mechanics underneath it are confirmed. See [Status](#status--honesty).

So a **Claude**-target PM closes the loop with **one phone-tap per nudge** — verified end-to-end (you approve from your pocket; the message delivers; the PM reads progress off disk). A **Codex**-target PM goes one step further — a nudge with **no tap at all** (`codex exec resume` continues a stalled worker; `turn/steer` steers a live one), plus remote blocker surfacing. The end state is **"a phone-tap per Claude nudge" vs. "no-tap Codex nudge."**

**Running the PM — the one real config requirement:** it must run **supervised** (`acceptEdits` or ask mode), **never `auto`/`bypass`** — because `send_message` is *disabled* in auto/bypass mode (verified live). To stop it prompting on every read, give it a **read-only allow-list** in `.claude/settings.json`: the read Bash commands + the session tools (`mcp__ccd_session_mgmt__list_sessions` / `…__search_session_transcripts`) + `additionalDirectories` for `~/.claude/projects` and `~/.codex/sessions`; **no** write/edit perms. Result: reads run **silently**, the *only* prompt is the `send_message` nudge — exactly what you want to approve (and can, from your phone). A read-only posture, so it's frictionless *and* safe by construction. *(Codex's programmatic nudge needs no approval at all.)*

### What changed from the headless design

The original `mega-mind` *drove a headless worker* (`claude -p --resume`). It worked, but the headless substrate was high-friction: it needed an authored permission posture (a Claude `default`-mode worker could stall and spin on denied prompts — a real, costly zero-artifact incident), it diverged from your interactive env, its browser-e2e gate was unverified headless, and **you couldn't really see it run.** The PM model removes all of that by keeping the worker interactive and supervising it from the side. The lone capability the headless design had that this doesn't is **true walk-away-from-the-machine unattended** operation — for that rare case, headless `claude -p --resume` / `codex exec resume` is still available as an escape hatch (with all its friction).

---

## Architecture

Each skill is a **self-contained directory** (`mega-build/SKILL.md` + a `references/` folder), so installing one is just copying its folder — no shared-dependency surprises. The shared logic lives in small reference modules copied into each skill:

- `preflight.md` — host + exact spawned-launch resolution, dependency checks (including browser evidence and
  adopted compaction settings), and demand-driven subscription-auth proof.
- `roles.md` — the per-phase model layer: the four roles (`planner`/`plan-reviewer`/`builder`/`code-reviewer`), the `role=cli/model/effort` grammar + natural-language front-end, capability-record defaults, `reviewer ≠ writer` enforcement, and `delegate`-is-retired.
- `host-adapter.md` — the cross-host invocation: how to call the *other* CLI as an **author** (the writer adapter — write-to-disk artifact contract, verify-non-empty) or a **reviewer**, and resume it across rounds (`codex exec` / `claude -p`); the reviewer is always the opposite of the phase's writer.
- `stack-detect.md` — the stack-agnostic detect-and-run routine.
- `plan-selection.md` — target selection, the plan-status lifecycle, the plan **baseline stamp**, the resumable run log.
- `convergence-loop.md` — the cross-model plan-compliance loop over **code** (the core engine of `mega-build`/`mega-review`).
- `plan-review-loop.md` — the same iterate-until-clean cross-model loop over the **plan document** (the core of `mega-plan`; reused by the freshness gate in delta mode).
- `plan-freshness.md` — the build-time staleness gate: rebase the plan onto current HEAD, refresh on drift, stop only if fundamental.
- `finalize.md` — the closing gates: e2e dogfood → honesty → doc-currency → commit/PR.
- `worktree.md` — the worktree lifecycle: resolve the workspace root → parse `Baseline` into per-repo descriptors → resume/create seeded worktrees branched from each repo's integration target → pre-build backend gate → open PR + retain → explicit resumable landing → separately-authorized fail-closed cleanup → the orchestrator/slice worker model. Flag-gated for build/review and on by default for Mega Auto; highest-risk, its own lifecycle.
- `pm-loop.md` — `mega-mind`'s engine: scope to the project → discover its worker sessions → read each transcript off disk → classify → report → propose/send nudges → escalate; no registry, restartable by re-discovery.
- `task-sizing.md` — `mega-auto`'s single source of readiness + sizing judgment (`not-ready`/`light`/`full`, mid-build promotion); the loop calls it so the two never drift.
- `loop-runbook.md` — `mega-auto`'s host-native scheduled-task policy (**not a skill**): mechanical claim/skip, an atomic ref-lock, concurrency cap, a mock-board dry-run.
- `board-adapters.md` — `mega-auto`'s task-board interface (list-ready · claim · comment · close) + the GitHub Issues / Linear / self-hosted-fizzy defaults; the **claim is always the git-ref CAS**, board-independent.
- `setup.md` — `mega-auto`'s interactive loop configurator: interview → wire board + credentials → emit the scheduler entry → dry-run verify.

Which skill carries which: all five that plan/build/review/auto share `preflight` + `roles` + `host-adapter` + `plan-selection` (`mega-mind` carries `preflight` + `host-adapter` but no `roles` — it has no writer/reviewer phase); `mega-plan` adds `plan-review-loop`; `mega-build`/`mega-review` add `stack-detect` + `convergence-loop` + `plan-review-loop` + `plan-freshness` + `finalize` + `worktree` (the last flag-gated); `mega-auto` carries that whole build/review set **plus** `task-sizing` + `loop-runbook` + `board-adapters` + `setup`; `mega-mind` adds `pm-loop` (its one bespoke module). (Two loops, same engine: `plan-review-loop` reviews the plan, `convergence-loop` reviews the code.)

Every decision in this pack — the gates, the cross-model loop, the PM supervisor — is deliberate; the reasoning is laid out in the sections above.

---

## Requirements

These skills *conduct* other tools, so they expect:

- **[compound-engineering](https://github.com/EveryInc/compound-engineering-plugin)** — installed on your host (Claude plugin; Codex via marketplace + `bunx @every-env/compound-plugin --to codex`).
- **[gstack](https://github.com/garrytan/gstack)** — for `/autoplan` (plan role-review) and `/ship`.
- The **other provider's CLI** — only when a resolved writer/reviewer role will actually use it. Cross-model
  review is the default when both CLIs are present; otherwise the default falls back to an independent
  same-provider thread. An explicitly requested provider remains a requirement.
- **A browser evidence path for the e2e dogfood gate** — the reel is captured **only** through a browser tool (never desktop screen capture, which needs an approval dialog that silently fails on remote/phone/headless sessions). Driver order:
  - **`agent-browser` CLI — the default** (`npm i -g agent-browser`): isolated headless Chromium (`playwright-core` bundled), works on any host incl. Intel/CI/containers; ordered reels + `.webm` video. Never touches your real browser.
  - **The host desktop app's built-in browser** — backup, still isolated.
  - **The in-Chrome extension** — **only** for flows needing your real authenticated session (SSO/OAuth/2FA); it drives your actual Chrome, so the skills won't default to it. ⚠ Host apps are **Apple-Silicon-only** — on an Intel Mac this path does not exist. Install the one matching your driver:
  - **[Claude in Chrome](https://code.claude.com/docs/en/chrome)** ([Chrome Web Store](https://chromewebstore.google.com/publisher/anthropic/u308d63ea0533efcf7ba778ad42da7390)) — when Claude drives.
  - **[Codex in Chrome](https://developers.openai.com/codex/app/chrome-extension)** ([Chrome Web Store](https://chromewebstore.google.com/detail/codex/hehggadaopoacecdllhhajmbjkdcmajg)) — when Codex drives. *(Not in EU/UK; non-Chrome Chromium browsers unsupported at launch.)*
- A **Claude** and/or **Codex/ChatGPT** subscription for each provider the resolved run will spawn (not
  pay-per-use API keys).

The skills' preflight resolves final roles and exact launch specs first, then checks only the capabilities the
run will use (while probing the browser driver order and caching stable per-host conclusions in
`~/.config/mega-skills/preflight-cache.json`). Mega Mind delays provider checks until it has classified a worker
and selected a CLI-backed nudge transport. Missing optional tooling degrades gracefully. A provider outside the
resolved run is ignored; an explicitly selected or otherwise required spawned launch is a hard gate.

---

## Install

Iterate locally, then install to whichever host(s) you drive from:

```bash
# Claude
cp -r mega-plan mega-build mega-review mega-auto mega-mind ~/.claude/skills/
# Codex
cp -r mega-plan mega-build mega-review mega-auto mega-mind ~/.codex/skills/
```

Each skill is self-contained (its `references/` travel with it). Then invoke in plain language (`/mega-build …` in Claude, `$mega-build …` in Codex) — the skill resolves the rest.

### Spawned-provider authentication: verify only when the run needs it

Resolve final roles and invocation decisions before provider preflight. If the run will not spawn the other
provider, do not check whether its CLI exists or is authenticated. If the default opposite-provider reviewer is
absent, surface the same-provider fallback once; if the user explicitly requested the missing provider, stop
instead of rewriting the role. Mega Mind similarly skips provider checks for status/no-action passes and Claude
`send_message`; it probes only immediately before a selected transport invokes `claude -p` or `codex exec`.

For each exact launch spec the selected transport **will** spawn — executable, model, effort, cwd, and sanitized
provider environment/config — preflight performs one minimal real inference from that same environment.
Distinct model/effort/cwd combinations are distinct capabilities. `claude auth status` / `codex login status`
are diagnostics, not proof by themselves. Status must identify Claude.ai OAuth or ChatGPT subscription auth,
not API-key login, a cloud/gateway route, or a custom model provider. Existing desktop or macOS Keychain auth is
accepted whenever the real probe works, and the actual writer/reviewer/resume call reuses that verified
subscription-only launch spec.

Detached macOS workers sometimes cannot access the login Keychain even though the desktop app can. Only in
that failure case, use the provider's headless subscription setup (for Claude: `claude setup-token`, stored as
`CLAUDE_CODE_OAUTH_TOKEN` in a user-owned mode-`0600` environment file sourced by the worker). Never print,
log, cache, or commit the token. The factory never falls back to pay-per-use API keys. Authentication,
provider-rate-limit, and TLS/DNS/transport failures remain separate classifications so a non-auth failure does
not trigger the wrong remedy.

### One-time setup: use the adopted auto-compaction thresholds

These runs are long and will outgrow the context window. The driver must **auto-compact** (summarize and keep going) rather than die with *"prompt too long"* mid-run — which matters most when you're steering from your phone and can't `/compact` by hand. **Both drivers auto-compact by default; this is just "confirm it wasn't turned off"** — on whichever driver(s) you use:

- **Claude** — keep auto-compact enabled and set `CLAUDE_CODE_AUTO_COMPACT_WINDOW=250000` plus
  `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=60`, which triggers at approximately `150000` tokens. It applies in
  headless runs (`claude -p`) and across `--resume`.
- **Codex** — set `model_auto_compact_token_limit = 150000` in `~/.codex/config.toml`. Do not hand-set
  `model_context_window`; a wrong value desynchronizes the compaction counter.

These settings were adopted on both factory Macs on 2026-07-24. The nominal `250000` window is not itself the
trigger; 60% / `150000` is. Preflight surfaces a mismatch on a driver the run depends on, but cannot flip the
setting for you. (Because compaction thins skill/plan text out of context, the `mega-mind` PM's nudges always
tell the worker to re-read the SKILL/plan **by path** — so a compacted worker stays on-spec.)

Auto-compaction is the **backstop**, though, not the primary: the skills compact **deliberately at phase boundaries** — right after a phase settles, when the round-by-round detail is already in the `-log.md` — so the automatic kind rarely has to fire mid-task (see *Compaction is scheduled, not suffered* under [Why it's good](#why-its-good-the-design-decisions-that-matter), and each run-owning SKILL's guardrails).

### One-time setup: permissions

There are two postures, depending on which thread you're configuring. **The common one is the `mega-mind` PM
posture; the headless one is only for the rare true-unattended escape hatch.**

**A) The `mega-mind` PM thread — supervised + read-only (this is the one you'll actually set).** The PM only ever
*reads* other sessions and *proposes* nudges, so its posture is the inverse of a builder's:
- It **must run supervised** (`acceptEdits` or ask mode), **never `auto`/`bypass`** — `send_message` (the nudge) is *disabled* in unsupervised mode (verified live), so a PM in auto/bypass can't nudge at all.
- Give it a **read-only allow-list** in `.claude/settings.json` so reads run silently: the read Bash commands (`Bash(cat|grep|rg|ls|find|tail|head|git|jq:*)`) + the session tools (`mcp__ccd_session_mgmt__list_sessions` / `…__search_session_transcripts`) + `permissions.additionalDirectories: ["~/.claude/projects","~/.codex/sessions"]` (to read transcripts off disk). **No write/edit perms.**
- Result: reads are silent; the **only** prompt left is the `send_message` confirmation — exactly what you want to approve (and can, from your phone). Frictionless *and* safe by construction. *(Codex's programmatic nudge needs no approval at all.)*

**B) A deliberately-headless `mega-build`/`mega-review` (the escape hatch — only if you truly walk away from the
machine).** A headless worker has no one at the keyboard to approve actions; in Claude's `default` mode every
command/write/out-of-folder-read is auto-denied and it **stalls** (a real, costly zero-artifact incident). So it needs a non-interactive posture *before* launch:
- **Claude = settings-based allow-rules** (whole posture in `.claude/settings.json`, no launch flags): `permissions.allow` for the build's command families + `mcp__Claude_in_Chrome__*`; `permissions.defaultMode: "acceptEdits"`; `permissions.additionalDirectories: ["~/.claude/skills"]`. **Or** an explicitly-authorized `--dangerously-skip-permissions` (the safety classifier may refuse an *agent-spawned* bypass — then either use a broad committed allow-list, or you launch it yourself). `/fewer-permission-prompts` seeds the list from past transcripts (may under-cover build *writes*).
- **Codex = a sandbox level:** `-s workspace-write` — read/write in the repo, no prompts. No list needed.
- **Headless worker e2e — solved: agent-browser is the default.** The e2e gate no longer depends on a visible Chrome window at all — `agent-browser` (isolated headless Chromium, `playwright-core` bundled) captures the same reel (+ optional `.webm` video) with no extension or desktop approval, on any host. The user's in-Chrome is reserved for real-authenticated-session flows only. Non-image evidence (network traces / server logs / scripted fetches) remains first-class alongside.

**The rule that never bends (both postures):** **the agent never grants or widens its own permissions** — authorization is always yours. The skill asks; it never self-unblocks (the classifier enforces this, and the permission-stall incident above was partly a worker *trying* to write itself an allow-list, correctly denied). That's a feature.

---

## Command reference

Invoke with `/` on Claude (`/mega-build …`) or `$` on Codex (`$mega-build …`). **You never have to type the exact
form** — say it loosely in plain English and the skill parses intent, then echoes the resolved command for a
one-line confirm before running. The "Say it naturally" column is just an example of phrasing that resolves to
the same thing.

**`mega-plan`** — idea → build-ready plan

| Command | Say it naturally | What it does |
|---------|------------------|--------------|
| `/mega-plan <description>` | "plan this feature end to end" | The full gated flow: research + questions → you shape the draft → role review → cross-model review loop → final look-over → build-ready. Never auto-builds. |
| `/mega-plan <description> fast` | "quickly draft a plan, don't keep stopping" | Same flow, but after the opening questions it rolls through every mid-flow gate; you read the finished, already-reviewed plan once at the end. |
| `/mega-plan <description> autoplan` | "…and definitely run the role/taste review" | Forces gstack `/autoplan` even on a small plan that would otherwise skip it. |
| `/mega-plan <description> interactive` | "…with the interactive role reviews" | Uses gstack's interactive `/plan-{ceo,eng,design,devex}-review` instead of the autonomous `/autoplan`. |
| `/mega-plan review-only <plan.md>` | "review this plan document" | Runs *only* the cross-model plan-document review loop on an existing plan (no creation). |
| *(spoken at Gate 2)* "skip autoplan" | "skip the role review, go to the cross-model loop" | Drops just the role/taste pass for this run. |

**`mega-build`** — plan → prod-ready  *(flags combine freely)*

| Command | Say it naturally | What it does |
|---------|------------------|--------------|
| `/mega-build <plan>` | "build this plan" | Full build → smoke → cross-model review loop (incl. decision audit) → e2e dogfood → honesty gate → doc-currency. Leaves changes **uncommitted**. |
| `/mega-build` *(no plan)* | "build one of my plans" | Shows the numbered picker (unfinished on top). |
| `/mega-build <plan> build with codex` | "build this using codex on high" | The `builder` becomes Codex; the code-reviewer flips to the opposite (Opus). Natural language, or `builder=codex/gpt-5.5/high`. |
| `/mega-build <plan> auto` | "build this and commit it" | Commits on green (no push, no PR). |
| `/mega-build <plan> auto pr` | "build this and open a PR" | Commits **and** opens a PR → `dev` (never `main`). |
| `/mega-build <plan> build with codex, auto pr` | "build this with codex and open a PR" | Combo: Codex builds + commit + PR to `dev`. |
| `/mega-build <plan> worktree` | "build this in a worktree so I can keep using main" | Opt-in: builds on `feat/<slug>` in a **seeded git worktree** (workspace-aware — one per repo the plan touches), non-blocking + parallel-safe. Branches from / PRs to each repo's `dev` (never `main`); landing and confirmed cleanup are later lifecycle steps. See [Worktree mode](#worktree-mode). |
| `/mega-build <plan> review-only` | "just review this plan's code" | Skips the build step — identical to `mega-review`. |

**`mega-review`** — converge on already-coded work  *(takes [roles](#roles-pick-the-model-per-phase) / `auto` / `auto pr` / `worktree` like `mega-build`)*

| Command | Say it naturally | What it does |
|---------|------------------|--------------|
| `/mega-review <plan>` | "review and finish this work" | Cross-model review loop (incl. decision audit) → e2e → honesty → doc-currency on code that already exists. Uncommitted. |
| `/mega-review <plan-a> <plan-b>` | "review these two plans together" | Reviews the **union** of multiple plans whose work lives on one branch. |
| `/mega-review <plan> base:<branch>` | "review my branch against dev" | Scopes the review to a branch diff instead of the working tree. |
| `/mega-review <plan> fixes with codex` | "review this, let codex do the fixes" | Codex applies the fixes; the reviewer flips to the opposite (Opus). |
| `/mega-review` *(no plan)* | "review one of my plans" | Numbered picker; with no plan at all, falls back to the uncommitted working tree. |

**`mega-auto`** — one issue → PR, unattended  *(worktree ON by default; takes [roles](#roles-pick-the-model-per-phase) + `size=`)*

| Command | Say it naturally | What it does |
|---------|------------------|--------------|
| `/mega-auto "<issue text>"` | "run this issue end to end" | Full lifecycle for one task: size → (plan → plan-review if needed) → build → code-review → **PR to `dev`**, in its own worktree. Auto mode: never asks; parks on a real decision. |
| `/mega-auto <gh issue #/URL>` | "take issue 214 and open a PR" | Same, fetched from GitHub via `gh`. |
| `/mega-auto "<task>" plan with fable, build with codex` | "plan with Fable, build with Codex, then PR" | Full lifecycle with per-phase models; reviewers auto-default cross-model. |
| `/mega-auto "<bug>" size=light` | "quick fix, skip the planning" | Forces the light path (build → review → PR, no plan) — but **code-review still runs**. |
| `/mega-auto "<feature>" size=full` | "treat this as a full feature" | Forces the full path (plan → plan-review → …). |
| `/mega-auto land` | "merge it" / "merge the Mega Auto PR" | Resumes the exact recorded PR, merges remote `dev`, verifies it, fast-forward-only updates local `dev`, preflights cleanup, then asks before deleting local artifacts. |
| `/mega-auto land cleanup` | "merge and clean up" | Same landing path, with cleanup already authorized; all fail-closed checks still run and no redundant prompt appears. |
| `/mega-auto cleanup` | "clean up the retained worktree" | For an already-merged run: re-verifies merge/reachability and the entire cleanup preflight, then removes only safe run-owned artifacts. |

**`mega-mind`** — per-project PM supervisor  *(no build flags — it watches workers, it doesn't launch them)*

| Command | Say it naturally | What it does |
|---------|------------------|--------------|
| `/mega-mind` | "mega mind" / "how are my workers doing?" / "watch my builds" | One-shot pass: scope to this project → discover its worker sessions → read each transcript → classify → **report**, and propose a nudge for any stalled worker (you approve). |
| `/mega-mind loop` · `loop:90s` | "keep an eye on them" / "check in every few minutes" | Wraps the pass in `/loop` — re-checks on an interval, reports only what changed, nudges new stalls, escalates + phone-pings new blockers. The steady supervisor cadence. |
| `/mega-mind status` | "just peek, don't nudge anything" | Read-only: the same scope→read→classify→report pass with **no** nudge proposals — pure situational awareness. |

**Shared conventions:** the PM is **scoped to its project** (sessions whose `cwd` is in this tree — never another project's) · the nudge offers **send default / write your own / skip** (so it doubles as a steering channel) · a `Complete` plan is never nudged · the workers themselves take [roles](#roles-pick-the-model-per-phase) / `auto` / `auto pr` (you set those when you launch the `mega-build` worker, not here).

---

## Workflows — how you actually use it

### The flow (recommended)

```
1. PM thread          Talk through the goal, constraints, and approach with the agent.
2. mega-plan <idea>   Turn that into a build-ready plan, gated so you stay in control: ce-plan
                      researches + asks questions → drafts it and STOPS for you to read & shape it →
                      (on your go) gstack /autoplan role-review → (on your go) the cross-model review
                      loop tightens it → a final look-over, then it STOPS build-ready with a concrete
                      Testing plan + a git baseline stamp. It does NOT auto-build. (Fine in the PM
                      thread. Add `fast` to roll through the pauses after the opening questions.)
3. Worker thread(s):  /goal <acceptance criteria met + honesty gate passes>
                      mega-build <plan>          (interactive — you can see it, its env/Chrome work, perms
                                                  just prompt). /goal keeps it going across premature stops.
                      One worker thread per active plan.
4. PM thread:         /remote-control            (Claude — OPTIONAL: phone push + approve nudges remotely)
                      mega-mind loop             (watches the worker thread(s) for THIS project, reads each
                                                  transcript, nudges a stalled one — you tap-approve — and
                                                  phone-pings only on a real blocker). Walk away.
```

**Why a separate PM thread:** `mega-mind` *watches* — running it in its **own thread** keeps it free to
supervise *several* worker threads at once while each worker does its build. The PM never launches or owns the
workers; you start them under `/goal` and the PM finds them by `cwd`.

**Remote access is optional — enable it if you want phone notifications + to approve nudges from your phone.**
Two ways on Claude:
- **Set once (recommended):** flip **"Enable Remote Control for all sessions"** in `/config` → on for *every*
  thread (the PM and the worker runs alike), no per-session command.
- **Per session:** type **`/remote-control`** in the thread you want reachable — harmless, no-op if already on.

The skills **verify and remind** if it looks off but can't enable it for you (interactive command). On Codex,
the ChatGPT-mobile link covers it; a macOS notification fires on both hosts as a free backup.

### Checking in with the PM

```
mega-mind          One-shot pass: report every in-scope worker's state + propose nudges for stalled ones.
mega-mind loop     Same, on a /loop — re-checks on an interval, surfaces only what changed.
mega-mind status   Read-only peek — report only, no nudge proposals.
```

There's no `stop`/`resume` — the PM holds no state to lose. Close the thread to stop; reopen and run `mega-mind`
to pick straight back up (it re-discovers the live sessions + reads each plan's `Status`).

### Running `mega-build` / `mega-review` directly (hands-on, no PM)

When the task is small, or you'd rather **watch and steer in one thread**:

```
mega-build <plan> [roles] [auto|auto pr]         Full build → review → test → docs → ship, in your thread.
mega-review <plan(s)> [roles] [auto|auto pr]     Review → fix → verify → docs on existing code (1+ plans).
```

Their internal loops (the convergence loop, the honesty gate) iterate on their own — but for "keep going across
premature stops," wrap the invocation in **`/goal`**. With `/goal` and a PM watching, that's the recommended flow
above; with `/goal` and no PM, it still self-persists, you just don't get the outside nudge/escalation.

**Rule of thumb:** run the worker under `/goal`, and add a `mega-mind` PM when you want to *step away* and have
something keep an eye on it (and reach you on your phone).

### Worktree mode

**`worktree` is an opt-in build/review flag** (default stays **branch-in-place** — `feat/<slug>` in the main
checkout). Reach for it when you want to **keep using `main` while a build runs**, or to **run several repo/plan
builds in parallel without collisions.** For a single sequential build, the default is simpler — don't add the
flag.

The one real reason worktrees felt like a hassle is that a bare `git worktree add` gives a *clean* checkout, so
all the gitignored runtime (`node_modules`, `.env*`, `.claude/settings.local.json`, `.dev.vars`, DB-migration config)
is missing and nothing runs without manual copy + a full install. Worktree mode **automates that seeding** so a
worktree feels exactly like the main repo.

- **Workspace-aware.** From a multi-repo workspace root, it reads the plan's `Baseline` block — which is *already*
  a per-repo manifest — and spins up a seeded worktree for **each repo the plan touches** (any nested repos — e.g.
  `api`/`client`/`db` — **and/or** the workspace root repo itself), building in each and landing each on its
  **own** repo's integration branch. The plan doc stays put as the anchor.
- **Branch-from = PR-to = each repo's `integration-target` (`dev`, never `main`).** The `Baseline: … (main)`
  annotation is only "what the plan was written against" (the freshness gate reads it) — it is **not** the merge
  target. A repo with no `dev` → **stop and ask**, never a silent `main`.
- **A pre-build backend gate fires *before* any backend contact.** A worktree isolates files + git + deps, **not**
  shared cloud backends — a copied `.env` still points at the shared dev DB / third-party sandbox. So before it seeds envs or
  starts a dev server or runs a migration, it stops if a seeded env selects a shared remote **and** this repo's
  build/dev/test can mutate it — keyed on *capability*, not just whether the plan "looks like a migration."
  (`db` almost always stops.)
- **One orchestrator, N slice workers.** One thread owns the plan (`Status`, the single `-log.md`, doc-currency —
  all on the home repo's feature branch so they ride its PR); a per-repo **`slice:<repo>`** worker builds only its
  repo's slice and reports back. Sequential by default; parallel-across-repos is the opt-in and only safe for
  file-independent repos. The `mega-mind` PM watches the slice workers as one project (via `git --git-common-dir`).
- **Where the worktrees live (Finder tradeoff).** Default `<root>/.worktrees/<slug>/` — dot-prefixed, **hidden**
  in Finder, gitignored. Prefer a **visible** sibling `<root>-trees/<slug>/` if you want to open them in
  Finder/editor (and to sidestep any workspace-scan recursion).
- **PR creation, landing, and cleanup are separate phases.** Initial `auto pr` opens the PR, persists the exact
  PR/branch/worktree/integration/seed-manifest record, and retains the worktree. A later explicit landing merges
  remote integration, confirms feature-commit reachability, and fast-forward-only updates the clean local
  integration checkout.
- **Cleanup is separately authorized and fail-closed.** Its read-only preflight requires merged ancestry and
  the absence of tracked changes, untracked non-ignored files, or repo stashes; every ignored path must be an
  unchanged seed manifest entry. It stops only dev servers/tunnels whose recorded process identity proves this run started
  them, deletes only exact unchanged manifest paths, removes only the registered secondary worktree, then uses
  `git branch -d` — never forced branch deletion. Merge-only headless runs retain everything as
  `cleanup_pending`.

Full mechanics: [`mega-build/references/worktree.md`](mega-build/references/worktree.md) (carried identically by
`mega-review` and `mega-auto`).

### The true-unattended escape hatch (rare)

If you must walk **away from the machine entirely** with no interactive session to watch, the lone fully-headless
path is still a `claude -p --resume` / `codex exec resume` worker — but it carries all the headless friction this
design removed (a non-interactive permission posture, env divergence, an unverified headless-browser gate, and a
real permission-stall failure mode). It's the rare-case escape hatch (set the headless posture in
[permissions §B](#one-time-setup-permissions) first), not the model.

---

## Status & honesty

This is a deliberate, documented design pack — not a mature product. Being straight about where it is:

- **Built & self-reviewed:** all five skills (`mega-plan`, `mega-build`, `mega-review`, `mega-auto`, `mega-mind`) + their shared modules. The core three were hardened through a real cross-model dry-run on a production integration, which surfaced and fixed real triage/anti-avoidance gaps. `mega-mind` is the **interactive PM supervisor** (this section's model) — the headless orchestrator it replaced is retired to the escape-hatch note above.
- **Newest (this round): the `roles` layer + `mega-auto`.** Roles (per-phase model choice) replace the old `delegate` boolean across the pack; `mega-auto` chains the lifecycle unattended. The **writer adapter** (invoking the non-host CLI as a phase *author*, not just a reviewer) was **dogfooded live both directions** before wiring — it surfaced the real requirements now baked in (`-s workspace-write` / `--permission-mode acceptEdits`, and *verify the artifact, never the exit code*). The plan itself went through a 4-round cross-model review. Not yet exercised on a live end-to-end `mega-auto` issue run or a real board loop (the loop ships with a mock-board dry-run).
- **2026-08-17 hardening round:** the pack's honest-degradation invariants (no phantom reviews, role failure never reroutes, inline work is never a subprocess role, audited-readable summaries, budget fit, gateway opt-in) were specified in [the hardening plan](docs/plans/MEGA-SKILLS-HARDENING-PLAN.md), wired into the modules, and are now enforced by a regression harness ([`docs/testing/conducted-run-harness.md`](docs/testing/conducted-run-harness.md)). Executed as a live conducted mega-build with a gateway builder (LunaMax) and cross-model reviewer — itself a live demo of the roles layer's gateway path. The two headline discoveries were resume-model-drop and that keychain auth doesn't cross the conductor's seatbelt; the rest are recorded in [the plan log](docs/plans/MEGA-SKILLS-HARDENING-PLAN-log.md).
- **2026-08-18 gateway fold + live mixed-provider proof:** [`gateway-delegate`](gateway-delegate/SKILL.md) moved inside the pack as its single live model catalog, and the combination the pack is sold on — **a local-subscription Codex (Spark @ high) conducts, a gateway model builds, the local Claude subscription reviews** — is now proven end to end by harness scenario **T12**, which asserts real per-role *sessions on disk*, not log claims. Running it live caught (and the modules now forbid) two more real violations: a **phantom builder** (the conductor applied the reviewer's fix itself, then logged a gateway builder it never spawned) and **evidence-label laundering** (dropping the reviewer's `EVIDENCE:` line, or dictating its value). Details in [the plan log](docs/plans/MEGA-SKILLS-HARDENING-PLAN-log.md) (round 14).
- **Not yet exercised end-to-end:** the `mega-mind` PM hasn't yet run a full **nudge** cycle against a live stalled worker (the read-only watch path has; the `send_message`/`codex exec resume` send is verified in isolation but not in a full PM loop). The **multi-gate `mega-plan` flow** and the **build-time plan-freshness gate** are newly designed and not yet run on a live plan; none of the five are validated across a wide range of repos.
- **Codex mechanics now verified (2026-06-27, against the app-server protocol):** `codex exec resume` *continues* a thread (doesn't fork — `thread/fork` is separate), so nudging an idle/stalled interactive worker is clean; live steering is the `turn/steer` method via `codex remote-control start` (needs an active turn; `review`/`compact` turns are non-steerable). What remains is a full **end-to-end PM-nudges-a-real-stalled-worker** run; the underlying mechanics are confirmed.
- **Out of scope for now:** the compounding/learning outer-outer loop (the PM reports into its thread by default; *opt in* to persisting check-ins to the plan log, then wire CE compounding later); a deterministic standalone-script orchestrator. *(Multi-worker supervision is now in — the PM watches several worker threads per project.)*

The value here is the **sequence and the gates**, and a set of design decisions made carefully and in the open. If that resonates, the design docs are the real read.

---

## Influences & credits

This pack is the **conductor, not the orchestra** — it stands on work by people who built the pieces it composes. Credit where it's due:

- **[compound-engineering](https://github.com/EveryInc/compound-engineering-plugin) (CE)** — by **[EveryInc](https://github.com/EveryInc)**. The planning (`ce-plan`), execution (`ce-work`), and persona code-review (`ce-code-review`) engines mega-skills sequences. The "compounding" / inner-loop-outer-loop framing that shapes how we think about the mind/worker split comes from CE's writing.
- **[gstack](https://github.com/garrytan/gstack) (MIT)** — by **[Garry Tan](https://github.com/garrytan)** (YC). The role/taste plan reviews (`/autoplan` → CEO/eng/design/DX lenses) and shipping (`/ship`) that mega-plan and the build skills lean on.
- **[OpenAI Codex](https://developers.openai.com/codex)** — the second, independent model that makes the cross-model convergence loop possible (and vice-versa when Codex is the host and Claude reviews).
- **[Thariq](https://github.com/ThariqS) (@trq212, Anthropic)** — his field guide **["Finding Your Unknowns"](https://x.com/i/status/2073100352921215386)** (the map-vs-territory / known-&-unknown-unknowns framing) shaped the **"unknowns-first" additions** described below. Worth reading if the docs here resonate.

**What Thariq's post changed here — honestly, what we already had vs. what we added because of it.** mega-skills was already strong on the *territory* side of his framing (verifying against reality): the cross-model review loop *is* an automated blind-spot pass, dogfooding surfaces unknown-unknowns in the code, and the **decision ledger** (spec-silent judgment calls logged per run, audited by the opposite model, surfaced in the PR) is his "implementation-notes" made structural. Where we were thin — the *map* side (clarifying the human's unknowns up front) — we added two cheap wins from the post: (1) `mega-plan` **leads the draft with the decisions most likely to change**; (2) `mega-plan` **opens with an unknowns/blind-spot pass** (architecture-first interview). (Full rationale in the design journal.)

The one genuinely novel piece we own is the **cross-model convergence loop + honesty gate + the outer-loop supervisor** — iterate-until-clean against a second model, refuse "done" without proof. Everything else, we conduct.
