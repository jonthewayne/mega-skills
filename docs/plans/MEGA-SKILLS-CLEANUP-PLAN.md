---
title: "chore: Fold the plan-review log into the plan + cost-tiering guidance"
type: chore
status: Complete
created: 2026-07-21
target_repo: mega-skills
---

# chore: Fold the plan-review log into the plan + cost-tiering guidance

**Status:** Complete (built 2026-07-21, mega-skills 8c74832)
**Target repo:** `mega-skills`
**Sibling plan:** `DECISIONS-AUDIT-PLAN.md` — the substantive change these two were bundled with in v1.

```
Baseline:
  mega-skills:          3483797 (main)  # re-stamped 2026-07-21 after quiz removal (was 2df149e)
  (research repo, retired 2026-07-22): 3aa093f (main)
  planned: 2026-07-21
```

> **Ship this one first — and the sibling MUST re-baseline after this lands.** The two plans overlap on **five
> files**: `mega-plan/SKILL.md`, `mega-auto/SKILL.md`, and all three `convergence-loop.md` copies (this plan
> adds the stripped-view handoff + builder notes; the sibling adds the decision-audit phase and its own
> `mega-auto` content to the same files). The overlap is the reason for strict ordering:
> if the sibling built from a pre-cleanup baseline it could silently erase the stripped-view text *while every
> copy-identity check still passes* (the copies would be identically wrong). The sibling's freshness gate handles
> this — but only if this plan is committed first. Split out of v1 after a six-voice review found that bundling
> maintenance with a substantial new gate prevented attribution.

---

## Summary

Two unrelated maintenance changes, both small, neither altering behavior at runtime.

**Fold the plan-review log into the plan.** `mega-plan`'s full-mode review currently writes a separate
`<slug>-plan-review-log.md`. Replace it with a terse appendix at the bottom of the plan itself, leaving a
two-file family: the plan and its execution log.

**Add cost-tiering guidance to `roles.md`.** Documentation only — no default changes.

---

## Problem frame

**A three-file plan family where two would do.** The separate review log is not load-bearing **for its readers**
— `ce-work` reads the plan, and `plan-selection.md` mentions the file only to exclude it from the picker. (Its
*isolation* did quietly serve the review loop by keeping findings out of the reviewed document — KTD-2 preserves
that mechanically.) The pack is already inconsistent about it — delta-mode review (`plan-freshness.md:88-100`)
appends a `### Plan refresh` block to the execution `-log.md` instead of creating a file. Full mode is the
outlier.

**No consolidated cost guidance exists** — only a single reviewer-knob sentence and two table rows, nothing
covering the builder or the roles as a whole. Role defaults have **two semantics** the guidance must respect: writer
roles (`planner`, `builder`) default to the **host's default model/effort** (`roles.md:14`, `:35`;
`preflight.md:39`), while **reviewers and explicitly-set-but-partial role specs** resolve to latest + high
(`roles.md:57-63`). The builder is by far the highest-token-volume role either way. The only prior cost art is
one sentence about reviewers being a "token-saving knob" (`roles.md:64`) and two table rows. Usage-limit
exhaustion is currently treated purely as a *waiting* problem (`pm-loop.md:234`) when it is partly a *spend*
problem.

---

## Requirements

| ID | Requirement |
|---|---|
| R1 | Full-mode plan review appends to a `## Plan review history` appendix in the plan; no **persistent project artifact** is created (the ephemeral stripped view lives under `.git/`, uncommittable). |
| R2 | The execution `-log.md` is unchanged. |
| R3 | Existing `-plan-review-log.md` files stay excluded from the plan picker and are left untouched on disk. |
| R4 | The review loop does not treat the appendix as part of the plan under review (mechanical stripped view; no persistent project artifact created). |
| R5 | `roles.md` gains cost-tiering guidance with **no default changes**. |
| R6 | Edited modules stay byte-identical across all copies, verified portably. |

---

## Key technical decisions

### KTD-1 — Existing review-log files are left in place

Two exist (`MEGA-AUTO-PLAN-plan-review-log.md`, `WORKTREE-PER-PLAN-plan-review-log.md`). They document finished
work. Migrating them is churn with no reader benefit and a real chance of mangling a historical record. The
picker keeps excluding the pattern — reworded as legacy recognition — so they are never mistaken for plans.

### KTD-2 — Reviewers get a mechanically stripped view, not an "ignore this" instruction

Non-obvious and the main reason this is not a pure find-and-replace. Today the findings live in a separate file,
so the artifact under review stays clean. Once they are an appendix, round N's reviewer reads rounds 1..N−1's
findings **inside the document it is reviewing**. That anchors it to prior findings — the opposite of the
"re-examine everything, not just the delta" discipline (`convergence-loop.md:90`) — and blunts the adversarial
"try to break this plan" pass. It also inflates context every round.

**Prompt text saying "ignore the appendix" is not genuine exclusion** — the appendix still enters the reviewer's
context the moment it reads the file. The exclusion must be **mechanical**, with a defined lifecycle:

- **Two variables, never conflated:** `{PLAN_FILE_PATH}` stays the real, editable source — all fix edits land
  there. A new `{PLAN_VIEW_PATH}` is what reviewer prompts receive.
- **Generation:** fresh before *each* reviewer round, into the run's **git admin area** —
  `VIEW=$(git rev-parse --git-dir)/mega-plan-view.md`; `sed '/^## Plan review history$/,$d' "$PLAN_FILE_PATH" > "$VIEW"`
  — regeneration per round means the reviewer always sees the latest edits. `.git/` placement (same convention
  as the sibling plan's scratch ledger) is deliberate over `mktemp -d`: it is inside the repo root a sandboxed
  read-only reviewer can already read (macOS `mktemp -d` creates `0700` dirs a differently-rooted sandbox may
  not reach), it is per-worktree so parallel runs can't collide, and it can never be committed.
- **Cleanup:** remove the view when the loop exits (a stale copy is harmless — regeneration overwrites — but
  don't leave clutter). No **persistent project artifact** is created (R1's precise meaning: the ephemeral view
  lives under `.git/`, outside anything a commit can capture).

This applies to the plan-review loop's rounds *and* to build-time readers of the plan-as-spec:
`convergence-loop.md`'s reviewer prompt hands over `{PLAN_VIEW_PATH}` the same way, and each builder handoff
gets a one-line "the `## Plan review history` appendix is history, not requirements." A resumed reviewer retains
its own prior findings in session memory — inherent to resume-the-same-session and unchanged by this plan; what
the stripped view prevents is the *document* re-anchoring every fresh read and any fresh session (including an
optional fresh adversarial session) inheriting the history.

*(The separate file was load-bearing for a reason v1's "not load-bearing" analysis missed: it checked the
readers — `ce-work`, the picker — and not the review loop itself.)*

### KTD-3 — Cost tiering states its tension with §4 out loud

`roles.md:59` hard-codes "latest" as the default posture, so a tiering section necessarily reads against it. It
must say explicitly that §4's defaults are unchanged and tiering is opt-in. Silence would look like a
contradiction and invite a future editor to "fix" one side.

---

## What this changes

*(Plain-language section per the sibling plan's R9 — internal maintenance, so it is two sentences.)*

A plan now keeps its review history inside itself instead of in a separate file, so a finished plan is two files
rather than three. And `roles.md` finally says which roles are worth spending a frontier model on — planning and
reviewing yes, executing usually not — without changing any default, so nothing about your existing runs moves
unless you ask it to.

---

## Implementation units

### U1. Fold the plan-review log into the plan

**Goal:** appendix replaces the separate file.
**Requirements:** R1, R2, R3, R4
**Dependencies:** none
**Files:**
- `mega-plan/references/plan-review-loop.md`, `mega-auto/references/plan-review-loop.md`, `mega-build/references/plan-review-loop.md`, `mega-review/references/plan-review-loop.md`
- `mega-plan/references/plan-selection.md`, `mega-auto/references/plan-selection.md`, `mega-build/references/plan-selection.md`, `mega-mind/references/plan-selection.md`, `mega-review/references/plan-selection.md`
- `mega-build/references/convergence-loop.md`, `mega-review/references/convergence-loop.md`, `mega-auto/references/convergence-loop.md` *(stripped-view for the plan-as-spec reviewer — KTD-2)*
- `mega-plan/SKILL.md`, `mega-build/SKILL.md`, `mega-auto/SKILL.md` *(one-line builder note at each builder
  handoff — `mega-auto` §5 invokes its own builder directly and never routes through `mega-build/SKILL.md`, so
  it needs the line itself)*

**Approach:**
The complete reference inventory is **15 hits, four distinct sentences** — independently confirmed by two models.
`README.md` has **zero**.

| Sentence | Location | Change |
|---|---|---|
| A — picker exclusion | `plan-selection.md:20` ×5 | **Keep both exclusions**; reword the review-log one as legacy recognition (R3) |
| B — naming aside | `plan-selection.md:76` ×5 | Review history is an in-plan appendix; the suffix is legacy |
| C — logging destination | `plan-review-loop.md:104-106` ×4 | Full mode appends to the appendix; delta mode unchanged |
| D — unique | `mega-plan/SKILL.md:147` | Point at the appendix |

**The trap on sentence A:** line 20 excludes `*-log.md` **and** `*-plan-review-log.md`. Both must survive — the
first because execution logs still exist, the second per R3. A careless edit here silently makes execution logs
selectable as plans.

Wire the **stripped view** per KTD-2: the prompt-assembly step generates it fresh each round and hands reviewer
prompts the distinct **`{PLAN_VIEW_PATH}`** (the editable `{PLAN_FILE_PATH}` is never given to a reviewer);
`convergence-loop.md`'s plan-as-spec handoff does the same; `mega-build/SKILL.md` **and `mega-auto/SKILL.md`**
each get the one-line builder note at their own builder handoffs.

**Appendix protocol (executable spec — same fields as today's logging contract, relocated):**
- Location: `## Plan review history` as the plan's **last section**, under a `---` rule; create it (rule +
  heading + the italic line *"(Appended, never rewritten.)"*) if absent.
- **Full mode only** (review-only counts as full): per cycle, append `### Cycle N — full review, <date>
  (<reviewer cli/model>)`, then the findings table `section · problem · MUST/SHOULD/WON'T · resolution`, then a
  one-line summary of the edits made — the exact fields `plan-review-loop.md:104-106` already requires,
  unchanged. **Delta mode keeps writing its `Plan refresh` block to the execution `-log.md`** exactly as today
  (`plan-freshness.md:90`) and never touches the appendix.
- **Append-only:** prior cycles are byte-preserved; cycle numbering continues across runs (next = last N + 1,
  scanning the existing appendix).
- Log after each cycle, never batch (existing rule, unchanged).

`plan-review-loop.md:107` is the file's last line, so the Logging section replacement lands cleanly.

**Test scenarios:**
- A full-mode review appends to `## Plan review history`; **no `-plan-review-log.md` is created**.
- The appendix sits below a horizontal rule; Implementation Units above are unchanged.
- Delta mode still appends its `Plan refresh` block to the execution `-log.md`.
- The picker still excludes `*-log.md` **and** legacy `*-plan-review-log.md`.
- The two existing review-log files are unmodified on disk.
- Every reviewer round receives the **stripped-view path**, not the raw plan path (KTD-2) — in the plan-review
  loop *and* in `convergence-loop.md`'s plan-as-spec handoff.
- A second review run on a plan with an existing appendix continues cycle numbering and byte-preserves cycles 1..N.
- The execution `-log.md` format is byte-unchanged.

---

### U2. Cost-tiering guidance

**Goal:** document tiering; change no defaults.
**Requirements:** R5
**Dependencies:** none (parallel-safe with U1 — no shared files)
**Files:** `mega-auto/references/roles.md`, `mega-build/references/roles.md`, `mega-plan/references/roles.md`, `mega-review/references/roles.md`, `mega-mind/references/pm-loop.md`

**Approach:**
Add `§4a — Cost tiering (opt-in posture)` after the token-saving-knob bullet at `roles.md:64-65`, leaving the
printed-roles paragraph at `:67-69` intact. (`mega-mind` carries no `roles.md` — 4 copies, not 5.)

Content: judgment roles (`planner`, `plan-reviewer`, `code-reviewer`) benefit from the strongest model; the
executor (`builder`) usually does not and is the highest-volume consumer. The section must respect **both
default semantics** (writers → host default, `roles.md:14`/`:35`; reviewers and partial explicit specs →
latest + high, `:57-63`) rather than asserting a single latest-everywhere baseline. It must also **reconcile the
two knobs on the reviewer**: the existing "reviewers are the natural token-saving knob — dial down" sentence
(`:64`) stays, and §4a frames it as the *budget posture*, with "keep the reviewer strong, downgrade the builder
first" as the *recommended* posture — two named postures, not a contradiction. Recommended mapping plus worked
opt-in examples through the existing natural-language front-end, consistent with the table rows at `:92-93`.
State the unchanged-defaults tension explicitly (KTD-3).

In `pm-loop.md`, add the guidance **inline as one sentence** near `:234` ("limit exhaustion is partly a spend
problem — the worker skills' `roles.md` §4a documents per-role cost tiering"), phrased as a qualified reference
to the *worker skills'* module — `mega-mind` deliberately carries no `roles.md`, so a bare `§4a` pointer would
dangle in the standalone skill. **Do not alter the cooling-off behavior.**

> **Honest framing:** guidance nobody must follow does not by itself reduce spend. This documents a posture and
> makes the lever discoverable; it is not a cost intervention. Changing defaults is deliberately deferred.

**Test scenarios:**
- `roles.md` §4 defaults byte-unchanged.
- §4a states explicitly that defaults are unchanged.
- Examples resolve through the documented grammar.
- `pm-loop.md` wait / notify-once / auto-resume behavior byte-unchanged apart from the cross-reference.

---

### U3. Verification

**Goal:** copies match; nothing protected regressed.
**Requirements:** R6
**Dependencies:** U1, U2
**Files:** none modified.

One command per module proves **count and identity together** (a digest-uniqueness check alone passes silently
when a copy is missing — the count on the same line closes that hole). `cksum` is POSIX, so no `md5`/`shasum`
portability caveats:

Self-asserting: run as one script; **any failure exits nonzero** (`FAIL` is never just an echo), and the
suffix check compares the exact sorted path set, not a count:

```bash
set -e
chk() { n=$(ls */references/$1 | wc -l); u=$(cksum */references/$1 | awk '{print $1}' | sort -u | wc -l)
        [ "$n" -eq "$2" ] && [ "$u" -eq 1 ] || { echo "FAIL $1 (count=$n uniq=$u)"; exit 1; }
        echo "OK $1 ($n copies, identical)"; }
chk plan-selection.md 5
chk plan-review-loop.md 4
chk roles.md 4
chk convergence-loop.md 3
diff <(grep -rl 'plan-review-log' mega-*/ | sort) <(printf '%s\n' \
  mega-auto/references/plan-selection.md mega-build/references/plan-selection.md \
  mega-mind/references/plan-selection.md mega-plan/SKILL.md \
  mega-plan/references/plan-selection.md mega-review/references/plan-selection.md | sort) \
  || { echo "FAIL suffix path set"; exit 1; }
echo "OK suffix-scope (exact path set)"
! grep -q 'plan-review-log' mega-plan/references/plan-review-loop.md || { echo "FAIL loop-module"; exit 1; }
echo "OK loop-module clean"
```

| Additional read-through check | Expected |
|---|---|
| `pm-loop.md` hang detector + rate-limit behavior | unchanged apart from the one inline spend sentence |
| a generated plan's Implementation Units / U-IDs / per-unit `Files:` | unchanged |
| the two legacy `-plan-review-log.md` files on disk | byte-identical to before |

---

## Testing plan

No test runner (markdown pack). Verification is: the checksum + count table in U3; grep assertions for the stale
suffix and the surviving picker exclusions; a structural read-through confirming the appendix is additive; and
one **dogfood** — run `mega-plan review-only` on a throwaway plan and confirm the appendix appears, no
`-plan-review-log.md` is created, and the units above it are untouched.

Evidence is deterministic non-image proof — the produced markdown and command output. No UI, no screenshots.

---

## Scope boundaries

**In scope:** the two changes above and their verification.

**Not in scope:** the decision audit and the plain-language plan section (`DECISIONS-AUDIT-PLAN.md`); migrating
existing review-log files (KTD-1); changing any role default; altering the execution `-log.md` or the
rate-limit behavior.

### Deferred to follow-up work
- Changing the `builder` default to a lower tier — a real behavior change deserving its own plan and a measured before/after.
- A persistent per-project roles config file (`roles.md:55` notes inline-only as temporary).

---

## Risks

| Risk | Severity | Mitigation |
|---|---|---|
| The `*-log.md` exclusion is dropped while editing line 20 | Medium — execution logs become selectable as plans | Called out in U1; explicit test scenario |
| Edit lands in some but not all copies | Medium — the pack's historical failure mode | U3 checksums with counts |
| The appendix anchors the reviewer to prior findings | Medium | KTD-2 — mechanical stripped view (`{PLAN_VIEW_PATH}`), regenerated per round; prompt instructions alone were rejected as insufficient |
| Cost-tiering section read as changing defaults | Low | KTD-3 requires an explicit statement |

---

## Open questions

1. **Should the dev-log fragment keep being written at all?** Its rollup aggregator is still unimplemented, so
   every finalize writes into a directory with no reader. Either build the aggregator (a newest-first concat) or
   stop writing fragments. Out of scope here, but it should not stay unresolved indefinitely.

---

## Plan review history

*(Appended, never rewritten. Dogfoods R1.)*

### Cycle 1 — inherited from the v1 six-voice review, 2026-07-21

These two changes were carved out of `DECISIONS-AUDIT-AND-LAUNCH-POST-PLAN.md` after both CEO voices independently
called the five-change bundle incoherent — "duplicated reference modules" is a repository-maintenance concern, not
a reason to ship unrelated behavior together, and bundling prevents attribution when runs get slower or better.

Findings carried into this plan: the reviewer-anchoring problem with the in-plan appendix (Claude eng), the
"one fewer file" claim being false as originally framed (both models — it holds *here*, where the family goes
three files to two, but did not hold in v1 where a launch file replaced the review log), `md5` portability
(both models), and the honest framing that documentation-only cost guidance is not a cost intervention
(Codex CEO).

### Cycle 2 — cross-model plan-document review, round 1 (Codex `gpt-5.6-sol`), 2026-07-21

Reviewer verified at HEAD `3483797`; **confirmed** the 15-hit/4-sentence inventory, all copy counts (5/4/4), and
README's zero hits. **Verdict: 9 findings (6 MUST)** — all resolved by plan edits this cycle:

| Finding | Resolution |
|---|---|
| "Ignore the appendix" prompt text isn't genuine exclusion | KTD-2 rebuilt: mechanical **stripped view** (`sed` to a scratch path) handed to every reviewer round |
| Build-time readers (convergence reviewer, builder) would consume history as spec | `convergence-loop.md` ×3 + `mega-build/SKILL.md` added to U1; stripped view + builder note |
| Appendix protocol not executable (fields, creation, numbering, preservation undefined) | Full protocol spec'd: location, per-cycle fields (= existing logging contract), append-only, cross-run numbering |
| "Every role resolves to latest+high" factually wrong (writers → host default) | Problem frame corrected to both semantics; §4a must respect them |
| "Strongest reviewer" vs existing "dial reviewer down" knob unreconciled | Two named postures: recommended (strong reviewer, downgrade builder first) vs budget |
| `pm-loop.md` §4a pointer dangles (mega-mind has no roles.md) | Inline sentence + qualified worker-skills reference |
| Digest-uniqueness check passes with a missing copy; `shasum` not POSIX | `cksum … \| sort \| uniq -c` proves count+identity in one line; POSIX-guaranteed |
| Ship-order rationale named a nonexistent README overlap | Corrected: overlap is `mega-plan/SKILL.md` alone |
| "Four-file family" contradicted the three→two claim | Corrected to three-file |

### Cycle 3 — round 2 (same reviewer resumed), 2026-07-21

Prior nine verified present; **7 findings (4 MUST)** from fresh tracing, all resolved: overlap statement expanded
to the real four files (`convergence-loop.md` ×3 + `mega-plan/SKILL.md`) with the erase-while-checks-pass hazard
named and the sibling's re-baseline made a hard dependency; `mega-auto/SKILL.md` added to U1 (its §5 invokes its
own builder, never `mega-build`'s); appendix protocol restricted to **full mode** (delta stays in the execution
log per `plan-freshness.md:90`); the stripped view got a lifecycle contract (`{PLAN_VIEW_PATH}` distinct from the
editable `{PLAN_FILE_PATH}`, per-run `mktemp -d`, regenerated per round, removed at loop exit); the risk-table
mitigation updated to match; U3 commands rewritten self-asserting (`OK/FAIL` per line, count+identity together,
`! grep -q` for zero-expectations, suffix-scope check covering all 6 legitimate files); both absolute
problem-frame claims qualified.

### Cycle 4 — round 3 (same reviewer resumed), 2026-07-21

**4 findings (3 MUST), all resolved:** overlap corrected to **five** files (+`mega-auto/SKILL.md`); U1 approach
synced to `{PLAN_VIEW_PATH}` + both builder notes; U3 script now exits nonzero on any failure and diffs the
exact suffix path set; stripped view relocated from `mktemp -d` (0700 on macOS) to the run's `.git/` admin area
— same convention as the sibling's scratch ledger, sandbox-readable, uncommittable — with R1/R4 reworded to "no
persistent project artifact."

### Cycle 5 — round 4 (same reviewer resumed), 2026-07-21

**1 MUST, resolved:** the appendix's own cycles were out of order (Cycle 4 inserted above Cycle 3, violating the
append-only protocol this very plan specifies — reviewer caught the plan breaking its own spec). Reordered
chronologically; numbering rule is `max(N)+1`.
