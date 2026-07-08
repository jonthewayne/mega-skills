# Shared module: Plan-freshness gate (rebase the plan onto current HEAD)

Runs at the **start** of `mega-build` / `mega-review` (after target selection in `plan-selection.md`, before any
building). A plan is a snapshot of the world at plan-time; by build-time the repo may have moved — another plan
landed, a dependency changed, a referenced file was refactored. **Operating off a stale plan is the failure this
prevents.** The mental model is a *rebase*: replay the plan's assumptions onto current HEAD and resolve the
conflicts before building.

Generalizes learning #4 (`convergence-loop.md`: "check the sibling repo's actual state before building") from
**space** (other repos) to **time** (the same repo, later).

## The baseline (written by `mega-plan`, read here)

`mega-plan` stamps a baseline into the plan when it creates/finalizes it (see `plan-selection.md` → "Plan
baseline"): per-repo HEAD SHAs + branch + plan date. Example:

```
Baseline:
  api:    a1b2c3d (feat/billing-hardening)
  client: 9f8e7d6 (dev)
  planned: 2026-03-14
```

If a plan has **no baseline** (older plan, or hand-written), don't fail: note "no baseline — freshness check
skipped; treating the plan as current" in the log, and proceed. (Optionally stamp one on this first build so
future runs have it.)

## Tier 0 — fast path (almost always; near-zero cost)

For each repo in the baseline: `git rev-parse HEAD`. **Unchanged from the baseline SHA → nothing drifted,
proceed straight to building.** This is the common case and must be cheap.

## Tier 1 — cheap drift check (only if a baseline SHA moved)

For each moved repo:

```bash
git diff --name-only <baseline_sha>..HEAD
```

Intersect that with the plan's **touched-file list** (the same `PLAN_FILE_LIST` the convergence loop extracts).

- **Empty intersection** → the drift doesn't touch anything this plan cares about. Note it in the log
  ("repo moved N commits since plan; no plan-relevant files changed") and **proceed.**
- **Non-empty intersection** → **material drift.** Go to Tier 2.

(Caveat — semantic drift: a shared helper the plan depends on can change without its file being in the list.
The cross-model verify in Tier 2 is the safety net for that; v1 does not build a dependency graph. If Tier 1
looks clean but you have a concrete reason to suspect a depended-on util moved, escalate to Tier 2 anyway.)

## Tier 2 — refresh the plan (main model updates → reviewer verifies → loop till clean)

On material drift, **don't build off stale info — update the plan first**, reusing the shared plan-review loop:

1. **Main model updates the plan in place** to absorb the drift — including **semantic drift it can resolve**
   (renamed symbols, changed helper shapes, a step another plan already did, a moved file). This is **not
   re-litigating** the plan's approved decisions — only bringing its **facts/assumptions** current. **Preserve
   the plan's Implementation Units / U-IDs / per-unit `Files:`** (see `plan-review-loop.md` → "Preserve the
   plan's structure") — `ce-work` parallelizes off that structure, so a refresh must update *within* it.
2. **Reviewer (opposite model) verifies the update** via `plan-review-loop.md` in **delta mode** — scoped to the
   drift diff + the edited sections, checking the update coheres and truly covers the drift.
3. **Loop until the reviewer is clean** (≤3 typical / 5 max — same budget).
4. **Re-stamp the baseline** to current HEAD and proceed to build.

## How loud / whether to stop — three tiers (only the top one blocks)

These three surface levels are **independent of the Tier 0/1/2 detection ladder above** — the tier is about how
many *files* moved; the surface level is about how much *meaning* moved (intent / scope / acceptance). A Tier-2
refresh usually surfaces as "normal," occasionally "loud," rarely "STOP." The note's prominence scales with how
much moved; **auto-proceed in all but the fundamental case** (honoring "don't interrupt me unless it's big"):

- **Auto-absorb, normal note** — intent + scope + acceptance criteria all unchanged; only implementation details
  the plan describes needed refreshing (the common refresh). → one log line + a mention in the final summary.
- **Auto-proceed, LOUD callout** — scope/acceptance shifted but the plan is still coherent and the change is
  bounded (e.g. an acceptance criterion's wording must change for a renamed field; a step is now redundant). →
  same auto-refresh, but the log **and** the final summary get a prominent
  `⚠ plan refreshed with a scope change: <what>` so it can't be missed. Still does **not** block.
- **STOP and surface** (direct run) / **escalate + notify** (under `mega-mind`, a blocker-class event — phone
  ping) — **only** the genuinely fundamental:
  - the plan's **goal or core approach is invalidated** (a dependency it relies on was removed/replaced),
  - **another plan already did this work** (building would duplicate or fight landed work),
  - the drift creates a **conflict the model can't resolve confidently** (real ambiguity about intent),
  - or the drift introduces **security / data-migration / irreversible** implications the approved plan lacked.

Why the middle tier exists: the user approved plan *v1*, so if *what "done" means* shifts, they should see it at
a glance even when we don't stop. It costs nothing — it's only how prominent the note is.

## Logging

Append to the execution `-log.md` whenever Tier 1+ runs:

```markdown
### Plan refresh
**Baseline:** {old per-repo SHAs} → {new per-repo SHAs}
**Drift:** {N commits; plan-relevant files changed: …}  **Tier:** {none | normal | ⚠ scope | STOP}
**Plan updated:** {sections edited and why} — reviewer cycles: {N}, reviewer: {codex|claude}
```

A `none`/`normal`-tier refresh is recorded but auto-proceeds; a `⚠ scope` refresh adds the loud callout to the
final summary; a `STOP` refresh halts (or escalates under `mega-mind`) before building.
