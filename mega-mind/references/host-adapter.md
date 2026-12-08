# Shared module: Host adapter (invoking a role in a spawned CLI — author, review, resume)

Resolves how to **call a spawned CLI** for any role that runs **outside the current thread** — a **different CLI**,
*or the **same CLI at a different model/effort***, as an **author** (the writer adapter) or a **reviewer** — and how
to **resume** a reviewer across rounds. The role *model* (who does each phase, the config grammar, defaults,
natural language) lives in `roles.md`; this module is the *invocation*.

## Orchestration ownership gate

Resolve the run mode before resolving a launch. In **standalone** mode Mega Skills owns the workflow conductor and
may invoke the host's CE capabilities, its independent reviewer lane, browser evidence, and selected worktree
policy. In **caller-owned** mode the caller (Prism) is the sole controller: it supplies the role bindings and owns
launching, model/harness/funding selection, retries, cancellation, and serial/parallel scheduling. Mega Skills
returns bounded assignment requests, findings, evidence, and typed handoffs; it must not spawn a second controller,
choose a replacement model, or start a nested reviewer, dogfood, or worktree loop.

The ownership split is intentionally narrow and auditable:

| Concern | Standalone owner | Caller-owned owner |
|---|---|---|
| workflow lifecycle and phase routing | Mega Skills | caller |
| role/model/harness/funding binding | Mega Skills + manifest/preflight | caller |
| reviewer launch and retry | Mega Skills | caller; Mega validates the binding only |
| browser dogfood and evidence decision | Mega Skills' finalize gate | caller; Mega returns an evidence request/result |
| worktree creation/landing | Mega Skills when opted in | caller; Mega declares required scope |
| serial/parallel policy | Mega Skills' worktree/CE unit checks | caller |

This is a boundary, not a second protocol implementation. Use the versioned caller-owned envelope/result contract
when present; if a required binding or capability is missing, return its typed unavailable/needs-human result rather
than falling through to standalone defaults.

## Factory route authority

In standalone mode, when the factory `model-routing` skill is installed, read it and
`model-routing/references/exec-workers.md` before a spawned call. Those files own pool resolution, exact model
slugs, effort/context defaults, separate-worker templates, and ledger verification. This module still owns
artifact contracts, reviewer isolation, resume lifecycle, hang detection, and failure handling. Its provider
examples are illustrative; never let one override the route selected by `model-routing`.
In caller-owned mode the caller's bindings are authoritative: validate them, and do not re-resolve them
through `model-routing`.

## Precondition — prove only the launch this run will spawn

After role resolution (or `mega-mind` target/transport selection) and the invocation decision below, every
distinct spawned launch spec — resolved executable, model, effort, cwd, and sanitized environment/provider
config — must pass `preflight.md` §5's minimal real inference **once for this mega run, from the exact
launching environment**. The real author/reviewer/resume call must reuse that same subscription-only launch spec;
do not probe with API/gateway variables removed and then invoke with them inherited. Do not probe an unused
provider. A successful desktop/Keychain-backed probe is enough; headless token setup is only remediation when a
required detached CLI cannot authenticate.

## Controlled-helper transport

This implements the `subagent-*` policy from `roles.md`; it is separate from the phase-role adapters below.
The launch rules in this section apply in standalone mode.

- Native Codex helper in the active phase: omit `model` to preserve the phase route, pass the resolved
  `reasoning_effort`, and map context to `fork_context=false|true`.
- Codex helper on another provider or outside the active phase: resolve the concrete route and use
  `codex exec -m <model> -c model_reasoning_effort=<effort>` with a complete brief. Separate processes support
  `context=none` only. A local-router route must use the active adapter from `model-routing`; under OpenCodex a
  provider-prefixed route must not force `model_provider=openai` and must be verified in its ledger. Do not copy
  that syntax or evidence source to Prism. A plain Codex model uses the native Codex subscription.
- Claude helper: use native Agent only when it can express and verify model, effort, and context. Otherwise use
  `claude -p --model <model> --effort <effort>` with task-appropriate tools/permissions and a complete brief;
  this path supports `context=none` only. Tool-less mode is for prose-only review, not a general default.
- Every separate route is a `REQUIRED_SPAWNED_LAUNCH` and must pass the exact preflight capability proof.
  `context=all` plus a separate route is invalid: stop/park rather than silently changing context.

The preflight line records the run default. Print a concrete `helper-launch:` line for a cross-phase resolution
or per-task exception so the actual model, effort, and context remain auditable.

In caller-owned mode, emit the bounded helper request and let the caller launch it; do not create a second
controller.

## Which CLI runs a role — an invocation decision, not just host-vs-other

**Invariant shorthand:** I3 — an inline script is not a subprocess role: code/text produced by the conductor's own
shell or editor is conductor work — never a "builder subprocess", and text the conductor writes itself is never a
"reviewer verdict".

> **Detecting which host you are — use the positive Codex markers, never the absence of a sandbox.** Verified on
> Codex v0.147.0-alpha (2026-08-18): a `codex exec` process always carries **`CODEX_THREAD_ID`** and
> **`CODEX_CI=1`**. `CODEX_SANDBOX` is set (`seatbelt`) only while a sandbox is *active* — a
> `codex exec -s danger-full-access` conductor has none — and **`CODEX_SESSION_ID` is version-dependent**
> (absent on the v0.147.0-alpha probes; present and mirroring `CODEX_THREAD_ID` in a 2026-08-18 full-access
> run), so never key detection on it either way. A live full-access conductor concluded "host = `claude`, no `CODEX_SESSION_ID` / `CODEX_SANDBOX` set"
> while running inside Codex. Test `CODEX_THREAD_ID`; treat a missing `CODEX_SANDBOX` as *unsandboxed*, not as
> *not-Codex*.

- **Standalone reviewers are ALWAYS a separate resumable session** (`codex exec` / `claude -p`) — never the current
  host thread, so the reviewer is independent and is never the writer's own thread. This holds even when the
  reviewer's CLI == host: **solo** mode still uses a separate same-model thread. In caller-owned mode the caller
  launches the reviewer; Mega Skills emits the bounded review request and never launches a second reviewer itself.
- **The reviewer invocation must create a REAL session** — a Codex session file on disk / a real `claude -p`
  process. Reviewer text produced by the conductor itself ("simulated review") is I3-invalid and counts as no
  review.
- **Run mode drives this — and it is NOT the `auto` flag.** `auto`/`auto pr` only change *commit/PR* behavior; a
  `mega-build auto` run is still **interactive** (a human is watching). Run mode = **interactive** (`mega-plan`,
  `mega-build`, `mega-review` — a human is present) vs **unattended** (`mega-auto`, or a deliberately-headless
  `claude -p`/`codex exec` worker — no human). **Every writer phase resolves its role, then runs this decision**
  (including a same-CLI, different-model/effort mismatch — don't assume the host builds in-thread).
- **In standalone mode, a writer role runs in the current host thread ONLY when its CLI == host AND its model AND effort already
  match the current session.** Otherwise the requested model/effort is honored via the **writer adapter** below —
  *how* depends on run mode:
  - **Interactive: SURFACE it, don't silently sub-thread.** For a host-CLI writer whose **model _or_ effort**
    differs from the session, **stop and print this line verbatim, then WAIT for input:**
    ```
    ⚠ conductor model <X> ≠ resolved <role> <Y> — say 'proceed' to spawn <Y>, or re-state roles
    ```
    **Ask the user to switch this thread** to the requested setting — e.g.
    *"The resolved planner binding differs from this thread. Switch the thread to the resolved setting so it plans
    here, interactively."* Native-in-thread is strongly preferred for **interactive-authoring phases** (notably
    `mega-plan`'s `planner`) where the gates/clarifying-questions/draft-shaping only work in your live thread. If
    the setting **can't be matched in-thread** (e.g. the thread exposes no effort control, or current effort is
    unknown), say so and offer the headless sub-process as the fallback — never silently proceed at the wrong
    setting.
  - **Unattended (no human to switch):** spawn the correctly-configured `codex exec` / `claude -p` at the
    requested `--model` + effort. It does **not** silently run as the session's model. (Reviewers always spawn
    independently in standalone mode — see above.)
- **In caller-owned mode, skip this local launch decision.** The caller supplies the exact launch binding and
  chooses whether/where to run it. Mega Skills returns the bounded work order and verifies the binding; it never
  creates a hidden child session to repair a missing or mismatched binding.
- **The cross-model reviewer defaults to the opposite CLI of the writer of that phase** (`plan-reviewer` with
  `planner`, `code-reviewer` with `builder`). Opposite CLI present → cross-model (the default); absent → **solo**.
  `roles.md` picks the model; this module makes the call and keeps the reviewer off the writer's thread.

| Writer CLI | Cross-model reviewer CLI | Author call (host thread only if writer==host & model+effort match) | Reviewer call |
|------------|--------------------------|---------------------------------------------------------------|---------------|
| `claude` | `codex` | current thread, else `claude -p` | `codex exec` |
| `codex`  | `claude` | current thread, else `codex exec` | `claude -p` |
| `gateway` | `claude` **(local subscription)** | always spawned — gateway writer block below | `claude -p` |

> A `gateway` writer is **never** the current thread (the host thread is on a subscription provider, and
> `model_provider` is session-global per process — a subprocess is the only way to switch). It is also never
> selected implicitly: see `roles.md` §4b.

### DON'T — forbidden pattern (observed 2026-08-18, "I was only applying the reviewer's fix" edition)

> A `mega-build` resolved to `builder=gateway/openai/gpt-5.6-luna/high` skipped the build phase outright. It ran
> the reviewer first against the seeded bug, **applied the reviewer's one-line fix with its own `apply_patch`**,
> reran the tests, and wrote `builder: gateway openai/gpt-5.6-luna/high` into the log. It never spawned the
> builder once — the only gateway call in the entire run was the `preflight.md` §5a auth probe.

**Applying a reviewer's suggested change yourself is building.** That the edit is one line, obvious, or dictated
verbatim by the reviewer changes nothing: once a writer role resolves to anything but the current thread, *every*
edit to the worktree in that phase goes through that writer's spawned session — fixes fed back from review
included. A conductor that patches the file itself and then names a builder in the log has filed a **phantom
builder** claim: the code can be correct and the log still false. If the builder cannot be spawned, that is a
`preflight.md` outcome (checkpoint/STOP, or ask when interactive) — never a licence to type the fix in.

- **Persistence is a resolved host capability, not a model promise.** `/goal` or an equivalent continuation facility
  attaches to the launching session, not to an arbitrary role. Probe the selected host/worker before relying on it;
  spawned calls must use the conductor's checkpoint/resume contract when the capability is absent. Caller-owned
  runs use the caller's lifecycle and resume policy, never a nested `/goal` or PM loop.

## Writer adapter — authoring a phase in a spawned CLI (write-to-disk contract)

Used whenever a writer phase runs **outside the current thread** — either a **different CLI**, or the **same CLI at
a different model/effort** (in an **unattended** run, *or* an **interactive** run where the user accepted this
subprocess fallback instead of switching the thread). The spawned CLI **authors the artifact on disk** and the
host re-reads it. **Stdout is a log, never the deliverable.** (Dogfooded both directions — see any
`mega-auto`/`mega-build` build log Gate 0.)

```bash
# Codex authors (from a Claude host, or a Codex-native builder): writes the file, then the host reads it.
# Preflight already rejected API-key login, custom model_provider, and openai_base_url FOR THIS ROLE.
# (That sanitation is per-role. An explicitly-resolved `gateway` role uses its own block below and is
#  deliberately exempt — it needs the key present. Every non-gateway role stays subscription-only.)
env -u OPENAI_API_KEY -u OPENAI_BASE_URL "$CODEX_BIN" exec -m <model> -c model_provider=openai \
  -c model_reasoning_effort=<effort> -s workspace-write -C <worktree> \
  "<author prompt naming the exact output path>" < /dev/null
#   -s workspace-write  REQUIRED to write.   < /dev/null  MANDATORY (else it blocks on stdin).
#   --skip-git-repo-check  only if <worktree> is not a git repo (a real worktree is → normally omit).

# Claude authors (from a Codex host): run with cwd inside the worktree.
env -u ANTHROPIC_API_KEY -u ANTHROPIC_AUTH_TOKEN -u ANTHROPIC_BASE_URL \
  -u CLAUDE_CODE_USE_BEDROCK -u CLAUDE_CODE_USE_MANTLE -u CLAUDE_CODE_USE_VERTEX \
  -u CLAUDE_CODE_USE_FOUNDRY -u CLAUDE_CODE_USE_ANTHROPIC_AWS \
  "$CLAUDE_BIN" -p --model <model> [--effort <level>] --permission-mode acceptEdits \
  "<author prompt naming the exact output path>" < /dev/null
#   --permission-mode acceptEdits  REQUIRED — without it `claude -p` returns exit 0 and writes NOTHING (silent-empty trap).
```

### Gateway writer (`<cli>=gateway`) — copy this block verbatim, substitute only the 4 placeholders

Used **only** when the role was explicitly resolved to `gateway` (`roles.md` §4b — never inferred, never a
fallback). Note the inversion from the two blocks above: those **strip** provider env to force subscription auth;
this one **requires** the gateway key to be present, so it must **not** be stripped. It is a separate spawn, so
the subscription-only sanitation on every other role is untouched.

```bash
# GATEWAY WRITER — substitute <MODEL_SLUG>, <EFFORT>, <WORKTREE>, <PROMPT>. Change nothing else.
export VERCEL_AI_GATEWAY_KEY="$(security find-generic-password -s VERCEL_AI_GATEWAY_KEY -w)"
[ -n "$VERCEL_AI_GATEWAY_KEY" ] || { echo "FATAL: gateway key not in Keychain"; exit 1; }

"$CODEX_BIN" exec \
  -c model_provider=vercel \
  -m <MODEL_SLUG> \
  -c model_reasoning_effort=<EFFORT> \
  -s workspace-write \
  -C <WORKTREE> \
  "<PROMPT>" \
  < /dev/null 2>&1 | grep -viE '^\{|models response|failed to refresh'
```

Placeholders — nothing else varies:

| Placeholder | Value | Example |
|---|---|---|
| `<MODEL_SLUG>` | full slug **with vendor prefix** | `openai/gpt-5.6-luna` |
| `<EFFORT>` | `none`…`max`; omit the whole `-c model_reasoning_effort` line if the model has no effort control | `max` |
| `<WORKTREE>` | absolute path to the build root | `/Users/…/repo` |
| `<PROMPT>` | the self-contained work order (names the output path + decision-ledger path) | — |

Four rules for this block, each a silent failure if missed:

- **`< /dev/null` is mandatory.** `codex exec` reads stdin to EOF and appends it to the prompt even when the
  prompt is an argument. Under any non-TTY shell it never reaches EOF, so Codex blocks in `resolve_root_prompt`
  **before creating a session** and hangs at 0% CPU forever. It is indistinguishable from a slow model.
  **Diagnostic:** no new file under `~/.codex/sessions/<yyyy>/<mm>/<dd>/` within ~10 s of launch = stuck on stdin.
- **`-s workspace-write` is required to write** (same as the Codex block above), and `-C <WORKTREE>` pins the
  write root. Add `--skip-git-repo-check` only if `<WORKTREE>` is not a git repo.
- **The `grep -v` filter is cosmetic, not error suppression.** Vercel's `/v1/models` returns `{"data":[…]}` where
  Codex expects `models`, so every run logs `ERROR … failed to refresh available models` and can dump ~340 KB of
  JSON to stderr. The run succeeds anyway. Do **not** treat that line as a failure.
- **Do not add `-c model_catalog_json`.** A pinned catalog only populates the interactive model *picker* and goes
  stale silently on Codex upgrade; `-m <slug>` needs none.

Resuming a gateway session uses the same rule as Codex below — `-C`/`-s` do **not** carry into
`codex exec resume`; pass `-m <MODEL_SLUG> -c model_provider=vercel -c model_reasoning_effort=<EFFORT>` (and
re-export the key) plus `--last` and the prompt.

- **Verify the artifact, never the exit code.** After authoring, assert the target file **exists and is
  non-empty** before carrying it forward — the Claude silent-empty case exits 0 with no file. Hard rule.
  **This applies identically to a gateway writer**, whose stdout is also just a log:
  ```bash
  [ -s "<output path>" ] || { echo "FATAL: writer produced no artifact"; exit 1; }
  ```
- Keep the author prompt self-contained (it doesn't share your context): name the output path, the plan/task, and
  the exact deliverable.
- **`builder`-role authoring only — two extra contract items** (they do NOT apply to a spawned `planner`, which
  may fan out research and records plan-time assumptions in the plan itself):
  - **Decision entries are a second required output.** The prompt names the run's **decision ledger path** (the
    conductor resolved it at run start — `plan-selection.md`) and requires an entry per spec-silent judgment
    call (choice · alternative · falsifier), or an explicit `none`; the verify step checks the ledger alongside
    the code artifact — stdout is never the carrier. IDs are assigned later by the audit phase, not the builder.
    (A review-only fixer reports only the decisions in its own fixes.)
  - **The spawned builder is subordinate.** The prompt states: do the work order yourself and report back — do
    not re-delegate the whole order. (Scoped to the work order: this does not bar `ce-work`'s unit
    parallelization, which the pack itself relies on, nor read-only review subagents.)

## Standalone reviewer is a resumable session — never a one-shot in-session subagent

In standalone mode, spawn the reviewer as a separate process and **resume the same session each round** so it keeps
context and intent. Do **not** use an in-session Task/Agent subagent for the loop — those are one-shot and can't be
resumed. In caller-owned mode, return the review request to the caller and let its harness provide the equivalent
resumable session; the same reviewer-is-independent invariant still applies.

### Codex as reviewer

```bash
# Round 1 — fresh session:
env -u OPENAI_API_KEY -u OPENAI_BASE_URL "$CODEX_BIN" exec -m <model> -c model_provider=openai \
  -c model_reasoning_effort=<effort> "<REVIEW PROMPT>"

# Round 2+ — resume the SAME session:
env -u OPENAI_API_KEY -u OPENAI_BASE_URL \
  "$CODEX_BIN" exec resume --last -m <model> -c model_provider=openai \
  -c model_reasoning_effort=<effort> "<FOLLOW-UP PROMPT>"
```

> **`codex exec resume` rejects the *session-shape* flags.** It **inherits** the original session's cwd + sandbox
> and **rejects** `-C` (cwd) / `-s` (sandbox) — put those on the **round-1** `codex exec` only; carrying them into
> resume out of habit errors out (an easy, non-obvious failure). It **does** still accept `-c <key=value>` (config
> override), `-m <model>`, and `--dangerously-bypass-approvals-and-sandbox` (verified via `codex exec resume
> --help`, 0.140.x) — so "no flags at all" is too strong; it's specifically `-C`/`-s` that don't carry.
> **Always re-pass** `-m <model>` + `-c model_provider=<provider>` (and effort) on every `codex exec resume` for a
> non-default-model role — resume does NOT inherit them, and for a gateway role the silent fallback re-bills a
> different model (live 2026-08-17: a DeepSeek-Pro reviewer resumed as `gpt-5.6-sol` at ~12x output price, with
> only a stderr warning; see plan Why §6).

### Claude as reviewer

> **`<model>` is the BARE model id — strip the `<cli>/` prefix.** A role resolves as
> `code-reviewer=claude/claude-opus-5/high`, but the flags take the pieces separately:
> `--model claude-opus-5 --effort high`. Passing the role string through verbatim
> (`--model claude/claude-opus-5`) fails with *"There's an issue with the selected model"*
> and exit 1 — verified. The same split applies to `codex exec -m`. Only `<cli>=gateway`
> keeps a slash in the model value, because there the slash is the **vendor** prefix
> (`-m openai/gpt-5.6-luna`), not the CLI.

```bash
# Round 1 — fresh session (run from the repo root so the session binds to this cwd):
env -u ANTHROPIC_API_KEY -u ANTHROPIC_AUTH_TOKEN -u ANTHROPIC_BASE_URL \
  -u CLAUDE_CODE_USE_BEDROCK -u CLAUDE_CODE_USE_MANTLE -u CLAUDE_CODE_USE_VERTEX \
  -u CLAUDE_CODE_USE_FOUNDRY -u CLAUDE_CODE_USE_ANTHROPIC_AWS \
  "$CLAUDE_BIN" -p --allowedTools "Bash,Read,Grep,Glob" --disallowedTools "Edit,Write,NotebookEdit" \
  --model <model> [--effort <level>] "<REVIEW PROMPT>" < /dev/null

# Round 2+ — continue the SAME session:
env -u ANTHROPIC_API_KEY -u ANTHROPIC_AUTH_TOKEN -u ANTHROPIC_BASE_URL \
  -u CLAUDE_CODE_USE_BEDROCK -u CLAUDE_CODE_USE_MANTLE -u CLAUDE_CODE_USE_VERTEX \
  -u CLAUDE_CODE_USE_FOUNDRY -u CLAUDE_CODE_USE_ANTHROPIC_AWS \
  "$CLAUDE_BIN" -p --allowedTools "Bash,Read,Grep,Glob" --disallowedTools "Edit,Write,NotebookEdit" \
  --continue --model <same-model> [--effort <same-level>] "<FOLLOW-UP PROMPT>" < /dev/null
```

#### The reviewer must be able to RUN the tests — `--allowedTools` is load-bearing

Without it, `claude -p` denies every tool call, so the reviewer can only *read* the code and reason
about what it would do. It will still find real defects — but its verdict is a **prediction**, not an
observation, and it is blind to anything that only appears at runtime (an import that doesn't resolve,
a dependency mismatch, a hang, environment-specific behavior). Verified 2026-08-17 on a repo with two
seeded bugs: the tool-less reviewer found both and honestly labelled its own evidence *inferred*; the
same model with `--allowedTools` ran `python3 -m unittest`, observed `FAILED (failures=2)`, and
reported *executed*. Same findings, different epistemic status — take the one backed by a run.

Three flag mechanics, all verified, all easy to get wrong:

> **`--allowedTools` is VARIADIC — never put the prompt directly after it.** It accepts a
> space-separated list, so it greedily swallows the next positional argument. Writing
> `--allowedTools "Bash,Read" "<REVIEW PROMPT>"` consumes the prompt as a tool name and the run dies
> with *"Input must be provided either through stdin or as a prompt argument when using --print"*.
> Always follow it with another **flag** (as above, `--model` / `--continue`), never with the prompt.

> **`< /dev/null` applies to `claude -p` too, not just `codex exec`.** Without it the CLI waits on
> stdin and logs *"no stdin data received in 3s, proceeding without it"* — it recovers rather than
> hanging, unlike Codex, but it costs 3 s on every single round for nothing.

> **`Bash` is granted unscoped on purpose.** Scoping to a runner (`Bash(python3:*)`) looks safer and
> isn't: `python3 -c "open('f','w').write(...)"` writes to the worktree anyway — **verified, the probe
> file landed.** Scoping only breaks the reviewer on projects that test with pytest/npm/cargo/go while
> blocking nothing. The sandbox already confines writes to the session cwd; the residual risk is a
> reviewer that "helpfully" edits what it found, which corrupts the loop because you can no longer
> tell whether the builder or the reviewer wrote a fix.

**So enforce `reviewer ≠ writer` by detection, not by permission.** The existing active checkout is the
default; `$WORKTREE` below names that checkout and is not permission to create another one. Do not create a
worktree merely for review. Capture a content-sensitive fingerprint for every Git repository in scope before
the review and re-check it after. A reviewer that modified anything is a protocol violation — stop and inspect
the mutation rather than silently accepting or reverting it.

```bash
REVIEW_STATE_SCRIPT="${CODEX_HOME:-$HOME/.codex}/skills/factory-workflow/scripts/review_state.py"
BEFORE="$(python3 "$REVIEW_STATE_SCRIPT" --repo "$WORKTREE")" || exit 1
# … run the reviewer …
python3 "$REVIEW_STATE_SCRIPT" --repo "$WORKTREE" --expect "$BEFORE" \
  || { echo "PROTOCOL VIOLATION: reviewer modified the checkout — discard this round"; exit 1; }
```

The script ships with the `factory-workflow` skill. If it is absent on a host, fall back to the weaker
`git status --porcelain; git rev-parse HEAD` snapshot and say so in the round's record; that fallback misses edits
to files that were already dirty.

The script detects changes to already-dirty tracked files, index state, nonignored untracked content, modes, and
symlink targets. Ignored generated artifacts are excluded. Run it separately for each nested repository in the
review assignment.

### Gateway as reviewer (`code-reviewer=gateway/…` — explicit only)

**Prefer the local Claude subscription.** This block exists for the case the user names after being told the
local subscription is exhausted (`roles.md` §4b) — e.g. *"use Fable via the gateway for review too."* Never
select it automatically, and never as a fallback from a failed subscription probe.

```bash
# Round 1 — fresh session:
export VERCEL_AI_GATEWAY_KEY="$(security find-generic-password -s VERCEL_AI_GATEWAY_KEY -w)"
"$CODEX_BIN" exec -c model_provider=vercel -m <MODEL_SLUG> \
  -c model_reasoning_effort=<EFFORT> "<REVIEW PROMPT>" \
  < /dev/null 2>&1 | grep -viE '^\{|models response|failed to refresh'

# Round 2+ — resume the SAME session (no -C / -s; they don't carry):
export VERCEL_AI_GATEWAY_KEY="$(security find-generic-password -s VERCEL_AI_GATEWAY_KEY -w)"
"$CODEX_BIN" exec resume --last -m <MODEL_SLUG> -c model_provider=vercel \
  -c model_reasoning_effort=<EFFORT> "<FOLLOW-UP PROMPT>" \
  < /dev/null 2>&1 | grep -viE '^\{|models response|failed to refresh'
```

**Run it from the repo root.** With no `-C`, `codex exec` binds to the current directory and refuses an untrusted
one: `Not inside a trusted directory and --skip-git-repo-check was not specified.` Inside the repo this never
fires; outside one, add `--skip-git-repo-check` to **round 1 only** (it is a session-shape flag and does not carry
into `resume`).

Cross-vendor still applies: a **gateway** reviewer must differ from the writer in *model*, not merely in route.
`builder=gateway/openai/gpt-5.6-luna` reviewed by `code-reviewer=gateway/openai/gpt-5.6-luna` is the same model
grading its own homework and is **rejected at preflight** — pick `anthropic/claude-fable-5` or similar instead.

> **Timeout — don't assume the `timeout` binary exists.** macOS has no `timeout` by default (it's `gtimeout`
> from coreutils, if installed). Prefer the harness's own per-call timeout (e.g. the Bash tool's `timeout`
> parameter). If you want a shell-level cap, use `gtimeout 180 …` only after checking `command -v gtimeout`;
> otherwise run the call plain and rely on the harness timeout. A large round-1 holistic review can legitimately
> take several minutes — give it room, then tighten later rounds.

> `--last` (Codex) / `--continue` (Claude) resume the most recent session in this directory. If you run other
> headless sessions concurrently in the same repo, capture the session id from round 1 instead and resume by id
> (`codex exec resume <UUID> …` / `claude -p --resume <session_id> …`).

## Execution discipline (applies to every reviewer call)

- **Foreground only, with a ~180s timeout.** Never background the reviewer or poll for it — that pattern stalls
  when the output isn't flushed. If it doesn't finish in ~3 min, kill it and re-run with a tighter prompt.
- **Never `sleep`/poll** for a reviewer process.
- **Long-running spawned calls (a delegated author/builder) — verify PROGRESS, not liveness.** The ~180s rule is
  for a *reviewer*; a delegated author/builder (`codex exec` / `ce-work mode:return-to-caller`) can legitimately run for a
  long time, so you can't just short-timeout it. A current CE delegated build uses
  `ce-work mode:return-to-caller` and returns its typed implementation envelope to the orchestration owner.
  But **alive ≠ producing**: a model call can hang — process alive,
  turn "open," yet **zero output, no tool calls, no error, no rate-limit** — for *hours* (a real incident: a
  `codex exec` builder printed its banner, produced nothing, and sat 6.5h). So for any long call, confirm it is
  **producing** — its output/log is **growing** and/or files are **changing** — within a bounded window. **Alive
  but silent past `T_hang` (~10–15 min) with no error/limit = *suspected* hung — don't kill on the timer alone**
  (a compile / test suite / large download / migration can legitimately emit nothing that long): **corroborate
  first** (a **second silent window**, or **no child-process CPU/I·O** on the spawned pid via `ps`), then **kill
  the process _tree_ (confirm it exited) + relaunch** and **positively verify output resumes** within a couple
  minutes. Do **not** trust "still running" as progress. (Distinguish from a *provider rate-limit*, which shows an
  actual limit/reset and IS a timed wait — never conflate a silent hang with a rate-limit, or the wait is
  infinite. `mega-mind`'s `pm-loop.md` §4a is the watch-side twin.)
- **Writer ≠ reviewer.** Whoever wrote/fixed the code (host, or the other CLI as the resolved writer) is never the
  reviewer; the reviewer is a **separate session — the opposite CLI by default, or an explicitly-chosen different
  model** (`roles.md`) — never the writer's own model/thread, and only reads + reports. Don't grade your own
  homework — the loop ends when the *reviewer* says clean.
- **Guard against a false "clean."** A real review cites specific files/lines/behaviors. If the reviewer returns
  an empty, generic, or "I couldn't access the files" response, do **not** treat it as clean — the session may
  lack read access or the prompt was too vague. Re-run with the explicit file list (and, for a Claude reviewer,
  ensure read tools are available); only trust "No issues found" when prior rounds produced concrete,
  file-grounded findings.
- **Reviewer drift across rounds → latest review is authoritative, but SURFACE the conflict — don't silently
  redo accepted work.** A resumed reviewer sometimes reverses itself: round N rejects a fix round N-1 explicitly
  accepted. The later review wins — re-examining everything each round is the point — but a reversal of
  *previously-accepted* work is not a routine finding: **say so to the user** ("round 3 now wants X where round 2
  accepted Y — switching, here's why") before churning, rather than quietly undoing landed, agreed work. The user
  may know which way is right, and silent oscillation is how the loop burns its ≤3/5 budget. (If two rounds
  genuinely deadlock on the same point, that's the 5-pass STOP.)

## Final-summary contract

Every run's final summary MUST contain the resolved-roles line plus this literal line:

```
REVIEW MODE: cross-model (<writer> ⇄ <reviewer>) | solo (user-approved) | NONE
```

Those are the only three legal values. `solo` is legal only when the user's approval is recorded in-thread. A
run with no distinct reviewer process must print `REVIEW MODE: NONE` and must not claim review rounds ≥ 1.

It MUST also carry the reviewer's evidence label forward, verbatim, as its own literal line:

```
EVIDENCE: executed | inferred
```

Copy the label the reviewer's final line actually carried (see `convergence-loop.md` / `plan-review-loop.md`).
**That line is a label, not a description.** Writing `EVIDENCE: <list of commands I ran>` is a violation even
when every command listed is true: the line's job is to record whether the *reviewer* executed or inferred, and
a prose rewrite destroys that while looking compliant. Observed 2026-08-18: a run whose reviewer genuinely ran
the suite logged `EVIDENCE: python3 -m unittest discover (pre-fix and post-fix), gateway probe marker, …` —
reading as thorough while carrying none of the gate's meaning. If no reviewer ran, the line is `EVIDENCE: none`
and `REVIEW MODE:` is `NONE`; never synthesize a label from your own work.

## Hard-failure handling

If a reviewer or author call hard-fails (CLI error, auth expiry/401, can't-start), or any required spawned role
can't start — **checkpoint, STOP, and surface to the user**. Never retry an authentication failure in a loop,
silently downgrade to solo, or switch providers after roles have resolved; return to `preflight.md` §5 and rerun
its real probe after the user repairs auth. **A `subscription/provider
rate-limit` is mode-specific, not a blanket STOP:** an *interactive* call **stops + surfaces** (you decide); a
*supervised `mega-mind` worker* enters the `pm-loop.md` §5a **cooldown** (wait for reset → auto-resume, no
hand-typed "keep going"); an *unattended conductor* **checkpoints + parks or waits** per its contract. Everything
else STOPs. Checkpoint loop state in the `-log.md` (see `plan-selection.md`) so the run resumes where it left off.
