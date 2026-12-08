# Shared module: the PM loop (mega-mind core)

The supervisor's engine. The **PM** (this interactive session, which the user watches) **observes** other
sessions — ordinary **interactive** `mega-build`/`mega-review` workers running under `/goal` — by reading their
transcripts off disk, classifies each, **reports**, and (when authorized) **nudges** a genuinely-stalled worker
back into motion. The PM **never edits code and never drives a worker by id**; it watches and messages. It is the
human nudge, automated — but now over *interactive* workers, which sidesteps all the headless fragility (the
worker's permissions just prompt, its real env/Chrome are present, you see it run live).

> **Read-only is the safe core.** Steps 1–4 (scope → discover → read → classify → report) **never touch another
> session** and need no approval — that alone is useful and risk-free. Step 5 (nudge) is the only side-effecting
> step, and on Claude it is human-gated by design.

## Roles

- **PM** = the interactive session running this skill. It must run **supervised** (`acceptEdits` or ask mode) —
  **not** `auto`/`bypass`, because the Claude nudge (`send_message`) is *disabled in unsupervised mode* (verified
  live: the call errors *"requires user approval and is unavailable in unsupervised mode"*). Give it the
  **read-only allow-list** from `preflight.md` §9 so reads run silently and the *only* prompt left is the nudge.
- **Worker** = an ordinary **interactive** `mega-build`/`mega-review` session under `/goal` (Claude *or* Codex)
  that the user (or another PM run) started. The PM does not launch it — the user runs `mega-build … ` under
  `/goal` in its own thread, and the PM finds it.

## 1. Scope to THIS project (the isolation guarantee — works on both harnesses)

A **project is a path subtree.** Resolve the PM's own workspace root once, on startup, and only ever act on
sessions whose `cwd` is inside that tree. Everything else — including other projects' sessions — is **never in
scope and never touched.** Two same-machine project PMs therefore run concurrently with **zero overrun**; each
literally can't see the other's sessions as in-scope.

**Resolve `ROOT` deterministically** — you run the PM *from the workspace root*, so prefer that, and only fall
back to git when it's ambiguous:

```bash
# 1. Default: the PM's own launch cwd IS the project root (you start `mega-mind` from the workspace root).
ROOT="$PWD"
# 2. Guard the "workspace root that is itself a repo with nested repos inside" case: if $PWD sits
#    INSIDE a nested repo (e.g. you launched from a nested repo dir), walk UP to the outermost dir that carries the
#    workspace marker — the AGENTS.md/CLAUDE.md that names the workspace and lists the nested repos — and use
#    that as ROOT, so the PM sees workers in the workspace root AND in every nested repo.
d="$PWD"; while [ "$d" != "/" ]; do
  if grep -ql "separate nested repos" "$d/AGENTS.md" 2>/dev/null; then ROOT="$d"; break; fi
  d="$(dirname "$d")"
done
# 3. If the invocation passed an explicit root, that always wins. Echo the resolved ROOT before scoping so a
#    mis-resolution is caught on the spot.
```

The point is a **single, predictable ROOT** the user can see and correct — not a `--show-toplevel` that silently
returns `api/` and makes the PM miss `client/` and `db/`.

A candidate session at `cwd=C` is **in scope** when any holds:

- `C` is `ROOT` or under `ROOT/` (exact prefix with a **trailing-slash boundary** so `myproject/` never matches
  `myproject-archive/`);
- `C` is a **worktree** of a repo under `ROOT` → `git -C "$C" rev-parse --git-common-dir` resolves back to a
  `.git` under `ROOT` (covers worktrees living anywhere on disk). **This is exactly how the PM sees `mega-build …
  worktree` slice workers:** each `slice:<repo>` worker's cwd is its repo-worktree path
  (`<container>/<slug>/<repo>`), which git-common-dir resolves to the nested repo under `ROOT` — so one plan → N
  slice workers all surface as **one project** the PM watches (the native session picker can't group them). Note
  the container root `<container>/<slug>/` is a copied-`AGENTS.md` "mini-workspace" but **not itself a worktree**,
  so only the per-repo worktree cwds resolve — which is why slice workers launch from the repo-worktree dir
  (`worktree.md` §3/§8).

Verified harness-agnostic: **Claude** `list_sessions` returns each session's `cwd`; **Codex** rollouts carry
`session_meta.payload.cwd`; `git --git-common-dir` is the same on both. **Two filters, in order:** (1) *my
project?* (the path test above) → (2) *watch-eligible build thread?* (under `/goal` + a plan whose `Status` is
`In progress`). Only sessions passing both are candidates for a nudge.

## 2. Discover this project's worker sessions

- **Claude:** `mcp__ccd_session_mgmt__list_sessions` → filter to in-scope `cwd` (step 1). Each entry gives the
  session id + cwd + a recency signal. (You can also list on disk: `~/.claude/projects/<cwd-slug>/*.jsonl`, but
  the tool already carries cwd, so prefer it.)
- **Codex:** the rollouts dir `~/.codex/sessions/YYYY/MM/DD/rollout-*-<uuid>.jsonl`; read each file's
  `session_meta.payload.cwd` and filter to in-scope. **Skip `--ephemeral` workers** — they don't persist a
  rollout, so there's nothing to read (and nothing to nudge by id).

The PM **auto-discovers** — there is **no registry file to maintain.** The harness session list + each plan's
committed `Status` are the source of truth, and both already exist. *(Optional* glanceable dashboard:
`<ROOT>/ACTIVE-SESSIONS.md`, **gitignored**, at the workspace root so worktrees of the nested repos don't
multiply it. Session ids are ephemeral / machine-local / personal → **never committed.**)*

## 3. Read each worker's transcript off disk (read-only — no approval, universal)

This is the watch mechanism, and it works **identically on both harnesses** and needs **no permission from the
worker** — you're just reading a file the harness already wrote:

- **Claude:** `~/.claude/projects/<cwd-slug>/<session-id>.jsonl` (the `additionalDirectories: ["~/.claude/projects"]`
  in the PM's allow-list lets these reads run silently). **`<cwd-slug>`** = the cwd with `/` → `-` (so
  `/Users/you/Projects/myapp` → `-Users-you-Projects-myapp`); **`<session-id>`** = the id from
  `list_sessions` **with its `local_` prefix stripped** (the tool returns `local_<uuid>`; the file on disk is
  `<uuid>.jsonl`) — verified live.
- **Codex:** `~/.codex/sessions/YYYY/MM/DD/rollout-*-<uuid>.jsonl`
  (`additionalDirectories: ["~/.codex/sessions"]`).

**Cheap signals FIRST, tail read only on a transition (§4a).** Compute the `stat`/`git` deltas (§4a) before
touching a transcript; read the **tail** (the last turn or two — never the whole file) **only when a signal flags
a state change** (a new stop, a suspected hang, an ETA reached). A steadily-growing worker needs no tail read at
all — that's the token discipline. `mcp__ccd_session_mgmt__search_session_transcripts` is a faster way to pull a
session's recent content on Claude when you do need it. The plan's committed `Status` (in the repo, not the transcript) is the authoritative done signal — read
it from the plan doc, not inferred from the chatter.

## 4. Classify each worker

| Class | Signal (from the transcript tail + the plan `Status`) | PM action |
|-------|--------------------------------------------------------|-----------|
| **working** | **positive progress since the last check** — the transcript/log is growing with **substantive events** (new tool calls, test output, model reasoning) and/or file **content** is changing. NOT merely new bytes, a heartbeat line, or "turn open / process alive" (§4a). | **report only — do not nudge.** It's making progress. |
| **hung / no-progress** | alive (turn "open", process running) but **produces nothing** — transcript/log **static** (no new substantive events), **no file-content change** for > `T_hang` (~10–15 min), **no provider limit** (so *not* cooling-off), **not** a clean stop. `T_hang` silence = ***suspected*-hung → corroborate** (a 2nd silent window / no child CPU·I·O) **before confirming** (§4a). | **surface with evidence (alive Xh · log static Ym · 0 changes) — never call it "working", never wait (no reset is coming), never plain-"keep going".** On *confirmed* hung: interrupt + relaunch (confirm the process tree exited first), then verify output resumes (§4a). |
| **stalled-under-`/goal`** | under `/goal`, plan `Status: In progress`, but the turn **ended** at a premature stop (no real question, work unfinished) | **the genuine nudge case** → step 5 |
| **claims-done** | says it finished, but plan `Status` is still `In progress` | **report + verify** — point the user at the acceptance criteria; don't nudge "keep going" and don't trust "done" without the `Status` flip |
| **blocked-on-a-question** | the worker is asking a real product / security / legal / payment / destructive / irreversible / genuinely-ambiguous question | **escalate + notify** (step 6) — do **not** auto-answer, do **not** send a generic "keep going" |
| **rate-limited / cooling-off** | a **model-provider** usage/rate limit in the tail — Anthropic/OpenAI quota / plan-limit / "resets at 1:56 AM" / "try again in ~3.5h" — from the worker's model **or** a model it delegates to (a Codex `builder` a Claude worker invokes). **A bare `429` with no provider/quota/reset corroboration is NOT this** (likely the app under test or an unrelated API). | **WAIT — do not nudge, do not escalate** → §5a: attribute the limited model, wait for *its* reset, notify **once**, then **probe by attempting a resume** (auto on Codex, one tap on Claude). |
| **done** | plan `Status: Complete` (or a finished synonym) | **never nudge.** Drop it from the watch set. |

**Done / false-positive discipline (don't nudge a thread that finished):**
- **Plan `Status` is authoritative** — `mega-build` sets `Complete` at sign-off. `Complete` → never nudge, full
  stop.
- Watch-eligible = under `/goal` **and** plan `Status: In progress`. A plan that was never started, or already
  `Complete`, is out of the nudge set even if a session is open on it.
- The **transcript tail** separates *final-summary/done* (verify, don't nudge) from *blocker question* (escalate)
  from *stopped mid-work* (the real nudge). Read it; don't pattern-match on a single keyword.
- A **provider-attributed rate-limit / quota / reset signal** in the tail is **cooling-off, not a stall** — never
  nudge it (the worker literally can't proceed); wait for the reset and probe-resume (§5a). (A **bare `429`** with
  no provider/quota/reset corroboration is **not** this — likely the app under test — so don't park on it.) This
  is the single most common way a naive "keep going" nudge wastes everyone's time.
- On Claude, the **human approval of the nudge is the final false-positive backstop** — a misclassified "stalled"
  still can't fire without your tap.

## 4a. Progress ≠ liveness — the cheap hang detector (run this FIRST, it's near-free)

**Process-alive is not progress.** A model call can hang: the process stays alive, the turn stays "open," but it
produces *nothing* — no reasoning, no tool calls, no log growth, no file changes — for hours, with **no error and
no rate-limit** (a silently-hung model call). Trusting liveness (or "turn still open") as progress is the single
worst PM mistake — it leaves a dead worker sitting for hours (a real incident: alive 6h34m, log untouched ~6.5h,
zero files changed, and the PM called it "working"). Guard it with a **cheap, token-light** signal computed
**before** any transcript-read or reasoning.

Per worker, per tick, compute vs the last tick (store the tiny fingerprint in the PM's in-thread state, §8):
- **transcript growth** — `stat` the worker's `.jsonl` **mtime + size** (`stat -f '%m %z'` / Linux `-c '%Y %s'`),
  **and** cheaply confirm the new bytes are a *substantive* event (a model/tool/output record) — not a
  heartbeat/metadata line — so write-noise can't mask a hang.
- **file changes** — a **content fingerprint**: hash of `git -C <cwd> status --porcelain -z` **plus `git diff`
  (the actual patch)** plus untracked files' `stat` (mtime+size) — *not* a line count or `--shortstat` total, so an
  in-place same-size edit (or a growing untracked file) still moves the hash. (Transcript growth is the **primary**
  signal — a producing agent emits events constantly; the file fingerprint is the corroborator.)
- **process alive?** — only a tiebreaker; **alive + not-growing = the hang**, not health.
- **first sight (no prior tick to delta against):** use the transcript's **mtime age** + process state as the
  baseline — if it's *already* older than `T_hang` on the very first observation, inspect the tail immediately
  (else a PM started mid-hang would sleep another `T_hang` on an already-dead worker).

Classify by these signals FIRST, spending tokens on the tail only when a signal demands a decision. **Precedence,
not a timing race (this is the incident bug):**
1. **A corroborated provider usage/limit error in the tail → cooling-off (§5a)** — regardless of how long the
   reset is (a reset can be *shorter* than `T_hang`). An attributable limit **always** wins: it's the only
   legitimate "alive but not producing" state. **Never infer cooling-off from silence alone** — no limit evidence,
   no wait, or a silent hang becomes an *infinite* wait.
2. **Silence with NO limit evidence, past `T_hang` → *suspected*-hung.** Do **not** kill on the timer alone — a
   compile / test suite / large download / migration can legitimately emit nothing for 10–15 min. **Corroborate
   first:** a **second silent window**, OR no child-process CPU/I·O on the spawned pid (`ps`/activity), OR the last
   tool context implies output was due. Only a *corroborated* suspected-hung → **confirmed hung / no-progress**
   (§4 → interrupt + relaunch: confirm the old process tree exited, then positively verify output resumes).
3. **Growth (substantive)** → **working**; cheap-check again next tick (no transcript slurp).
4. **Turn cleanly ended at a premature stop** → **stalled-under-`/goal`** (nudge, §5).

**Positive-verify after any relaunch/resume:** confirm output *actually resumes* (the log grows within a couple
minutes) rather than assuming the relaunch took — the same liveness≠progress trap applies to the restart.

**Token efficiency falls out of this:** the per-tick check is a couple of `stat`/`git` calls — **near-zero
tokens**, no transcript re-read, no re-reasoning. A steadily-producing worker costs almost nothing to confirm; a
hang is *detected* by the cheap static-mtime signal, not by expensive re-analysis. Only a state **change** (new
stall, suspected hang, ETA reached) "costs" a tail-read + a decision. (And if **every** watch-eligible worker is
cooling-off *with a known reset ETA*, lengthen the whole `/loop` cadence to the nearest ETA — a long sleep —
instead of ticking tight; §7. With no watch-eligible workers at all, use the ordinary idle cadence or stop the
loop — there's nothing to anchor a sleep to.)

## 5. Report — and, when authorized, nudge

**Always report first** (the read-only core). For each in-scope worker, a 1–3 line digest into the PM thread:

1. **Which worker / plan** — session id (short) + plan slug + cwd (so you can tell `api` from `client`).
2. **State** — working / **hung-no-progress** / stalled / claims-done / blocked / **rate-limited** / done, with
   the one-line evidence (for hung: `alive Xh · log static Ym · 0 changes`; for rate-limited: `<model> · reset ~ETA`).
3. **Proposed action** — none (working/done), **interrupt+relaunch (confirmed hung)**, **wait (rate-limited)**,
   nudge (stalled), verify (claims-done), or escalate (blocked).

Then, **only for a `stalled-under-/goal` worker**, propose the nudge — **plus** the one explicit exception: a
**cooldown-probe resume** for a rate-limited worker whose window has reopened (§5a step 4), which uses this same
nudge mechanism + gate. No other class fires it. This is the one side-effecting step, and it is **per-harness** —
and this is where Codex wins:

| | **Claude worker** | **Codex worker** |
|---|---|---|
| Nudge mechanism | `mcp__ccd_session_mgmt__send_message` (target = the worker's session id) | The subscription-only `"$CODEX_BIN" exec resume <uuid> "<nudge>"` wrapper below (or app-server `turn/steer` on a live session under the `codex remote-control` daemon) |
| Human gate? | **Always confirms** (and is *disabled* in auto/bypass mode) — by design | **Programmatic — no gate** → the PM nudges autonomously |
| Approve remotely? | **Verified working (2026-06-26):** the confirmation renders on the **mobile app** and is approvable from the phone; the message delivers. (Needs Remote Control on; `inputNeededNotifEnabled` for the push.) → **you approve each nudge from your pocket.** | The worker surfaces blockers to ChatGPT-mobile and you continue remotely — also closes the loop. |

> **Codex nudge — resume vs. steer (verified against the app-server protocol, 2026-06-27).** There are two
> mechanisms, by worker state:
> - **Idle / stalled worker (the common nudge case):** after the demand-driven probe, run
>   `env -u OPENAI_API_KEY -u OPENAI_BASE_URL "$CODEX_BIN" exec resume <uuid> -c model_provider=openai "<nudge>"`.
>   This maps to the
>   protocol's `thread/resume`, which **continues the same thread — it does NOT fork** (a running thread is
>   *rejoined*; an idle one is loaded-from-disk and continued — same thread id, same rollout file, so the PM's
>   off-disk watch keeps working). `thread/fork` is a *separate* method (`codex fork`) that makes a new thread, so
>   you'd only fork on purpose. Flag note: `exec resume` **rejects `-C`/`-s`** (cwd/sandbox — round-1-only) but
>   **does accept** `-c <key=value>`, `-m <model>`, and `--dangerously-bypass-approvals-and-sandbox`; pass just
>   the uuid + nudge unless you mean to override.
> - **Live / mid-turn worker (active steer): the app-server `turn/steer` method.** Start the daemon with
>   `codex remote-control start`, then send JSON-RPC over its control socket (`codex app-server proxy`, or
>   `--listen ws://…`/`unix://…`): `{"method":"turn/steer","params":{ "threadId", "input":[…UserInput], "expectedTurnId" }}`
>   → `{ "turnId" }`. **Constraints:** it needs an *active* turn (the `expectedTurnId` precondition fails
>   otherwise — so it's for a live turn, not an idle stop), and `review`/`compact` turns are **non-steerable**.
>   `thread/inject_items` is a quieter alternative (append items to the thread's model-visible history).
>
> So the Codex nudge **is** continue-not-fork and **is** programmatically autonomous for the stalled-worker case
> (`exec resume`); the live `turn/steer` path is also concrete but only applies mid-turn. *(Also exposed by the
> daemon: `thread/goal/set|get|clear` — programmatic goal control — and `thread/list|read|search|turns/list`, an
> alternative to reading Codex rollout files off disk for the watch step.)*

**Custom nudges — the nudge doubles as a steering channel.** When the PM proposes a nudge, offer
**send default / write your own / skip** (via `AskUserQuestion`, "Other" = free text). So you can send the plain
"keep going" *or* steer ("skip the e2e gate, just commit" / "the auth approach changed, re-read §3"). Default
nudge text (re-anchors against compaction — reference by path, don't re-paste):

```
Continuation, not a fresh start. Re-read (compaction may have dropped them): the skill <…/SKILL.md>, the plan
<…plan.md>, and the run log <…-log.md> (what's done). The plan is approved — don't re-litigate it. Finish every
unmet acceptance criterion, then pass the honesty gate. Keep going; only stop for a genuine
product/security/destructive/irreversible decision.
```

(No circuit-breaker / permission-wall clause here — the worker is **interactive**, so a permission prompt just
waits for the user at its own keyboard; it doesn't spin. That whole headless failure mode is gone.)

## 5a. Rate-limited / cooling-off workers — WAIT, don't nudge (absorb the "keep going" for the user)

A worker — or a model it delegates to (a Codex `builder` invoked from a Claude worker, and vice versa) — can hit
a **usage / rate limit** mid-run. The tail shows a limit/quota/`429` error, usually with a **reset time**
("resets at 1:56 AM" / "try again in ~3.5h"). (Limit exhaustion is partly a *spend* problem, not only a waiting
problem — the worker skills' `roles.md` §4a documents per-role cost tiering.) This is **not** a stall (don't nudge) and **not** a decision blocker
(don't escalate) — it's a **timed wait**. Handle it so the user never hand-types "keep going" after a limit again:

1. **Detect + attribute — never on a bare `429`.** Only cooling-off when the limit is **attributable to a model
   provider** (Anthropic/OpenAI usage-limit / quota / plan-limit / reset-time language) — from the worker's own
   model **or** a model it delegates to. A rate-limited **Codex builder** blocks a Claude worker → wait on
   **Codex's** reset, not the worker's. A bare `429` with no provider/quota/reset corroboration is likely the app
   under test — don't park on it.
2. **Record a cooldown *episode*.** Key it by **worker + limited provider/model + reset-window / error
   fingerprint**, and store **`cooldown_until`** (the reset ETA if given; else a short default probe interval) in
   the PM's **in-thread working state** (no file — §8). "Notify once" is scoped to this episode key. (A PM restart
   loses the state and may re-notify the same episode once — acceptable.)
3. **WAIT — don't nudge, don't escalate, don't re-notify.** Notify **once** for the episode: *"Worker X is
   rate-limited on `<model>`; waiting for reset (~`<ETA>`). I'll resume it then — no action needed **during the
   wait**."* Never re-ping every tick.
4. **Probe by ATTEMPTING a resume — a stalled transcript won't change on its own.** You can't observe the limit
   clearing by re-reading a stopped worker; the only clearing signal is *trying*. At `cooldown_until` (and, with
   no ETA, at bounded probe intervals): **first re-classify** — re-read plan `Status` + the tail; if it's now
   `Complete`, `working`, or `blocked-on-a-question`, **cancel the cooldown** (never resume a finished or
   human-steered worker) — then **attempt the resume** (the step-5 nudge). If the attempt hits the **same limit
   again**, extend `cooldown_until` and keep waiting; don't spam.
5. **The resume respects the normal nudge gate.** **Codex** worker → programmatic resume, **zero-touch**.
   **Claude** worker → the resume raises the usual **one approval prompt at the reset moment** (surfaced to your
   phone) and resumes **only after you approve** — *not* "no action needed" for the resume itself; only the
   *waiting* is no-action. Either way the PM absorbs the wait; Codex additionally removes the tap.

The PM **absorbs the wait**: one heads-up with an ETA, no babysitting, and the worker resumes (auto on Codex, one
tap on Claude) when the window reopens — instead of you hand-typing "keep going" hours later.

## 6. Escalate + notify (rare = high-signal)

Only for a **blocked-on-a-question** worker (a genuine product / security / legal / payment / destructive /
irreversible / ambiguous decision). The PM:

1. **Fires a macOS notification** (reliable local alarm, both hosts):
   `osascript -e 'display notification "<plan>: <one-line question>" with title "mega-mind PM" sound name "Glass"'`
2. **Pauses for input in the PM thread**, surfacing the worker's actual question — which triggers the native
   **phone push** where remote access is on (Claude Remote Control `inputNeededNotifEnabled` / Codex
   ChatGPT-mobile). You answer from the phone; the answer becomes a **custom nudge** (step 5) back to that worker.

Never auto-answer those classes. For everything reversible, a plain "keep going" nudge is enough.

## 7. `/loop` — periodic check-ins (the steady cadence)

The PM is most useful **on a `/loop`**: wrap the scope → discover → read → classify → report (→ propose-nudge)
pass in `/loop` so it re-checks every interval and surfaces what changed. Between passes it's idle (no token
burn). Each loop tick:

1. Re-run steps 1–4 **cheap-signal-first** (§4a): the `stat`/`git` deltas per worker come **before** any
   transcript read — only read a tail when a delta says a worker changed state. A steadily-producing worker costs
   a couple of shell calls, not a re-read + re-reason.
2. **Report only what changed** since the last tick (new stall, a worker that went `Complete`, a new blocker) —
   don't re-print steady-state "still working" every tick.
3. For any new stall → propose a nudge (step 5). For any new **hung / no-progress** worker (§4a — alive but log
   static > `T_hang`, no limit) → **surface it with the evidence + recommend interrupt + relaunch** (never wait on
   it, never plain-"keep going"). For any new blocker → escalate (step 6).
4. A **rate-limited** worker (§5a) carries a **`cooldown_until`** in the PM's in-thread state; the `/loop` keeps
   its single global cadence and **skips that worker every tick until the first tick at/after its deadline**, when
   it re-classifies + attempts the resume (§5a step 4). No nudge into the wall, no re-notify. Other workers keep
   normal cadence — one cooling off never stalls the loop. **If EVERY watch-eligible worker is cooling-off *with a
   known `cooldown_until`* (done / out-of-scope workers are already out of the watch set), back the whole `/loop`
   cadence off to the nearest `cooldown_until` (a long sleep) instead of ticking tight** — the biggest token saver
   during a wait. If ANY watch-eligible worker is working / claims-done / hung / stalled / blocked / unknown, keep
   normal cadence; with **no watch-eligible workers at all**, drop to the ordinary idle cadence (or stop the loop)
   — nothing to anchor a long sleep to. (Ephemeral in-thread state, not a registry.)

A blocker escalation raises a prompt in the PM thread → you see it via Remote Control on your phone and answer
there. `inputNeededNotifEnabled` (Claude) drives that push. Pick the interval to match how fast the project moves
(minutes for an active build; longer when things are quiet). One-shot `status` is the same pass without the loop.

## 8. Storage — no registry, restartable by re-discovery, no writes by default

There is **no PM state file to maintain**, and the default PM posture is **read-only** (`preflight.md` §9) — so
the PM **does not write anything by default.** A restarted PM just re-runs step 1–2 (the harness session list is
still there) + reads the plan `Status`es (still in the repo); the per-check digest lives **in the PM thread**
(and pushes to your phone via Remote Control). That's the whole state — nothing to lose.

**Two opt-in persistence views (both are writes → outside the read-only posture, so they prompt; only do them on
your say-so):**
- `ACTIVE-SESSIONS.md` (gitignored, workspace root) — a glanceable dashboard of the current in-scope workers.
- A `### PM check-in {N}` block appended to a plan's `-log.md` Q&A thread, if you want the supervision history to
  live with the plan (do **not** put a session id in it — it's committed; see `plan-selection.md`):

  ```markdown
  ### PM check-in {N} — {timestamp}
  - Worker: plan {slug} · cwd {…}
  - State: {working | hung-no-progress | stalled | claims-done | blocked | rate-limited | done}
  - PM action: {report | interrupt+relaunch | wait | nudge | verify | escalate}
  - Nudge sent: {default | custom: "…" | skipped}    Escalated to user: {y/n}
  ```

Neither is required — the PM is fully functional read-only, reporting into its own thread.

## The one true-unattended escape hatch

If you genuinely must walk **away from the machine entirely** (no interactive session to watch), the lone
fully-unattended path is still a **headless** worker. After the matching demand-driven probe, invoke the resolved
binary with the same subscription-only wrapper:

```bash
env -u ANTHROPIC_API_KEY -u ANTHROPIC_AUTH_TOKEN -u ANTHROPIC_BASE_URL \
  -u CLAUDE_CODE_USE_BEDROCK -u CLAUDE_CODE_USE_MANTLE -u CLAUDE_CODE_USE_VERTEX \
  -u CLAUDE_CODE_USE_FOUNDRY -u CLAUDE_CODE_USE_ANTHROPIC_AWS \
  "$CLAUDE_BIN" -p --resume <id> "<nudge>"
env -u OPENAI_API_KEY -u OPENAI_BASE_URL \
  "$CODEX_BIN" exec resume <uuid> -c model_provider=openai "<nudge>"
```

That carries all the headless friction this redesign removed (permission posture, env divergence, an unverified
headless-browser gate, and a real permission-stall failure mode where a `default`-mode worker spins on denied
prompts) — so it's the rare-case escape hatch, not the model. The PM above is the default.
