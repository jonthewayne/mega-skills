# Shared module: Plan-document review loop (cross-model, iterate-until-clean)

The iterate-until-clean cross-model review loop that operates on the **plan document itself** (not code).
Sibling of `convergence-loop.md` — same engine (opposite-model reviewer, resume each round, adversarial pass,
≤3/5 budget), different target: this one reviews/edits the **plan**, the convergence loop reviews/fixes **code**.

> **Reviewer = the resolved `plan-reviewer` role — the OPPOSITE CLI of the `planner`** by default (`roles.md`;
> see `host-adapter.md`); the call/resume
> mechanics (`codex exec` / `claude -p`, resume by `--last`/`--continue` or session id, foreground + timeout,
> false-clean guard) are identical to the code loop. This reviews the plan — **no test run, no code edits, no
> doc sync.** If a finding implies a code change, record it *in the plan* for a later `mega-build`.

> **Preserve the plan's structure when editing it (both modes).** `ce-plan` organizes work into
> dependency-ordered **Implementation Units** (each with a stable **U-ID** + an authoritative per-unit
> **`Files:`** list) — that structure is exactly what `ce-work` reads to **parallelize the build** (its Parallel
> Safety Check maps the per-unit `Files:` for overlap). Fix facts/decisions *within* that structure; **never
> flatten the units or drop per-unit `Files:`/U-IDs.** Any Testing-plan section is **additive**, not a
> replacement. This applies to mega-plan's full-mode editing *and* the freshness gate's delta-mode refresh.

## Two modes (same loop, different scope)

- **Full review** (`mega-plan`) — review the **entire plan** against the current codebase and prior phases.
  This is the canonical use; `mega-plan review-only <plan>` is exactly this loop run by itself.
- **Delta review** (`plan-freshness.md`, at build time) — the plan was already shaped + reviewed once, then the
  repo drifted and the plan was updated to absorb the drift. Here the loop verifies **the update**: does the
  refreshed plan still cohere, does it actually cover the drift, did the edit introduce a gap or contradiction?
  Scope the prompt to the changed files + the edited plan sections (the diff since the baseline), but still let
  the reviewer flag anything the drift broke elsewhere.

## Preparation (before round 1)

- Read `CLAUDE.md`/`AGENTS.md` + the docs index for project context.
- Read the plan fully; read its **parent plan**, dependencies, and any **prior-phase logs**.
- **Spot-check factual claims** (`file:line`, function names, schema fields, "current behavior") against the
  code **as it is now** — drift is the highest-value finding.
- Build the list of plan-referenced files to hand the reviewer.
- For **delta mode**, also collect the drift context: `git diff --name-only <baseline>..HEAD` (plan-relevant
  files) and the plan's own edit diff, so the reviewer sees exactly what changed and why.

## The loop (≤3 cycles typical, 5 max)

Every review round follows these numbered steps:

1. **Snapshot before spawning/resuming:** capture `BEFORE="$(git status --porcelain; git rev-parse HEAD)"`;
   use the worktree-snapshot check in `host-adapter.md`.
2. Spawn or resume the reviewer.
3. **Validate after the verdict:** compare the worktree status and `HEAD` with `BEFORE`; the reviewer edits
   nothing, so on a mismatch discard the verdict and log `PROTOCOL VIOLATION: reviewer modified the worktree — discard this round`.
4. Increment the round count only when a distinct reviewer SESSION produced the verdict; conductor-produced
   text counts as no round, and a discarded round does not increment.

Spawn/resume the reviewer via `host-adapter.md`. **Round-1 prompt (full mode):**

```
Read the plan at {PLAN_VIEW_PATH}. Also read: {PARENT_PLAN}, {PRIOR_PHASE_PLANS+LOGS}, CLAUDE.md/AGENTS.md.
Then read the current state of these plan-referenced files to verify factual claims: {PLAN_REFERENCED_FILES}.
Review the PLAN DOCUMENT ITSELF — not an implementation. Find every problem that would cause trouble during
implementation or make the plan hard to trust. Check:
1. Factual accuracy — every file:line/function/schema/'current behavior' claim matches the code NOW (quote drift).
2. Coherence with parent plan + prior-phase logs (honored or explicitly overridden?).
3. Scope clarity — in/out unambiguous, non-goals explicit.
4. Decision completeness — every architectural decision picks a side with justification; flag open questions.
5. Data-model correctness — schema internally consistent, indexes cover new queries, migrations considered.
6. Invariant coverage — every promised rule has a numbered invariant + a test.
7. Testing plan — the plan has a concrete Testing section covering all three layers: stack identification
   (vitest? convex+TS→tsc? pytest? — matches what the repo actually uses), unit (pure logic), integration
   (routes + security/error paths), and a named e2e/dogfood flow list with acceptance + setup. "We'll test it"
   is a finding — each layer must be specific enough to execute later without guessing.
8. Rollout safety — slices land independently with rollback paths.
9. Risk honesty — real risks, concrete mitigations.
10. Deferral hygiene — deferrals explicit with triggers to revisit.
11. Internal consistency — no section contradicts another; tables match decisions.
12. Writing quality — terse, specific, grounded.
Do NOT edit the plan or propose code changes. Output numbered findings: section, problem, fix direction.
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


**Delta-mode round-1 prompt** (substitute for the above when invoked from `plan-freshness.md`):

```
This plan was written against baseline {BASELINE_SHA} and already reviewed once. Since then these
plan-relevant files changed: {DRIFT_DIFF}. The plan was just edited to absorb that drift; here is its edit
diff: {PLAN_EDIT_DIFF}. Read the updated plan at {PLAN_VIEW_PATH} and the CURRENT state of {DRIFT_FILES}.
Verify the UPDATE: (a) every plan claim still matches the code now, (b) the update actually covers the drift —
no step is now wrong/redundant/conflicting/newly-missing, (c) the edit introduced no gap, contradiction, or
scope creep beyond what the drift required, (d) acceptance criteria and the Testing plan are still coherent.
Do NOT edit the plan or propose code changes. Output numbered findings: section, problem, fix direction. If the
update is sound, say 'No issues found'.
End the verdict with exactly one final line: `EVIDENCE: executed | inferred` — choose `executed` if you
actually ran tests or read the files on disk this round; choose `inferred` if you reasoned from context.
```

**Apply findings:** categorize MUST / SHOULD / WON'T FIX (with reasons) and **edit the plan file only** — never
touch code, tests, or other docs from this loop. Architectural disagreements are the user's call: mark WON'T FIX
and flag them in the summary (this loop owns mechanical correctness; the user owns architecture).

**Resume the SAME reviewer** each subsequent round:

```
The plan was edited to address previous findings. Re-read the plan at {PLAN_VIEW_PATH} (regenerated) and re-verify against the current code —
NOT just the changed sections. Confirm prior fixes landed, look for new issues or contradictions introduced by
the edits. Do NOT change anything. Output remaining findings, or say 'No issues found' if clean.
End the verdict with exactly one final line: `EVIDENCE: executed | inferred` — choose `executed` if you
actually ran tests or read the files on disk this round; choose `inferred` if you reasoned from context.
```

**Evidence gate:** on a repo with a runnable suite, any CLEAN verdict labeled `EVIDENCE: inferred` triggers
exactly one re-ask to execute; if it is still labeled `EVIDENCE: inferred`, do not re-ask again and say so in the
final summary.

Exit when the reviewer is clean; **at 5 passes, STOP and ask the user.**

## Adversarial pass (once, after the loop converges)

"Try to break this plan" — dropped prior-phase steps, plausible-but-stale facts, decisions ignoring a prior
constraint, untestable invariants, racing migrations, hidden-shared-state slices, magical-thinking mitigations,
dumped deferrals. Edit the plan for valid findings; if edited, resume the reviewer once to confirm.
*(In delta mode the adversarial pass is optional — the plan already had a full adversarial pass when first
written; run it only if the drift was large.)*

## Logging (write progressively)

Log every cycle. **Full mode** (review-only counts as full) appends to a `## Plan review history` appendix —
the plan's **last section**, under a `---` rule; create it (rule + heading + the italic line *"(Appended, never
rewritten.)"*) if absent. Per cycle append: `### Cycle N — full review, <date> (<reviewer cli/model>)`, then the
findings table (section · problem · MUST/SHOULD/WON'T · resolution), then a one-line summary of the edits made.
**Append-only:** prior cycles are byte-preserved; numbering continues across runs (`max(N)+1`, scanning the
existing appendix). No separate review-log file is created — the old
separate-file suffix survives only as a picker exclusion for legacy plans (see `plan-selection.md`). **Delta mode** is unchanged: it appends a `### Plan refresh` block to
the execution `-log.md` (see `plan-freshness.md`) and never touches the appendix. Never batch — log after each
cycle.

### The stripped view — reviewers never see the appendix

The appendix would anchor every fresh read to prior findings and blunt the adversarial pass, so reviewers get a
**mechanically stripped view**, not an "ignore it" instruction. Before *each* reviewer round, regenerate
`{PLAN_VIEW_PATH}`:

```bash
VIEW=$(git rev-parse --git-dir)/mega-plan-view.md
sed '/^## Plan review history$/,$d' "{PLAN_FILE_PATH}" > "$VIEW"
```

Hand reviewer prompts **`{PLAN_VIEW_PATH}`** (this file); all fix edits land in the real `{PLAN_FILE_PATH}` —
the two are never conflated. `.git/` placement is deliberate: readable to a sandboxed read-only reviewer,
per-worktree (parallel runs can't collide), uncommittable. Remove the view when the loop exits. *(It is written
by the host — a sandboxed writer could not write `.git/`, which is why the decision ledger lives elsewhere.)*
