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
- [ ] **Claude CLI installed + subscription-authed** — when Codex hosts, the cross-model reviewer is Claude
      (`claude -p`). No Claude → solo mode only.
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
- [ ] Subscription auth (not API keys) for codex + claude.
- [ ] Auto-compaction on; sandbox = `workspace-write` + network enabled.
- **Pass:** any mega-skill prints a clean preflight, no missing-dep surprises.

## Phase 1 — Cross-model plumbing smoke test (riskiest new thing under Codex)
- [ ] A `claude -p` reviewer call works from a Codex session (real output, authed).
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

## Experiment (not a gate) — compaction threshold × phase-boundary compaction

**Hypothesis (2026-07-21):** the pack's compact-at-phase-boundaries guardrail (in `mega-build`/`mega-review`/
`mega-auto` SKILL.md) and Codex's `model_auto_compact_token_limit = 150000` (config key verified real in the
binary; note Claude Code has **no** equivalent numeric setting — `autoCompactEnabled` is boolean-only) should
**compose, not conflict**: boundary compaction is the primary mechanism (compacts at cheap moments where the
detail is already in the `-log.md`), and the 150k threshold becomes a backstop that only fires when a single
phase runs long enough to exceed it — exactly the case where a backstop is wanted. Expected upside: lower
per-turn input burn + less long-context quality degradation. **Deliberately NOT set yet.**

- [ ] Run 3–5 comparable `mega-build`/`mega-auto` tasks **without** the config key (boundary compaction only);
      record per-run token burn, wall time, review rounds, and any mid-phase auto-compact events.
- [ ] Repeat with `model_auto_compact_token_limit = 150000` set.
- [ ] Compare: (a) is there a big improvement at all? (b) how much attributes to the **threshold** vs. the
      boundary-compaction habit alone? (c) did the backstop ever fire mid-phase, and did the run recover cleanly
      from the `-log.md`?
- **Adopt the config key only if (a) is real and (c) is clean.** Provenance: a claimed-improvement tweet whose
  Claude half cited a nonexistent setting — mechanism plausible, self-report unreliable, hence measure first.

---

_Written 2026-07-07; updated 2026-07-10 (added the codex-binary-reachable check, the interactive model-switch
surfacing test, and the mega-mind rate-limit-waiting test); 2026-07-21 (added the compaction-threshold
experiment). See the mega-skills README (loop + scheduler table,
roles), `mega-auto/references/setup.md`, `board-adapters.md`, `loop-runbook.md`, `host-adapter.md` (invocation
decision), and `mega-mind/references/pm-loop.md` (rate-limited state)._
