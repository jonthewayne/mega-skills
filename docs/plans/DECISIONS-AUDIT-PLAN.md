---
title: "feat: Decision audit in the review loop + decisions in the PR"
type: feat
status: Complete
created: 2026-07-21
target_repo: mega-skills
supersedes: DECISIONS-AUDIT-AND-LAUNCH-POST-PLAN.md (v1, rejected at plan review)
---

# feat: Decision audit in the review loop + decisions in the PR

**Status:** Complete (built 2026-07-21, mega-skills de8fcd4; live dogfood runs deferred to CODEX-VALIDATION — consistent with the pack's validation posture)
**Target repo:** `mega-skills` (paths are relative to that repo)
**Sibling plan:** `MEGA-SKILLS-CLEANUP-PLAN.md` — maintenance changes split out of v1. **Build order is a hard
dependency:** the sibling lands first (it rewrites `convergence-loop.md`'s plan handoff to a stripped
`{PLAN_VIEW_PATH}` and touches `mega-plan/SKILL.md`/`mega-auto/SKILL.md`); this plan then **re-baselines via the
freshness gate** and its U1 edits build on that text. Building from a pre-cleanup baseline could erase the
sibling's edits while every copy-identity check still passes.

```
Baseline:
  mega-skills:          8c74832 (main)  # re-stamped at build start (sibling cleanup landed); built → de8fcd4
  (research repo, retired 2026-07-22): 3aa093f (main)
  planned: 2026-07-21
```

> **This is v2.** v1 proposed a new closing gate (`Gate 1b`) and bundled five changes. A six-voice plan review
> (three Claude, three Codex) rejected it: the gate would have **shipped inert** — the conductors invoke
> `finalize.md` by *range* (`Run Gate 1`, `Run Gates 2–5` — now `2–4` since the quiz removal), so a gate inserted between them is never called, and
> v1's own verification would have certified it as working. All six reviewers independently recommended the same
> fix: make the audit a **prompt inside the existing review loop**, not a gate. See the review appendix.

---

## Decisions most likely to change

1. **The audit is a phase of the existing convergence loop, not a gate** (KTD-1). No new budget, no new gate number.
2. **A delegated builder reports its decisions as part of its write-to-disk deliverable** (KTD-3) — the only way this works when the builder is a spawned CLI.
3. **`mega-review` runs the reviewer half only** (KTD-4) — it did not make the decisions in pre-existing code.
4. **The plain-language section's *shape* scales with audience; it is still written for every plan** (KTD-6).
5. **No new files.** The extracted launch file from v1 is dropped entirely (KTD-7).

---

## Summary

Two changes, one mechanism.

**The decision audit.** At the close of the existing cross-model review loop, the builder reports the judgment calls it made where the plan was silent, and the reviewer is asked the inverse — *which material decisions were made and not reported*. Findings are ordinary loop findings under the loop's existing budget. Surviving decisions land in the execution log and the PR body, so an unattended overnight PR can be triaged by reading a short list of choices before reading the diff.

**A plain-language section in every plan.** A short "What this changes" section written the way you would explain the change to whoever it affects. For user-facing work that is a handful of capability lines; for an internal refactor it is a sentence or two. Written at plan time, refreshed at doc-currency, never extracted to a separate file and never posted anywhere.

---

## Problem frame

**The pack has no structured way to review what the builder decided.**

Verified against the pack: there is no decision list, prompt, schema, gate, or artifact anywhere.
`mega-build/SKILL.md:154` says "document implementation deviations" with no mechanism, destination, or format.
`mega-auto/SKILL.md:95` records assumptions, but at *plan* time and in auto mode only. (v1 claimed "no mechanism
anywhere"; the accurate claim is **no structured mechanism** — a bare unenforced guardrail does exist.)

The three existing checks each miss decision quality for a different structural reason:

| Check | Asks | Why it misses |
|---|---|---|
| Convergence loop | "does the diff match the plan?" | A diff does not announce choices. A one-line change looks like a correct one-line change. |
| Adversarial pass | "what was missed?" | Closest existing thing — but framed around attack vectors and defects, not around choices the spec left open. |
| Honesty gate | "is anything left undone?" | **Completeness, not judgment.** A confidently-wrong choice is *complete*. |

**The failure mode:** an agent fixes a performance problem by doubling a buffer. Tests pass. It declares success.
The underlying issue is dormant. That passes all three today.

**Second problem:** nothing in the pack states, in ordinary language, what a change lets someone do. Writing that
before building surfaces edge cases — you cannot claim "shows every valid next step" without deciding what happens
when there is no valid next step.

---

## Requirements

| ID | Requirement |
|---|---|
| R1 | At the close of the review loop, material decisions where the plan was silent are surfaced. |
| R2 | The reviewer is asked the **inverse** question — which material decisions were made and *not* reported. |
| R3 | Audit findings are ordinary loop findings under the loop's **existing** budget. **No new budget.** |
| R4 | The audit works when the builder is a **spawned CLI**, not just the host thread. |
| R5 | The decision record is written to the run's **decision ledger** when produced, not held in context. The ledger is resolved by the conductor at run start: plan run → the current run's section of `-log.md`; planless or slice run → a named scratch file the conductor provides. |
| R6 | Surviving decisions appear in the PR body, scannable, capped; overflow links to the log **when one exists** (planless: full list inline). |
| R7 | A run whose reviewer is the same model as the builder (solo) marks its audit output as not independently checked. |
| R8 | An audit finding that is a genuine product/security/irreversible decision **parks** in unattended mode rather than being filed WON'T FIX. |
| R9 | Every plan carries a short plain-language "What this changes" section, its length scaled to audience. |
| R10 | No new file is created per plan. The section stays in the plan and is refreshed at doc-currency. |
| R11 | Every caller of the changed modules is verified to actually invoke the new behavior. |
| R12 | Edited modules stay byte-identical across all copies, verified by a **portable** command. |
| R13 | No new project-specific proper nouns (diff-scoped — the pack legitimately names tools and models). |
| R14 | The e2e `_private/` guard, the dev-log fragment/rollup split, and the `pm-loop.md` hang detector do not regress. |

---

## Key technical decisions

### KTD-1 — The audit is the final phase of the convergence loop, not a gate

v1 put it after e2e as `Gate 1b`. Three independent failures, all avoided by moving it into the loop:

- **It would never run.** `mega-build/SKILL.md:133` runs "Gate 1"; `:141` runs "Gates 2–4" (was 2–5 pre-quiz-removal). `mega-review/SKILL.md:72,79` mirrors it. A gate between them is called by nobody.
- **It would stale the e2e evidence.** An audit fix changes code *after* e2e passed; v1's diagram routed back to the audit, not through e2e. The committed screenshot reel would describe a pre-audit build.
- **It needed a third budget** on top of budgets that already multiply (see the budget note below).

Placing it at the end of the loop — **before** the adversarial pass and **before** e2e — means audit fixes are settled by machinery that already exists, and e2e still runs last on final code. Sequence:

`build → review loop (…final round: decision audit) → adversarial → e2e → honesty → docs → PR`

### KTD-2 — No new budget; correct the record on how many already exist

Audit findings are findings. They re-enter the loop the loop already runs, under its existing ≤3/5.

For the record, because v1 got this wrong and it is worth writing down once: the pack has **five** independent
caps, not two — convergence ≤3/5 (`convergence-loop.md:102`), honesty ≤3/5 (`finalize.md:114`), **doc-verify ≤3**
(`finalize.md:165`), plan-review ≤3/5 (`plan-review-loop.md`), and the freshness gate's delta review. Honesty
re-asks re-enter a *fresh* loop, so caps **multiply**: the documented worst case already permits ~40 structured
reviewer passes. Adding a sixth cap that also wraps the loop was the wrong direction. **This plan adds none.**

### KTD-3 — A delegated builder reports decisions as part of its deliverable

The writer adapter (`host-adapter.md:46-68`) is a **one-shot, write-to-disk contract** — a spawned `codex exec` /
`claude -p` builder has no resume protocol, so there is no session left to ask afterward. Since the roles layer
exists precisely so the builder *can* be the other CLI, "ask the builder at the end" is unavailable in the
configuration this feature most needs to serve.

So the decision record becomes **part of the authored artifact**: the author prompt names a second output — the
decision entries appended to **the run's decision ledger** (U1) — alongside the code. This reuses the existing
artifact contract and its verify-the-artifact-never-the-exit-code rule rather than inventing a resume mechanism.

### KTD-4 — Review-only runs get the reviewer half only

Scoped by **mode, not skill**: in any review-only run — `mega-review` *or* `mega-build review-only` (the two are
explicitly equivalent, `mega-build/SKILL.md:16`) — the fixer only applies review fixes; it did not make the
decisions embedded in pre-existing code and cannot truthfully report them. So in review-only mode the self-report
step is skipped for the pre-existing code and the reviewer **reconstructs** material decisions from the plan,
diff, and code. One carve-out: fixes applied *during* the review are authored by the fixer, so spec-silent
choices made in those fixes **are** self-reported. This prevents a review-only run from fabricating a decision
list about code it never wrote while still auditing the decisions it does make.

### KTD-5 — The reviewer's inverse question is the load-bearing half

A model rating its own confidence structurally under-reports — it does not know what it does not know, which is
why the buffer-doubling agent declares success. Two consequences the design must honor:

- The self-report is an **input that narrows the reviewer's search**, never evidence on its own.
- The reviewer's reconstruction is framed around **observable facts**, not introspection: deviations from the
  plan, spec-silent behavior, and new constants, limits, defaults, schemas, permissions, dependencies, or
  conventions. Those are checkable against the diff; "how sure were you" is not.

Correspondingly the PR entry keeps the **falsifier** ("wrong if …") and drops free-form rationale — rationale is
the field a model can always fill fluently, so it carries the least information.

### KTD-6 — The plain-language section scales with audience instead of being all-or-nothing

The review argued for making it conditional, on the evidence that v1's own dogfooded sample produced tautological
filler for internal items ("A Spawned Executor Stays an Executor") and that seven identically-shaped Title Case
entries read as generated.

Both are fair, but the original motivation stands: writing plainly helps whoever maintains the thing, not only an
end user. So the **section is always present and its shape scales** — capability lines for user-visible work, one
or two sentences for an internal refactor. Concretely, the module forbids the failure modes the review identified:
no fixed template, no uniform entry count, sentence case to match the pack's voice, and no manufactured benefit
for work that has none.

### KTD-7 — No extracted file

v1 extracted the section to `docs/plans/<slug>-launch.md`. Dropped, for four reasons the review surfaced:

- **It would have been picked up as a plan.** `plan-selection.md:8-20` treats a file with no `Status:` as
  unfinished; v1 never added the exclusion.
- **Its e2e links would rot.** `finalize.md:69-72` clean-replaces the public frame folder every run and names
  frames by ordinal (`s01-`, `s02-`), so committed links go dead or silently point at a different screenshot.
- **It contradicted Gate 4**, which leaves default runs uncommitted.
- **It had no reader.** "Committed but never posted" is archive generation.

The plan section captures the entire authoring benefit. Nothing else was earning its cost.

### KTD-8 — Name the phase, don't number it

`mega-build/SKILL.md:116` already uses **`1b`** for the quick smoke dogfood, so v1's `Gate 1b` would have put two
different `1b` stages in one run. The pack's prose already refers to every gate by name ("the honesty gate",
"doc-currency"). This phase is called **the decision audit** and is never numbered.

---

## What this changes

*(This plan's own plain-language section — dogfooding R9. Internal-facing work, so it is short.)*

**You can review an overnight PR by reading its decisions first.** The PR body gains a short list: what the build
chose where the plan didn't say, and what would prove each choice wrong. It's a reading order for the diff, not a
replacement for it — the list is written by the same agent that wrote the code, which is exactly why the reviewer
is separately asked what the builder failed to mention.

**Plans say in ordinary words what the change does.** A sentence for a refactor, a few lines for a feature. The
point is the writing forces the question: you can't claim a capability without deciding what happens at its edges.

No new committed file appears in your repo, and nothing gets posted anywhere. (An ad-hoc run keeps a private
scratch note at untracked `.mega/decisions.md` while it works; the finalize gate removes it and asserts it never
lands in a commit.)

---

## High-level technical design

### Where the audit sits

```mermaid
flowchart TD
    B["build (host thread or spawned writer)"] --> L["convergence loop — rounds 1..N<br/>existing ≤3/5 budget"]
    L --> A["<b>final round: DECISION AUDIT</b><br/>1. builder's spec-silent decisions (from -log.md)<br/>2. reviewer reconstructs what went unreported<br/>3. findings triaged MUST / SHOULD / WON'T"]
    A -->|"MUST/SHOULD remain"| L
    A -->|clean| ADV["adversarial pass"]
    ADV --> E2E["Gate 1 — e2e on final code"]
    E2E --> H["Gate 2 — honesty"]
    H --> D["Gate 3 — doc-currency"]
    D --> PR["Gate 4 — PR body incl. Decisions"]
```

Gate numbering is untouched. Nothing is inserted between gates, so no conductor range changes — the loop
already runs before Gate 1 in every caller.

### Where the decision record lives

| Moment | Destination |
|---|---|
| Run start | conductor resolves the **decision ledger** (`plan-selection.md`; `mega-auto`: at §1 sizing): plan run → `-log.md` run section; planless/slice → untracked `.mega/decisions.md` at the worktree root |
| Builder produces entries (host or spawned) | appended to the ledger immediately |
| Reviewer adds unreported decisions | appended to the ledger in the cycle entry |
| Resolved during the loop | marked resolved in place |
| Gate 4 | reads the ledger, writes the PR `## Decisions` section |

Writing on production (not at Gate 4) matters because the honesty gate sits between, can re-enter the loop up to
five times, and compaction can thin context in a long run. This matches the loop's existing
"log after every cycle — never batch" discipline.

### Entry shape

One line per decision in the PR — **what was chosen, and what would make it wrong**:

> `Retried on 503 only, not 500 — wrong if the upstream returns 500 for transient overload. [unresolved]`

The log keeps the fuller form (choice · alternative · falsifier · resolution). One format per audience, mapped
once, so the two never drift — v1 specified four fields in one unit and three different ones in another.

---

## Implementation units

### U1. The decision audit in the convergence loop

**Goal:** add the audit as the loop's final phase, both halves.
**Requirements:** R1, R2, R3, R4, R7, R8
**Dependencies:** **external precondition — the sibling cleanup plan is committed first** (shared
`convergence-loop.md`/SKILL.md edits; see header)
**Files:** `mega-build/references/convergence-loop.md`, `mega-review/references/convergence-loop.md`, `mega-auto/references/convergence-loop.md`, `mega-build/references/host-adapter.md`, `mega-review/references/host-adapter.md`, `mega-auto/references/host-adapter.md`, `mega-plan/references/host-adapter.md`, `mega-mind/references/host-adapter.md`, `mega-build/references/plan-selection.md`, `mega-review/references/plan-selection.md`, `mega-auto/references/plan-selection.md`, `mega-plan/references/plan-selection.md`, `mega-mind/references/plan-selection.md` *(ledger resolution at run start — the module already owns log opening)*, `mega-auto/SKILL.md` *(one line at §1 sizing: resolve the ledger there — `mega-auto` never invokes `plan-selection.md`, so placing the resolver only in the module would leave its no-worktree path without one)*

**Approach:**
In `convergence-loop.md`, add a **decision audit** section after the loop's exit condition and before the
adversarial pass, with two prompts in the existing prompt-block style:

- **Self-report** (per KTD-4, scoped by **mode**: in any review-only run — `mega-review` *or* `mega-build
  review-only` — skipped for pre-existing code, but decisions made in the run's *own fixes* are still
  self-reported): the entries the builder already appended to the **decision ledger**. Framed on observables —
  deviations from the plan, spec-silent behavior, new constants/limits/defaults/schemas/permissions/dependencies/
  conventions — not on confidence.

**The decision ledger (one concept, owned here in U1):** resolved **at run start, in `plan-selection.md`** — the
module that already opens/resumes the `-log.md` in every conductor, so the in-thread builder knows the ledger
*before* any decision is made (R5's progressive-write guarantee), and the ad-hoc fallback at
`plan-selection.md:21` resolves the planless case in the same breath. Destinations:

- **Plan run** → the current run's section of `-log.md`.
- **Planless run or worktree slice** → `.mega/decisions.md` at the **repo/worktree root** — an untracked working-tree
  path. *Not* the git admin dir: a spawned Codex builder runs `-s workspace-write`, which makes `.git`
  **read-only** (the sibling plan's `.git` stripped view is fine — that one is written by the unsandboxed host
  and only *read* by reviewers; this ledger must be **written by the sandboxed builder**, so it needs a working-tree
  home). Left untracked (not gitignored); collision-free per worktree; rediscoverable on resume by path.
- **Run scoping:** the scratch ledger opens with a `run:` header (date + branch). The conductor **truncates it
  when starting a new run** and keeps it on an explicit resume — so a later ad-hoc run in the same checkout can
  never republish an earlier run's decisions.
- **Lifecycle guards:** Gate 4 reads it, then **removes `.mega/` before committing**, and the pre-commit
  assertion mirrors the `_private/` check (`git diff --cached --name-only | grep '^\.mega/'` must be empty); a
  worktree orchestrator removes it before teardown so the dirty-tree check can't trip.

Producers append plain entries; the **audit phase consolidates and assigns short stable IDs** (`D1, D2, …`) with
later updates (resolved / superseded / withdrawn) made in place. When an orchestrator merges slice ledgers, it
**prefixes IDs with the slice repo** (`api:D1`); a multi-plan review prefixes with the plan slug — merged
ledgers stay collision-free and a cross-plan decision routes to the plan whose prefix it carries. Downstream
consumers (Gate 4, worktree orchestrators) read the ledger — never re-derive the list from context. The
`-log.md` case is **additive**: a new decision-entry block inside the existing run section, no change to any
existing log field.
- **Inverse** (always): "Which material decisions did this change make that are *not* in that list? Reconstruct
  from the plan, the diff, and the code."

State plainly: this is the **existing resumed reviewer**, not a new session; findings are triaged MUST/SHOULD/WON'T
like any other; **no new budget**. Two ordering/budget rules, stated explicitly in the module:

- **Budget composition:** the audit itself is one reviewer resume *after* the loop exits clean and does not
  count against the loop cap; audit-driven **fix rounds re-enter the loop under the existing ≤3/5**. If the loop
  converged exactly at its cap, the existing at-5 behavior applies unchanged (interactive: stop + ask;
  unattended: park) — the audit never grants a sixth pass.
- **Post-audit code changes re-audit the delta.** The adversarial pass runs after the audit; if it (or any later
  phase) changes code, the existing confirm-resume additionally re-asks the audit questions **scoped to the new
  diff only** — cheap, and it closes the hole where a late fix introduces a new unaudited default/limit/choice.

Three mode rules, each closing a hole the review found:
- **Solo** (reviewer is the same model as the builder): the audit still runs, and its output is marked
  `not independently cross-checked` everywhere it surfaces. The final summary already prints `mode:`.
- **Product/security/irreversible decisions:** the loop normally files these non-blocking WON'T FIX
  (`convergence-loop.md:97-99`), but unattended runs must **park** them (`mega-auto/SKILL.md:104-110`). The audit
  section must resolve this conflict explicitly rather than saying "triaged like any other."
- **Arbitration:** a reviewer-raised decision may not be dismissed by the builder on the grounds that "it wasn't a
  decision." WON'T FIX requires a stated reason *and* reviewer confirmation on the next resume — otherwise the
  load-bearing half is optional at the builder's discretion.

In `host-adapter.md`, two edits to the **writer adapter** section (`:46-68`), which has no literal prompt body —
the prompt is a placeholder, so both are new bullets after `:68`. **Both bullets are scoped to the `builder`
role authoring implementation work** — the same adapter authors planners, and a spawned planner must *not* be
required to produce an execution-log decision artifact (plan-time assumptions already have a home,
`mega-auto/SKILL.md:95`) nor be barred from fanning out research:

1. **Decision entries as a second required output** (KTD-3, builder-role only): the author prompt names the
   **ledger path the conductor resolved** (the `-log.md`, or in slice/planless mode the named scratch decisions
   file) as the destination, and the verify step checks for the entries alongside the code artifact — the
   on-disk-deliverable rule is satisfied in every mode, stdout is never the carrier. Spawned builders append
   plain entries; **ID assignment stays with the audit phase** (U1), so the adapter needs no ID language. (A
   review-only fixer reports only the decisions in its own fixes — KTD-4.)
2. **The subordinate-role line.** A spawned writer is never told it is subordinate, so nothing stops it fanning
   out its own nested agents. Require the author prompt to say it does the work order itself and reports back
   rather than delegating. **Scope it to the `builder` role, not "the writer adapter" generally** — the same
   adapter authors the *planner*, and a spawned planner legitimately fans out research and role reviewers.
   **Carve out `ce-work`'s unit parallelization**, which the pack explicitly relies on (`mega-plan/SKILL.md:99`).
   Word it as "do not re-delegate the whole work order," not "do not spawn subagents," so it cannot be read as
   contradicting `mega-build/SKILL.md:11`, which permits subagents for read-only review.

*(This rides here rather than in the sibling cleanup plan purely for file locality — two plans editing five
byte-identical copies of the same file is the pack's known failure mode.)*

**Test scenarios:**
- A build that made a spec-silent choice produces an entry naming the choice and its falsifier.
- A build that made none produces an explicit "none" rather than an omitted section.
- The inverse question surfaces at least one decision absent from the self-report on a build with a silent-spec choice.
- Audit findings appear as an ordinary cycle in `-log.md` with no new counter.
- A **spawned** (non-host) builder produces decision entries; the host verifies them as an artifact.
- Any review-only run (`mega-review` **and** `mega-build review-only`) skips self-report for pre-existing code,
  fabricates nothing — and still self-reports decisions made in its own fixes.
- A solo-mode run marks its audit output as not independently checked.
- A product-decision audit finding parks in unattended mode rather than becoming WON'T FIX.
- A reviewer-raised decision cannot be closed WON'T FIX without reviewer confirmation.

---

### U2. Decisions reach the log and the PR

**Goal:** durable record, then a scannable PR section.
**Requirements:** R5, R6
**Dependencies:** U1
**Files:** `mega-build/references/finalize.md`, `mega-review/references/finalize.md`, `mega-auto/references/finalize.md`, `mega-build/references/worktree.md`, `mega-review/references/worktree.md`, `mega-auto/references/worktree.md`

**Approach:**
**Gate 4** (`:168-185`) carries mode/branch-safety/worktree policy but **delegates PR composition with no
content hook** (the delegation line is `:174`). Add: when a PR is opened, the body carries a `## Decisions`
section built **from the current run's decision entries in `-log.md`**, one line per surviving decision (choice +
falsifier + status). Cap at ~5; on overflow link to the log rather than truncating silently. It remains a body
section handed to the existing PR skill — PR composition is not reimplemented, and the pack does not control
that skill's internals, so the wording must be a request, not an assumption about its API.

**Entry identity comes from the ledger (defined in U1; U2 only reads it):** Gate 4 reads the **final state of
the current run's ledger entries** — never a whole-history scan, so honesty-loop re-entries and prior runs can't
produce duplicates. A multi-plan `mega-review` groups the PR section per plan, each from its own ledger.

**Planless runs** (`mega-auto` light path; ad-hoc working-tree `mega-build`/`mega-review`): the conductor
resolves the ledger to a **named scratch decisions file** (R5) — the durable record exists in every mode, and a
spawned builder's writer-adapter deliverable has a real on-disk destination even though there is no `-log.md`.
At the end: PR opened → the list goes in the PR body (planless runs are small; if it ever exceeds the cap,
include the full list — there is no log to link as overflow). No PR (default uncommitted ad-hoc) → the list is
printed in the **final summary to the conversation**, which is where every other result of an ad-hoc run already
lands.

**Worktree mode transport** (the orchestrator/slice split): two hops, both defined. *Inner:* a spawned builder
inside a slice writes to the **slice's own scratch ledger** (the slice conductor resolves it — slices never
touch the shared `-log.md`, and stdout is not a deliverable). *Outer:* the slice worker consolidates its ledger
into its **existing return contract** ("a summary + its branch state", `worktree.md:426`), and the
**orchestrator** appends those entries to the home repo's `-log.md` ledger and carries them in the home PR. One
sentence in `worktree.md`'s return-contract line + one in its orchestrator duties — the ×3 copies are in Files
above.

**Gate 3 dev-log fragment** (`:155-163`): add a one-line decisions count. **The fan-out rule survives verbatim** —
a finalize writes only its own fragment and never regenerates or commits the shared rollup (R14).

> **Note:** the rollup aggregator is still unimplemented, so this fragment currently has no reader. Adding one
> line is nearly free, but the honest position is recorded in the sibling cleanup plan's open questions.

**Test scenarios:**
- An `auto pr` run produces a PR `## Decisions` section sourced from the run's ledger in `-log.md`.
- No decisions → the section says so.
- Overflow links to the log; nothing is silently dropped (planless: full list inline, no link).
- Decisions survive an honesty-gate loop between production and Gate 4.
- A planless run with no PR prints the decision list in the final summary; with a PR, it lands in the body.
- A spawned builder in a planless run delivers entries to the scratch ledger (on-disk, verified).
- Two parallel worktree runs each write only their own fragment.
- In worktree mode, slice workers return decisions to the orchestrator; the **home repo's** PR carries them.

---

### U3. "What this changes" in every plan

**Goal:** a plain-language section whose shape scales.
**Requirements:** R9, R10
**Dependencies:** none (parallel-safe with U1/U2)
**Files:** `mega-plan/SKILL.md`, `mega-auto/SKILL.md`

**Approach:**
Add a `## What this changes` section requirement near the Testing-plan block (`mega-plan/SKILL.md:80-100`),
following the established additive pattern exactly: name where it goes, say it is **additive, never a
replacement**, name the downstream consumer that must not break (`ce-work` reads U-IDs + per-unit `Files:`), and
cross-reference "Preserve the plan's structure."

Specify the writing, since the failure mode is generated filler:
- **Scale to audience** — capability lines for user-visible work; one or two sentences for an internal refactor.
- **No fixed template, no uniform entry count.** Vary length. Note an edge case only where writing the line
  actually surfaced one.
- **Sentence case**, matching the pack's voice.
- **Never manufacture a user benefit** for work that has none — say what it does for whoever maintains it.
- Refreshed at doc-currency (Gate 3) to describe what shipped. **No extraction, no new file, never posted.**

**Light path** (`mega-auto`, no plan document): the same content goes in the PR body beside `## Decisions`.

**Gate 3 wiring:** the doc-currency pass is the normative hook for the ship-time refresh — add one line to
`finalize.md` Gate 3's plan-sync bullet ("refresh the plan's `What this changes` section to describe what
shipped"). That line lands in the **same `finalize.md` edit batch as U2** so the three copies stay in sync; it's
listed here because it implements this unit's requirement.

**Test scenarios:**
- A new plan contains the section; Implementation Units, U-IDs, and per-unit `Files:` are unchanged.
- An internal-refactor plan produces a short plain section, not manufactured capability headlines.
- A user-facing plan produces capability lines.
- Gate 3 refreshes it to shipped state; **no `*-launch.md` is created**.
- A light-path run puts the content in the PR body and creates no plan file.

---

### U4. Docs

**Goal:** README + validation checklist current.
**Requirements:** R9
**Dependencies:** U1–U3
**Files:** `README.md`, `research: CODEX-VALIDATION.md`

**Approach:** document the audit as a phase of the review loop (not a gate) wherever the flow is described —
`README.md:50`, `:118-127`, `:132`, `:143`, and the command flows at `:428`/`:441` all enumerate the sequence
(v1 caught only one; `:329` is the plan-freshness inventory and needs no edit). Fix the stale claim at `:603`
that the `-log.md` "deviation record" already exists — after U1 it does.
Add validation checks for the audit (both halves, spawned-builder case, solo marking) and the plain-language
section. Note `codex` is now `0.145.0-alpha.18`.

---

### U5. Caller-invocation and sync verification

**Goal:** prove the new behavior is actually reachable and the copies match. **This unit exists because v1's
verification would have passed a feature that never ran.**
**Requirements:** R11, R12, R13, R14
**Dependencies:** U1–U4
**Files:** none modified.

| Check | Expected |
|---|---|
| **Every caller that runs the convergence loop reaches the audit** — trace each invocation in `mega-build`, `mega-review`, `mega-auto` SKILL.md | reachable in all three |
| **Sibling preservation:** `grep -q PLAN_VIEW_PATH` in all 3 `convergence-loop.md` copies (the cleanup plan's stripped-view handoff survived this plan's edits — the regression copy-identity checks can't catch) | present ×3 |
| **Ledger resolution present** in all 5 `plan-selection.md` copies | present ×5 |
| No new gate number introduced; `Gate 1`–`Gate 4` unchanged (Gate 5 was removed 2026-07-21, pre-build) | no diff |
| `shasum -a 256 */references/convergence-loop.md \| awk '{print $1}' \| sort -u \| wc -l` | `1` (3 copies) |
| same for `finalize.md` (3), `host-adapter.md` (5), **`plan-selection.md` (5), `worktree.md` (3)** — every module this plan edits | `1` each |
| copy count per module (paired with each identity check, not separate) | matches |
| **diff-scoped** new-proper-noun check (deny-list of project-specific terms — the pack legitimately names tools and models) | no hits |
| `_private` fail-closed rule in all 3 `finalize.md` | unchanged |
| "does NOT regenerate" rollup rule in all 3 | unchanged |
| `pm-loop.md` hang detector | unchanged |

Portable checksums only — `md5 -q` is macOS-only and this pack is meant to be shared.

---

## Testing plan

**There is no test runner.** Markdown only, no build, no CI. Verification is four mechanisms, in order of value:

**1. Caller-invocation tracing (the primary check).** For each of `mega-build`, `mega-review`, `mega-auto`: follow
the SKILL.md text to confirm the audit is actually reached. This is the check v1 lacked, and its absence is the
single most expensive lesson in the review.

**2. Byte-identical sync checks.** U5's table. They prove sameness, not correctness — they cannot catch an
unreachable feature, which is why they are second here, not first.

**3. Structural read-through.** New sections additive; U-IDs and per-unit `Files:` untouched; gate numbering
untouched; reviewer spawn/resume section untouched.

**4. End-to-end dogfood — three runs, not one.** v1 proposed a single run that could not reach its own claimed
coverage:
- a `mega-plan` + small `mega-build` in a scratch repo — the section appears, the audit fires, decisions reach `-log.md` and the PR body;
- one run with a **spawned** (cross-CLI) builder — decision entries arrive as an artifact (KTD-3);
- one `mega-auto` **light-path** run — audit runs, content lands in the PR body, no plan file appears.

**Evidence:** this pack has no UI, so evidence is deterministic non-image proof — the produced markdown and
command output. Runs happen in a throwaway scratch repo, so the `_private/` guard is not exercised here; U3 no
longer touches it (the extracted file is gone), which removes v1's untested interaction with a fail-closed guard.

---

## Scope boundaries

**In scope:** the decision audit, its record in log + PR, the plain-language plan section, docs, verification.

**Not in scope:**
- Folding the plan-review log and cost-tiering guidance → `MEGA-SKILLS-CLEANUP-PLAN.md`. (The executor
  role-check line moved *into* U1 for file locality — it edits the same `host-adapter.md` section.)
- Any new gate, gate number, or budget.
- Any new per-plan file.
- Changing role defaults, or any **existing** execution `-log.md` field/structure — the decision ledger adds one
  new additive block type inside the run section (U1); nothing already written changes shape.
- Reimplementing PR composition.

### Deferred to follow-up work
- **Measure whether the audit earns its cost.** After ~10–20 real builds, record: findings unique to the audit, findings the adversarial pass already caught, filler rate, added reviewer rounds. **If no audit finding is ever escalated to MUST FIX across those runs, the audit is theater and should be deleted.** Recording the kill criterion now is the point.
- **Reduce the five caps to one post-build correction budget.** The review's strongest structural suggestion, deliberately out of scope here because it changes existing behavior.
- **De-duplicate the reference modules** (a shared source generating the copies). This is the pack's highest-leverage structural fix and taxes every change.
- Seed a behavioral-rules file for the target repo at preflight.
- Build the dev-log rollup aggregator, or stop writing fragments.

---

## Risks

| Risk | Severity | Mitigation |
|---|---|---|
| The audit is unreachable from a caller (v1's actual defect) | **High** | U5's caller-invocation trace is the first test, not the last |
| Self-report degrades into fluent filler | **High** | It is an input, never evidence (KTD-5); reviewer reconstructs from observables; a kill criterion is recorded |
| Spawned builders can't report | **High** | KTD-3 folds it into the write-to-disk artifact contract |
| Edit lands in some but not all copies | Medium | U5, portable checksums |
| Decision record lost to compaction | Medium | Written to the run's ledger on production (R5), not held until Gate 4 |
| PR section becomes a substitute for reading the diff | Medium | One line per decision, cap ~5, framed as a reading order; the "instead of 1200 lines" claim is dropped |
| Plain-language section becomes boilerplate | Medium | Shape scales, no template, no uniform count, no manufactured benefits |

---

## Open questions

1. Exact cap for the PR `Decisions` list — settle at build time from a real run's typical length.
2. Whether the audit should also run in `mega-plan` for planner decisions. Out of scope; plan-review already covers plan-level decision completeness.

---

## Sources

- Six-voice plan review of v1 (three Claude subagents, three Codex `gpt-5.6-sol` at xhigh) — see the appendix.
- File:line citations originally verified against `mega-skills` at `2df149e`; **re-verified at `3483797`** by the round-1 plan review (2026-07-21), which corrected the post-quiz-removal drift (SKILL.md:154, README `:428`/`:441`/`:603`). The duplication counts and the four claims v1 made about `plan-selection.md` / `plan-review-loop.md` were independently confirmed correct by both models.
- Decision audit: the "audit the choices, not the code" argument — a capable model converts good decisions into good code but makes bad calls wherever the spec is silent.
- Working-backwards: writing the customer-facing description before building, adapted to scale with audience.

---

## Plan review history

*(Appended, never rewritten.)*

### Cycle 1 — six-voice role/taste review (autoplan), 2026-07-21

Voices: Claude CEO / Eng / DX subagents + Codex `gpt-5.6-sol` CEO / Eng / DX. Design phase skipped (no UI scope).
Verdict on v1: **reject as written** (5 of 6 explicitly; the sixth recommended the same restructure).

| # | Finding | Consensus | Resolution in v2 |
|---|---|---|---|
| 1 | `Gate 1b` orphaned — conductors invoke finalize by range, so it would never run and v1's verification would pass it | Both models | Audit moved into the convergence loop (KTD-1); caller-invocation trace is now test #1 (U5) |
| 2 | Budget table wrong — five caps exist, not three; they multiply to ~40 passes | Both models | No new budget (KTD-2); the real count recorded |
| 3 | Post-e2e placement stales the screenshot reel | Codex ×2 | Audit runs before adversarial + e2e (KTD-1) |
| 4 | `Gate 1b` collides with existing step `1b` (smoke dogfood) | Both models | Phase is named, never numbered (KTD-8) |
| 5 | Delegated builder has no resume protocol — "ask the builder" impossible for a spawned CLI | Codex eng | Decision entries are part of the write-to-disk deliverable (KTD-3) |
| 6 | `*-launch.md` would be selected as a plan (no `Status:`) | Codex eng | Extraction dropped entirely (KTD-7) |
| 7 | Launch-post e2e links rot — folder is clean-replaced, frames named by ordinal | Claude eng | Extraction dropped (KTD-7) |
| 8 | "One fewer file" was false — replaced a file, didn't remove one | Both models | Claim removed; the actual reduction lives in the cleanup plan |
| 9 | Unconditional launch post → manufactured benefits; v1's own sample produced tautological filler | 4 voices | Section retained, shape scales, template banned (KTD-6) |
| 10 | Four-field format too heavy, and U1/U2 specified different fields | Both DX voices | One line (choice + falsifier) in the PR, fuller form in the log; mapped once |
| 11 | `mega-review` cannot self-report decisions it did not make | Codex eng | Reviewer half only (KTD-4) |
| 12 | Decision list had no durable home across the honesty loop + compaction | Claude DX, Codex eng | Written to `-log.md` on production (R5) |
| 13 | Product-decision findings conflict: loop says non-blocking, unattended must park | Codex eng | Resolved explicitly in U1 |
| 14 | Builder could dismiss reviewer findings as "not a decision" | Claude eng | Arbitration rule in U1 |
| 15 | Solo mode degenerates to self-assessment | Claude eng | Output marked not independently checked (R7) |
| 16 | Bundling five uneven changes; shared files force serialization so bundling buys nothing | Both CEOs | Split into this plan + `MEGA-SKILLS-CLEANUP-PLAN.md` |
| 17 | `md5 -q` is macOS-only in a pack meant to be shared | Both models | `shasum -a 256` (U5) |
| 18 | Proper-noun sweep not executable — pack legitimately contains proper nouns | 3 voices | Diff-scoped deny-list (R13) |
| 19 | U1 omitted the SKILL.md files | Both models | Moot under KTD-1; caller trace covers it |
| 20 | No criterion under which the audit is judged theater | Both CEOs | Kill criterion recorded in Deferred |
| 21 | "Read five decisions instead of 1200 lines" trains reviewers to skip the diff | Claude CEO | Framed as a reading order; claim dropped |
| 22 | Pack unvalidated end-to-end; adding gates before running existing ones | Both CEOs | Accepted as real. Scope cut ~⅔; structural fixes (cap reduction, de-duplication) recorded as deferred rather than taken on now |

**Not adopted here:** removing the adversarial pass and collapsing the five caps into one — both are sound and
both change shipped behavior, so they belong in their own plan, not smuggled into this one. *(The Gate 5 quiz the
review also flagged was since removed directly at the user's request — 2026-07-21 — independent of these plans.)*

### Cycle 2 — cross-model plan-document review, round 1 (Codex `gpt-5.6-sol`), 2026-07-21

Reviewer verified at HEAD `3483797`. **Confirmed:** the central caller claim (audit reachable in all three
conductors via whole-module invocation, no wiring), the host-adapter placeholder-prompt claim, and U3's
`ce-work` compatibility. **Verdict: 9 findings (8 MUST)** — all resolved by plan edits this cycle:

| Finding | Resolution |
|---|---|
| Loop-budget composition undefined (converge-at-5 + audit) | Explicit rules in U1: audit resume is not a loop pass; fixes re-enter under the existing cap; at-cap behavior unchanged |
| Adversarial fixes could introduce post-audit decisions | Confirm-resume now re-asks audit questions on the delta |
| `mega-build review-only` ≡ `mega-review` but treated differently | KTD-4 rescoped by mode, not skill; fixer's own fixes still self-reported |
| Writer-adapter decision bullet unscoped (would hit planners) | Both bullets scoped to builder-role implementation work |
| Worktree slice→orchestrator decision transport unimplemented | `worktree.md` ×3 added to U2; return contract + orchestrator append specified |
| Planless runs have no `-log.md` anchor for Gate 4 | Audit→PR-body direct; durable-record step explicitly waived, stated in-module |
| "Surviving decisions" had no identity/dedup rule | Stable IDs, in-place updates, current-run-section scope, per-plan grouping |
| Gate 3 refresh of *What this changes* not wired | One line in finalize.md Gate 3 plan-sync, batched with U2's finalize edits |
| Citation drift post-quiz-removal (SKILL:154, README :428/:441/:603, Gate 4 mischaracterized) | All corrected; Sources re-stamped at `3483797` |

### Cycle 3 — round 2 (same reviewer resumed), 2026-07-21

Five of nine verified clean. **4 MUST remained**, all rooted in the decision record lacking one well-defined
home; resolved with a single new concept — the **decision ledger** (U1): conductor-resolved destination per run
mode (plan → `-log.md` run section; planless/slice → named scratch file), audit phase owns ID assignment,
producers append plain entries. Individually: U1 wording rescoped review-only by mode (not skill) with the
fixes-still-reported carve-out and a matching test; planless runs now have a durable ledger + no-PR fallback
(final summary) instead of a waiver contradicting R5; ID/format ownership moved to U1 and the scope boundary
reworded to "additive block, existing fields unchanged"; the worktree **inner hop** (spawned builder → slice)
defined via the slice's scratch ledger. Header also gained the hard build-order dependency on the sibling
(shared `convergence-loop.md` edits).

### Cycle 4 — round 3 (same reviewer resumed), 2026-07-21

**5 findings (4 MUST), all resolved:** ledger resolution moved to **run start in `plan-selection.md` ×5** (the
module that already opens the log — the in-thread builder now knows the ledger before building; R5 holds);
scratch ledger given an executable home — `$(git rev-parse --git-dir)/mega-decisions.md` (sandbox-writable,
untrackable, teardown-safe, resume-discoverable); merged-ledger IDs prefixed by slice repo / plan slug;
coherence sweep (R6, KTD-3, design table, What-this-changes, compaction risk row) aligned to "ledger"; sibling
build-order made an explicit U1 external precondition with two new U5 assertions (`PLAN_VIEW_PATH` preserved ×3,
ledger resolution present ×5).

### Cycle 5 — round 4 (same reviewer resumed), 2026-07-21

**4 MUST, all resolved:** `mega-auto/SKILL.md` added to U1 (resolve the ledger at §1 sizing — it never invokes
`plan-selection.md`); scratch ledger relocated `.git` → untracked `.mega/decisions.md` at the worktree root
(spawned Codex builders run `workspace-write`, which makes `.git` read-only — the sibling's host-written view
can stay in `.git`; a builder-written ledger cannot), with run-header truncation for run scoping and Gate-4
read→remove→assert-unstaged lifecycle mirroring the `_private/` guard; U5 gains identity checksums for
`plan-selection.md` ×5 and `worktree.md` ×3 (presence checks alone couldn't prove equality).
