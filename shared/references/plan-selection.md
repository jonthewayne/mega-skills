# Shared module: Target selection, plan status, and the run log

## Target selection

`mega-build` and `mega-review` operate on a target. Resolve it in this order:

1. **Explicit plan path given** (`mega-build docs/plans/<file>.md`) → use it.
2. **No plan path** → list plans in `docs/plans/` whose `Status:` is **not finished**, and ask the user to
   pick one. Treat `Complete` **and the synonyms** `Done` / `Implemented` / `Shipped` as finished (older plans
   may use those); everything else (`Not started`, `In progress`, `Planned`, `Draft`, or no status) is
   unfinished. Print a numbered table, unfinished plans on top, by date:

   ```
   | # | Status      | Plan                                   | Summary                          |
   |---|-------------|----------------------------------------|----------------------------------|
   | 1 | In progress | 2026-03-12-feat-billing-import.md      | Billing import + sync            |
   | 2 | Not started | 2026-03-10-feat-foo.md                 | …                                |
   | 3 | Complete    | 2026-03-01-feat-bar.md                 | …                                |
   ```
   Ask "Which plan? (enter a number)" and wait for the reply. Exclude `*-log.md` (execution logs) and the legacy `*-plan-review-log.md` suffix (older plans; review history now lives in the plan's own appendix).
3. **Genuinely no plan (ad-hoc work)** → fall back to the **uncommitted working tree** as the review/build
   scope (`git status`, `git diff`), and say that's what you're reviewing.

`mega-review` may also take `base:<branch>` to scope the review to a branch diff instead of the working tree.
**Multiple plans:** you may pass more than one plan path (e.g. two related plans whose work lives on the same
branch). Review the **union** of their files plan-holistically against both specs, and handle each plan's
status/log separately.

## Working branch (mega-build / mega-review — settle this BEFORE any code changes)

1. Read the current branch: `git rev-parse --abbrev-ref HEAD`.
2. **On a protected/default branch** (`main` / `master` / `dev`) → **create and checkout** `feat/<plan-slug>`
   and do all work there.
3. **Otherwise you're already on a feature branch** (anything not in that protected set, e.g.
   `feat/billing-hardening`) → **STAY on it. Do NOT create a new branch.** You're likely resuming in-progress work;
   creating a branch would orphan it. This is the common case.

Never make code changes or commits directly on a protected/default branch. *(`mega-plan` edits only plan/ADR
docs and never commits, so it simply uses the current branch — no branch handling needed.)*

## Plan status lifecycle

Every plan carries a status line in its header: **`Status: Not started → In progress → Complete`**.

- `mega-plan` writes `Status: Not started` when it creates a plan.
- `mega-build` sets `In progress` when it starts, and `Complete` at sign-off (in the doc-currency pass).
- `mega-review` reads status and advances it if its work completes the plan.
- Keep the plan index (`docs/plans/README.md`) in sync with the status (it's updated in doc-currency).

If a repo has no `docs/plans/` layout, **create the structure** rather than failing (graceful conventions).

## Plan baseline (for the build-time freshness gate)

`mega-plan` stamps a **baseline** into the plan header when it creates/finalizes it — the repo HEAD(s) the plan
was written against — so a later `mega-build`/`mega-review` can tell whether the world moved under it (see
`plan-freshness.md`). Write it as a `Baseline:` block, per-repo (a plan may span `api`/`client`/`db`):

```
Baseline:
  api:    a1b2c3d (feat/billing-hardening)
  client: 9f8e7d6 (dev)
  planned: 2026-03-14
```

Capture a SHA for **each repo the plan touches** (`git -C <repo> rev-parse HEAD` + `--abbrev-ref HEAD`). Stamp it
at plan-finalize (and **re-stamp** it when the freshness gate refreshes the plan). A plan with no `Baseline:`
block just skips the freshness check — don't fail; optionally stamp one on first build.

## The run log (`-log.md`)

Create a log alongside the plan to capture the full progression — derive the path from the plan:

- Plan: `docs/plans/2026-03-12-feat-billing-import.md`
- Log:  `docs/plans/2026-03-12-feat-billing-import-log.md`

(`mega-plan`'s review history is a `## Plan review history` appendix inside the plan itself; the `-plan-review-log.md` suffix is legacy — recognize it on old plans, never create it.)

**On startup, if a log already exists:** read it fully, use it as context (what's done, what's WON'T FIX and
why, where the last run stopped), **resume — don't repeat**, and append a new run section:

```markdown
---

## Run {N}: {date and time}
**Skill:** {mega-build | mega-review}
**Resuming from:** {phase/cycle where the previous run stopped, or "fresh start"}
```

> **Don't record the session id in the committed log.** Session ids are ephemeral / machine-local / personal —
> the `-log.md` is committed, so a session id doesn't belong in it. A `mega-mind` PM watching this run discovers
> the live session by its `cwd` at runtime (via the harness session list); it never needs a persisted id.

If no log exists, create one with a `# Execution Log: {plan title}` header and a `## Run 1` section.

**Resolve the decision ledger here too** (the destination for spec-silent decision entries; consumed by the
convergence loop's decision audit and Gate 4): a **plan run** uses the current run's section of this `-log.md`;
a **planless run** (ad-hoc working tree) or a **worktree slice** uses untracked **`.mega/decisions.md`** at the
worktree root — working-tree placement is deliberate (a spawned sandboxed builder can write it; `.git/` is
read-only under `workspace-write`). The scratch ledger opens with a `run:` header (date + branch); **truncate it
when starting a new run**, keep it on an explicit resume. It is read then **removed by Gate 4 before commit**
(staged-path assertion mirrors the `_private/` guard); a worktree orchestrator removes it before initial
finalization, not during the later landing/cleanup continuation.

**Write to the log progressively** — after each phase and each review cycle, not at the end. This is also the
checkpoint that makes a rate-limited or interrupted run resumable (see `host-adapter.md` hard-failure handling).
