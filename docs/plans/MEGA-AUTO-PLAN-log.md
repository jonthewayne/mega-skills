# MEGA-AUTO-PLAN — build log

Skill: `mega-build` (host = Claude / Opus 4.8; cross-model reviewer = Codex / gpt-5.5). Branch `feat/mega-auto`
off `main` (workspace repo, main-only, no remote → build in place, uncommitted until asked). Plan:
[MEGA-AUTO-PLAN.md](MEGA-AUTO-PLAN.md) (build-ready, 4-round cross-model review).

## Gate 0 — A3 writer-adapter dogfood (the plan's designated first gate) — ✅ PASSED 2026-07-07

Proved the non-host CLI can **author** an on-disk artifact (not just review), both directions, with a
write-to-disk artifact contract. Findings (fed back into A3):

- **Codex as author** (Claude-host → Codex writer):
  `codex exec -m gpt-5.5 -c model_reasoning_effort=low -s workspace-write [--skip-git-repo-check] -C <dir> "<prompt>" < /dev/null`
  → wrote `PLAN-FRAGMENT.md` with exact content, exit 0. `-s workspace-write` is **required** to write;
  `--skip-git-repo-check` needed **only** when the target dir isn't a git repo (a worktree is one → normally
  unneeded); `< /dev/null` mandatory (else blocks on stdin).
- **Claude as author** (Codex-host → Claude writer):
  `claude -p --model claude-sonnet-5 --permission-mode acceptEdits "<prompt>" < /dev/null`
  → wrote the file, exit 0 — **but only with `acceptEdits`.** Without it, `claude -p` returns **exit 0 and
  writes nothing** (silent-empty trap), and can only write inside its own session's allowed working dir (the
  worktree). Run it with cwd inside the worktree.
- **Contract confirmed:** author writes the file; host re-reads it; stdout is a log, not the deliverable.
- **Load-bearing rule:** the adapter MUST assert the artifact exists + is non-empty after authoring — **never
  trust the exit code** (the Claude silent-empty case returns 0).

Gate outcome: the one true build-time unknown is resolved. Proceeding to implementation.

## Build phases (this plan)

1. **Feature A** — role config into `host-adapter.md` + `preflight.md` (all synced copies), writer-adapter spec,
   NL front-end, latest/high defaults; **remove `delegate`** across the pack.
2. **Feature B** — new `mega-auto/` skill (SKILL.md + references, reusing shared modules).
3. **Feature C** — dev-log fragment+rollup step in `finalize.md` (both copies).
4. **Docs** — README rewrite + per-SKILL.md role docs + invocation examples.
5. **Cross-model code review** (Codex) → finalize gates (grep-clean `delegate`, synced-copy hash-match).

## Phases 1–4 landed (2026-07-07)

- **Feature A** — new shared `roles.md` (role model, grammar, NL front-end, latest/high defaults, reviewer≠writer,
  delegate retired); `host-adapter.md` rewritten (writer adapter + reviewer, invocation-decision model);
  `preflight.md` §2b role resolution; `convergence-loop.md` + `plan-review-loop.md` reworded to role terms.
- **Feature B** — new `mega-auto/` skill (SKILL.md + `task-sizing.md` + `loop-runbook.md` + copies of all reused
  shared modules).
- **Feature C** — dev-log fragment step in `finalize.md` Gate 3.
- **`delegate` sweep** — removed as a flag across all SKILL.md + shared modules; only NL-synonym/retirement notes
  and the real `work_delegate_sandbox` Codex config key remain.
- **Docs** — README updated: five-skill framing, a **Roles** section with examples, `mega-auto` flow + command
  table, the loop, the dev-log, delegate-retired; architecture + install + status updated.

## Gate 2 — cross-model code review (Codex, resumed plan-review session) — round 1: 6 MUST + 4 SHOULD + 1 CONSIDER

All accepted; fixes applied. Highlights:
- **Host-native roles couldn't set model/effort** → host-adapter now an *invocation decision*: reviewers always a
  separate session; a writer runs in-thread only if CLI==host AND model/effort match, else via the writer adapter.
- **Reviewer opposite-CLI over-stated** → reconciled: opposite-CLI is the *default*, `reviewer≠writer` (CLI+model)
  is the hard rule, an explicit same-vendor reviewer is allowed + flagged (matches the user's Fable-plans/
  Opus-reviews ask).
- **mega-plan resolved planner but ignored it** → step 1 now routes drafting through the planner role/writer
  adapter; preflight CE note no longer claims the alt-CLI is "only for review."
- **mega-auto worktree ran before target known** → reordered to size + resolve target repo(s) → worktree (home
  repo first, two-stage create for full-plan repos).
- **mega-auto never forced PR** → step 7 invokes finalize Gate 4 as `auto pr` unless parked/hard-failed.
- **Dev-log rollup still conflicted under fan-out** → each finalize writes ONLY its fragment (mandatory run-id in
  the name); the `DEV-LOG.md` rollup is rebuilt by a single aggregator, never per-run.
- **Loop CAS wasn't a real command** → concrete git ref CAS (below).
- SHOULD: task-sizing readiness threshold defined; mega-build §1 header + preflight "CE-provided" wording;
  build-log verification evidence (this section).

## Gate 2 verification evidence

- **Mock-board dry-run (loop CAS)** — the dry-run **caught a real bug**: pushing `HEAD` to a claim ref no-op-
  succeeds for a second racer at the same SHA (both "won"). Fixed to a **unique claim commit** (`git commit-tree
  HEAD^{tree} -m "claim <id> <RUN_ID>"`) + braced push (`"${CLAIM}:refs/agent-claims/<id>"`, avoids the zsh `:r`
  modifier). Re-proven: two racers on one task → **exactly one create succeeds, the loser is rejected
  non-fast-forward**; owner recorded in the ref message; release+reclaim works; independent tasks claim in
  parallel.
- **Shared-module hash parity** — all 10 duplicated modules `1 unique` across their copies (preflight ×5,
  host-adapter ×5, plan-selection ×5, roles ×4, plan-review-loop ×4, finalize/convergence/stack-detect/
  plan-freshness/worktree ×3).
- **`delegate` sweep** — `grep -rin delegate` shows **no live-flag references** (only NL-synonym/retirement notes
  + the real `work_delegate_sandbox` config key).

## Gate 2 — code review rounds 2 & 3 → CONVERGED

- **Round 2:** 6/7 items CLOSED; 1 open (loop-runbook's GitHub-adapter example still showed the buggy `HEAD:`
  form) + 2 new (host-adapter had a stale absolute "reviewer is opposite CLI" line; README dev-log still said
  each run regenerates the rollup).
- **Round 3:** all three fixed (adapter example → CAS form + anti-`HEAD` warning; host-adapter reviewer wording →
  "opposite CLI by default or an explicit different model, never the writer's thread"; README dev-log →
  fragment-only, aggregator-owned rollup). **Verdict: plan-compliant and ready.** Codex independently re-verified
  shared-module hash parity and the never-main / integration-branch invariants.

## Finalize

- **Honesty gate:** acceptance criteria met for what this workspace can host — Feature A (roles + writer adapter,
  dogfooded), Feature B (mega-auto conductor), Feature C (dev-log fragments), delegate sweep, docs. **Deferred
  (stated in plan Status + README):** a live end-to-end `mega-auto` issue run + a real board drain — this
  main-only/no-remote workspace can't host them; the primitives underneath (writer adapter, CAS) are dogfood-proven.
- **e2e gate:** N/A (markdown skill authoring) — verification is the structural/non-image evidence above
  (dogfoods, hash parity, grep sweep), first-class per `finalize.md`.
- **Doc-currency:** plan `Status: Complete`, this log, README rewritten (roles + mega-auto + dev-log + loop +
  examples). No `skills/research/plans/` index exists to update; the workspace `docs/plans/README.md` is a
  different thread's file (out of scope). The `docs/dev-log.d/` fragment step is *authored*, not self-applied to
  this meta-build (the workspace has no dev-log convention yet).
- **Commit:** left **uncommitted** on `feat/mega-auto` — per standing instruction, commit only when asked.

**Build status: COMPLETE.** 5 skills (added `mega-auto`), roles layer, dev-log, delegate retired, docs current.
Landed as `2a12d9e` on `main`.

## Follow-on — `mega-auto setup` (the loop configurator) — 2026-07-07

Built the endorsed setup mode (was the one open item after mega-auto shipped): new `references/setup.md`
(interview → verify target repo → wire board + creds → emit scheduler → bounded dry-run) + `references/board-adapters.md`
(list-ready/claim/comment/close interface + GitHub Issues / Linear / self-hosted-fizzy defaults; claim is always
the git-ref CAS), `setup` mode wired into `mega-auto/SKILL.md`, README loop section + architecture updated.

Cross-model review (Codex): **2 rounds → ready.** Round 1: 4 MUST + 7 SHOULD — all fixed: repo-prereq gate
(remote + integration-branch≠main + claim-ref push probe) before emitting; airtight secret handling (values only
outside repo / by-name in artifacts / chmod 600 / never in prompt or log); honest split dry-run (CAS verified via
a *synthetic* ref, scheduler *emitted-not-executed*); deterministic idempotency keys; host-version-gated scheduler
instructions; `gh` prereq + REST fallback; Linear shapes verify-live; fizzy hosted-API confirm-at-setup. Round 2:
all CLOSED; nonce-suffixed the setup probe ref. Note: board integrations can't be **live-tested here** (no board/
creds/remote) — GitHub is the concrete path; the user runs the real dry-run once a board is chosen.
