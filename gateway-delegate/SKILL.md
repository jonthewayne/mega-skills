---
name: gateway-delegate
description: Delegate real work to a model hosted on the Vercel AI Gateway (LunaMax, Luna, Sol, Terra, DeepSeek Pro/Flash, Opus 5, Sonnet 5, Gemini, Grok, Kimi, GLM) by spawning a full Codex harness that edits files on disk; catalog/reference companion to the mega-skills pack. Use when asked to "use LunaMax via the gateway", "run this through Vercel", "delegate to <model>", "have <model> do it and review it", or when the user, having hit the ChatGPT Codex quota, asks to keep working through the gateway (never auto-route on quota exhaustion — the gateway spends metered credits and is only ever user-named).
---

# gateway-delegate — Vercel Gateway catalog + invocation traps

**This ships as part of the mega-skills pack** and is its single source of truth for gateway model
names, slugs, pricing, and effort ladders. Two jobs, one file:

- **Conducted builds** (builder/reviewer roles, cross-model review) run through the pack's `<cli>=gateway`
  roles — see `roles.md` §4b for the mechanics and the never-a-fallback rules. Those roles resolve a
  plain-language model name ("LunaMax") against the table below.
- **One-shot delegation** — handing a single self-contained task to a gateway model — runs the command
  in this file directly.

The table is deliberately held here and never copied into the pack's reference modules: prices and
effort ladders drift as vendors reprice, and four stale copies would be worse than one live one.

Runs `codex exec` as a subprocess pointed at the Vercel AI Gateway, isolating provider selection per invocation.

## The command

```bash
export VERCEL_AI_GATEWAY_KEY="$(security find-generic-password -s VERCEL_AI_GATEWAY_KEY -w)"
codex exec \
  -c model_provider=vercel \
  -m <slug> \
  -c model_reasoning_effort=<effort> \
  --sandbox workspace-write \
  --cd <repo-root> \
  '<self-contained task>' \
  < /dev/null
```

**`< /dev/null` is mandatory, not optional.** See the first gotcha below — without it the command
hangs forever and looks like a slow model.

Drop the `model_reasoning_effort` line entirely for models marked "—" in the table below; they expose
no effort control and passing one is meaningless.

## Name → slug + effort

What the human says, and what to run. **"Max" always means `model_reasoning_effort=max`, not a
different model.**

| They say | `-m <slug>` | `-c model_reasoning_effort=` | $/M in → out |
|---|---|---|---|
| **LunaMax**, "Luna on max" | `openai/gpt-5.6-luna` | `max` | 0.20 → 1.20 |
| **Luna** (bare) | `openai/gpt-5.6-luna` | `high` | 0.20 → 1.20 |
| **Sol** | `openai/gpt-5.6-sol` | `high` (accepts `none`…`max`) | 2.50 → 15.00 |
| **Terra** | `openai/gpt-5.6-terra` | `high` (accepts `none`…`max`) | 2.00 → 12.00 |
| **DeepSeek Pro** | `deepseek/deepseek-v4-pro` | `high` or `xhigh` only | 1.74 → 3.48 |
| **DeepSeek Flash** | `deepseek/deepseek-v4-flash` | `high` or `xhigh` only | 0.13 → 0.26 |
| **Opus 5** | `anthropic/claude-opus-5` | — | 5.00 → 25.00 |
| **Sonnet 5** | `anthropic/claude-sonnet-5` | `low`/`medium`/`high`/`xhigh` | 2.00 → 10.00 |
| **Gemini** | `google/gemini-3.7-flash` | — | 0.75 → 3.75 |
| **Grok** | `xai/grok-4.6` | — | 2.00 → 6.00 |
| **Kimi** | `moonshotai/kimi-k3` | — | 3.00 → 15.00 |
| **GLM** | `zai/glm-5.2` | `high` or `xhigh` | 1.10 → 3.85 |

Effort ladder where supported: `none` < `low` < `medium` < `high` < `xhigh` < `max`.

**The table above is derived, not hand-maintained.** The gateway's `/v1/models` returns per-model
`pricing` and `reasoning_options`, so run `./refresh-catalog.sh` to check it against the live catalog
(exit 0 = clean, exit 1 = drift), or `./refresh-catalog.sh --write` to emit a fresh table to paste in.
Do that before trusting a price or an effort level for anything cost-sensitive — vendors reprice, and
a model can be pulled from the catalog entirely. Last verified 2026-08-17: 11 tracked, 0 drifted.

`-fast` variants exist for Luna, Sol, Terra, Opus, Kimi, GLM (e.g. `openai/gpt-5.6-luna-fast`) at
**exactly 2× the price** for lower latency. Use only if the human asks for speed over cost.

**Default when unspecified:** LunaMax. It is by far the cheapest capable option (~30× cheaper output
than Sol) and honours effort properly.

## Never use the dated slugs

`deepseek-v4-flash-0731` and `deepseek-v4-pro-0813` are pinned snapshots that report **no reasoning
options**. Effort is silently ignored, and Flash in particular reasons to the token cap and returns
no answer at all. Always use the undated `deepseek/deepseek-v4-pro` / `deepseek/deepseek-v4-flash`.

## Rules & gotchas

- **Always redirect stdin: `< /dev/null`.** `codex exec` reads stdin to the end and appends it to the
  prompt, *even when the prompt is already given as an argument*. Under any non-TTY shell — a tool
  call, a background job, a script — stdin is an open pipe that never reaches EOF, so Codex blocks in
  `resolve_root_prompt` **before the session is even created** and waits forever at 0% CPU. It looks
  exactly like a slow or hung model, and it is not. Diagnostic: if no new file appears under
  `~/.codex/sessions/<yyyy>/<mm>/<dd>/` within a few seconds of launch, it is stuck on stdin.
- **The key is not in the environment of a non-interactive shell.** `~/.zshrc` sets
  `VERCEL_AI_GATEWAY_KEY` from the login Keychain, but `zsh -lc` and tool-run shells do not source
  it. Always `export` it from Keychain in the same command, as shown above. Symptom if you forget:
  a 401 from the gateway.
- **Never run this via `zsh -ic`.** An interactive shell does not exit, and the call hangs forever.
- **The prompt must be fully self-contained.** The delegate is a fresh process with no access to this
  conversation. Include file paths, the goal, and any constraints. Vague prompts waste money.
- **Always pass `--cd <repo-root>`.** `--sandbox workspace-write` grants write access to the working
  directory, so pin it deliberately rather than inheriting whatever cwd happens to be.
- Add `--skip-git-repo-check` when the target is not a git repo.
- **stderr is noisy and it is not an error.** Codex tries to auto-refresh the model list from the
  gateway; Vercel returns `{"data":[…]}` where Codex wants `models`, so every run logs
  `ERROR ... failed to refresh available models` and can dump ~340 KB of JSON. The run succeeds
  anyway. Filter it:
  ```bash
  2>&1 | grep -viE '^\{|models response|failed to refresh'
  ```
- **No `model_catalog_json` is required** and none is configured, deliberately. A pinned catalog only
  populates the model *picker* and goes stale silently on every Codex upgrade. Naming the model with
  `-m` is the durable path. Do not reintroduce a catalog to "make the model available".
- **Nothing about the default setup changes.** The base config still defaults to `gpt-5.6-sol` on the
  ChatGPT provider. This skill never edits config; it passes flags for one invocation.
- **Review the diff afterward.** `git diff` in the target repo. The delegate is cheap and fast, not
  trusted — treat its output as a proposal.

## Interactive alternative

For a hands-on TUI session on the gateway rather than a one-shot delegation:

```bash
codex -p vercel          # profile at ~/.codex/vercel.config.toml; defaults to Luna @ max ("LunaMax")
```

Add `-m <slug>` / `-c model_reasoning_effort=<effort>` to override per-session.

**A gateway model cannot join an existing ChatGPT-provider thread.** `codex exec resume <id>` onto
`model_provider=vercel` fails: resume runs a pre-sampling compact using the thread's ORIGINAL model
slug, which the gateway does not host (404, verified 2026-08-18) — and a `resume --last` variant can
silently start a FRESH session that answers confidently with none of the thread's memory. Same-provider
resume (any ChatGPT model via `-m`) carries history fine. To get gateway-model input on prior work,
hand it the artifacts on disk (plan, log, diff) in a new session instead.

**Adding a model to the catalog:** any model the gateway hosts already works by slug — nothing to
install (`curl -s https://ai-gateway.vercel.sh/v1/models -H "Authorization: Bearer $VERCEL_AI_GATEWAY_KEY"`
lists them). To also document it here, add a row to `TRACKED` in `refresh-catalog.sh`, run
`./refresh-catalog.sh --write`, and paste the regenerated table into this file — prices and effort
ladders are derived from the live catalog, never hand-typed.

## Setup this depends on

- `[model_providers.vercel]` in `~/.codex/config.toml` (`base_url = https://ai-gateway.vercel.sh/v1`,
  `env_key = VERCEL_AI_GATEWAY_KEY`, `wire_api = "responses"`).
  **Why the config file at all:** a skill is instructions, not a plugin — it can only tell the agent
  which command to run, and the `-c model_provider=vercel` flag in that command is resolved against
  the provider definitions in Codex's own config. Without this block the name `vercel` means nothing
  and the launch fails. The block is inert on its own: it holds no key (`env_key` names an environment
  variable, read from the Keychain at invocation time) and routes nothing until a launch names it.
- The key in the login Keychain under service `VERCEL_AI_GATEWAY_KEY`. Rotate with:
  ```bash
  security add-generic-password -a "$USER" -s VERCEL_AI_GATEWAY_KEY -U -w '<new-key>'
  ```
- Billing is Vercel gateway credits, **separate from the ChatGPT Codex quota** — which is the point:
  this keeps working when the weekly Codex allowance is exhausted. Check balance:
  ```bash
  curl -s https://ai-gateway.vercel.sh/v1/credits \
    -H "Authorization: Bearer $VERCEL_AI_GATEWAY_KEY"
  ```

## Verified live

Both on 2026-08-17, `openai/gpt-5.6-luna` (LunaMax) via `codex exec`:

1. Given a `calc.py` whose `add()` subtracted, the delegate corrected it to `a + b`, wrote a new
   `test_calc.py` with a passing assert, and ran Python to verify — reporting that pytest was
   unavailable.
2. Given an `inventory.py` with two bugs (off-by-one skipping the last item, and ignoring `qty`), it
   fixed both, wrote `test_inventory.py`, and ran `python3 -m unittest discover -v` to confirm.
   Independently re-checked afterward: `total_value(...) == 11`. ✅

Real tool use, real edits on disk, self-verified by the delegate.

**Latency expectation:** ~36 s wall clock for run 2 (two-file edit + test execution) at
`model_reasoning_effort=max`; ~5 s for a trivial no-tool prompt. If a run exceeds a couple of minutes
with no session file on disk, it is the stdin bug above — not the model.
