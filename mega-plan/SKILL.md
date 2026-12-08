---
name: mega-plan
description: "The whole planning process in one call — research + clarifying questions, a drafted plan you read and shape, then (on your go) a role/taste review and a cross-model plan-document review loop, an optional invariant ADR, and a build-readiness gate. A thin conductor over ce-plan + gstack /autoplan + a custom cross-model plan-review loop, with explicit gates so it never rushes to review before you're ready. Use when the user says 'mega plan', 'plan this end to end', or wants a plan taken from idea to build-ready. 'mega-plan review-only <plan>' runs just the review loop; 'fast' rolls through the gates after the opening questions."
argument-hint: "[feature description, or a plan path to review] [review-only] [fast] [autoplan] [interactive]"
---

# mega-plan — idea → build-ready plan

A thin conductor for the full planning process. It does **not** reimplement planning or review — it sequences
`ce-plan` (create), gstack `/autoplan` (role/taste lenses), and a **cross-model plan-document review loop**
(the custom core, in `references/plan-review-loop.md`), behind **explicit gates** so the heavy review machinery
never runs until you've shaped the plan and said go. Steering at the gates *is* the back-and-forth.

> **Reference modules.** This skill's detailed procedures live in its own `references/` folder
> (`references/preflight.md`, `references/plan-review-loop.md`, etc.) — read each as the steps below call for it.
> The skill is self-contained.

## Orchestration owner

Read `references/orchestration-owner.md` first. Standalone mode keeps this skill's current conductor behavior.
In a validated caller-owned envelope, Prism is the only conductor: return the plan/unit graph, bounded prompts,
findings, role assignment requests, and typed phase result; do not launch a planner, reviewer, or provider.

## Modes & arguments

- `mega-plan <description>` — the full gated flow (below).
- `mega-plan review-only <plan.md>` — **only** the cross-model plan-document review loop
  (`references/plan-review-loop.md`, full mode) on an existing plan. Runs **step 3 alone** — steps 1–2 and all
  four gates are bypassed.
- `fast` flag — after the opening clarifying questions, **roll straight through** draft → autoplan → review loop
  → ADR with **no mid-pauses**, stopping only at the final look-over (Gate 4). You read the already-hardened
  plan once, at the end. (`fast` never skips the opening questions — only the mid-flow gates.)
- `autoplan` flag — force the gstack `/autoplan` role/taste pass. **It runs by default** (see step 3); this flag
  just forces it for a small plan that would otherwise skip it.
- `interactive` flag — use interactive `/plan-{ceo,eng,design,devex}-review` instead of autonomous `/autoplan`.

> **The gates (default flow).** ① open-ended refinement (you read + interrogate the draft) → ② ready for review?
> (autoplan runs unless you skip it) → ③ ready for the final loop? → ④ one last look-over. `fast` collapses
> ①–③ and keeps ④.

## 0. Preflight

Run `references/preflight.md` (detect host, resolve **roles**, derive and prove only the exact spawned launch
specs the run needs, check CE + gstack and auto-compaction). Resolve the `planner` + `plan-reviewer` roles per `references/roles.md`
(model/effort per phase — e.g. "plan with Fable" sets the planner and the plan-reviewer defaults to the opposite
CLI) and the reviewer invocation per `references/host-adapter.md` — for mega-plan the reviewer reviews the **plan
document**, but the call/resume mechanics are identical.

## 1. Create the draft — research + clarifying questions  *(skip in review-only mode)*

> **Honor the resolved `planner` role via the host-adapter invocation decision (`host-adapter.md`).** If the
> planner's CLI **and model+effort** match this session, `ce-plan` + drafting run natively here. If they **differ**
> — including a **same-CLI, different-model/effort** mismatch (you're on `gpt-5.5`, planner is `gpt-5.6`) — run the
> decision: **interactive** → **surface it and ask the user to switch this thread** to the planner's setting
> (native interactive is best — the gates, clarifying questions, and draft-shaping only work in your live thread);
> **unattended** → author via the writer adapter (write-to-disk + verify-non-empty), noting `ce-plan`'s research
> fan-out is host-native so a spawned cross-CLI planner drafts directly rather than through `ce-plan`. Either way,
> the plan-review loop (step 3) uses the cross-model `plan-reviewer`.

Invoke CE's `ce-plan` with the feature description → it fans out grounded research and **asks its own clarifying
questions** (let it; this opening Q&A always happens, including under `fast`). It writes
`docs/plans/<date>-<slug>.md`. Set the plan header `Status: Not started` (see `references/plan-selection.md`).
**No `ce-brainstorm`** — start at `ce-plan`.

> **Open with an explicit unknowns pass — surface *the user's* blind spots, not just the plan's.** `ce-plan`'s
> questions shape the plan; layer on a short move that helps the user find what *they* don't know yet, because
> that's where long-horizon plans go wrong. Two cheap tools, used as fits:
> - **Interview, architecture-first:** ask **one question at a time**, and **prioritize questions whose answer
>   would change the architecture/scope** (not surface details) — stop as soon as the high-leverage unknowns are
>   settled; don't interrogate for its own sake.
> - **Blind-spot pass (for an unfamiliar area):** if the user is working somewhere they don't know well, offer to
>   *teach them their unknown-unknowns* first — "here's the historical context / the potholes / what 'good' looks
>   like here" — so they can steer the plan instead of rubber-stamping it.
>
> *(Rationale + the framing: Thariq's "A Field Guide to Fable — Finding Your Unknowns,"
> https://x.com/i/status/2073100352921215386 — the pre-implementation blind-spot pass + interview patterns.)*

> **Name the two pre-draft checkpoints so they don't read as a repeat.** On a solo invocation `ce-plan` fires
> its own **pre-research scope gate** (Phase 0.7) *before* it spends the research fan-out — the cheap "is this
> the right target before I pay for research?" check. Answer it. It is **distinct from Gate 1 below**: 0.7 is
> *scope-level, pre-research*; Gate 1 is *content-level, post-research* (shaping the written draft). Set the
> roadmap up front so the user sees two purposeful steps, not one asked twice:
> **scope check (0.7) → research → draft → 🚦 Gate 1 (shape the draft).** Don't suppress 0.7 (e.g. via a
> headless ce-plan) — that would research an unconfirmed scope and defeat the cost guard it exists for.

Ensure the plan contains a concrete **"Testing plan" section** covering all three layers (this is the checklist
`mega-build`/`mega-review` execute, so it must be specific):
- **Stack identification** — what this repo uses, found by reading it (e.g. "Vitest + supertest, plain JS/ESM,
  no typecheck" vs. "Convex + TypeScript → test cmd + `npx tsc --noEmit`" vs. pytest/go/cargo). For review + to
  prime the build; the **exact commands are still resolved live at build time** by `stack-detect`.
- **Unit** — the pure logic to cover.
- **Integration** — which routes/behaviors, including the security/error paths (auth required, bad input
  rejected, documented failure modes).
- **E2E / dogfood** — the named end-to-end user flows to drive, each with its acceptance + any setup (dev
  server, a tunnel for webhook/redirect flows, the logged-in browser session). **Declare the evidence per flow up
  front:** a **human-visible** flow produces a **screenshot** in `docs/e2e/<plan-slug>/` — committed **only if
  clearly public**; authenticated / sensitive / uncertain frames stay in the gitignored `_private/` (the build
  captures the reel there — `finalize.md` Gate 1). An **API / headless** flow declares **deterministic non-image
  evidence** instead (network trace / server log / scripted fetch) — non-image proof is first-class here, not a
  fallback. Flag any flow that shows **real user data / secrets** so its shots are held to the gitignored
  `_private/` (the project-agnostic, fail-closed sensitivity guard). Declaring this up front makes
  verification-by-evidence part of the artifact, not an afterthought.

If `ce-plan` didn't produce this section, add it. **Add it without disturbing `ce-plan`'s Implementation Units
(U-IDs + per-unit `Files:`)** — that structure is what `ce-work` reads to parallelize the build; the Testing-plan
section is additive, never a replacement (see `references/plan-review-loop.md` → "Preserve the plan's structure").

Ensure the plan also carries a short **"What this changes" section** — the change in plain language, written
the way you'd explain it to whoever it affects. **Shape scales with audience:** user-visible work → a handful of
capability lines (each a commitment that forces its edge cases: you can't claim "shows every valid next step"
without deciding the empty case); internal work → one or two sentences for whoever maintains it. Sentence case,
no fixed template, no uniform entry count, never a manufactured user benefit. Like the Testing-plan section it
is **additive** — never disturb the Implementation Units (U-IDs + per-unit `Files:`). It is refreshed at
doc-currency (finalize Gate 3) to describe what shipped; no separate file, never posted anywhere.

**Lead with the decisions most likely to change.** Make sure the draft carries a short **"Decisions most likely
to change"** digest **near the top** — the data-model changes, new type/interface contracts, and user-facing/UX
flow choices — with the mechanical/refactoring detail below it. Those are the calls the user is most likely to
tweak, so surfacing them first makes Gate 1 land where it matters instead of on boilerplate. **Additive only —
do not reorder or flatten `ce-plan`'s Implementation Units** (they stay in dependency order for `ce-work`); this
is a top-of-doc decisions digest that *points into* the units, not a replacement. *(Rationale: same Fable field
guide — the "lead your implementation plan with the parts most likely to change" pattern.)*

**Report the clickable path** to the user: "Draft written → `docs/plans/<date>-<slug>.md` — open it and read it
over." (So they can open the `.md` directly in Claude/Codex Desktop.) When you report it, **foreground the
"most likely to change" decisions** so the user reacts to those first.

### 🚦 Gate 1 — open-ended refinement, post-research / content-level (you drive)  *(skipped under `fast`; not reached in review-only)*

**STOP here and hold.** The user reads the draft, interrogates it, raises questions, reshapes scope/approach;
you edit the plan in place on their direction — **as many rounds as they want.** Do **not** advance to any review
step. Periodically offer "anything else, or ready to move on to review?" Only proceed when the user gives an
explicit go.

> Under `fast`: skip Gate 1 — go straight on (the user reads at Gate 4 instead).

### 🚦 Gate 2 — "Ready for review?"  *(skipped under `fast`; not reached in review-only)*

When the user is happy with the draft, ask: **"Ready for the review pass? I'll run the role/taste review
(`/autoplan`), then the cross-model plan-review loop. Say *skip autoplan* to go straight to the cross-model
loop."** Wait for the go. (`autoplan` runs by default; the user can opt to skip just that pass.)

## 2. Role/taste review — gstack `/autoplan`  *(default-on; skip in review-only; user can skip at Gate 2)*

Run gstack `/autoplan` for the CEO/eng/design/DX lenses (with `interactive`, use
`/plan-{ceo,eng,design,devex}-review`). **Report the findings to the user** and apply edits per their call.
This is taste/role coverage — the correctness pass is step 3.

> Skip this step if: `review-only` mode, the user said "skip autoplan" at Gate 2, or it's a small/well-scoped
> plan and `autoplan` wasn't forced. Under `fast`, it runs (unless trivially small) with no pause.

### 🚦 Gate 3 — "Ready for the final review loop?"  *(skipped under `fast`; not reached in review-only)*

After reporting the role/taste findings, ask: **"Ready for the final cross-model review loop?"** Wait for the go.

## 3. Plan-document review loop (custom core)

Run `references/plan-review-loop.md` (**full mode**): the opposite-model reviewer reviews the **plan document**
against the current codebase and prior phases; you edit the plan in place; resume the reviewer until clean; then
the adversarial "try to break this plan" pass. **This reviews the plan, not code — no test run, no doc sync.**
Logs each cycle to the plan's own `## Plan review history` appendix (see `references/plan-review-loop.md`; the old separate `-plan-review-log.md` file is legacy). `review-only` mode *is* just this
step. **Report the review summary** (cycles, biggest finding categories, anything left for the user).

## 4. Capture a cross-cutting invariant — only if one was genuinely decided

If planning surfaced a **durable, cross-cutting, system-wide** invariant (spans many features, outlives this
plan), write/update a `docs/adr/NNNN-*.md`: title · context · decision · **invariants** (→ test targets) ·
consequence of ignoring · file refs. **A handful total, never one per plan.** Routine per-feature decisions
belong in the plan, not an ADR.

## 5. 🚦 Gate 4 (final) — one last look-over → build-ready

Bring it home: **"Here's the final plan — give it one last look. Any last questions before I call it
build-ready?"** Answer the user's last questions and make any final edits. Then:

- **Stamp the baseline** into the plan header (`references/plan-selection.md` → "Plan baseline"): the current
  HEAD SHA + branch of **each repo the plan touches**, plus the plan date. This is what `mega-build`'s freshness
  gate later rebases against.
- Ask the readiness question: "Truly ready to build — scope, acceptance criteria, a concrete Testing plan
  (stack + unit + integration + e2e flows), risks all covered?" Report the final summary (cycles run, finding
  categories, unresolved items, whether it's ready for `mega-build`).
- **If this will be built hands-off** (`mega-mind` / a headless worker), remind the user now to set the
  **worker permission posture** (`preflight.md` §9) before that run — a headless Claude worker stalls without it.
  Surfacing it here (and at preflight) means it's ready by build time, not discovered mid-spin.
- **STOP — do not auto-start building.** Leave all plan edits uncommitted.

> This is the only gate `fast` keeps: under `fast`, steps 1→4 run straight through after the opening questions,
> and the user's first read of the (already role-reviewed + cross-model-hardened) plan happens **here.**

## Guardrails

- The plan is the deliverable here — **edit only the plan/ADR docs**, never code.
- **Never run the review machinery before the user releases Gate 2** (default flow) — the whole point is to not
  rush to review. `fast` is the explicit opt-out, and even it keeps the opening questions + the final look-over.
- Do **not** commit or push. Reviewer calls run foreground with a timeout (see `references/host-adapter.md`).
- Self-contained skill — the plan-review loop lives in its own `references/plan-review-loop.md` (copied to the
  build skills for the freshness gate, kept in sync), not a runtime dependency on another skill.
