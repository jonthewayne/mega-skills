# Shared module: Preflight & environment

Every `mega-*` skill runs this first. **Surface and offer — never silently auto-install, never hard-fail.**
The conductor still runs with whatever is present; it just tells the user what would make it stronger.

## 0. Host-capabilities cache — read first, only probe what can change

**Don't re-derive the machine every run.** Before any check below, read
**`~/.config/mega-skills/preflight-cache.json`**. If it exists and matches this hostname, **trust it** and
skip the corresponding probes per the stability tiers below. If it doesn't exist (first run on this host),
run the full preflight and **write it** (create the dir). After any run, write back changes.

```json
{ "hostname": "mighteous", "arch": "x86_64", "updated": "2026-07-23",
  "permanent": { "inChromePossible": false, "gstackBrowseRuns": false },
  "semiStable": { "cePluginClaude": true, "cePluginCodex": true, "gstackSkills": true,
                   "playwrightChromium": true, "autoCompaction": true },
  "notes": "Intel: in-Chrome host apps can never run; gstack browse is an arm64 binary (bad CPU type). Browser evidence path = Playwright (chromium pre-pulled, probe-verified)." }
```

**Stability tiers:**
- **`permanent`** — facts of the machine; **never re-probe** while the file exists: CPU arch,
  whether in-Chrome is even *possible* (Apple-Silicon-only host apps → permanently false on Intel),
  whether the gstack `browse` binary runs on this arch (§7).
- **`semiStable`** — trust for **7 days** (by `updated`), then re-verify on the next run: CE plugin
  (§3), gstack skills (§4), Playwright browser cache, auto-compaction (§8).
- **Volatile — always live-check (they're cheap and can flip between runs):** which agent is driving
  (§1/§2), in-Chrome *actually connected right now* (§7 — only if `inChromePossible`), subscription
  auth (§5), notification readiness (§6), permission posture (§9).

The `notes` field is for the next agent's benefit — one sentence of "what kind of machine is this and
what did we conclude." A user saying "re-run preflight" / a `fresh` arg → ignore the cache, full probe,
rewrite. If a semiStable probe *fails* where the cache said true (e.g. plugin uninstalled), fix/surface
it and update the file — never silently trust a contradicted cache.

## 1. Detect the host (which agent is driving)

The skill is host-agnostic. Determine the host once, up front:

- If `$CODEX_SESSION_ID` or `$CODEX_SANDBOX` is set in the environment → **host = Codex**.
- Otherwise → **host = Claude**.

Record `HOST` (`claude` | `codex`). Everything host-specific (which CLI builds, which CLI is the
cross-model reviewer) flows from this. See `host-adapter.md`.

## 2. Detect the alternate reviewer agent

Check for both CLIs so the review loop can pick cross-model vs. solo:

```bash
command -v codex || ls /Applications/Codex.app/Contents/Resources/codex 2>/dev/null   # Codex present?
command -v claude                                                                      # Claude present?
```

- **Both present →** cross-model review is available (the default and most powerful mode).
- **Only the host's own model →** solo mode (an independent same-model thread). Surface this:
  > "Codex not found — using a separate Claude thread as the independent reviewer. Tip: many find it more
  > powerful with both models." (or the symmetric message when Codex is the host and Claude is missing)

Do not add a flag for this — it is auto-detected. Just say which mode you're in.

## 2b. Resolve roles (who does each phase — model, effort)

Per `roles.md`, resolve the run's roles before anything else runs:

- Parse **inline overrides** (`<role>=<cli>[/<model>[/<effort>]]`) and/or the **natural-language** phrasing
  ("plan with Fable", "build with Codex on high", "review the build with Sonnet to save tokens"; the word
  "delegate" resolves to `builder=<the CLI opposite the host>`).
- **Fill omissions:** writer → host CLI + host default; reviewer → the **opposite CLI of its phase's writer**;
  omitted model → that CLI's **latest** (`claude-opus-4-8` / `gpt-5.5`); omitted effort → **`high`**.
- **Enforce `reviewer ≠ writer`** (same CLI *and* model) — reject with a clear message unless **solo** (the other
  CLI is absent).
- **Print the resolved roles once** so the run is auditable — e.g. `planner: claude claude-fable-5/high ·
  plan-reviewer: codex gpt-5.5/high · builder: codex gpt-5.5/high · code-reviewer: claude claude-opus-4-8/high`.
  Show only the roles the skill uses (`mega-plan`: planner + plan-reviewer; `mega-build`/`mega-review`: builder +
  code-reviewer; `mega-auto`: all four). Defaults set nothing → the print still shows the host-writes/opposite-
  reviews resolution, unchanged from prior behavior. **`mega-mind` is a PM — it has no writer/reviewer roles and
  skips this step entirely** (it carries no `roles.md`).

## 3. compound-engineering installed? (host-native on both)

- **Claude-host:** `claude plugin list | grep -i compound`. If missing → surface (and offer to run):
  - `claude plugin marketplace add EveryInc/compound-engineering-plugin`
  - `claude plugin install compound-engineering@compound-engineering-plugin`
- **Codex-host:** check `~/.codex/skills/` for `ce-*` entries. If missing → three steps (run 1–2, prompt for 3):
  1. `codex plugin marketplace add EveryInc/compound-engineering-plugin`
  2. `bunx @every-env/compound-plugin install compound-engineering --to codex`  *(needs `bun`)*
  3. **Tell the user** to launch `codex`, run `/plugins`, pick **Compound Engineering → compound-engineering →
     Install**, then restart Codex. (Codex has no plugin-install subcommand — step 3 must be done by hand.)

CE runs **natively in whichever host is driving** — the alternate CLI (`codex exec` / `claude -p`) is used for
the cross-model *reviewer* and the *writer adapter* (a role authored on the other CLI — see `roles.md` /
`host-adapter.md`), but **never for reaching CE** (CE is always host-native).

## 4. gstack installed?

- **Claude-host:** check `~/.claude/skills/gstack` (and that `/autoplan` resolves).
- **Codex-host:** check `~/.codex/skills/` for the gstack skills.
- If missing → surface the clone + `./setup` steps (and the `bun` prerequisite). Install for all detected hosts
  with `./setup --host auto` (Claude + Codex).

## 5. Subscription auth (soft warning)

We use **subscriptions only** (`codex` via Codex/ChatGPT plan, `claude` via Claude plan) — never pay-per-use
APIs. If an API-key environment variable (`OPENAI_API_KEY`, `ANTHROPIC_API_KEY`) appears to be the active auth
path, **warn** that this may bill per use, and suggest switching to subscription auth. This is a warning, not a
blocker.

## 6. Notification readiness — verify + remind (can't enable)

Remote access (phone push + steer-from-phone) is **optional** — surface it so a long run can ping the user on a
real blocker. **Claude** — check Remote Control / push looks on (e.g. `agentPushNotifEnabled` /
`inputNeededNotifEnabled` in `settings.json`); if it doesn't, **recommend either: set the all-sessions toggle
once (`/config`), OR type `/remote-control` in this session if you want it reachable.** **Codex** — assume the
ChatGPT-mobile link if connected. A skill **cannot self-issue `/remote-control`** (interactive command), so this
is verify-and-recommend only — never claim to have enabled it.

## 7. Browser evidence path — agent-browser is the default; the user's Chrome is the LAST resort

The e2e dogfood gate (`finalize.md` Gate 1) captures screenshots **only** through a browser tool — **never**
desktop screen capture (`computer-use`), whose one-time `request_access` dialog silently fails on
remote/phone/headless sessions. Probe in this order and record the result in the host-capabilities cache (§0):

1. **`agent-browser` CLI — the default on every host** (Apple Silicon, Intel, SSH, CI, containers).
   Vercel Labs' agent CLI; isolated headless Chromium with `playwright-core` bundled inside — so
   "Playwright" is not a separate tier, and no extension or desktop app is involved. Probe:
   `agent-browser open about:blank && agent-browser screenshot /tmp/probe.png && agent-browser close`.
   **Not installed? Install it** (`npm i -g agent-browser`; login shell on nvm machines) — a missing
   install is a to-fix, not a reason to fall through.
2. **The host desktop app's built-in browser**, where the host offers an embedded browser surface —
   acceptable backup; still isolated from the user's own Chrome.
3. **The in-Chrome extension** (Claude-in-Chrome / Codex-in-Chrome) — **reserved for flows that need the
   human's real authenticated session** (third-party SSO/OAuth, 2FA-gated services, a logged-in payment
   sandbox). **Never default to it: it drives the user's ACTUAL browser** — tabs opening under their hands
   while they work. Don't be lazy about "needs a real session": attempt login inside agent-browser first;
   switch only after an observable wall (2FA / bot-detection / unscriptable SSO), and name it. Availability limits: host apps are **Apple-Silicon-only** (an Intel host can never have
   this path — the cache's `inChromePossible:false` is permanent), extension must be installed + connected
   (`list_connected_browsers` on a Claude host). Install links if the user asks for this path:
   [Claude in Chrome](https://code.claude.com/docs/en/chrome) ·
   [Codex Chrome extension](https://developers.openai.com/codex/app/chrome-extension) *(not in EU/UK)*.

(gstack's `browse` CLI, if present *and* arch-compatible — probe `--version`; an arm64 build dies with
"bad CPU type" on Intel — is a fine ad-hoc tool for scrapes/inspection, but agent-browser is the e2e
evidence standard.)

If step 1 fails **and** can't be installed, surface it now with the exact error — don't discover at Gate 1
that no reel can be captured. Non-image-only evidence (network traces, server logs, scripted fetches) is a
genuinely-rare last resort and must be called out in the report.

## 8. Auto-compaction — verify ON (so a long run self-survives, not "prompt too long")

A long build/review/PM run **will** outgrow the context window; the driver must auto-compact rather than
die with "prompt too long" — especially when the user is steering from their phone and can't `/compact` by
hand. Both drivers auto-compact **by default**; this check just confirms it wasn't disabled, on **whichever
driver(s) this run uses** (the host, plus — for an interactive worker the `mega-mind` PM watches — that worker's
driver too):

- **Claude:** on by default (`autoCompactEnabled: true`). Confirm it's not off — `~/.claude/settings.json`
  has no `"autoCompactEnabled": false`, and `DISABLE_AUTO_COMPACT` is unset (1 disables it). Toggle lives in
  `/config` → **Auto-compact**. Works headless (`claude -p`) and across `--resume`. (Manual fallback:
  `/compact [focus]`.)
- **Codex:** on by default (model-default threshold). Confirm `~/.codex/config.toml` hasn't disabled it; to
  fire **earlier** on a big run, set `model_auto_compact_token_limit` to ~60% of the window (it's silently
  capped at 90%). Don't set `model_context_window` by hand unless you must — a wrong value desyncs the
  compaction counter.

If auto-compaction is disabled on a driver this run depends on → **surface it and recommend re-enabling**
before a long run (a skill can't flip the setting itself). Compaction degrades skill/plan text in context, so
`mega-mind`'s nudges always re-read the SKILL/plan **by path** after a likely compaction — auto-compact keeps
the session alive; the by-path re-read keeps it on-spec.

## 9. Permission posture

Two different postures, depending on how you run things. **For `mega-mind` (the interactive PM supervisor), skip
straight to the PM subsection at the end of this section** — it's the primary posture for the PM and the only one
that gate matters. The headless-worker posture immediately below applies to the **deliberately-headless
escape-hatch run** of `mega-build`/`mega-review` (the rare true-unattended case — `pm-loop.md`), *not* to
`mega-mind` itself, which no longer launches a headless worker.

### Headless-worker posture (only for a deliberately-headless `mega-build`/`mega-review` run)

A **headless** worker (a `mega-build`/`mega-review` launched via `claude -p` / `codex exec` for a true-unattended
run) has **no human to answer approval prompts**. In Claude's `default` permission mode that means
**every Bash/Write — and any Read outside cwd, including the skill's own `~/.claude/skills/**` references — is
denied, and the worker SPINS** — a real failure mode where a hands-off worker burns real money and time and
produces **zero artifacts**, because `/goal` keeps retrying the same permission wall hundreds of times. So if
you're going hands-off, surface the posture **as early as possible** — this section
runs at the **start of every skill, including `mega-plan`**, so the need shows up *before you even draft a plan*
and is ready by build time. *(An ordinary **interactive** `mega-build` doesn't need any of this — it approves
prompts live; this is only for the headless escape hatch.)*

> **Authorization is the human's — never self-grant.** The agent must **route this to the user** and must
> **never edit permission settings / sandbox flags to unblock itself.** Claude's safety classifier blocks an
> agent self-granting a bypass (correctly); a worker that tries it is misbehaving (the incident worker tried
> twice). Ask; don't self-authorize.

The non-interactive posture, condensed (this is the escape hatch — not `mega-mind`'s concern, so it's a
heads-up, not a presented menu):
- **Claude worker:** put the whole posture in committed `.claude/settings.json` so **no launch flags are needed**
  on launch *or* resume — `permissions.allow` for the build's command families + `mcp__Claude_in_Chrome__*`;
  `permissions.defaultMode: "acceptEdits"`; `permissions.additionalDirectories: ["~/.claude/skills"]`. (Seed it
  with `/fewer-permission-prompts` from your real transcripts; it may under-cover build *writes* until hit.) An
  explicitly-authorized `--dangerously-skip-permissions` is the looser alternative — but the safety classifier may
  refuse an *agent-spawned* bypass, so either use a broad committed allow-list or **you** launch it yourself.
- **Codex worker:** the **sandbox**, not an allow-list — **`-s workspace-write`** (+ network for live tests). No
  list needed.

> **⚠ UNVERIFIED — the e2e *browser* gate may not run headless.** Claude-in-Chrome drives a **visible** Chrome
> window; whether a headless `claude -p` worker can reach it is **not confirmed.** Fall back to non-image evidence
> (network traces / server logs / scripted fetches) or run the e2e gate interactively. *(One more reason the
> interactive-worker + PM model is the default — there the browser just works.)*

**Severity:** only a **deliberately-headless** run needs this set before launch (a missing posture there = a real
stall). In interactive `mega-plan` / direct interactive `mega-build` it's an **early heads-up** ("set this up *if*
you later go fully hands-off"), not a blocker. **`mega-mind` no longer launches a headless worker, so it has no
such gate** — its posture is the PM one below.

### `mega-mind` PM posture (PRIMARY for the PM) — supervised + read-only allowlist

This is **`mega-mind`'s posture** — the one that matters for the PM. The headless posture above is about a worker
*not stalling*; the **`mega-mind` PM thread** (the interactive supervisor that watches + nudges other sessions —
`pm-loop.md`) needs the **opposite**, and it's **verified-live**:

- **It MUST run supervised — `acceptEdits` or ask mode, NOT `auto`/`bypass`.** `send_message` (the nudge) is
  **disabled in unsupervised/bypass mode** (confirmed: the call errors with *"requires user approval and is
  unavailable in unsupervised mode"*). So a PM in auto/bypass **cannot nudge at all.**
- **Give it a read-only allowlist so it never gets stuck asking on routine work:** `permissions.allow` for the
  read commands (`Bash(cat|grep|rg|ls|find|tail|head|git|jq:*)`) + the session tools
  (`mcp__ccd_session_mgmt__list_sessions`, `…__search_session_transcripts`) +
  `permissions.additionalDirectories: ["~/.claude/projects", "~/.codex/sessions"]` (to read other threads'
  transcripts off disk). **No write/edit perms** — the PM only observes + proposes nudges. The reads run silent;
  the **only** prompt left is the `send_message` confirmation.
- **That confirmation is by design and can't be allowlisted** — you approve every Claude nudge (verified: it
  renders on the mobile app and is approvable from your phone). On **Codex**, nudging is programmatic
  (`codex exec resume` / app-server `turn/steer`) — **no per-nudge approval**, so a Codex-target PM is more
  autonomous.

## 10. Degrade gracefully

Missing CE → skip the CE-provided steps and say so. Missing gstack → skip `/autoplan` (mega-plan) and say so.
Missing alternate model → solo review. Missing in-Chrome tool → non-image evidence + surface. The conductor
always runs with what's present and reports what's absent.
