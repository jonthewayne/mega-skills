# mega-auto setup — stand up the loop in one interactive pass

`mega-auto setup` (say "set up my loop") is an **interactive configurator**: it interviews you, verifies the
target repo, wires the board + credentials, emits the scheduled task for your host, and does a **bounded dry-run
verify** — so a working overnight loop is a few questions away. It **builds no product code** and **never writes a
secret value into the repo, a config the repo tracks, or the scheduler prompt/log.**

## 0. Verify the target repo FIRST (the loop can't run without this)

Before anything board-related, confirm the code repo the loop will build in can actually host the loop:
- **A git remote exists** (`git remote -v`) — the claim CAS pushes lock refs to it.
- **An integration branch exists and is NOT `main`** (default `dev`; `worktree.md`'s invariant). No integration
  branch → **stop** and tell the user to create/designate one.
- **Claim-ref push+delete works** — create then delete a throwaway `refs/agent-claims/_setup-probe-<nonce>`
  (unique commit + a per-run nonce so a crashed/concurrent setup can't false-fail this check) to prove push/delete
  permission. If it fails (no perms / protected refs), **stop** with the exact fix.

If any of these fail, setup halts here — a board without a pushable repo can't drive the loop.

## 1. Interview (ask, don't assume)

1. **Which board?** — `GitHub Issues` (recommended, zero-setup) · `fizzy.do` · `Linear` · `Other`. Then the
   board specifics (see `board-adapters.md`); for `Other`, run the **research step** (look up its API + auth, tell
   the user exactly what to generate and where, then collect it).
2. **Concurrency cap** (default `3`).
3. **Schedule** — interval / nightly time.
4. **Which host drives?** — `Codex` (recommended) or `Claude`.
5. **Task visibility (Codex only, optional)** — Desktop worktree threads vs the Triage queue.

## 2. Credentials — collect → store outside the repo → verify (airtight)

- **Store the value ONLY in the host secret store or a file OUTSIDE the repo tree** — e.g.
  `~/.config/mega-auto/<board>.env`, created `chmod 600`. If a secret path must live under the repo, it MUST be
  `git check-ignore`-confirmed ignored before any value is written; otherwise refuse and use `~/.config`.
- **Emitted artifacts reference the secret by NAME/handle, never by value** — the loop config and the scheduler
  prompt contain `$LINEAR_API_KEY` (a reference the scheduler injects), never the key itself. **No secret ever
  appears in a repo file, the scheduler prompt, or a log line.**
- **Verify with a read-only call** (`gh auth status` / a Linear `viewer` query / the fizzy base URL) and report
  success before continuing; a failed verify stops setup with the exact fix.
- **Never self-grant broader permissions** to make it work — surface what's needed; the user provides it.

## 3. Emit the artifacts (host-version-aware)

First **confirm the scheduler feature exists in the installed app** — the emitted instructions are
host-version-dependent; if the app lacks the panel, say so and offer the raw `cron`/`launchd` fallback. Then write:

- **Loop config** — a deterministic path (`~/.config/mega-auto/<project-slug>.loop.json`): board type,
  ready-marker, cap, repo, integration branch, secret **names**. (This path is also the idempotency key — §-idem.)
- **Scheduler entry for the chosen host**, with copy-paste steps and a **named entry key** (`mega-auto:<project-slug>`)
  so a re-run updates rather than duplicates:
  - **Codex Desktop → Automations** (per project): cron + the pre-filled runbook prompt. (If your version exposes
    it, the Automations tab is under the project; confirm before instructing.)
  - **Claude Desktop → Routines**: interval/cron + the same prompt; enable "Keep computer awake" if present.
- **The pre-filled runbook prompt** — the `loop-runbook.md` template with `<board>`, `<ready-label>`, `<cap>`,
  repo, and skill path substituted (secret **names** only).

## 4. Dry-run verify — bounded, and honest about each result

Run a **no-build** dry-run; report each result separately (don't collapse into one "pass"):
- **Board reachable + credential valid** — the read-only list/viewer call succeeded (0 ready tasks is still a pass
  for *reachability*).
- **Claim CAS verified** — always testable *without a real task*: create then delete
  `refs/agent-claims/_dryrun-<nonce>` with a unique claim commit; exactly-one-winner behavior is a property of the
  git server (already proven), this just confirms *this remote* accepts it.
- **Comment op** — verified **only if** a real test task exists; if the board has no delete/edit-comment op, say
  so and **leave** the "mega-auto setup verified" note (or skip commenting) rather than promise a clean removal.
- **Scheduler** — reported as **emitted, not executed** (setup writes the entry; it does not prove the scheduler
  will fire with the injected env — the first real run does).

## 5. Hand-off + security checklist

Summarize board · ready-marker · cap · schedule · host · config path · scheduler entry key · "feed it work by
labeling a task `ready-for-agent`." Then confirm the **security checklist** explicitly:
- ✅ no secret **value** in any repo file, the loop config, the scheduler prompt, or a log;
- ✅ secret file is outside the repo (or `git check-ignore`-confirmed) and `chmod 600`;
- ✅ only read-only calls were made during setup; no permissions self-widened.

## Idempotency

Re-running setup is **update-in-place**, keyed on the deterministic config path
(`~/.config/mega-auto/<project-slug>.loop.json`) and the named scheduler entry (`mega-auto:<project-slug>`):
overwrite the config, replace the scheduler entry of that key. Never duplicate.

## Guardrails

- **No secret value in the repo, the config, the scheduler prompt, or logs — ever.** References by name only.
- **The dry-run never builds**; each check is reported with its true scope (see §4).
- **Verify the target repo (remote + integration branch + claim-ref push) before emitting anything** (§0).
- **Never self-widen permissions.** Setup asks; it doesn't unblock itself.
