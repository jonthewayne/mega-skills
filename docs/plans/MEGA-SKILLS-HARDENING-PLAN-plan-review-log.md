# MEGA-SKILLS-HARDENING-PLAN — cross-model plan-review log

Reviewer: **DeepSeek Pro (`deepseek/deepseek-v4-pro`), xhigh effort, via the Vercel AI Gateway**
(gateway use explicitly commissioned by the user for this review). Writer: Fable 5 (Claude host).
Loop per `plan-review-loop.md`. Reviewer session: `01a012ba-ee9c-74e3-a3fb-55e5392eaeb2`,
`codex exec -s read-only --cd <mega-skills-root>`, every round `EVIDENCE: executed` unless noted.

## Round 1 — 2026-08-17

10 findings (3 BLOCKER / 3 MAJOR / 4 MINOR). The reviewer read the plan **and** the on-disk
reference modules; two findings were factual errors it caught against the tree. Dispositions:

| # | Sev | Finding | Disposition |
|---|-----|---------|-------------|
| 1 | BLOCKER | U4 budget target unmeasurable ("fits the budget" is host-dependent) | **Fixed** — static targets: ≤300 chars per description, ≤1,600 total (from 3,649), CI grep check + runtime I7 acceptance + bisection fallback. |
| 2 | BLOCKER | T4 expected verdicts unstated — ladder untestable as written | **Fixed** — all 7 case verdicts embedded in the plan + fixture file `docs/testing/fixtures/gateway-ladder-2026-08-17.md` added to U6. |
| 3 | BLOCKER | U5 crosses repo boundaries with no ownership split | **Fixed** — delegate-side trim is a **non-blocking follow-up** in SoftwareFactory; mega-skills ships without it. |
| 4 | MAJOR | Rollout said "all five copies" for U3, but convergence-loop exists in 3 skills, plan-review-loop in 4 | **Fixed** — per-unit copy counts in rollout (U1/U2: 5; U3: 3+4; U4: 5; U5: 4). |
| 5 | MAJOR | I2 lacked a solo-vs-self-review glossary; "degradation" ambiguous | **Fixed** — glossary added: *self-review* = conductor-as-reviewer, always forbidden; *solo* = distinct same-model session, allowed only with recorded user approval; I2 scope extended to mid-run failures. |
| 6 | MAJOR | T3/T5 assertions not grep-able | **Fixed** — literal assertion strings specified (T5 exact mismatch line; T3 tokens). |
| 7 | MINOR | Plan claimed roles.md in all 5 skills — **mega-mind has none** | **Fixed** — U5 scope corrected to the four roles.md copies. |
| 8 | MINOR | "behavior-neutral" claim in U4 unfounded | **Fixed** — struck. |
| 9 | MINOR | Fixture provenance undated | **Fixed** — fixture named with capture date. |
| 10 | MINOR | I4 REVIEW MODE line lacked the solo-approval variant | **Fixed** — `solo (user-approved)` variant added to the literal format. |

## Round 2 — 2026-08-17

**First attempt failed and produced a new plan item:** `codex exec resume --last` without `-m`
resumed the session on `gpt-5.6-sol` via the gateway (stderr: "session was recorded with model
deepseek/deepseek-v4-pro but is resuming with gpt-5.6-sol") with filesystem tools unavailable —
`EVIDENCE: inferred`, round discarded. Retry with
`-m deepseek/deepseek-v4-pro -c model_reasoning_effort=xhigh -c model_provider=vercel`:
all 10 findings **RESOLVED** → **PLAN CLEAN**, `EVIDENCE: executed` (re-read the full edited plan,
verified on-disk reference file counts against its per-unit claims).

## Round 3 (delta) — 2026-08-17

The failed resume was folded into the plan as Why §6 + U2(d) (resume must re-pin `-m` + provider +
effort; the "simplest habit: pass just `--last`" sentence is wrong for non-default-model roles) +
T11. Delta review of only those additions: reviewer verified the "simplest habit" sentence and the
un-pinned gateway resume block **in all five host-adapter.md copies (MD5-identical)** and confirmed
coherence with I2 (I2 handles failures; U2(d) prevents a silent fidelity bug that is not a failure).
1 MINOR: acceptance line said "T1–T10 pass" while T11 was gating by placement — **Fixed** to
"T1–T11 pass". Otherwise **DELTA CLEAN**, `EVIDENCE: executed`.

## Outcome

Plan hardened over 3 effective rounds; final state **CLEAN**. The loop itself live-validated the
gateway-reviewer path (cross-vendor reviewer, read-only sandbox, evidence footers) and live-caught
one of the defects the plan now fixes (resume model drop, Why §6).
