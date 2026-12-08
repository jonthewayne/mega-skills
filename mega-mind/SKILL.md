---
name: mega-mind
description: "A per-project PM supervisor: watch your other interactive mega-build/mega-review sessions and keep them moving. Scopes to THIS project (sessions whose cwd is in this tree — never another project's), reads each worker's transcript off disk, classifies (working / hung-no-progress / stalled-under-/goal / claims-done / blocked / rate-limited-waiting / done-by-plan-Status) by log-growth not process-liveness, reports, and nudges a genuinely-stalled worker past a premature stop — Claude via send_message (you tap-approve, works from your phone), Codex via codex exec resume (programmatic). Never edits code. Use when the user says 'mega mind', 'watch my builds', 'PM my sessions', 'keep my workers going', or wants a thread that supervises other threads. Read-only by default (scope→read→classify→report); nudging is the gated add-on. Run it on a /loop for steady check-ins."
argument-hint: "[blank = one-shot report] [loop | loop:Ns = periodic check-ins] [status = read-only peek]"
---

# mega-mind — the PM that keeps your interactive workers going

The human nudge, automated — over **interactive** workers, not headless ones. The **PM** (this session, which
you watch) finds your other `mega-build`/`mega-review` sessions for **this project**, reads each one's transcript
off disk to see what it's doing, and when one **stalls at a premature stop** it proposes a nudge — *"the plan's
ready, re-read the skill, finish it, keep going."* It escalates + pings you **only** for a genuine
product/security/destructive/irreversible decision. The PM **never edits code and never drives a worker by id** —
it observes and messages.

This is the **outer loop** over `/goal`, the same triage brain as before — but it now **watches and messages
interactive workers** instead of *driving* a headless one. That single change removes all the headless pain:
the worker's permissions just prompt (no posture to author, no headless permission-stall), its real env/Chrome
are present, and you can *see* it run.

> **Reference modules.** Procedures live in this skill's own `references/` — read each as called for:
> `pm-loop.md` (the PM engine — the only mega-mind-specific one), plus the shared `preflight.md`,
> `plan-selection.md`, and `host-adapter.md` (carried by all four skills). Self-contained.

## Orchestration owner

Read `references/orchestration-owner.md` first. `mega-mind` is standalone-only. If invoked with a
`prism.caller-owned-workflow/v1` envelope, return a typed `capability_unavailable` handoff explaining that Prism
already owns supervision, then stop. Never create a second PM/controller beside Prism.

## What it is (and isn't)

- **It IS** a supervisor thread: scope to a project → discover that project's worker sessions → read their
  transcripts → classify → report → propose/send nudges → escalate real blockers.
- **It is NOT** a headless driver. The workers are **ordinary interactive `mega-build`/`mega-review` sessions you
  run under `/goal`** in their own threads. The PM doesn't launch or own them; it watches and nudges them.
- **Read-only is the safe core** (scope → read → classify → report) — no approval, no risk. Nudging is the only
  side-effecting step, and on Claude it's human-gated (you approve each one, from your phone).

## Modes & natural-language invocation

You say it loosely; the skill resolves the command:

| Command | Natural phrasing | Does |
|---------|------------------|------|
| `mega-mind` | "mega mind" / "watch my builds" / "how are my workers doing?" | **One-shot pass:** scope → discover → read transcripts → classify → **report**, and propose a nudge for any stalled worker. |
| `mega-mind loop` · `loop:Ns` | "keep an eye on them" / "check in every few minutes" | **Wrap the pass in `/loop`** — re-check on an interval, report only what changed, nudge new stalls, escalate new blockers. The steady supervisor cadence. |
| `mega-mind status` | "just peek, don't nudge anything" | **Read-only:** the same scope→read→classify→report pass with **no nudge proposals** — pure situational awareness. |

There's no `build`/`review`/`auto`/`watch`/`adopt`/`resume`/`stop`/`bypass` anymore — those were the
headless-driver's flags. The PM doesn't launch workers (so nothing to `build`/`auto`/`bypass`), and an
interactive worker needs no `adopt`/`resume`/`stop` (it's already yours to steer). **Auto-detect the host**
(preflight) and just run.

> **The lone true-unattended escape hatch (kept, one line).** If you must walk away from the machine entirely
> with no session to watch, headless `claude -p --resume <id>` / `codex exec resume <uuid>` still works — it just
> carries all the headless friction this redesign removed, so it's the rare case, not the model (`pm-loop.md`).

## 0. Preflight

Run the generic portions of `references/preflight.md` — detect the host, read/refresh the machine cache, check
CE + gstack, compaction and notification readiness, and — **critically for the PM** — the **PM permission
posture (§9): supervised + read-only
allow-list.** The PM **must run supervised** (`acceptEdits` or ask mode), **never `auto`/`bypass`**, because the
Claude nudge (`send_message`) is *disabled in unsupervised mode* (verified live). Give it the **read-only
allow-list** (read Bash commands + `mcp__ccd_session_mgmt__list_sessions` / `…__search_session_transcripts` +
`additionalDirectories: ["~/.claude/projects","~/.codex/sessions"]`, **no** write/edit perms) so reads run
silently and the *only* prompt left is the nudge you want to approve. If that posture isn't set, **say so and
route it to the user — never self-grant.** (This is a config heads-up, not the old hard gate — a missing posture
just means the PM prompts more, it doesn't stall a headless worker.)

Do **not** probe a provider during startup preflight: no worker or nudge transport has been selected yet. After
discovery/classification, and only immediately before the first approved action whose transport actually invokes
`codex exec` or `claude -p`, derive its exact launch spec and run `preflight.md` §5. Skip provider presence/auth/
inference checks for `status`, a pass with no actionable nudge, and Claude `send_message` (the connected session
tool, not a spawned provider CLI).

## 1. Run the PM loop

Run `references/pm-loop.md`:

1. **Scope to this project** (§1) — resolve the workspace root; in-scope = sessions whose `cwd` is in this tree
   (worktrees via `git --git-common-dir`; trailing-slash boundary). Other projects are never in scope.
2. **Discover** this project's worker sessions (§2) — Claude `list_sessions` cwd / Codex rollout cwd. No registry.
3. **Sample cheap signals, then read only on a transition** (§3/§4a) — `stat`/`git` deltas per worker first; read
   a transcript tail off disk **only when a signal flags a state change** (universal, read-only, no approval).
4. **Classify** (§4) — working / **hung-no-progress (alive but log static > T_hang, no limit → interrupt +
   relaunch, §4a)** / stalled-under-`/goal` / claims-done / blocked / **rate-limited (real provider limit → wait
   for reset, don't nudge)** / done (plan `Status` is the authoritative done signal; never nudge a `Complete`
   plan). **Progress is judged by log growth + file changes, never by process-liveness (§4a).**
5. **Report** (§5) — a short per-worker digest into this thread; then, for a genuinely-stalled worker only,
   **propose the nudge** (send default / write your own / skip). Claude: `send_message`, you tap-approve (works
   from your phone — verified). Codex: `codex exec resume`, programmatic — *two open items to confirm first
   (`pm-loop.md` §5): clean continue vs. fork on an idle interactive session, and the live `turn/steer` invocation.*
6. **Escalate + notify** (§6) — only for a real blocker: macOS notification + a pause-for-input that phone-pushes.
7. **`/loop`** (§7) if `loop` — re-check on an interval, surface only what changed.

## Guardrails

- The PM **never edits code** and **never drives a worker by id** — it watches, reports, nudges, escalates.
- **Project isolation is by path** — the PM acts *only* on sessions whose `cwd` is inside its workspace tree.
  Multiple project PMs run concurrently with zero overrun (disjoint scopes).
- **Supervised, read-only posture is the human's** — the PM never self-grants, never widens its own permissions,
  never edits permission/sandbox settings. Read-only allow-list in; no write/edit perms.
- **Never auto-answer** product / security / legal / payment / destructive / irreversible questions → escalate +
  notify. Prefer reversible assumptions for everything else → a plain "keep going" nudge.
- **Plan `Status` (committed) is the authoritative done signal** — never nudge a `Complete` plan; verify a
  "claims-done" worker against its acceptance criteria, don't trust the chatter.
- **Custom nudges** — every proposed nudge offers default / write-your-own / skip, so it doubles as a steering
  channel, not just a "keep going" button.
- Additive skill — it **observes + messages** `mega-build`/`mega-review`; it doesn't modify them.
