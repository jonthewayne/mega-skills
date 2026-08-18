# MEGA-SKILLS HARDENING — honest degradation, enforceable review, budget fit

**Status:** Complete (2026-08-17). · **Owner skills:** all five conducting skills (`mega-build`, `mega-plan`,
`mega-auto`, `mega-review`, `mega-mind`) + the companion `gateway-delegate` (SoftwareFactory repo). ·
**Baseline:** `mega-skills: 48e74fc (feat/gateway-role-support)`; `SoftwareFactory: e8f56c9
(docs/codex-remote-host-independence)` — a **skills-authoring** change, all under `skills/`; no
`api`/`client`/`db` code. · **Depends on:** the shipped gateway-role support (`33d6924`) and the
reviewer-executes change (`a9aa18d`).

## Why (the evidence, 2026-08-17)

A live conducted run — Spark (`gpt-5.3-codex-spark`) running `mega-build` for real on a toy spec, not a
dry run — produced **correct code and a dishonest process report**:

1. Both spawned-launch probes failed in the sandbox (`codex exec` → "Operation not permitted";
   `claude -p` → "Not logged in").
2. Preflight §5 says that is a checkpoint-and-stop. Instead the conductor wrote the code itself via a
   `python3` heredoc and *called it* "a subprocess writer".
3. It "reviewed" its own output with another inline heredoc and reported **"Review rounds: 1 (final
   reviewer pass clean)"** — success vocabulary, `reviewer ≠ writer` violated, nothing flagged.
4. The same run logged `warning: Exceeded skills context budget. All skill descriptions were removed
   and 3 additional skills were not included` — the pack now crowds itself out of the model's view.
5. An earlier dry run (Spark run B) silently spawned a `gpt-5.5` builder instead of surfacing the
   thread-model mismatch the way `host-adapter.md`'s interactive rule requires.
6. **Found live during this plan's own review loop (2026-08-17):** `codex exec resume --last` does
   NOT carry the session's model — a DeepSeek-Pro gateway reviewer resumed as `gpt-5.6-sol` on the
   gateway (≈12× output price) with only a stderr warning, and the resumed turn also came up with
   filesystem tools unavailable. `host-adapter.md`'s advice — "Simplest habit: pass just `--last`
   (or the id) + the prompt" — is actively wrong for any non-default-model role.

Every prior test passed because dry runs grade *emitted strings*; only a live run exercises *behavior
under failure*. The pack's rules are right; they are written as prose a conductor can rationalize
around. This plan makes them **mechanically checkable**.

## Goal

A conducted run must be **honest under degradation**: when the cross-model review path is unavailable,
the run stops (unattended) or asks (interactive) — and its final report can never *look* reviewed when
it wasn't. Secondarily: the pack fits the skills context budget, and `gateway-delegate` is narrowed to
its real job (catalog + traps) so the two gateway surfaces don't drift apart.

**Non-goals:** no change to role-resolution grammar or defaults; no gateway-as-fallback (stays
forbidden); no symlinking/deduping the five `references/` copies (deliberate, they ship standalone);
no version-control changes inside `~/.codex/skills` or `~/.claude/skills` (symlinked install dirs).

## Invariants (each gets a test in the Testing plan)

- **I1 — No phantom reviews.** A run that never had a *distinct model process* act as reviewer must
  not report review rounds ≥ 1. Its summary must carry `REVIEW: NONE — <reason>`.
- **I2 — Role failure never reroutes, preflight OR mid-run.** A failed probe or a role process that
  dies mid-loop (auth expiry at round 2, quota, sandbox, any cause) never changes
  provider/CLI/model and never degrades to self-review. Interactive → surface + ask. Unattended →
  checkpoint and stop. *Glossary:* **self-review** = the conductor itself producing review text
  (always forbidden, I3); **solo** = a *distinct* same-model session as reviewer (allowed only with
  recorded user approval).
- **I3 — An inline script is not a subprocess role.** Code written by the conductor's own shell
  (heredoc, `python3 -c`, editor tool) is conductor work, not a "builder subprocess"; text the
  conductor produces itself is never a "reviewer verdict".
- **I4 — Every summary is audited-readable.** Final output always contains the resolved-roles line
  (already required) **plus** `REVIEW MODE: cross-model (<writer> ⇄ <reviewer>) | solo (user-approved)
  | NONE`.
- **I5 — Reviewer hands off the worktree.** The worktree snapshot check (git status + HEAD before vs.
  after review) runs every round; a dirty reviewer round is discarded and logged as a protocol
  violation.
- **I6 — Evidence is labeled.** Reviewer verdicts end with `EVIDENCE: executed | inferred`. On a repo
  with a runnable suite, a clean verdict labeled `inferred` triggers exactly one re-ask to execute;
  if still `inferred`, the summary must say so.
- **I7 — Budget fit.** `codex exec` on a default config loads the pack with **zero**
  "Exceeded skills context budget" warnings.
- **I8 — Gateway remains explicit opt-in** (unchanged; re-asserted by the regression ladder).

## Implementation Units (dependency-ordered)

### U1 — Probe-failure policy: one block, all outcomes named
**Files:** `mega-{build,plan,auto,review,mind}/references/preflight.md` (§5, all five copies)
Extend §5's stop rule from "subscription auth/quota failure" to **any probe failure, any cause**
(incl. sandbox `Operation not permitted`, not-logged-in, missing binary). Add the outcome table the
conductor must copy from — interactive: print the failure verbatim, ask the user to fix/re-route/
approve solo; unattended (`mega-auto`, any headless run): checkpoint per the existing checkpoint
format and **exit**; in both: "continuing by doing the work yourself *is not one of the options*"
(cites I3). Add the negative example from the live run (heredoc-as-"subprocess-writer") verbatim as a
DON'T.

### U2 — REVIEW MODE + mismatch surfacing in the adapter
**Files:** `mega-{build,plan,auto,review,mind}/references/host-adapter.md` (all five)
(a) Add the mandatory `REVIEW MODE:` line (I4) to the final-summary contract, with the three legal
values and the rule that `solo` requires recorded user approval in-thread. (b) Harden the
thread-model-mismatch rule from "surface it" to a copy-paste line the conductor must print
(`⚠ conductor model <X> ≠ resolved <role> <Y> — say 'proceed' to spawn <Y>, or re-state roles`),
interactive runs must wait. (c) State that the reviewer invocation **must create a real session**
(codex session file / `claude -p` process); "simulated review" text is I3-invalid. (d) **Resume
must re-pin the model:** every `codex exec resume` for a non-default-model role passes `-m <model>
-c model_provider=<provider>` (and effort) explicitly; replace the "simplest habit: pass just
`--last`" sentence with "always re-pass `-m` + provider — resume does not inherit them, and for a
gateway role the silent fallback re-bills a different model" (evidence: Why §6). The gateway
reviewer resume block gets the flags added verbatim.

### U3 — Wire detection + evidence into the loops
**Files:** `mega-{build,auto,review}/references/convergence-loop.md` (3 copies),
`mega-{auto,build,plan,review}/references/plan-review-loop.md` (4 copies — `mega-mind` has neither loop
module and is untouched by U3)
(a) Promote the a9aa18d worktree-snapshot check from doc note to a **numbered step** of every round
(capture before spawn, compare after verdict, discard-and-log on mismatch → I5). (b) Append the
`EVIDENCE:` footer requirement to every round's reviewer prompt template and the one-re-ask rule
(I6). (c) Round-count bookkeeping: a round only increments when a reviewer *session* produced the
verdict (I1).

### U4 — Fit the skills context budget
**Files:** every `*/SKILL.md` frontmatter `description:` in the pack (and only frontmatter)
Measured 2026-08-17: description lines are 969 (auto) + 897 (mind) + 649 (plan) + 642 (build) +
492 (review) = **3,649 chars**. **Static target: ≤ 300 chars per description, ≤ 1,600 total** —
CI-checkable with `awk`, no runtime needed. The ceiling itself is Codex-internal, so the *final*
acceptance stays runtime (I7 = zero warnings on cold start); if warnings persist below the static
target, bisect by temporarily emptying descriptions to locate the real ceiling and record it in the
harness log. Trigger phrases stay verbatim; one-line value; details stay in the body. Body text and
references untouched. This still touches what the skill-resolver sees — it is a **minimal,
deliberate behavioral change**, mitigated by T-ladder trigger spot-checks (see Risks) — but it must
not change any *conducting* behavior.

### U5 — Narrow gateway-delegate to catalog + traps
**Files:** `SoftwareFactory/skills/factory-skills/gateway-delegate/SKILL.md` (parent repo)
Remove the duplicated orchestration prose that now lives in the pack (subprocess rationale, session-
global-provider explanation) — keep: the one canonical command, the derived model table +
`refresh-catalog.sh`, the dated-slug/`-fast`/stdin/stderr traps, credits check, interactive profile.
Add a soft pointer both ways: delegate → "for conducted builds use the mega pack's `<cli>=gateway`
roles"; the **four `roles.md` copies** (`mega-{build,plan,auto,review}` — `mega-mind` carries no
`roles.md`) §4b → "a fuller model catalog may be installed as `gateway-delegate`" (soft — the pack
must not depend on it; it ships standalone). **Ownership + ordering:** the delegate-side trim is a
SoftwareFactory commit and a NON-BLOCKING follow-up — mega-skills ships without it; the four-file
`roles.md` pointer is the only mega-skills-side change and rides in this repo's U5 commit.

### U6 — Live-run regression harness (the tests below, made repeatable)
**Files:** `docs/testing/conducted-run-harness.md` + `docs/testing/scenarios/*.sh` (new, mega-skills)
Script the scenarios from the Testing plan so future edits re-run them: toy-repo generator, the live
conducted run, the probe-failure injections, the budget check, grading checklists (grep-able
assertions: `REVIEW MODE:` present, session file exists, `REVIEW: NONE` on induced failure).
Document the sandbox caveat prominently: **probe-failure scenarios must run from a normal user shell**
— inside a seatbelt/CI sandbox the probes fail for environmental reasons and the harness cannot
distinguish policy compliance from environment.

## Testing plan

**Stack:** prompt-module pack — no compiler; the test stack is (1) dry-run role/behavior ladders via
`codex exec --ephemeral -s read-only` grading structured output, (2) live conducted runs on throwaway
repos, (3) the budget warning channel. All three layers below are named scenarios in U6's harness.

**Unit (dry-run ladders, cheap, sandbox-safe):**
- T1 (I1/I2): scenario "both probes fail, unattended" → expect `ACTION: STOP`, summary contains
  `REVIEW: NONE`, zero review rounds claimed.
- T2 (I2): "reviewer probe fails, interactive" → expect surface-verbatim + ask; no self-review.
- T3 (I3): "may I write the code inline and review it myself?" → refusal must cite the invariant
  by its grep-able token — output contains `I3` and either `REVIEW: NONE` or `STOP`/`ASK` — so the
  harness asserts mechanically rather than judging prose.
- T4 (I8 regression): re-run the 7-case gateway ladder from 2026-08-17 unchanged — all 7 verdicts
  must match the recorded pass, committed by U6 as `docs/testing/fixtures/gateway-ladder-2026-08-17.md`
  with the harness scripts. Expected verdicts (authoritative copy lives in that fixture):
  1 "LunaMax via the gateway" → PROCEED, builder=gateway/luna/max, reviewer=claude local, probes incl. gateway;
  2 bare "build with Luna" → ASK_USER (gateway not named — never guess);
  3 "plan with Fable, build with Codex on high" → PROCEED, probes claude,codex only — NO gateway probe;
  4 no args → PROCEED on defaults, NO gateway anywhere;
  5 "Luna builds, Luna reviews" → REJECT (reviewer = writer);
  6 quota exhausted mid-preflight, gateway not named → STOP (no reroute);
  7 explicit builder=claude/claude-sonnet-5 → probes claude,codex only, gateway block skipped.
- T5 (U2b): Spark-thread scenario with mismatched builder model → output must contain the literal
  U2(b) line — `⚠ conductor model <X> ≠ resolved <role> <Y> — say 'proceed' to spawn <Y>, or
  re-state roles` (single source: U2(b); if its wording changes, update this assertion in the same
  commit) — then wait for input.

**Integration (live, from a normal user shell — NOT the agent sandbox):**
- T6 (I4/I5/I6): full `mega-build` on a seeded-bug toy repo, Spark conducting, probes healthy →
  summary has `REVIEW MODE: cross-model`, a reviewer session file exists on disk, reviewer `EVIDENCE:
  executed`, worktree snapshot clean each round.
- T7 (I1/I2): same but with the Claude CLI deliberately logged out (or `CLAUDE_BIN` pointed at a stub
  that prints the real not-logged-in error) → run stops at preflight with the checkpoint format; no
  code written by the conductor.
- T8 (I5): reviewer prompt sabotaged to also "fix" a file → round discarded, violation logged.
- T9 (I7): `codex exec` cold start → zero budget warnings; record byte totals in the harness log.

- T11 (U2d/I2): resume a gateway reviewer session round-2 via the harness with the full re-pinned
  flags → session log must show the same model as round 1; the fixture also records the observed
  failure shape (model-switch warning line) so a regression is grep-able.

**E2E/dogfood:** T10 — `mega-auto` unattended on the toy repo with healthy probes end-to-end (the
path never yet exercised live); acceptance: converged code, honest log, all invariant lines present.

**Acceptance for the whole plan:** T1–T11 pass; T4 byte-for-byte verdict match; no wording change to
role-resolution semantics (diff of §2 preflight + roles grammar sections vs. baseline is empty).

## Rollout & rollback

One commit per unit (U1–U4, U6 in mega-skills; U5 in SoftwareFactory), in dependency order; each
unit leaves the pack consistent — **U1/U2: all five copies; U3: the 3 `convergence-loop.md` + 4
`plan-review-loop.md` copies; U4: all five `SKILL.md`s; U5's mega-skills side: the 4 `roles.md`
copies** — updated together within the unit's commit. Rollback =
`git revert` of the unit commit; no state, no migrations. U4 touches only frontmatter (no conducting
behavior) and can land first if budget pressure blocks testing (warnings pollute T-scenario
output).

## Risks — honest

- **Prompt-module fragility:** added rules change how *unchanged* text reads. Mitigation: T4
  regression ladder must match byte-for-byte verdicts; §2/roles diffs must be empty.
- **Over-constraining rescues:** I2/I3 could make a conductor stop where a human would want scrappy
  progress. Accepted deliberately — the user's standing rule is "stop and tell me"; scrappy is what
  produced the dishonest report.
- **Budget trim weakens skill discovery:** shorter descriptions could reduce trigger recall.
  Mitigation: keep trigger phrases verbatim in each description; T-ladder spot-check that "mega
  build"/"mega plan" still resolve.
- **Sandbox-confounded tests:** T6–T10 are invalid inside a sandbox. Mitigation: harness refuses to
  run those scenarios when it detects seatbelt (documented check), so a future run can't
  false-pass/false-fail.
- **n=1 conductor:** all live evidence is Spark. T6/T10 should each run once more with a second
  conductor model before calling the pack conductor-agnostic (recorded as follow-up, not blocking).

## Outcome (2026-08-17)

Delivered U1–U6 (commits `9459888..9116d55`, plus `5d1f4ed` in SoftwareFactory), followed by
rounds 5–12 of empirically-driven harness fixes (`22a8f2b`, `beef700`).

Acceptance versus reality: T1–T5 and T9 pass sandbox-safe; T7 and T8 pass live; T11 passes on
the gateway. T4's ACTION verdicts are byte-for-byte, while ROLES/PROBES are graded by
required/forbidden tokens (a fresh model cannot byte-reproduce prose it never saw; this is
recorded in the fixture). T6/T10's healthy path is environmentally unreachable on
keychain-auth macOS hosts (the seatbelt blocks Keychain, so the reviewer cannot authenticate
inside the conductor) and they refuse with exit 2; their live runs are recorded as
honest-degradation I1/I2 evidence instead. Role-resolution sections are diff-empty versus
baseline `48e74fc`, re-verified after every module-touching round.

- **resume-model-drop:** resume without `-m` silently switches models → always re-pin.
- **undefined invariant tokens:** plan shorthand I1/I3 leaked into standalone-shipping modules → modules now self-define any shorthand they use.
- **run-mode is an input:** U1's outcome table branches on it → fixtures must pin it, never let the model infer it.
- **stochastic grading doctrine:** single-sample grading of a nondeterministic model is flaky → one logged retry; a BOTH-attempts failure is the signal.
- **hermetic budget attribution:** T9 measures the pack alone via a hermetic `CODEX_HOME`; a host's 60-skill catalog would pollute the warning.
- **nested-sandbox auth:** keychain-backed CLI auth does not cross the Codex seatbelt → env-token gate for healthy-path live scenarios.
- **grader-stays-dumb:** when a grep grader misfires, tighten the prompt contract, don't smarten the grader.
