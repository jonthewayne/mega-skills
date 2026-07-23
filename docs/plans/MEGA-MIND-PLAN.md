# Plan: `mega-mind` — the orchestrator that keeps the worker going

Date: 2026-06-17
Status: **BUILT (2026-06-18) — V1 (Approach A) authored & self-reviewed; not yet run end-to-end on a live plan.**
A fourth skill, additive to `mega-plan`/`mega-build`/`mega-review` (see
[SKILLS-UPGRADE-PLAN.md](SKILLS-UPGRADE-PLAN.md)). Skill: `mega-mind/SKILL.md` + `references/{preflight,
host-adapter, plan-selection, supervision-loop}.md`.

## North star

Automate the thing the user already does by hand: start a worker on a ready plan, and every time it stops —
which is almost always premature, not a real blocker — read what it asked, tell it *"the plan is ready, re-read
the skill, do all you can to finish it, keep going,"* and log the exchange. `mega-mind` is that supervisor.

## The honest framing — NOT reinventing `/goal`; it's the OUTER loop

`/goal` is a keep-going loop, and where it exists we **use it, not rebuild it.** But it decides for *itself*
when the goal is met or when it "needs input" — which is exactly the premature stop. It doesn't re-anchor
(re-read skill/plan), doesn't triage (real blocker vs. just-stopped), doesn't demand evidence before "done,"
keeps no learning record, dies with the session, and doesn't exist headless on Codex.

So, in the inner/outer-loop framing:
- **Inner loop** = `/goal` (Claude, headless) or the worker's own run — keeps going *within* a run.
- **Outer loop = `mega-mind`** — catches the inner loop's premature stops/exits, re-anchors, demands
  acceptance-criteria evidence, logs the Q&A thread, escalates only real blockers.

`mega-mind` **uses** the inner loop where it exists (Claude `/goal`), **provides** it where it doesn't (Codex
headless), and **adds** the four things `/goal` lacks (re-anchor · triage · evidence-gate · learning ledger).

## What the worker is

The worker runs **`mega-build` OR `mega-review`** (both supported; `mega-mind` picks which). The worker may
**`delegate`** the actual work to the other model (contextual — Claude→Codex / Codex→Claude); the convergence
reviewer flips to the opposite of whoever writes (already wired into `host-adapter.md`/`convergence-loop.md`).
Orchestrator and worker are the **same host** (Claude orchestrator → headless Claude worker; Codex → Codex).

## V1 = Approach A only (no deterministic-B fallback yet)

The mind is a **watched agent session** running the `mega-mind` skill, driving the worker via blocking
headless calls. It stays alive by **structure, not willpower**:
- **Blocking loop (event-driven, not polling, ~no idle token burn):** each `claude -p --resume` / `codex exec
  resume` **blocks until the worker's turn ends** — the worker stopping *is* the event that returns control. The
  mind doesn't poll or spin, and burns no tokens while blocked; it spends only a little per check-in (read →
  classify → nudge → narrate). The worker's own work is the bulk of the token cost (unavoidable). It detects
  "needs input" by **reading the returned message** (headless turns exit with their final output), then
  classifies just-stopped / claims-done / real-blocker.
- **Stateless-restartable:** all state (worker session id, plan path, cycle count, last status, the Q&A thread)
  lives in the **plan-log ledger**, not the mind's context. If the mind dies (rate-limit, sleep, kill, drift),
  relaunching `mega-mind` reads the ledger, **re-attaches to the worker by id, and continues losslessly.**
- **The mind does NOT use `/goal` (decided for V1).** A skill can't self-issue `/goal`, so wrapping the mind in
  it would force the user to type it (friction we're avoiding) for marginal gain — the blocking loop already
  keeps the mind busy almost continuously, the user is watching it narrate, and a death is a lossless relaunch
  from the ledger. The only residual risk is the mind drifting in the brief gap *between* cycles; if that proves
  annoying in real use, add a `/goal` wrap then (interactive `/goal` works on both hosts). Not in V1.
- **You are the final backstop:** the mind narrates live; if it goes quiet, relaunch (lossless via ledger).

Deterministic **Approach B** (a standalone loop *script*) is **out of scope for V1** — add only if A proves
flaky in practice.

## The loop

1. **Launch** the worker headless running `mega-build`/`mega-review` (with `delegate`/`auto` as resolved), and
   **capture its session/thread id into the ledger immediately.**
   - Claude: `claude -p "/goal <done-condition>. Run mega-build on <plan>…" --output-format json` → `session_id`.
   - Codex: `codex exec "Run mega-build on <plan>. Finish every acceptance criterion; don't stop." --json`
     → `thread_id` (from `thread.started`). **Never `--ephemeral`** (un-resumable).
2. Worker runs the inner loop; **stops** (almost always prematurely).
3. **Read** the worker's last message. **Classify:** real blocker (product / security / legal / payment /
   destructive / irreversible / genuinely-ambiguous → **escalate to the user**) vs. just-stopped (everything
   else). Almost always the latter.
4. **Narrate** one line to the mind thread *and* **append** to the ledger Q&A thread (`worker said → mind replied`).
5. If just-stopped: **resume** the worker with the nudge (re-anchor + objective):
   > *"Continuation, not a fresh start. Re-read the skill `<SKILL.md>`, the plan `<plan>`, and the log
   > `<-log.md>` (what's done) — they may have been compacted out. The plan is approved — don't re-litigate it.
   > Finish every unmet acceptance criterion, then pass the honesty gate. Keep going; only stop for a genuine
   > product/security/destructive/irreversible decision."*
   (Re-read-by-path defends against compaction; the objective re-assertion *is* goal mode on Codex.)
6. **Repeat** until: worker reports genuine done (→ hand to the honesty/verification gate — require evidence,
   don't trust "done"), a **real blocker** (→ user), or a **safety cap** (max nudges / repeated-identical stall
   → stop + summarize).

## Invocation — natural language; the skill builds the command

You say it loosely; `mega-mind` parses **mode** (build/review), **delegate** ("using/with the other model"),
and **commit** ("ship it"/"open a PR" → `auto`/`auto pr`), auto-detects the host, runs the **plan picker** if
you didn't name one, then **echoes the resolved command for a one-line confirm** before launching (catches a
misparse). Examples: "mega-mind build this using codex" → build + delegate→Codex + (reviewer flips to Claude);
"mega-mind review using codex" → review, Codex reviewer (already default in Claude).

### Command surface (each prompts the picker if no plan given)

| Command | Does |
|---|---|
| `mega-mind [build\|review] [plan] [delegate] [auto\|auto pr]` | Start/continue: open plan + log → resume worker id if present, else launch fresh → run the loop |
| `mega-mind resume [plan]` | Re-attach after the mind died — resume worker id from the ledger, continue |
| `mega-mind status [plan]` | Read-only peek: worker's last state, cycle count, Q&A tail (no driving) |
| `mega-mind stop [plan]` | Halt the loop; pause the worker's goal |

(Codex: `$mega-mind …`.) If no `build|review` on a fresh start, infer from plan status (Not started/In progress
→ build; already built → review) and confirm. `status`/`resume` with no worker id yet → say "no run yet" /
offer to start.

### Plan picker (full list, uncompleted on top)

Numbered table — `# · Status · Plan · Summary` — **all** plans, uncompleted (`Not started`/`In progress`/
`Planned`/`Draft`) sorted to the top (so a stale old one is visible, and a `Complete` one is still re-runnable).
Enter a number. (Reuses `plan-selection.md` with the full-list tweak.)

## Skill structure (additive, self-contained — mirrors the other mega-* skills)

`skills/mega-mind/SKILL.md` + its own `references/`:
- `preflight.md` (shared — host/agent detection).
- `plan-selection.md` (shared + full-list-uncompleted-on-top tweak).
- `supervision-loop.md` (new, mega-mind-specific): launch+capture-id, classify, nudge template, ledger/Q&A
  format, escalation taxonomy, caps, restartability, the host launch/`/goal` split.

Host-adapter split (the one thing that differs): **launch + goal** — Claude bakes `/goal <done-condition>` into
the worker launch prompt; Codex states the objective in the prompt and the mind loop is the goal-keeper. Resume
mechanics (`claude -p --resume` / `codex exec resume`) are the same family already used by the convergence loop.

## The ledger / Q&A thread (outer-loop substrate)

The mind owns an audit ledger in the plan's `-log.md`: run metadata (worker id, plan, branch, skill, mode,
delegate, started) + an ordered **Q&A thread** (per check-in: timestamp · worker message · classification ·
mind action · nudge sent · escalated? · next expected). This is **both** the mind's resume state **and** the
raw material for the outer-outer loop (learning). **Start simple — just capture it.** Wiring CE's
`ce-compound`/`ce-learnings-researcher` to propose skill improvements from a stack of logs is a **later,
human-approved** upgrade, not V1.

## Guardrails

- Never auto-answer product / security / legal / payment / destructive / irreversible questions → escalate.
- **Notify on escalation (rare = high-signal) — native path, no third-party service.** When the mind escalates
  a real blocker it does two things: **(1) pauses for input in its own thread** asking the one-line question, and
  **(2) fires a macOS notification** (`osascript -e 'display notification "<plan>: <question>" with title
  "mega-mind" sound name "Glass"'`).
  - The **pause-for-input** triggers the **native phone push** where the connection is live — Claude **Remote
    Control** (`inputNeededNotifEnabled` = "push when actions required") / Codex **ChatGPT-mobile** ("needs your
    attention"). You answer from the phone (or hop into the paired app to steer).
  - The **macOS notification** is the **reliable local alarm on both hosts**, independent of the phone link.
  - **Prereqs (user, not the skill):** **Claude** — Remote Control only needs to be on the **mind (interactive)
    session** (that's where escalation pauses-for-input fire; the headless worker never pushes directly). Either
    **type `/remote-control` first** in the mind session (harmless per-session enable; no-op if already on) or
    set **"Enable Remote Control for all sessions"** once via `/config`. **Codex** — QR-connect the Mac to
    ChatGPT mobile. A skill can't reliably self-issue `/remote-control`, so the user enabling it (per-session or
    via the global toggle) is the dependable path; mega-mind's preflight only verifies + reminds.
  - **Preflight verify-and-surface (harmless double-check):** mega-mind's preflight **checks** that push/RC
    looks enabled (e.g. the Claude push flags in `settings.json`) and **warns if it doesn't** — best-effort
    re-assert where the host allows, but it never blocks and never claims to have forced the interactive toggle.
    Cheap insurance against "RC quietly off again."
  - **Reliability note:** Claude's native push is solid once set up. **Codex's live link is fragile** (drops on
    sleep/network, buggy re-pair, no thread-start self-check), so on Codex treat the macOS notification as the
    dependable alarm and the phone push as best-effort; the deterministic Codex trigger is a **`PermissionRequest`
    lifecycle hook**. Optional Codex phone-reliable-without-a-third-party: an **Apple Shortcuts webhook**.
  - ntfy/Pushover are **not** used by default — only an option if you later want Codex phone-guaranteed and
    prefer not to use Apple Shortcuts.
- Prefer reversible assumptions; the mind **never edits code** — it watches, nudges, logs, escalates.
- Safety caps: max nudges per run + repeated-identical-stall detection → stop + summarize (the intentional stop).
- Never accept "done" without acceptance-criteria evidence (hand to the honesty/verification gate).
- Commit/PR only per the `auto` flag (default uncommitted); PRs target `dev`, never `main`.

## Decisions (resolved)

- Name: **`mega-mind`**. Worker = `mega-build` **or** `mega-review`. Orchestrator + worker = **same host**.
- **Outer loop over `/goal`**, not a replacement — use inner `/goal` on Claude, provide the loop on Codex.
- **V1 = Approach A** (watched mind session, blocking loop, ledger-restartable). **Mind does not use `/goal`**
  (loop + restart + user watching cover it; add a wrap later only if it drifts). Approach B (script) deferred.
- **`delegate` is contextual** ("the other model from the host") and works on **both** build and review;
  **reviewer = opposite model of the writer** (wired into the shared modules).
- **Natural-language invocation** → parse mode/delegate/commit → host auto-detect → plan picker → confirm line.
- **Plan picker = full list, uncompleted on top**; every subcommand prompts it if no plan passed.
- **Worker id lives in the ledger** → mind is stateless-restartable; resume by id, lossless.
- **Headless mechanics:** Claude `/goal` works headless + persists across `--resume`; Codex has **no** headless
  `/goal` (so the mind is the goal-keeper there); never launch the Codex worker `--ephemeral`; **always
  re-read-by-path in the nudge** (compaction). Verified against current docs (2026-06-17).
- **Outer-outer learning loop:** start simple (capture the Q&A thread); CE compounding is a later, human-approved upgrade.

## Build order

1. **Phase 0 — `supervision-loop.md`** (the core): launch+capture-id, classify, nudge, ledger/Q&A, caps,
   restartability, the host launch/`/goal` split.
2. **Phase 1 — `mega-mind/SKILL.md`**: natural-language parse → mode/delegate/commit → host detect → plan
   picker (full-list) → confirm → run the loop; the four subcommands (start/resume/status/stop). Self-contained
   `references/` (copy preflight + plan-selection, add supervision-loop). Iterate locally; install to both host
   skill dirs only once working.
3. **Phase 2 — verification:** dry-run on a real plan (start → worker stops → mind nudges → resume → done),
   confirm the ledger Q&A thread + live narration + lossless restart-from-ledger.

## Out of scope (V1)

- Deterministic **Approach B** loop script (add only if A drifts).
- Multi-worker parallelism (one mind + one worker first).
- CE compounding / `docs/solutions/` automation (capture logs now; wire later).
- A Codex **App Server** harness (the `turn/*` JSON-RPC path) — powerful, but not needed for V1; the headless
  resume loop covers it. Adopt if/when the desktop apps expose reliable cross-thread control.
