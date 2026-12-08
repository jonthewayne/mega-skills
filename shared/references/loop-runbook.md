# mega-auto loop runbook (a host-native scheduled task — NOT a skill)

Draining a task board on a schedule is a **host-native scheduled task** (e.g. Codex Desktop's scheduled tasks),
not a portable skill: scheduling can't live inside a skill, and the loop's logic is thin. This runbook is the
**policy** the scheduled task follows; it calls `mega-auto` once per claimed task.

## What the loop does (mechanics only — no semantic judgment)

All "is this well-specified / auto-safe / how big" judgment lives in `task-sizing.md`, which `mega-auto` runs. The
loop is pure mechanics:

1. **List ready tasks** — only those bearing an explicit ready marker (label/column, e.g. `ready-for-agent`).
   Nothing else is ever picked up.
2. **Claim atomically (a real single-winner CAS — not label-flip-and-hope).** Label transitions are **not**
   atomic; two fires can both flip a label and both believe they won. Use remote-ref creation, which the git
   server makes atomic — exactly one racer's create succeeds:
   ```bash
   RUN_ID="$(hostname)-$$-<dispatch-timestamp>"       # unique per run; timestamp passed in at dispatch
   # A UNIQUE claim commit (unrelated history) — NOT HEAD. Pushing HEAD would no-op-SUCCEED for a second
   # racer at the same SHA (proven in the dry-run); an unrelated commit makes the loser a non-fast-forward.
   CLAIM=$(git commit-tree HEAD^{tree} -m "claim <task-id> $RUN_ID" </dev/null)
   # Brace the SHA so zsh doesn't eat ":r" as a modifier. Create-only succeeds for exactly one racer:
   if git push origin "${CLAIM}:refs/agent-claims/<task-id>" 2>/dev/null; then
     : # WON — the ref points at our claim commit; its message carries RUN_ID (ownership + stale-audit).
   else
     continue   # LOST (ref exists; our unrelated commit is a non-fast-forward) → skip this task.
   fi
   ```
   The `RUN_ID` is **required, never optional** (it's the commit message, so ownership + age are auditable from
   the ref). Move the board label to `agent-in-progress` only for human visibility — **the ref is the lock, not
   the label.** (Dry-run-proven: two racers on one task → exactly one create succeeds, the other is rejected
   non-fast-forward.)
3. **Respect the concurrency cap** — at most N in flight, counted from the **live claim refs**
   (`git ls-remote origin 'refs/agent-claims/*' | wc -l`), never from labels.
4. **Dispatch** `mega-auto "<task>"` per claimed task, in **auto mode** (worktree per task — the worktree module
   makes fan-out collision-free; one worktree each).
5. **On a parked / escalated run** (mega-auto block-labels a `not-ready` or decision-class task, or a plan fails
   to converge): leave the task labeled `blocked`, release its claim ref, and continue. Never block the loop.
6. **Stale-lock recovery** — a claim ref older than T with no live run is reclaimable: delete it
   (`git push origin :refs/agent-claims/<task-id>`) and re-list on the next pass.

## Board adapters

The adapter interface (**list-ready · claim · comment · close**) and the concrete defaults — **GitHub Issues**
(zero-setup), **Linear**, **self-hosted fizzy** — live in `board-adapters.md`. The **claim is always the unique
claim-commit git-ref CAS above**, board-independent (never a bare `HEAD:` push); the board only supplies *which
tasks are ready* + *where to comment/close*. `mega-auto setup` (`setup.md`) wires the chosen adapter interactively
and dry-runs the claim before you trust it.

## Scheduled-task prompt template (Codex Automations / Claude Desktop Routines)

Point a **local** scheduled task — Codex Desktop **Automations** (per-project, cron) or Claude Desktop
**Routines** (cron/interval, "Keep computer awake" on) — at a prompt like:

```
Follow skills/mega-skills/mega-auto/references/loop-runbook.md. List ready tasks
(label: ready-for-agent). For each, atomically claim it (git ref lock
refs/agent-claims/<id> with a RUN_ID; skip if the create fails), then run
mega-auto "<task text>" in auto mode, one worktree per task, cap 3 in flight
(count live claim refs, not labels). Park (leave `blocked`, release the ref)
anything mega-auto escalates. Recover claim refs older than 2h with no live run.
Each mega-auto writes its own docs/dev-log.d/ fragment; do NOT touch docs/DEV-LOG.md
from the loop — the rollup is rebuilt by the aggregator, post-merge.
```

## Guardrails

- **Never widen permissions** to drain faster; the scheduled task runs under the host's normal posture. On Codex
  that's the sandbox (`-s workspace-write`) — which is exactly what keeps each unattended `mega-auto` run from a
  permission-stall.
- **The scheduled loop never merges** — its initial `mega-auto` dispatches open PRs and retain their worktrees.
  Merge requires a later explicit Mega Auto landing continuation (`mega-auto/SKILL.md`) or another human policy;
  it is out of scope for board draining.
- Log what was **dropped** (skipped/stale/parked) so a silent partial drain doesn't read as "did everything."

## Verification (this plan)

This runbook ships with a **mock-board dry-run**: simulate two concurrent fires against the same ready task and
confirm exactly one wins the claim, the cap holds, and a stale lock is reclaimed. Draining **real** issues is a
follow-on, not part of this plan.
