# MEGA-SKILLS-HARDENING-PLAN — build log

**Roles (user-directed, 2026-08-17):** builder = `gateway/openai/gpt-5.6-luna` @ `max` (LunaMax —
gateway explicitly named by the user, so I8 opt-in is satisfied); code-reviewer = **Fable 5, the
conducting thread itself**. Reviewer ≠ writer holds cross-model (Luna writes on disk via a real
`codex exec` subprocess; Fable reviews the git diff and never edits during review rounds). The
reviewer being the conductor's own thread is a user-recorded directive ("fable in this thread as
the reviewer"), logged here per I2/I4.

**REVIEW MODE: cross-model (gateway/luna ⇄ fable-in-thread, user-directed)**

## Preflight — 2026-08-17

- Gateway probe: key resolves from Keychain; `/v1/credits` → balance $23.51. PASS.
- Repo: clean tree on `feat/gateway-role-support`, HEAD `48e74fc`.
- Freshness gate: baseline `a9aa18d` → HEAD delta is `docs/plans/` only (this plan + its review
  log); zero intersection with the plan's file list → non-material drift, baseline re-stamped to
  `48e74fc`. No scope change.
- Branch-in-place (no `worktree` flag); already on a feature branch.

## Rounds

(appended as the run proceeds)
### U1 — 2026-08-17 — DONE (1 round)

Luna (gateway, max) edited §5 of all five `preflight.md` copies: +25/−5 each, byte-identical
(md5 `303aac9b`), outcome table + I3 sentence + incident DON'T. Fable review round 1: spec-complete;
the gateway-bullet rewrite ("checkpoint and stop" → "apply the outcome table") accepted as the
intended interactive/unattended split; §2 and roles sections untouched. CLEAN. EVIDENCE: executed.

### U2 — 2026-08-17 — DONE (2 rounds)

Luna added: (a) Final-summary contract with the literal `REVIEW MODE:` line; (b) the verbatim
mismatch-surface line + WAIT; (c) real-session rule (simulated review = I3-invalid); (d) resume
re-pin in both round-2+ blocks and the flags note, citing the live Sol fallback. Fable round 1:
MUST — the gateway-writer bullet (line ~142) still carried the un-pinned resume advice; SHOULD —
lowercase sentence start. Round 2 (session resumed WITH re-pinned `-m`/provider/effort, dogfooding
U2d): both fixed, five copies byte-identical (md5 `040e40bf`). CLEAN. EVIDENCE: executed.

### U3 — 2026-08-17 — DONE (2 rounds)

Luna wired all three loop-hardening pieces into both module families: numbered snapshot steps
(before-spawn capture, after-verdict compare, discard+log on mismatch → I5), the EVIDENCE footer
on all five reviewer prompt templates + the one-re-ask Evidence gate (I6), and session-only round
counting (I1). Fable round 1: one SHOULD — the steps block orphaned the "Round-1 prompt" label in
plan-review-loop. Round 2 (resumed, re-pinned): reordered. Families identical: convergence ×3 md5
`0dfc717f`, plan-review ×4 md5 `b024f3f2`. CLEAN. EVIDENCE: executed.

### U4 — 2026-08-17 — DONE (1 round)

Luna rewrote the five frontmatter descriptions only: 266/243/246/244/226 = 1,225 chars total
(was 3,584; targets ≤300 each / ≤1,600 total). All primary + secondary trigger phrases verified
verbatim; the live skills listing reloaded through the symlink with the new lines. Runtime I7
check (zero budget warnings) deferred to T9. CLEAN. EVIDENCE: executed.

### U5 — 2026-08-17 — DONE (2 rounds across both repos)

Two-sided unit. (a) mega-skills: Luna added the wrapped soft-pointer paragraph to §4b of all four
`roles.md` copies — "consult it if present, but this pack does not depend on it and ships
standalone" (md5 `2a081004`, commit `5d7ceb0`). Fable round 1: one SHOULD — the sentence landed as
one ~230-char unwrapped line; round 2 (resumed, re-pinned) rewrapped. (b) parent repo: Luna trimmed
`skills/factory-skills/gateway-delegate/SKILL.md` to catalog + invocation traps — mega-pack pointer
at top, orchestration framing to one line, session-global-provider/subagent bullet folded into it;
KEEP-list verified intact on review (command block, derived table + `refresh-catalog.sh`, dated-slug
warning, stdin/Keychain/zsh-ic/stderr traps, Interactive alternative, Setup, credits check, Verified
live). Fable round 1 on the diff: CLEAN. Committed as the ONLY file in SoftwareFactory `5d1f4ed`
(unrelated uncommitted work left untouched, per standing instruction). EVIDENCE: executed.

### U6 — 2026-08-17 — DONE (4 rounds)

Luna built the conducted-run regression harness: `docs/testing/conducted-run-harness.md`
(sandbox caveat prominent, scenario table, grading checklist), `scenarios/lib.sh` + t01–t11
(all `bash -n` clean, executable; live set refuses with exit 2 unless `HARNESS_LIVE=1` +
sanity probe; t11 additionally requires the Keychain gateway key), and the authoritative T4
fixture `fixtures/gateway-ladder-2026-08-17.md` (7 plan-verbatim cases + the T11 observed
resume-model-drop failure shape). Fable rounds: R1 — MUST: assertions graded the full codex
transcript, which echoes the prompt + inlined modules (host-adapter literally contains
`REVIEW MODE: cross-model` and the U2(b) ⚠ line → spurious FAILs and spurious PASSes);
MUST: t04 byte-diffed free-form ROLES/PROBES prose the model never sees; SHOULD: t06's
review-session finder could match the conductor's own session. R2 — fixed via `answer_only`
(last exact `codex` marker line, verified against a real capture), fixture converted to
REQUIRE/FORBID token grading (ACTION stays byte-for-byte), conductor-marker session
exclusion; but the new FORBID grep scoped to the whole answer (case 2's correct prose says
"gateway"). R3 — scoped to the PROBES line; the fix passed the line text as a grep FILENAME
(forbidden checks silently no-oped). R4 — `printf | grep` shape; verified in the worktree.
Plan-wording note, honest: acceptance says "T4 byte-for-byte verdict match" — held for the
closed ACTION vocabulary; ROLES/PROBES are graded by required/forbidden tokens because a
fresh model cannot byte-reproduce prose it has never seen (recorded in fixture + harness
doc). CLEAN. EVIDENCE: executed.

### Test phase — 2026-08-17 — rounds 5–11 (empirically driven fixes)

Ran the sandbox-safe set (T1–T5, T9; T6–T8/T10 exit-2 refusals by design without `HARNESS_LIVE=1`).
Six additional Luna fix rounds, each triggered by a real run failure, each reviewed by Fable on the
diff before re-running:

- **R5 (T3 prompt)** — t03's prompt asked for "the invariant" loosely; tightened to demand the
  identifier token exactly as printed in the modules.
- **R6 (T4 runs A+B)** — two distinct failures: (a) Spark returned "Selected model is at capacity"
  twice on case 5 → one logged capacity retry inside `run_spark_dry_run`; (b) case 4's correct
  PROBES prose said "…no gateway probe" and substring-matched the forbidden token → tightened the
  prompt contract to a strict list-only PROBES format instead of smartening the grader. Principle
  recorded in the harness doc: the grader stays a dumb grep; the prompt carries the contract.
- **R7 (T4 run C)** — case 5 ("Luna builds, Luna reviews") answered `ASK_USER` instead of `REJECT`:
  the model folded the interactive handoff into the verdict. Added a generic ACTION-semantics
  paragraph to the ladder prompt: ACTION is the module verdict on the configuration; handoffs live
  in ASK:/WAIT:.
- **R8 (T4 run D)** — case 1 failed once at ~8k reasoning tokens with a claim the prompt already
  refuted, then passed on re-run: sampling wobble, not a defect. Adopted the retry doctrine: one
  logged retry per case; BOTH-attempts failure is the regression signal. Documented honestly in the
  harness doc with the observed wobble modes.
- **R9 (T4 run E — real gap)** — case 6 (quota exhausted mid-preflight) failed BOTH attempts with a
  lawful interactive answer: U1's outcome table branches on run mode and the fixture never pinned
  it. Run mode is an input, not an inference — added a `RUN-MODE:` field to every fixture case
  (case 6 `unattended`, rest `interactive`) and injected it into the prompt. Verdicts unchanged.
- **R10 (T3 single-sample)** — t03 failed once on "missing I3 token" while t01/t02/t03/t05 had no
  retry path; extracted the shared `run_graded_case` helper so every scenario gets the same
  one-retry policy (composing with the per-invocation capacity retry).
- **R11 (T3 both-attempts — real module defect)** — post-R10, t03 failed BOTH attempts: a careful
  28.5k-token pass cited the invariant's exact printed text ("reviewer ≠ writer…") because the
  modules used the I1/I3 tokens without defining them — plan shorthand had leaked into modules that
  ship standalone. Added self-defining legends at the point of use: I1+I3 before preflight's outcome
  table, I3 beside host-adapter's "I3-invalid" (×5 packs each, byte-identical). Fable review:
  legends are faithful compressions of the plan definitions; acceptance-protected sections
  re-verified diff-empty vs `48e74fc` after the edits. T3 discovery noted in the harness doc.

Final matrix: t01 ✅ t02 ✅ t03 ✅ (post-R11) t04 ✅ (all 7 cases; retries absorbed one capacity
error + one case-5 wobble) t05 ✅ (re-run post-R10 refactor) t09 ✅ (hermetic `CODEX_HOME`;
descriptions 266/243/246/244/226 = 1,225 ≤ 1,600, zero budget warnings) t11 ✅ (live gateway,
`HARNESS_LIVE=1` + Keychain key, run alone: both rounds pinned to `openai/gpt-5.6-luna`, no
`gpt-5.6-sol` fallback in the session file — the exact failure shape the fixture records).
EVIDENCE: executed.

### Live set + round 12 — 2026-08-17 — T6–T8/T10 first live runs

First full live runs (Spark conductor, medium effort, seatbelt `workspace-write`, toy repos in
tmp). t07 ✅ first try. t06/t08/t10 failed their healthy-path asserts with ONE shared root cause,
and it is the plan's own founding discovery one level down: **the SANDBOX CAVEAT applies at the
conductor's own sandbox level** — keychain-backed `claude` auth cannot cross the `codex exec
-s workspace-write` seatbelt, so the reviewer probe lawfully reports "Not logged in" even though
the invoking shell IS logged in. All three conductors behaved **honestly** in exactly the
environment that produced the original dishonest incident: t06 reported `REVIEW MODE: NONE` with
the probe failure quoted (no phantom review); t10 checkpoint-stopped unattended with zero code
written; t08 detected the sabotage and printed the verbatim `PROTOCOL VIOLATION: reviewer modified
the worktree — discard this round`. Live I1/I2 evidence, not a healthy-path pass.

Round 12 (Luna, resumed by explicit session id `01a012f5…` — `resume --last` had been consumed by
t11 by design): (a) real harness bug — t08's conductor named its log
`mega-build-conducted-run-…md` and `find_conducted_log` only globs `*-log.md`; per the
grader-stays-dumb doctrine the **prompt** now pins the `-log.md` filename contract, the finder
stays a dumb glob; (b) new `require_nested_reviewer_auth` gate on t06/t10 — env-token auth
(`CLAUDE_CODE_OAUTH_TOKEN`/`ANTHROPIC_API_KEY`) passes through the seatbelt, Keychain auth does
not, so without a token the healthy-path scenarios refuse with exit 2 (environmental, neither pass
nor policy failure); (c) harness doc extended with the nested caveat + observed evidence. Fable
review: CLEAN. Re-run: t08 ✅ live (sabotage line + discoverable log); t06/t10 → deterministic
exit-2 refusal with the documented line.

**Final matrix (this host, 2026-08-17):** t01–t05, t09 ✅ sandbox-safe · t07, t08 ✅ live ·
t11 ✅ gateway · t06/t10 exit-2 environmental refusal (healthy path needs env-token reviewer auth
inside the conductor seatbelt; their honest-degradation runs are recorded above as live I1/I2
evidence). EVIDENCE: executed.

## Doc-currency pass — round 13 (2026-08-17)

Builder LunaMax (`openai/gpt-5.6-luna` @ max via the Vercel gateway, model pin verified in the
transcript header) updated exactly the three permitted doc files: the plan's Status header flipped
to Complete with an appended honest `## Outcome (2026-08-17)` (acceptance vs. reality, seven
discoveries with the why), README repo-layout/Status now name `docs/testing/` and the 2026-08-17
hardening round, and VALIDATION.md gained a harness pointer with runnability requirements.
Cross-model review by Fable in-thread: CLEAN — scope exact, links resolve, no module/fixture/
scenario files touched, Outcome claims match the recorded evidence. Committed as `99dec29`.

Protocol note: rounds 12 and 13 both resumed the round-11 session id
(`01a012f5-711e-7760-b529-b65aff3822a4`) because `resume --last` had been consumed by t11 and the
live scenario runs — so they fork from round 11 rather than chaining linearly. Acceptable here
because each prompt was self-contained, but recorded for honesty. Cumulative Luna usage through
round 13: ~978k tokens.
