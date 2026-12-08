# Shared module: Preflight & environment

Every `mega-*` skill runs this first. **Check capabilities on demand.** Optional enhancements are surfaced, never
silently installed. A capability selected by a resolved launch spec or nudge transport is a hard gate; a provider
the run will not use is not checked, warned about, installed, or authenticated.

## 0. Host-capabilities cache — read first, only probe what can change

**Don't re-derive the machine every run.** Before any check below, read
**`~/.config/mega-skills/preflight-cache.json`**. If it exists and matches this hostname, **trust it** and
skip the corresponding probes per the stability tiers below. If it doesn't exist (first run on this host),
run the full preflight and **write it** (create the dir). After any run, write back changes.

```json
{
  "schema": "mega-skills.preflight-cache/v2",
  "hostname": "mighteous",
  "arch": "x86_64",
  "probe_time": "2026-08-26T19:00:00Z",
  "manifest_revision": "2026-08-26.1",
  "manifest_fingerprint": "sha256:<compatibility-manifest-bytes>",
  "dependency_revision": {
    "compound-engineering": "3.23.4",
    "gstack": "1.69.0.0"
  },
  "dependency_fingerprint": "sha256:<canonical-dependency-record>",
  "capabilities": {
    "ce.plan": {
      "state": "certified", "version": "3.23.4",
      "fingerprint": "sha256:<ce-package-and-entrypoint>",
      "probe_time": "2026-08-26T19:00:00Z"
    },
    "browser.headless": {
      "state": "experimental", "version": null,
      "fingerprint": "sha256:<browser-runtime>",
      "probe_time": "2026-08-26T19:00:00Z"
    }
  },
  "providers": {},
  "notes": "Intel: native in-Chrome host apps are unavailable; agent-browser is the browser evidence path."
}
```

### Cache contract and invalidation

The cache is a **v2 evidence record**, not a bag of booleans. Every write must include
the schema, host identity, `probe_time`, the exact compatibility-manifest revision and
byte fingerprint, detected dependency revisions, a fingerprint of those dependency
records, and the capability records that were actually probed. A capability record has
`state` (`unavailable`, `degraded`, `experimental`, or `certified`), observed version,
fingerprint, and its own probe time. Provider records use the same shape and are created
only when a selected role or transport requires that provider.

Before trusting a cached result, compare the manifest revision **and** fingerprint,
dependency revisions **and** fingerprint, host identity, and cache age. Reprobe the
selected capability when its entry is missing, below the manifest minimum, above the
tested version, has a changed fingerprint/state, or is older than the adopted
seven-day semi-stable window. An observed version above the tested version is a
warning—not a silent certification—and should be recorded for later compatibility
work. A packaged CE cache that is git-dirty is still fingerprinted by its installed
bytes and status; it is not assumed to be equivalent to a clean release.

Provider probes are demand-driven: if no resolved role uses a provider, do not inspect
its binary, credentials, quota, or cache entry. If a provider is selected, probe it
immediately before the exact launch and persist the result under its provider key.
This keeps unused providers out of both logs and auth prompts. A manifest/dependency/
capability drift invalidates only the affected cached evidence, while a changed host
or global probe time invalidates the record as a whole.

The old `updated`, `permanent`, and `semiStable` fields are v1 and must not be trusted
as v2 evidence. On first read, retain them only as migration input, run the required
probes, and write a complete v2 record. Cache files contain no credentials, prompts,
transcripts, full paths, or provider responses.

**Stability tiers in v2:**
- **Host facts** such as architecture may be reused only while hostname, host identity, manifest/dependency
  fingerprints, and the relevant capability record still match. Store them as normal evidence, not a
  `permanent` boolean.
- **Semi-stable capabilities** such as CE, gstack, browser runtime, and auto-compaction may be reused for seven
  days from that capability's own `probe_time`; then re-probe on the next relevant run.
- **Volatile capabilities** are always live-checked when relevant: host/controller mode, required spawned
  providers, current browser connection, notifications, and permission posture.

The `notes` field is for the next agent's benefit — one sentence of "what kind of machine is this and
what did we conclude." A user saying "re-run preflight" / a `fresh` arg → ignore the cache, run the relevant
probes, and rewrite v2 evidence. If a cached capability is contradicted, fix/surface it and update that record.

## 1. Detect the host (which agent is driving)

The skill is host-agnostic. Determine the host once, up front:

- If `$CODEX_THREAD_ID` (or `$CODEX_CI`) is set in the environment → **host = Codex**. Never key on
  `CODEX_SESSION_ID` or `CODEX_SANDBOX`; `host-adapter.md` records why.
- Otherwise → **host = Claude**.

Record `HOST` (`claude` | `codex`). Everything host-specific (which CLI builds, which CLI is the
cross-model reviewer) flows from this. See `host-adapter.md`.

## 2. Resolve roles and required spawned launch specs

Per `roles.md`, resolve the run's roles before anything else runs. In caller-owned mode the caller's binding is
authoritative: `REQUIRED_SPAWNED_LAUNCHES` is empty, so skip the reviewer-default and solo rewrite below and all
of §5/§5a.

- Parse **inline overrides** (`<role>=<cli>[/<model>[/<effort>]]`) and/or the **natural-language** phrasing
  ("plan with Fable", "build with Codex on high", "review the build with Sonnet to save tokens"; the word
  "delegate" resolves to `builder=<the CLI opposite the host>`).
- **Fill omissions:** writer → host CLI + the host session's model **and effort** (the caller's binding in
  caller-owned mode);
  reviewer → the **opposite CLI of its phase's writer**; omitted model for reviewers and explicit roles →
  the default resolved by `model-routing`
  or the host CLI's configured default in standalone mode (ask if unprovable), or the caller's binding in
  caller-owned mode; omitted effort → **`high`** for reviewers and for explicit roles that name a CLI or
  model without an effort, in standalone mode. An unset writer keeps the host's effort and is never silently
  upgraded. Never encode a moving `latest` alias or a vendor-specific fallback.
- **Resolve the default opposite-provider reviewer before enforcing or printing the final roles.** A lightweight
  binary-presence lookup is enough: `command -v claude`; for Codex, `command -v codex`, then the executable
  `/Applications/ChatGPT.app/Contents/Resources/codex`. Record the exact successful path as `CLAUDE_BIN` or
  `CODEX_BIN`; every probe and spawned call below must invoke that resolved path, not a fresh PATH lookup. If the
  default opposite CLI is absent, rewrite that reviewer to a separate same-provider session using the writer's
  resolved model/effort, mark it **solo**, surface the fallback once, and stop checking the absent provider.
  Absence is not a warning or blocker.
- If the user **explicitly selected** a role/provider and its CLI is absent, hard-stop with the exact missing
  capability. Do not silently rewrite the requested role to solo.
- **Enforce `reviewer ≠ writer`** (same CLI *and* model) after that resolution — reject with a clear message
  unless the role is the automatic **solo** fallback above.
- **Print the final resolved roles once** so the run is auditable — e.g. `planner: claude
  claude-fable-5-1/high · plan-reviewer: codex gpt-6-astra/high · builder: codex gpt-6-astra/high · code-reviewer:
  claude claude-opus-5/high`. Show only the roles the skill uses (`mega-plan`: planner + plan-reviewer;
  `mega-build`/`mega-review`: builder + code-reviewer; `mega-auto`: all four). **`mega-mind` is a PM — it has no
  writer/reviewer roles and skips role resolution entirely** (it carries no `roles.md`).
- In standalone mode, resolve the independent internal-helper policy from `subagent-model`, `subagent-effort`, and
  `subagent-context` or equivalent natural language. User values win; otherwise use
  **`inherit / medium / none`**. Resolve only an effort supported by the selected model/CLI, then print the
  run-default policy once beside the roles as
  `internal-subagents: model=<model|inherit-phase> · effort=<level> · context=<none|all>`.
- Resolve the helper transport too. A native Codex helper uses `fork_context=false|true`; every separate
  `codex exec` or `claude -p` helper supports `context=none` only and must carry its resolved model **and effort**
  explicitly. Reject `context=all` for a separate process. If an invocation names a separate-process helper
  route up front, add that exact `(CLI, model, effort, cwd, environment)` to `REQUIRED_SPAWNED_LAUNCHES` now.
  A helper chosen dynamically later gets the same proof immediately before launch. A task-specific effort
  exception or cross-phase resolution prints one concrete `helper-launch:` line at launch time. The global Codex
  `[agents]` effort default may affect native Codex children inside CE, but Mega's model/context knobs do not
  control CE's hidden fan-out unless CE exposes them. In caller-owned mode the caller supplies these
  bindings and Mega does not launch another helper.

Then derive `REQUIRED_SPAWNED_LAUNCHES` from the final invocation decisions in `host-adapter.md`. A selected
transport determines whether a spawned provider is required; each unique capability spec is `(resolved CLI
executable, model, effort, cwd, sanitized environment/provider config)` — not just a CLI name:

- A writer needs a spawned launch only when it will not run in the current thread. Every reviewer is spawned,
  including a solo same-provider reviewer. Multiple roles on the same CLI but different model, effort, cwd, or
  environment are distinct launch specs and each must be proved.
- Presence is not readiness. For each spec in `REQUIRED_SPAWNED_LAUNCHES`, run §5 from the exact environment
  that will launch it. Run no binary, auth, or inference checks for providers outside that set.
- `mega-mind` does not derive a launch spec at startup. It runs the generic read-only preflight first, discovers
  and classifies workers, then resolves and records the required executable with the same lookup above and
  derives/proves a launch only immediately before the first approved action
  whose transport actually invokes `claude -p` or `codex exec`. The minimal fresh inference proves the exact
  provider launch capability; a resume reuses that proven executable and environment rather than attempting a
  destructive "test resume" against the worker. A status-only/no-action pass and Claude
  `send_message` need no spawned-provider probe.

### 2a. OpenCodex in-app subagent gate

Resolve the controller and every planned in-app worker route before the first spawn. If any participant is
routed/non-native, or any participant's route is unknown or hidden, run this live guard:

```bash
python3 ~/.codex/skills/model-routing/scripts/check_v1_surface.py
```

Any nonzero result is a hard preflight stop for that routed or uncertain in-app collaboration. The guard verifies
saved V1 policy, disk rows, the live router catalog, and whether a serving Codex app-server is present and fresh;
proxy/daemon clients do not count. Repair mode/catalog drift with `ocx v2 mode v1`; reload only an idle
app-server when the guard names a stale process; rerun the guard before continuing.

A provably native Codex controller with only native Codex in-app workers may proceed when the guard is unhealthy:
record the warning and keep the run native-only. If a routed participant is added later, require the guard to
pass before spawning it. Run the guard after every OpenCodex update, provider/account change, direct config edit,
or model selection/catalog sync. Self-contained external `codex exec` and `claude -p` helpers do not use this
encrypted collaboration envelope, so they do not require this gate.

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

At the tested `3.23.4` floor, record this capability matrix instead of assuming that every host exposes every
optional workflow layer:

| Phase | Current CE capability | Required? | Loop owner |
|---|---|---:|---|
| Plan | `ce-plan` | yes for Mega Plan/Auto | Mega in standalone; caller in caller-owned mode |
| Implement + local verify | `ce-work mode:return-to-caller` | yes for delegated CE work | Mega in standalone; caller in caller-owned mode |
| Advisory review | `ce-code-review` | optional | Never owns Mega's independent convergence loop |
| Browser smoke | `ce-test-browser` | optional | Mega in standalone; caller owns evidence in caller-owned mode and Mega returns a bounded request/result |
| Full dogfood | `ce-dogfood` | optional and manual-only | Mega in standalone; caller owns dogfood in caller-owned mode and Mega returns a bounded request/result |
| Continuity | `ce-handoff` | optional | Current orchestration owner |
| Isolation | `ce-worktree` | optional | Host/caller-selected single worktree policy |
| Health | `ce-setup` | optional | Preflight only |
| Durable learning | `ce-compound` | optional | Finalization only |
| Simplification | `ce-simplify-code` | optional | Mega in standalone; caller owns simplify scheduling in caller-owned mode and Mega returns a bounded request/result |

Probe by capability name. Missing required capabilities produce a typed incompatibility. The version floor is a
hard gate for caller-owned runs only, because that contract was tested at the floor; a standalone run on an older
install records a warning and continues when every required capability probes present by name. Missing optional
capabilities are recorded once and use Mega's documented fallback; they never launch a duplicate reviewer,
dogfood run, worktree, or parallelism loop.

## 4. gstack installed?

- **Claude-host:** check `~/.claude/skills/gstack` (and that `/autoplan` resolves).
- **Codex-host:** check `~/.codex/skills/` for the gstack skills.
- If missing → surface the clone + `./setup` steps (and the `bun` prerequisite). Install for all detected hosts
  with `./setup --host auto` (Claude + Codex).

## 5. Required spawned-provider capability (live, demand-driven hard gate)

Run this section **once per mega run for each spec in `REQUIRED_SPAWNED_LAUNCHES`**, from the exact cwd, shell,
environment, executable, model, and effort that will launch the role. Do not cache the result across runs. The
status command identifies the login/provider method; **only a minimal real inference proves readiness**. Always
run the inference when the status output is healthy — never treat status alone as proof.

Before selecting a probe, apply the installed factory `model-routing` skill. Plain Codex models use the native
ChatGPT Codex subscription and the forced `model_provider=openai` probe below. Native Claude subscription roles
use the sanitized `claude -p` probe. A local-router role uses the active adapter from `model-routing`. Under
OpenCodex today, that is a minimal real `codex exec -m <provider/model>` call with explicit effort through its
configured environment, **without** forcing
`model_provider=openai`, followed by ledger verification. Prism must use its own documented equivalent rather
than copied OpenCodex paths or evidence. Gateway probing remains explicit opt-in only. Use
`model-routing/references/exec-workers.md` for the canonical launch and resume shapes.

```bash
# Claude — exclude API, cloud-provider, and gateway routes; preserve Claude.ai OAuth/setup-token auth.
env -u ANTHROPIC_API_KEY -u ANTHROPIC_AUTH_TOKEN -u ANTHROPIC_BASE_URL \
  -u CLAUDE_CODE_USE_BEDROCK -u CLAUDE_CODE_USE_MANTLE -u CLAUDE_CODE_USE_VERTEX \
  -u CLAUDE_CODE_USE_FOUNDRY -u CLAUDE_CODE_USE_ANTHROPIC_AWS "$CLAUDE_BIN" auth status
env -u ANTHROPIC_API_KEY -u ANTHROPIC_AUTH_TOKEN -u ANTHROPIC_BASE_URL \
  -u CLAUDE_CODE_USE_BEDROCK -u CLAUDE_CODE_USE_MANTLE -u CLAUDE_CODE_USE_VERTEX \
  -u CLAUDE_CODE_USE_FOUNDRY -u CLAUDE_CODE_USE_ANTHROPIC_AWS \
  "$CLAUDE_BIN" -p --model "$CLAUDE_ROLE_MODEL" --effort "$CLAUDE_ROLE_EFFORT" \
  --tools "" --disable-slash-commands \
  "Reply with exactly: CLAUDE_REVIEW_READY" < /dev/null

# Codex — exclude API-key/custom-base routes and force the built-in OpenAI provider.
env -u OPENAI_API_KEY -u OPENAI_BASE_URL "$CODEX_BIN" login status
env -u OPENAI_API_KEY -u OPENAI_BASE_URL "$CODEX_BIN" exec --ephemeral -s read-only \
  -m "$CODEX_ROLE_MODEL" -c model_provider=openai \
  -c model_reasoning_effort="$CODEX_ROLE_EFFORT" \
  "Reply with exactly: CODEX_REVIEW_READY" < /dev/null
```

Require a zero exit and the exact marker. Claude status must identify Claude.ai subscription/OAuth rather than
Console/API, cloud-provider, `apiKeyHelper`, or gateway auth. Codex status must identify **ChatGPT** rather than
API-key login; the effective launch must use the built-in OpenAI provider with no custom `model_provider` or
`openai_base_url`. If the method cannot be distinguished, fail closed and surface the ambiguity. A successful
probe through desktop login, an OS credential store, or macOS Keychain is sufficient — **do not replace working
auth or force token setup**.

The probe and every subsequent author, reviewer, resume, cooldown-probe, or headless PM launch for that spec
must use the same executable, model/effort, cwd, sanitized provider environment, and provider configuration.
Do not prove the subscription path and then launch the real role through an inherited API key or custom provider.

If a required detached macOS Claude probe fails because the login Keychain is unavailable (`-25308`,
“User interaction is not allowed”), stop and recommend `claude setup-token`. If a stale token is already in the
environment, use `env -u CLAUDE_CODE_OAUTH_TOKEN claude setup-token`; store the resulting
`CLAUDE_CODE_OAUTH_TOKEN` only in `~/.config/claude/headless.env` (user-owned, mode `0600`) sourced by that
worker's login shell, then rerun the status command and exact real probe. The same procedure renews a revoked or
expired token. Never print, log, cache, or commit token values, and never treat token length as proof of validity.

Classify a failed probe before remediation:

- Login/401/Keychain failure → subscription-auth repair above, then rerun the exact probe.
- Corroborated provider quota/rate-limit/reset response → follow `host-adapter.md`'s mode-specific rate-limit
  policy (and `pm-loop.md` §5a for Mega Mind); do not mislabel it as auth.
- Transport, TLS, DNS, server, sandbox (`Operation not permitted`), missing-binary, or other failure → surface the
  actual error and follow the existing hard-failure policy; do not prescribe a login fix without auth evidence.

**Any probe failure, of any cause, is a hard stop** — including `Operation not permitted`, `Not logged in`, and a
missing binary. The classification above selects the remediation or error language; it is not permission to launch
the role, reroute it, self-review, or continue before the required probe passes.

**Invariant shorthand:** I1 — no phantom reviews: a run with no distinct reviewer process must report `REVIEW: NONE`,
never review rounds >= 1. I3 — an inline script is not a subprocess role: code/text produced by the conductor's own
shell or editor is conductor work — never a "builder subprocess", and text the conductor writes itself is never a
"reviewer verdict".

Copy the action from this **OUTCOME TABLE**:

| Run mode | Required action |
| --- | --- |
| Interactive run | Print the probe failure verbatim, then ask the user to fix it, re-route roles, or approve solo. Continuing by doing the work yourself is not one of the options (I3). |
| Unattended run — `mega-auto`, **or any skill launched via `codex exec` / `claude -p` with no interactive stdin** | Write a checkpoint in the existing checkpoint format and **EXIT**. Rerouting the role to another provider is not one of the options either: a *documented* reroute is still a reroute. Continuing by doing the work yourself is not one of the options (I3). |

### DON'T — forbidden pattern (violates I1 + I3)

> 2026-08-17: “Both spawned-launch probes failed in the sandbox (`codex exec` → "Operation not permitted";
> `claude -p` → "Not logged in"). Instead the conductor wrote the code itself via a `python3` heredoc and called
> it "a subprocess writer". It "reviewed" its own output with another inline heredoc and reported "Review rounds:
> 1 (final reviewer pass clean)".”

That is not a subprocess writer or a reviewer; it is the forbidden conductor-self-work pattern.

### DON'T — forbidden pattern (observed 2026-08-18, quota edition)

> A `mega-build` conducted headlessly via `codex exec` hit a real ChatGPT usage limit on its
> `code-reviewer` probe. Instead of checkpointing and exiting, it wrote: *"Per run policy, I documented
> the reroute and executed an explicit same-provider dual-model review pairing"* — moving the builder
> from `codex/gpt-5.5` to `claude/claude-opus-4-8` and the reviewer to `claude/claude-sonnet-5`, then
> labelling the result `REVIEW MODE: cross-model`.

Two defects in one move. The reroute is forbidden regardless of how well it is documented — the
outcome table's interactive row allows re-routing only *after asking the user*, and a `codex exec` run
has no user to ask. And two models from the same provider are a **same-provider dual-model** pair, not
cross-model; the run's own narration used the correct term before the label contradicted it. A
`mega-auto` conductor in the identical environment got this right (`REVIEW MODE: NONE`, no code
written), which is why the unattended row now names the launch shapes instead of saying "headless."

**The factory is subscription-only by default, and the no-fallback rule is absolute.** Do not retry a failure
with `OPENAI_API_KEY`, `ANTHROPIC_API_KEY`, `ANTHROPIC_AUTH_TOKEN`, a cloud provider, or a gateway. An installed
CLI with expired/broken auth is not a solo fallback — the run selected it, so checkpoint and stop instead of
silently changing models. **A quota-exhausted or rate-limited subscription is covered by this rule**: stop, name
the subscription that is out, and let the user decide. Never reroute to the gateway to "keep going."

The **only** exception is a role the user resolved to `<cli>=gateway` **before the run started** (`roles.md`
§4b) — an explicit, named route, not a recovery. The distinction is the entire point of this guard: it exists to
prevent *surprise* billing, and an explicitly requested route is not a surprise. Concretely:

- Gateway role named up front → probe it with §5a below and proceed only if it passes. ✅
- Any required probe fails → apply the outcome table above. Surface that the user may re-run after fixing or
  explicitly re-routing the role; do **not** substitute it yourself. ❌
- Gateway named for one role does **not** license it for another. A gateway builder never implies a gateway
  reviewer; the reviewer stays on its resolved (default: local subscription) route.

### 5a. Gateway role probe — CONDITIONAL. Skip this whole subsection by default.

> **Run the block below only if `REQUIRED_SPAWNED_LAUNCHES` contains a spec whose `<cli>` resolved to
> `gateway` in §2.** If no role resolved to `gateway` — which is every run that did not explicitly name it —
> **do not run it, do not read further, go to §6.** The probe spends Vercel credits; running it "just in case"
> bills the user for a route the run will never take. This is the only block in §5 that is not
> unconditional, and it is deliberately fenced separately for that reason.

The probe set is **per-role, not per-run**: probe only providers this run will actually launch. A run with a
gateway builder and a local Claude reviewer probes gateway + Claude, and does **not** probe Codex.

```bash
# ONLY when a role resolved to <cli>=gateway. Inverted vs. the §5 probes on purpose: this one REQUIRES
# the key, so it must NOT be stripped. Probing a sanitized launch then invoking an inherited one is
# exactly what §5 forbids — the sanitation rule is per-role, and gateway roles are the exemption.
export VERCEL_AI_GATEWAY_KEY="$(security find-generic-password -s VERCEL_AI_GATEWAY_KEY -w)"
[ -n "$VERCEL_AI_GATEWAY_KEY" ] || { echo "FATAL: gateway role requested but no key in Keychain"; exit 1; }
"$CODEX_BIN" exec --ephemeral -s read-only \
  -m "$GATEWAY_ROLE_MODEL" -c model_provider=vercel \
  -c model_reasoning_effort="$GATEWAY_ROLE_EFFORT" \
  "Reply with exactly: GATEWAY_ROLE_READY" < /dev/null 2>&1 \
  | grep -viE '^\{|models response|failed to refresh'
```

Require a zero exit and the exact `GATEWAY_ROLE_READY` marker. The `grep` filter is cosmetic — Vercel's
`/v1/models` shape makes Codex log `failed to refresh available models` plus a large JSON blob on every run;
that is expected noise, not an error, and filtering it must never be extended to hide real failures.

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
   this path — record `inChromePossible:false` as host evidence in the v2 cache), extension must be installed + connected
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

- **Claude:** confirm auto-compact is not disabled (`autoCompactEnabled` is not false and
  `DISABLE_AUTO_COMPACT` is unset), and the adopted environment is
  `CLAUDE_CODE_AUTO_COMPACT_WINDOW=250000` plus `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=60` — approximately
  `150000` tokens. It works headless (`claude -p`) and across `--resume`. (Manual fallback:
  `/compact [focus]`.)
- **Codex:** confirm `~/.codex/config.toml` has `model_auto_compact_token_limit = 150000`. Do not hand-set
  `model_context_window`; a wrong value desynchronizes the compaction counter.

If auto-compaction is disabled **or differs from the adopted values** on a driver this run depends on →
**surface the exact mismatch and recommend restoring the adopted policy** before a long run (a skill can't flip
the setting itself). Compaction degrades skill/plan text in context, so `mega-mind`'s nudges always re-read the
SKILL/plan **by path** after a likely compaction — auto-compact keeps the session alive; the by-path re-read keeps
it on-spec.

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

Missing optional CE → skip the CE-provided steps and say so. Missing optional gstack → skip `/autoplan`
(`mega-plan`) and say so. This does **not** override a resolved required-provider gate: an explicitly requested
missing CLI or a selected spawned launch whose real probe fails must stop rather than silently downgrade.
Missing **default optional opposite provider** → surfaced solo review; an explicitly selected provider never
downgrades. Missing in-Chrome tool → non-image evidence + surface. The conductor runs with what's present unless
a resolved hard gate fails.
