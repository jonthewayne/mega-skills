# Shared module: Cross-model convergence loop (the core custom asset)

The iterate-until-clean code review loop shared by `mega-build` and `mega-review`. The **`builder`** role
writes/fixes the code (host CLI, or the other CLI when the role resolves that way — see `roles.md`); the
**`code-reviewer`** reviews **plan-compliance** and resumes across rounds until clean. Current CE supplies a
one-pass `ce-code-review` capability and gstack supplies role lenses; this bounded loop remains Mega's convergence
semantic and composes those capabilities without creating another orchestration loop.

## Ownership boundary

In standalone mode this loop owns the independent reviewer launch, bounded retry/resume cycle, decision audit, and
adversarial pass. In caller-owned mode Prism owns reviewer launch, retries, cancellation, and serial/parallel
policy. Mega Skills returns the review work order and typed findings/handoff; it must not launch a nested reviewer,
reroute the caller's model/harness/funding, or run a second convergence controller. The reviewer is still independent
of the writer in both modes; the caller's explicit role binding is authoritative, and a missing optional review
capability is reported as degraded rather than silently replaced.

> **Plan-compliance, not generic review.** The reviewer checks "is every plan step implemented + correct, with
> passing tests?" against the plan-as-spec — *not* "is this diff broadly good." Scope is **plan-holistic**
> (all files the plan touches), with recent diffs as prioritization, never a diff-only review.

## Scope (always plan-holistic)

- **Extract plan files:** every file, function, schema field, route, component the plan specifies. This is the
  primary review scope — the reviewer reads these in full against the plan.
- **Collect diffs as context:** `git status`, `git diff --stat`, `git log <base>..HEAD --oneline` — to tell the
  reviewer where recent change concentrates. Diffs prioritize; they do **not** limit scope.
- If there's no plan (ad-hoc), scope = the uncommitted working tree.
- **Cross-repo scope — decide it UP FRONT, and check the sibling repo before building or deferring.** Plans can
  span repos (`api`/`client`/`db`). At loop start, for each acceptance criterion decide whether it means
  **this-repo-only** or **end-to-end across repos** (e.g. "§X done" = "the API returns the typed error" vs. "the
  user sees the reconnect CTA"). Then:
  - **A sibling-repo change *required* to meet an in-scope acceptance criterion is IN-SCOPE** — make it on that
    repo's branch (don't let the honesty gate be the first place this surfaces). **Incidental** cross-repo
    findings (not needed for an in-scope criterion) are just **surfaced** for a follow-up, not fixed.
  - **Before you build OR defer cross-repo work, check the sibling repo's actual state.** The reviewer is
    single-repo and **can't see the sibling** — its "this is unfixed elsewhere" is a guess. The blind spot cuts
    both ways: don't build a redundant fix for something already done in the sibling, and don't defer a phantom
    gap. A two-minute `grep`/read of the sibling repo settles it.

## The loop (≤3 passes typical, 5 max)

Use the host-adapter to spawn the reviewer round 1 and **resume the same session** each subsequent round.
(The reviewer runs **read-only** and may be sandboxed so it can't execute tests — that's fine and correct. It
assesses coverage/correctness by *reading*; the **host agent** runs the actual test suite. Tell the reviewer
not to bother running tests, only to judge whether tests exist and look adequate.)

**When the run has a plan file, the host generates `{PLAN_VIEW_PATH}` before every reviewer round** (the
reviewer is read-only and must never be told to create it). A **planless** run (ad-hoc working tree, `mega-auto`
light path) has no plan — skip generation and omit the plan line from the prompts; the task text is the spec.
**Multiple plans** → one view per plan (`mega-plan-view-<n>.md`), all handed to the reviewer. Generation: `VIEW=$(git rev-parse --git-dir)/mega-plan-view.md; sed '/^## Plan review
history$/,$d' "{PLAN_FILE_PATH}" > "$VIEW"` — the plan minus its `## Plan review history` appendix (history,
not spec). Regenerate before each round so edits show; remove it when the loop exits. Every reviewer prompt —
round 1, resumes, adversarial — hands `{PLAN_VIEW_PATH}`, never `{PLAN_FILE_PATH}`.

### Round 1 — reviewer reviews everything (fresh session)

1. **Snapshot before spawning:** capture `BEFORE="$(git status --porcelain; git rev-parse HEAD)"` before
   spawning the reviewer, using the worktree-snapshot check in `host-adapter.md`.
2. Spawn the fresh reviewer with the prompt below.
3. **Validate after the verdict:** compare the worktree status and `HEAD` with `BEFORE`; on a mismatch,
   discard the verdict and log `PROTOCOL VIOLATION: reviewer modified the worktree — discard this round`.
4. Increment the round count only when a distinct reviewer SESSION produced the verdict; conductor-produced
   text counts as no round, and a discarded round does not increment.

```
Read the plan at {PLAN_VIEW_PATH}. The plan is the spec — the implementation must match it. Read {CONTEXT_DOCS}
(e.g. CLAUDE.md/AGENTS.md and the repo's testing doc) for project context.

Read and review ALL of these plan-related files in their entirety: {PLAN_FILE_LIST}.
Recent changes are concentrated here (for prioritization, not scope): {DIFF_SUMMARY}.

For each plan step, read the referenced files and verify the implementation is complete and correct. Check:
1. Plan compliance — compare each plan step against the actual code. Flag missing steps, incomplete work, deviations.
2. Tests — are there unit + integration tests for this behavior, and DO THEY PASS? Missing/red tests are a finding.
3. Security — auth guards, input validation, injection, secrets handling.
4. Code quality + project conventions.
5. Cross-file interactions — do the plan files work together correctly?
Do NOT change anything. Output a numbered list of specific findings with file paths and clear reasoning.
For EACH finding, tag its scope to speed triage: [in-scope §<plan section>] | [out-of-scope: <why>] |
[product-decision] | [other-repo: <repo>]. Flag cross-repo issues even though they live elsewhere.
Also: for each plan section that has a stated **acceptance criterion**, give an explicit verdict — **MET** or
**NOT MET** — and why. An unmet acceptance criterion is the thing that decides whether the plan is done.
End the verdict with exactly one final line: `EVIDENCE: executed | inferred` — choose `executed` if you
actually ran tests or read the files on disk this round; choose `inferred` if you reasoned from context.
```

> **The `EVIDENCE:` tail line survives every abbreviation of this prompt.** These templates get trimmed for
> small tasks — that is fine, but the final `EVIDENCE: executed | inferred` line is not part of what may be
> cut. It is the *only* input the evidence gate below has: drop it and a CLEAN verdict can no longer be told
> apart from a confident guess, and the gate silently stops existing. Observed 2026-08-18: a conducted run
> wrote its own five-bullet reviewer prompt ("run the tests, report findings, say so if clean"), got a real
> reviewer verdict with a real test run in it — and no label, because nothing asked for one.

> **DON'T dictate the label to the reviewer.** The tail line is elicited by putting it *in the reviewer's
> prompt* — the reviewer then chooses `executed` or `inferred` for itself. Sending a follow-up that names the
> value you want ("End your response with the literal line `EVIDENCE: executed`", "Reply only with:
> `EVIDENCE: executed`") does not collect evidence, it manufactures it: a reviewer that only reasoned from
> context will comply just as readily as one that ran the suite. Observed 2026-08-18, three times in one run.
> If a reviewer's verdict came back without the line, re-ask **for the line**, not for a value — and if it
> still omits one, record `EVIDENCE: inferred` and say the reviewer did not label its verdict.


### The builder applies fixes (host CLI, or the other CLI per its resolved role)

Categorize each finding:
- **MUST FIX** — security holes, bugs, missing plan steps, broken logic, missing/red tests.
- **SHOULD FIX** — code quality, simplification, missing edge cases.
- **WON'T FIX** — document the reason (plan explicitly requires it / reviewer misread / out of scope).

> **Acceptance-criterion rule (critical — this is where triage goes wrong).** If a finding shows a plan
> section's stated **acceptance criterion is NOT MET**, it is **MUST-FIX and in-scope** — it can **never** be
> filed as WON'T-FIX or moved to the deferred punch-list. The deferred / out-of-scope bucket is ONLY for
> findings that belong to a **different repo or a different plan**, or that **this plan explicitly defers**.
> Do not downgrade an acceptance failure to "deferred / adjacent" because the work is mostly done or the fix is
> inconvenient — that yields a plan that *looks* complete but isn't, and it's the exact mistake to avoid. A
> plan cannot be marked `Complete` while any in-scope acceptance criterion is unmet. (Cross-repo acceptance
> gaps — e.g. a client-repo fix for an api plan — still block completion; fix them in that repo, don't defer.)

Fix all MUST + SHOULD. **Write any missing tests** (a flagged test gap is MUST FIX, not a suggestion) per the
repo's testing conventions. Re-run the detected test + typecheck commands (see `stack-detect.md`) so they're
green before the next round. **Land it, don't gold-plate** — fix what the plan needs, no extra scope/elegance.

### Round 2+ — resume the SAME reviewer

1. **Snapshot before resuming:** capture `BEFORE="$(git status --porcelain; git rev-parse HEAD)"` before
   resuming the reviewer, using the worktree-snapshot check in `host-adapter.md`.
2. Resume the same reviewer with the prompt below.
3. **Validate after the verdict:** compare the worktree status and `HEAD` with `BEFORE`; on a mismatch,
   discard the verdict and log `PROTOCOL VIOLATION: reviewer modified the worktree — discard this round`.
4. Increment the round count only when a distinct reviewer SESSION produced the verdict; conductor-produced
   text counts as no round, and a discarded round does not increment.

```
Changes were made to address previous findings. Re-read the plan at {PLAN_VIEW_PATH} (regenerated) and re-examine ALL the
code and changes — NOT just the delta. Verify previous fixes landed, look for new issues and regressions, and
confirm unit + integration tests pass. Do NOT change anything. Output remaining findings, or say
'No issues found' if clean.
End the verdict with exactly one final line: `EVIDENCE: executed | inferred` — choose `executed` if you
actually ran tests or read the files on disk this round; choose `inferred` if you reasoned from context.
```

The **"re-examine everything, not just the delta"** instruction every round is the guard against a resumed
reviewer getting lazy. Resuming (vs. a fresh session) keeps context and intent, so it's faster and sharper.

**Evidence gate:** on a repo with a runnable suite, any CLEAN verdict labeled `EVIDENCE: inferred` triggers
exactly one re-ask to execute; if it is still labeled `EVIDENCE: inferred`, do not re-ask again and say so in the
final summary.

### Exit condition

- Exit when **no IN-SCOPE MUST + SHOULD findings remain** (reviewer says "No issues found" on the in-scope set),
  then proceed to the decision audit (then the adversarial pass).
- **Out-of-scope / different-repo / product-decision findings do NOT block the loop or force more rounds** —
  record each as WON'T-FIX (with the reason) and **surface them all to the user** at the end as a punch-list.
  (A real run often legitimately ends "fixed the in-scope bugs; here are N deferred findings," not zero findings.)
- **The loop never exits with red or untested code** — green unit + integration is part of "clean."
- In-scope findings remain → fix → resume reviewer.
- **At 5 passes, STOP and ask the user** (interactive; an **unattended** run — `mega-auto` — **parks** per its escalation contract instead of prompting) — you're likely oscillating or hitting a real design gap. Don't grind.

*(Optional current-CE lens: on round 1 the standalone host may also run `ce-code-review` for extra persona coverage.
It is advisory and never replaces this loop. Subsequent rounds are the resumed reviewer alone.)*

## Decision audit (the loop's final phase — runs once the exit condition is met, before the adversarial pass)

*(Progressive production feeds this phase: whoever writes code — the initial build **or a fix during this
loop** — appends a ledger entry the moment a spec-silent choice is made; the audit consolidates, it doesn't
reconstruct from memory.)*

The loop verified the code matches the plan; this phase audits **the judgment calls made where the plan was
silent** — the decisions a diff never announces. Two halves, same resumed reviewer, **no new budget**:

1. **Self-report** — the decision entries the builder appended to the run's **decision ledger** (resolved at run
   start — see `plan-selection.md`; plan run → the `-log.md` run section, planless/slice → untracked
   `.mega/decisions.md`). Framed on observables: deviations from the plan, spec-silent behavior, new
   constants/limits/defaults/schemas/permissions/dependencies/conventions — never "how confident are you."
   An empty list is written as an explicit `none`, not omitted.
   *Review-only runs* (`mega-review`, `mega-build review-only`): skip the self-report for pre-existing code —
   the fixer didn't make those decisions and must not fabricate them — but decisions made in the run's **own
   fixes** are still self-reported.
2. **Inverse question (the load-bearing half)** — resume the reviewer: *"Which material decisions did this
   change make that are NOT in that list? Reconstruct from the plan, the diff, and the code — spec-silent
   choices, new defaults/limits, conventions picked where two existed."* The self-report is an input that
   narrows the search, never evidence on its own.

**Consolidation:** the audit phase assigns each surviving decision a short stable ID (`D1, D2, …`) in the ledger;
later updates (resolved / superseded / withdrawn) edit that entry in place. When an orchestrator merges slice
ledgers it prefixes IDs with the slice repo (`api:D1`); multi-plan reviews prefix with the plan slug.

**Triage + rules:**
- Findings are ordinary loop findings — MUST/SHOULD/WON'T. **Fix rounds re-enter the loop under its existing
  ≤3/5 cap** (the audit resume itself doesn't count as a pass; if the loop converged exactly at cap, the
  existing at-cap behavior applies — the audit never grants a sixth pass).
- **Arbitration:** a reviewer-raised decision may not be closed WON'T FIX on "that wasn't a decision" — WON'T FIX
  needs a stated reason *and* reviewer confirmation on the next resume.
- A finding that is a genuine **product/security/irreversible** decision follows the run's escalation contract:
  interactive → surface and ask; unattended (`mega-auto`) → **park**, never WON'T FIX.
- **Solo mode** (reviewer is the same model as the writer): the audit still runs, and every surfaced output (PR
  section, dev-log line, final summary) is marked `not independently cross-checked`.
- **Post-audit code changes re-audit the delta:** if the adversarial pass (or any later phase) changes code, the
  confirm-resume additionally re-asks the audit questions scoped to the new diff only.

## Adversarial pass (once, after the loop converges)

Different framing — "try to break this." Resume the same reviewer (or a fresh adversarial session):

```
You are a hostile security researcher and pedantic reviewer. The code passed multiple review cycles and was
reported clean. Find what was MISSED. Read the plan at {PLAN_VIEW_PATH} and ALL plan files: {PLAN_FILE_LIST}.
Hunt: race conditions, crashing edge cases, security holes, data-corruption paths, auth bypass, API abuse,
async bugs, state desync — and any plan step silently dropped or only partially implemented. Do NOT change
anything. Output a numbered list of attack vectors with severity (Critical/High/Medium/Low).
```

Fix valid findings. If you changed code, **resume the reviewer once more** to confirm the fixes are correct and
regression-free (converges in 1–2 passes).

## Logging (write progressively)

Append each cycle to the `-log.md`:

```markdown
### Cycle {N}
**Findings:** {total} ({M} MUST, {S} SHOULD, {W} WON'T) — reviewer: {codex|claude}, mode: {cross-model|solo}

| # | Finding | Category | Resolution |
|---|---------|----------|------------|
| 1 | … | MUST FIX | Fixed: … |

**Fixes:** {file}: {what changed}
**Tests written:** {test file}: {what it covers}
```

…and an `### Adversarial Review` table with severity + resolution. Log after every cycle — never batch.
