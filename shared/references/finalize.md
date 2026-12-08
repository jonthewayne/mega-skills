# Shared module: Closing gates (e2e → honesty → docs → commit)

The gates that run **after** the convergence loop converges clean, shared by `mega-build` and `mega-review`.
Order matters: full e2e → honesty → doc-currency (once) → commit.

## Gate 1 — Full e2e dogfood + screenshot reel (agent-browser by default)

On reviewed-clean code, the **starting (host) agent** drives the full end-to-end user flow in a real browser.
**Driver order — default to the isolated headless browser; the user's real browser is the LAST resort:**
1. **`agent-browser` CLI (the default, everywhere).** Vercel Labs' agent CLI — isolated headless Chromium
   (`playwright-core` is bundled inside it, so "Playwright" is not a separate tier), works identically on
   Apple Silicon / Intel / SSH / CI / containers. Ordered screenshot reels plus **video**
   (`recordVideo` / a `VIDEO_RECORDING=1`-style wrapper → `.webm` — attach it beside the reel when the flow
   is animation/timing-sensitive). If it's not installed: `npm i -g agent-browser` (login shell on nvm
   machines) — a missing install is a to-fix, not a reason to fall through.
2. **The host desktop app's built-in browser** (where the host offers an embedded browser surface) — fine
   as a backup; still doesn't touch the user's own Chrome.
3. **The in-Chrome extension** (Claude-in-Chrome / Codex-in-Chrome — Apple-Silicon desktops only) —
   **reserved for flows that genuinely need the human's real authenticated session** (third-party SSO/OAuth,
   a logged-in payment sandbox, 2FA-gated services a cold profile can't pass). **Do NOT default to it: it
   drives the user's actual browser** — tabs opening under their hands while they work. **The rule: don't
   hijack the user's browser unless absolutely necessary — and don't be lazy about "necessary."** "Login is
   annoying to automate" does not qualify: first attempt the session in agent-browser (fixtures, OTP helpers,
   the app's own login form) and only switch after that **observably fails** on a genuine wall (third-party
   2FA, bot-detection, SSO you can't script). Name the wall when you switch.

Prefer automating login *inside* agent-browser via test fixtures/OTP helpers (the GoodLocal pattern) over
borrowing the human's session — a fresh profile that logs itself in is *stronger* e2e evidence than a
pre-authenticated one. The isolated default does **not** excuse the image reel — same evidence, same bar.
This is the comprehensive pass (the earlier smoke check wasn't). It catches the architectural bugs
unit/integration miss.

### Dogfooding is MANDATORY — attempt the full setup before ever reporting it undone

> **The single most common failure mode here is the agent declaring e2e "not feasible / needs your
> environment / I'll leave that to you" without actually trying.** Both Claude and Codex do this. Do **not**.
> You must *attempt* the setup yourself. "Skipped" / "needs your involvement" is NOT an acceptable first answer —
> it is only acceptable after you hit a **specific, named, observed blocker** (see escape hatch).

**Drive the plan's e2e flows.** If the plan has an "E2E / dogfood plan" section (it should — `mega-plan`
requires one), **execute those named flows and check each acceptance** — that's your checklist, so there's no
"what do I test?" ambiguity. If the plan has none (older plan / ad-hoc), derive the flows from the changed
surface and note that the plan lacked an e2e section (a doc-currency follow-up).

**Setup playbook — actually run these (don't assume any of them is impossible):**
1. **Start the app.** If the dev server isn't already up, start it (command from `stack-detect.md`, e.g.
   `npm run dev`) in the background and wait for it to answer on its port. Start both api + client if the flow
   needs both.
2. **Open the app in agent-browser** and *look* at the actual auth state. Log in via the app's own flow,
   using test fixtures / OTP-capture helpers where the repo has them (the GoodLocal pattern) — the login is
   part of the tested flow. **Only** switch to the in-Chrome extension (driver order above) when the flow
   needs the human's real third-party session (SSO/OAuth/2FA) that a fresh profile can't establish.
3. **Inbound callbacks / webhooks → stand up a tunnel.** For flows that need a public URL (webhook deliveries,
   OAuth redirects), start a tunnel to localhost (`cloudflared tunnel --url http://localhost:<port>`, or `ngrok`),
   register the **dev** webhook/redirect against the tunnel URL, drive a real delivery, then tear the tunnel +
   test webhook down at the end. (Never point a prod app at a tunnel.) **If the tunnel binary is missing and
   there's no package manager (`brew`), download the official binary directly** (e.g. cloudflared's GitHub
   release `cloudflared-darwin-<arch>.tgz` → `~/.local/bin`) — a missing binary is not a reason to skip; install
   it. **If a third party's outbound handshake/delivery is itself flaky** (e.g. it stays "pending" while your
   endpoint is provably reachable), that's a real finding to report — verify your endpoint's reachability first
   (a bad-token request that reaches your handler), then if the external side still won't deliver, exercise the
   downstream path with a correctly-signed local request to the live endpoint and flag the external flakiness.
4. **Drive the real flow + capture the reel** (below).

**Escape hatch — only with a specific blocker.** If a concrete step genuinely fails, report the **exact command
and error** (e.g. `cloudflared: command not found`, `no dev DB credentials in .env`, `the browser tool isn't
connected`), state **what you tried**, and ask the user for that **one specific thing**. Never a vague "this
needs your environment." A blocker is something you observed after attempting — not something you assumed.

**Remote / unattended — never hang on a desktop dialog.** The user may be away or steering from their phone, so
a step that needs a **synchronous desktop approval** (e.g. `computer-use` `request_access`, an OS permission
prompt) may **never be answered** — don't sit on a timing-out dialog. Prefer the headless / in-Chrome path that
needs no desktop approval; if you genuinely need the user, **escalate + notify** (surface it now / fire the
notification) rather than blocking silently until timeout.

**Pre-report checklist (answer before you may call e2e anything other than "passed"):** Did you (a) try to
start the dev server? (b) open the app in the browser and check the actual auth state? (c) for webhook/redirect
flows, try to stand up a tunnel? If any answer is "no" and you don't have a named blocker, **go do it now.**

- **Capture evidence — BOTH an image reel AND non-image proof:**
  - **Screenshots via a browser tool ONLY** — `agent-browser` by default, the host's built-in browser as
    backup, the in-Chrome tool only when the flow needed the human's real session — **never
    `computer-use` / desktop screen capture.** The desktop tool needs a one-time `request_access` approval
    dialog that **silently fails on remote / phone / headless / unattended sessions** (the user may be steering
    from their phone — the whole `mega-mind` premise). Headless captures count fully — same reel, plus optional
    **video** (`.webm`) for animation/timing-sensitive flows. Save an ordered reel (`s01-…`, `s02-…`) to the e2e folder
    **`docs/e2e/<plan-slug>/`** (path configurable); capture the failing state too; keep it to the **flows that
    matter** (a handful of frames, not every click). The reel is committed **at Gate 4 per the `auto` flag** —
    default runs leave it written-but-uncommitted like the rest of the diff — so report its path **and** whether it
    was actually committed.
    - **Before capture — guarantee the private lane is ignored, and clean-replace.** Ensure
      `docs/e2e/<plan-slug>/_private/` is gitignored (write/verify the rule; `git check-ignore` it — a downstream
      repo may have no matching rule). Then **clear the public folder's prior frames** (preserving the ignore
      rule), so a shorter new reel can't leave a stale — possibly sensitive — shot behind.
    - **Sensitivity guard (project-agnostic, FAIL-CLOSED).** Classify **each** frame explicitly: *does it show
      **real user/account data**, PII, or a **secret/token**?* **If yes — OR you're unsure — OR it's any
      authenticated view → it goes to the gitignored `_private/`** (default-private on doubt). Only clearly
      public / pre-login / seeded-dummy-data frames land in the committed folder.
    - **Before commit (Gate 4) — assert nothing sensitive is tracked OR staged, in this order.** First
      **`git ls-files '*_private/*'` must be empty** (catches a `_private` frame already *tracked* from before the
      ignore rule existed — `git rm --cached` it + fix the ignore if not). **Then** stage, **then**
      `git diff --cached --name-only | grep _private` must be empty (image secrets evade text secret-scanners, so
      this staged-path check is the backstop). Abort + surface on either.
    - **Config knob:** `e2e_screenshots: guard-sensitive` (default) `| all-private | commit-all`, plus the folder
      path. **`commit-all` is an explicitly-unsafe override** — it bypasses the guard and can commit real user
      data; only use it on an app with genuinely no sensitive data, and say so.
  - **Non-image evidence is first-class, not a consolation.** For **security / API-level** flows,
    deterministic proof — **network traces, server logs, scripted in-page fetches** showing the exact behavior
    pass *and* fail — is *equal or stronger* than a screenshot. Capture it explicitly as evidence.
  - **Do both.** Non-image proof where it's stronger, **and** a screenshot of anything a human would see/click.
    Non-image evidence is **not** a license to skip driving the UI — don't let "I have logs" become the new
    "needs your environment." With agent-browser installable anywhere, "no in-Chrome extension" is **never** a
    reason to go image-less: `npm i -g agent-browser` + a probe screenshot gets you a reel on any host.
- By the end, **all three test types are green**: unit + integration (from the loop) + e2e (here).
- **Security escalation:** if the work touches auth / payments / migrations / secrets, run a dedicated security
  pass (`ce-security-sentinel`) on top of the generic review.

The host agent drives the browser directly (agent-browser by default) — never a self-fixing autonomous harness.
Any code changed while fixing an e2e bug **re-enters the convergence loop** before sign-off.

## Gate 2 — Honesty gate (two-stage loop — not terminal)

Ask the main agent, in plain terms:

> "Truly done and ready for production? unit + integration + browser/dogfood all green? both models agree? And
> — is there ANY test or work you left undone that you could actually finish right now?"

(The last question surfaces the most.) **Docs are NOT asked about here** — they're brought current once in the
next gate, so this gate never loops on doc staleness.

**If it names ANY gap:** fix it → **re-enter the convergence loop** — and crucially, **pass the SAME reviewer
the honesty exchange itself**: the exact question asked, what the agent found, and the changes made, then "now
check everything again and make sure this is solid." Re-ask the honesty question → repeat until a genuine "yes"
(≤3 typical, **5 max**; at 5, stop and surface to the user). The gate re-enters the loop with full context; it
doesn't just end it.

> **This 5-max is the honesty gate's OWN budget** — the count of honesty re-asks — separate from the convergence
> loop's own ≤3/5 in `convergence-loop.md`. Each honesty re-ask runs the loop afresh (which has its own cap);
> the honesty counter caps how many times *this gate* may bounce back. Two independent safety valves, not one
> shared pool.

> **This gate legitimately does real work — it's not a rubber stamp.** A clean convergence loop answers "is the
> in-scope code correct?"; this asks the broader "is it *honestly* finished, nothing left undone?" — a question
> the loop structurally can't, so it routinely catches the *defensible-but-incomplete* (e.g. a cross-repo
> deliverable rationalized as out-of-scope, or a spot missed in brand-new code the loop never saw). Substantive
> loops here are **expected and healthy**, and each counts against the ≤3/5 budget. Don't treat a non-trivial
> honesty-gate finding as a failure of the loop — it's the gate doing its job.

## Gate 3 — Final doc-currency pass (MANDATORY, runs ONCE after honesty passes)

> **Not optional, and not gated by the `auto` flag or a "dry-run/test" framing.** The moment the honesty gate
> passes, proceed **directly** into this pass — do **not** stop to ask permission, and do **not** downgrade it
> to a "your call" suggestion or skip it because the run will stay uncommitted. Updating docs and committing are
> *different* steps: **doc-currency always runs when honesty passes; only the commit/PR (Gate 4) is gated by
> `auto`.** Leaving the work uncommitted does not mean leaving the docs stale. (Treat "I'll let the user decide
> whether to run a mandatory gate" as the same avoidance failure as skipping e2e — don't.)

Bring **every** related doc current to the final code (a Codex/reviewer doc-verify pass confirms nothing stale):

- **Plan** — sync any implementation details that drifted; keep design/rationale; **refresh the plan's
  `## What this changes` section to describe what actually shipped** (plain language, shape scaled to audience). **Set `Status: Complete`
  ONLY when this run genuinely finishes the plan's scope** — i.e. no in-scope findings remain deferred and the
  work isn't gated on something downstream (e.g. a deploy/prod-verification step). `mega-build` at sign-off
  normally completes the plan; **`mega-review` advances to `Complete` only if its work completes the plan** — a
  review that fixes incremental bugs but leaves real in-scope findings deferred, or runs on already-built/
  not-yet-deployed work, **leaves the status as-is and records the state in the log instead.** Don't stamp
  `Complete` just because tests pass.
- **Plan log** (`-log.md`) — final summary (see below).
- **Plan index** (`docs/plans/README.md`) — update this plan's row/status.
- **Feature doc** — *update the relevant existing one*; create a new one **only** if the feature is
  new/substantial and none exists. Past-tense operational voice. If created, add it to the docs index.
- **Touched ADR(s)** (`docs/adr/NNNN-*.md`) — update if a cross-cutting invariant changed.
- **Test catalog** — in the repo's testing doc (e.g. `docs/TESTING.md`; create if absent): add new/changed
  unit/integration/e2e tests, kept grouped by layer/feature and in logical order. A feature→tests *map*, not a
  per-assertion dump.
- **Conditional — only if the work needs special production handling** (migrations, webhook/external-service
  config, env/secret changes, prod-only checks): add a **"Prod deploy & verification" section to the plan**.
  Vanilla deploys need none.
- **Running dev log (append a dated fragment — the ONLY per-run write).** Drop a per-run fragment
  `docs/dev-log.d/<YYYY-MM-DD>-<run-id>-<slug>.md` — the `<run-id>` (task id or run nonce) is **mandatory** so
  retries and same-day tasks never collide — holding a one-paragraph "what changed", the PR/plan link, and status
  (`open` · `merged` · `blocked`), plus a one-line decisions count (`decisions: N (M unresolved)` from the run's
  ledger). **A finalize writes only its own fragment; it does NOT regenerate or commit the
  shared rollup** — doing so would make parallel worktree runs collide on one file. The newest-first rollup view
  `docs/DEV-LOG.md` is (re)built by a **single aggregator** — post-merge, or on demand (a plain concat of
  fragments, newest on top) — never by each parallel run. Path is configurable (defaults `docs/dev-log.d/` +
  `docs/DEV-LOG.md`); create the dir on first use. This runs on **every** finalize (hand or auto), so the log
  doubles as a general development activity journal, not just an overnight artifact.
- **Worktree lifecycle mirror.** For a worktree run, include the stable run ID plus the repo, source/integration
  checkout, feature branch + reviewed commit, retained worktree path, integration branch, seed-manifest section,
  and current cleanup status in the plan log (or the dev-log fragment for a planless run). This repo-side mirror
  is the pre-PR identity record; the final source-task/thread run record becomes canonical once the PR number is
  known and remains mutable after merge. Never put secret values in either record.

**Doc-verify loop (≤3 cycles):** after updating docs, have the reviewer compare docs against code and report
stale paths/functions/flows/env-vars/test entries. Fix and re-verify until clean.

## Gate 4 — Commit / PR (the `auto` flag)

Honors "commit/PR only when asked," with opt-in automation:

- **Default (no `auto`):** stop with changes **uncommitted** for the user to review the diff.
- **`auto`:** after green tests + honesty pass, **commit** with a clear message (no push, no PR).
- **`auto pr` / `auto:pr`:** commit **and open a PR feature→`dev`** via `ce-commit-push-pr base:dev` (or `/ship`).
  **Ask the PR skill to include a `## Decisions` section** (a body-section request — don't reimplement PR
  composition): one line per surviving decision from the **final state of the current run's decision ledger** —
  `**what was chosen** — wrong if <falsifier>. [resolved|unresolved]` — capped at ~5; on overflow link to the
  `-log.md` rather than truncating silently (planless runs: include the full list inline; there is no log to
  link). No decisions → the section says `none`. Solo-mode runs mark the section `not independently
  cross-checked`. **Multi-plan runs** group the section per plan (slug-prefixed IDs), each from its **own** `-log.md`, and an
  overflow link names that plan's log specifically. Worktree mode: slice decisions arrive via the orchestrator
  (slice return contract, `worktree.md`) and ride the **home repo's** PR, slice-prefixed (`api:D1`). A planless run that opens **no** PR
  prints the decision list in the final summary instead.
- **Scratch-ledger lifecycle (planless/slice runs):** Gate 4 reads `.mega/decisions.md`, composes the section,
  then **removes `.mega/` before committing**; assert like the `_private/` guard —
  `git diff --cached --name-only | grep '^\.mega/'` must be empty.
- **Precedence:** run flag > `.compound-engineering/config.local.yaml` setting > default (off).
- **Branch safety:** you should already be on a feature branch from setup (see `plan-selection.md` → "Working
  branch"). As a final guard, **never commit onto a protected/default branch** (`main`/`master`/`dev`) — if
  somehow still there, create `feat/<plan-slug>` and commit on it. Follow the repo's commit-message conventions.
- **Never** auto-push to a protected branch; PRs target `dev`, never `main`.
- **Worktree mode** (`worktree.md`, when the `worktree` flag is set): the PR targets each repo's resolved
  **`integration-target`** — which is **still `dev`, still never `main`** (the `integration-target` is `dev` by
  convention; a repo with **no `dev` → STOP and ask**, never silently `main`). Each repo's worktree lands on
  **its own** `integration-target` via its own PR; the plan/`Status`/`-log.md`/doc-currency ride the **home
  repo's** feature-branch PR (`worktree.md` §4/§7). This note keeps the "never `main`" invariant intact for the
  worktree path — it doesn't loosen it.
- **Post-PR handoff in worktree mode:** after opening the PR, update the canonical source-task/thread lifecycle
  record with the PR number/URL/state and every field required by `worktree.md` §5e; set
  `cleanup_status: retained`; report its locator. **Then stop with the worktree and local feature branch
  intact.** Initial finalization does not merge, pull local `dev`, stop retained servers/tunnels, or clean up.
  Those actions belong only to a later explicit landing continuation (`worktree.md` §7c–§7e).

## Final summary (to the log + the conversation)

```markdown
## Final Summary
**Status:** Done    **Completed:** {date and time}
- Review cycles: {N} structured + 1 adversarial — reviewer: {codex|claude}, mode: {cross-model|solo}
- Findings: {N} found / {N} fixed / {N} won't fix
- Tests: {N} new — unit {n} / integration {n} / e2e {n}; all green
- E2E reel: `docs/e2e/{plan-slug}/` — {committed at Gate 4 | written, uncommitted (no `auto`)}; {N} sensitive frames held to gitignored `_private/`
- Docs updated: {plan (Complete), log, index, feature doc, test catalog, ADR?, prod-verification?}
- Commit/PR: {uncommitted | committed | PR #→dev}
- Lifecycle record: {source task/thread locator; run id}
- Feature: {branch @ reviewed commit}; worktree: {path | n/a} — {retained | n/a}
- Integration: {branch}; local sync: {pending landing | n/a}
- Seed manifest: {exact log section | n/a}
- Cleanup: {retained | cleanup_pending | cleanup_in_progress | cleanup_blocked | cleanup_complete | n/a}
```
