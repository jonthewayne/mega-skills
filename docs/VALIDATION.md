# Codex-as-driver validation checklist

A step-by-step shakedown of the mega-skills pack **and** the Codex-as-driver approach — ordered cheapest →
riskiest so you fail fast. Nothing here has been run end-to-end under a Codex host yet (all authored + cross-model
reviewed; the writer adapter + loop CAS were CLI-dogfooded only). Start at Phase 0 → 1; if the cross-model
plumbing (Phase 1) works under Codex, everything downstream is high-confidence.

> **Resolved 2026-07-10:** the `codex` binary had moved — OpenAI **bundled it into the ChatGPT app** at
> `/Applications/ChatGPT.app/Contents/Resources/codex` (old `/Applications/Codex.app` is gone). Re-pointed
> `~/.local/bin/codex` → the new path; `codex --version` = `0.145.0-alpha.18` (was 0.144.0-alpha.4) (note: **alpha** channel now — suspect the version if a `codex exec` behavior shifts). Phase 0's
> first check catches this class of breakage.
>
> **Heads-up:** the **fizzy adapter is currently a spec, not concrete** (hosted fizzy.do's public agent API was
> undocumented in our research). A fizzy API key turns Phase 4 into "discover the real API + wire it," not just
> "run it." GitHub Issues is the one fully-concrete adapter.

---

## Prerequisites — have these ready first
- [ ] A **throwaway test repo** with a **git remote** + a **non-`main` integration branch** (`dev`). The worktree/PR
      flow and the loop's claim-lock (`git push refs/agent-claims/*`) both need a pushable remote.
- [ ] Install/authenticate the **other provider's CLI only if a resolved test role will use it**. With defaults,
      an absent Claude CLI under Codex selects surfaced solo mode; an explicitly requested Claude role requires
      `claude -p` and becomes a hard gate.
- [ ] **fizzy API key** + a fizzy board with 2–3 test tasks, one marked "ready."
- [ ] A few dummy tasks (e.g. "add a /health endpoint") to feed the loop.

## Phase 0 — Codex environment readiness (preflight)
- [ ] **`codex` + its companion binaries reachable** — `command -v codex` resolves to a **real executable**, AND
      the sibling helpers **`codex-code-mode-host`** and **`codex_chronicle`** are symlinked *next to it* (Codex
      looks for them beside the `codex` symlink — e.g. `~/.local/bin/` — NOT inside the app bundle). We hit **both**
      after OpenAI moved Codex into `/Applications/ChatGPT.app`: the main binary first dangled to a deleted
      `/Applications/Codex.app`, and after relinking, `codex-code-mode-host` was missing → Codex ran but **couldn't
      read files** (silent review failures). Fix:
      `ln -sf /Applications/ChatGPT.app/Contents/Resources/{codex-code-mode-host,codex_chronicle} ~/.local/bin/`.
- [ ] 5 mega-skills visible in Codex (symlinked — confirm Codex loads symlinked skills; only unverified env bit).
- [ ] **CE for Codex** installed (marketplace + `bunx @every-env/compound-plugin install compound-engineering --to codex` + manual `/plugins` step).
- [ ] **gstack for Codex** (`./setup --host auto`).
- [ ] **Codex Chrome extension** installed + connected (e2e dogfood gate).
- [ ] Subscription auth (not API keys) for each provider this test run will spawn; unused providers are not
      checked.
- [ ] Adopted auto-compaction settings: Claude window `250000` at `60%`; Codex
      `model_auto_compact_token_limit = 150000`. Sandbox = `workspace-write` + network enabled.
- **Pass:** any mega-skill prints a clean preflight, no missing-dep surprises.

## Phase 1 — Cross-model plumbing smoke test (riskiest new thing under Codex)
- [ ] **Unused-provider case:** with no role requiring Claude, a missing or unauthenticated Claude CLI is ignored;
      preflight does not prompt for installation/authentication.
- [ ] **Default-fallback case:** with the opposite CLI absent and no explicit provider override, preflight
      surfaces solo mode once and continues with a separate same-provider reviewer.
- [ ] **Explicit-provider case:** request a Claude role with Claude absent → preflight hard-stops instead of
      silently rewriting the role.
- [ ] **Real capability case:** a required `claude -p` reviewer call works from the exact Codex worker
      environment and returns the requested marker. `claude auth status` alone does not pass the gate.
- [ ] **Broken-auth case:** CLI/status present but real inference returns 401/auth failure → checkpoint + hard
      stop, no retry loop and no downgrade to solo.
- [ ] **Desktop-auth case:** when the minimal probe succeeds through the desktop login or macOS Keychain,
      preflight accepts it and does not recommend `setup-token`.
- [ ] **Detached-Keychain case:** when a required detached macOS Claude probe fails with `-25308`, preflight
      recommends `claude setup-token` and reruns the real probe after repair.
- [ ] **Subscription-only/secrets case:** run probes with API/gateway variables removed; if only an API key
      works, hard-stop. Confirm token values never appear in output, the preflight cache, or git.
- [ ] **Exact-launch case:** two spawned roles using the same CLI but different model, effort, cwd, or sanitized
      environment are probed as separate launch specs, with each probe carrying its real model/effort.
- [ ] **Reuse case:** after a clean probe, inspect the real author/reviewer/resume invocation and confirm it uses
      the same executable, cwd, model/effort, subscription-only environment, and built-in provider configuration.
- [ ] **Provider-route case:** Codex API-key login, `model_provider`/`openai_base_url` overrides, and Claude
      API/cloud/gateway routes are rejected rather than accepted as subscription auth.
- [ ] **Failure-classification case:** a quota/reset response follows the rate-limit policy, while TLS/DNS/server
      failures surface their real cause; neither is mislabeled as authentication failure.
- [ ] **Mega Mind demand case:** a status-only/no-action pass and a Claude `send_message` nudge perform no provider
      probe; a selected `claude -p`/`codex exec` action probes only after worker classification and immediately
      before launch.
- [ ] Writer adapter, inverted direction: "plan with **Fable**" under Codex → shells to
      `claude -p --model claude-fable-5 --permission-mode acceptEdits` → returns a plan file (verify non-empty).
- [ ] Roles resolve + print (`planner: … · plan-reviewer: … · builder: … · code-reviewer: …`) with the right models.
- [ ] **Interactive model-switch *surfaces*, not silent sub-thread:** on a thread set to model A, ask to "plan
      with **model B**" → the skill **stops and asks you to switch this thread to B** (interactive-authoring stays
      native in your thread), and does **not** quietly spawn a subprocess. Then confirm the opposite in
      `mega-auto`/unattended: the same mismatch **auto-spawns** at B without asking.
- **Pass:** Codex-host + Claude-reviewer round-trips cleanly; roles map to the named models; interactive
  mismatch prompts a thread-switch while unattended mismatch auto-spawns.

## Phase 2 — Each skill on a throwaway target
- [ ] **mega-plan** a tiny idea (try "plan with Fable") → gated flow, `/autoplan`, plan-review loop (Codex writes /
      Claude reviews) converges, baseline stamped, never auto-builds.
- [ ] **mega-build** that plan (try "build with Codex on high") → build → convergence loop (Claude reviews) → e2e
      in Codex-Chrome → honesty → doc-currency incl. a **dev-log fragment** → PR.
- [ ] **E2E screenshot guard (project-agnostic, security-relevant):** the reel lands in `docs/e2e/<plan-slug>/`;
      a frame showing real/authenticated data (or any uncertain one) is **held to gitignored `_private/`**
      (fail-closed); the pre-commit checks pass (`git ls-files '*_private/*'` empty, then the staged-path grep
      empty); only clearly-public frames commit. **Confirm no real user data reaches the commit.**
- [ ] **Decision audit (new):** a build with a spec-silent choice yields a ledger entry (choice · alternative ·
      falsifier) in the `-log.md` run section; the reviewer's **inverse question** surfaces ≥1 unreported
      decision; the PR body carries `## Decisions` (≤5 lines, `wrong if …` falsifiers); an empty audit says
      `none` explicitly. **Spawned-builder variant:** a cross-CLI builder delivers ledger entries as an on-disk
      artifact. **Light path:** planless run writes `.mega/decisions.md`, Gate 4 consumes + removes it (never
      committed). **Solo mode** marks the section `not independently cross-checked`.
- [ ] **What-this-changes section:** every new plan carries it; internal plans get sentences, user-facing plans
      get capability lines; Gate 3 refreshes it to shipped state; no separate file appears.
- [ ] **mega-review** on existing code → review-only path (decision audit runs reviewer-half only — no
      fabricated self-report).
- [ ] **mega-mind** watching the mega-build worker → programmatic nudge (`codex exec resume`, no tap).
- [ ] **mega-mind rate-limit waiting (the "keep going" fix):** when the worker — or a model it delegates to (a
      Codex `builder` under a Claude worker) — hits a usage/rate limit, the PM classifies it **rate-limited /
      cooling-off** → **waits** (does NOT nudge), notifies **once** with the reset ETA, and **auto-resumes at
      reset** (Claude worker = one tap at the reset, surfaced to your phone; Codex worker = zero-touch). It must
      **not** fire a "keep going" nudge into a live limit, and must **not** re-notify every tick.
- [ ] **mega-mind hang detection (liveness ≠ progress — the 6.5h-hang bug):** a worker whose process is **alive
      but log static + 0 files changed** for > `T_hang`, **with no rate-limit error**, is classified **hung / no-
      progress** — NOT "working," NOT "cooling-off" — and **surfaced with evidence + interrupt/relaunch
      recommended, never waited on** (a silent hang has no reset → waiting would be infinite). Verify the PM uses
      **cheap `stat`/`git` deltas each tick** (not a full transcript re-read), and **positively verifies output
      resumes** after a relaunch rather than assuming.
- [ ] **Token efficiency of the watch:** a steadily-producing worker costs ~a couple shell calls/tick (no re-read
      + re-reason); when every watched worker is cooling-off/idle, the PM backs its cadence off to the nearest
      reset ETA (long sleep) instead of ticking tight.
- **Pass:** each skill completes; reviewer is genuinely Claude; delegate absent (roles only); a rate-limited
  worker is waited-out + auto-resumed; a **hung** worker is caught by log-growth (not liveness) and
  relaunched, never waited on; the watch is cheap per tick.

## Phase 3 — mega-auto, single task, end-to-end
- [ ] **Light path:** `mega-auto "<small bug>"` → size=light → worktree → build → review → PR to `dev` (no plan,
      review still runs).
- [ ] **Full path:** `mega-auto "<small feature>"` → plan → plan-review → build → review → PR.
- [ ] Never targets `main`; opens a PR (doesn't merge); a genuine-decision task **parks** (comment + label), no prompt.
- **Pass:** both paths produce a PR to `dev`, worktree isolated, auto-mode silent.

## Phase 4 — Board adapter + fizzy (uses your key)
- [ ] **Discover the real fizzy API** with the key — list tasks, read status/labels, comment, close/move. (Turns
      the fizzy adapter spec → concrete.)
- [ ] **mega-auto setup** → pick fizzy → paste key → stored outside repo (`~/.config/mega-auto/…`, chmod 600, never
      committed), verified via a read-only call.
- [ ] **Dry-run:** fizzy reachable · claim CAS via synthetic ref against the test remote · scheduler emitted. All green.
- **Pass:** setup wires fizzy end-to-end, key never touches the repo, dry-run green.

## Phase 5 — The loop (scheduled automation)
- [ ] Create the **Codex Automation** (per-project, cron) from setup's emitted prompt; keep-awake on.
- [ ] Fire once manually → lists ready fizzy tasks, **atomically claims** one, dispatches mega-auto, opens a PR,
      parks escalations.
- [ ] Concurrency + idempotency: 2–3 ready tasks, cap=2 → exactly the cap run, no double-pick, stale-lock recovery.
- [ ] Overnight run (Mac awake) → wake to PRs + a Triage queue.
- **Pass:** an unattended fire drains ready tasks into PRs, no double-work, no stalls.

## Phase 6 — The "new approach" specifics
- [ ] **Roles in anger:** Fable plans / Codex-high builds / Opus reviews — confirm from transcripts each phase used
      the named model.
- [ ] **Codex remote control:** steer/approve from ChatGPT-mobile mid-run without the Claude-Desktop disconnect pain.
- [ ] **Sidebar/Triage:** confirm where loop output lands (Triage); whether worktree threads show in the
      project-sorted sidebar (openai/codex#26875, Windows-tagged → likely fine on Mac).
- [ ] **dev-log:** fragments accumulate under `docs/dev-log.d/`; rollup renders newest-first.
- **Pass:** model-per-phase + remote-control + visibility all hold under real use.

---

## Adopted compaction policy — regression checks

**Adopted on both factory Macs, 2026-07-24:** Claude uses
`CLAUDE_CODE_AUTO_COMPACT_WINDOW=250000` with `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=60`; Codex uses
`model_auto_compact_token_limit = 150000`. Both therefore target approximately `150000` tokens. The `250000`
window is not the trigger. Phase-boundary compaction remains the preferred cheap point, while the numeric
threshold is the backstop.

- [ ] Preflight recognizes the exact adopted values on each driver the run depends on and ignores unused
      providers.
- [ ] Enabled-but-wrong values (not only a disabled setting) surface the exact mismatch: Claude window/pct other
      than `250000`/`60`, or a Codex limit other than `150000`.
- [ ] A run that compacts mid-phase resumes from the plan + progressive `-log.md`, then re-reads the skill/plan
      by path before continuing.
- [ ] A phase-boundary compaction preserves the resolved roles, current phase, outstanding findings, next
      action, and artifact paths.
- [ ] Record any regression in correctness, review-round count, wall time, or recovery after compaction; do not
      remove the adopted threshold merely because one run is noisy.

---

_Written 2026-07-07; updated 2026-07-10 (added the codex-binary-reachable check, the interactive model-switch
surfacing test, and the mega-mind rate-limit-waiting test); 2026-07-24 (adopted the 150k compaction policy and
added demand-driven spawned-provider auth regression cases). See the mega-skills README (loop + scheduler table,
roles), `mega-auto/references/setup.md`, `board-adapters.md`, `loop-runbook.md`, `host-adapter.md` (invocation
decision), and `mega-mind/references/pm-loop.md` (rate-limited state)._
