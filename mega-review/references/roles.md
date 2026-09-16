# Shared module: Roles (who does each phase — model, effort, and how you say it)

The one place that resolves **which CLI + model + effort** performs each phase of a run, and how a user selects
that in plain language. Replaces the old single `delegate` boolean with an explicit, per-phase choice. The actual
CLI *invocation* (author call, reviewer call, resume) lives in `host-adapter.md`; this module is the **model** and
the **config surface**.

There are two ownership modes:

- **Standalone:** Mega Skills resolves roles from the host's installed capability record and the user's explicit
  overrides. It may choose a reviewer lane when the independent capability is available.
- **Caller-owned:** the caller supplies the resolved role bindings in its versioned envelope. Mega Skills consumes
  those bindings and reports requests/results; it does not resolve a replacement model, harness, funding source,
  retry policy, or parallelism plan. A missing binding is a typed capability/configuration result, not permission
  to silently fall back to the host defaults.

The compatibility manifest and preflight are the source of truth for model aliases and capability state. This file
must not encode a moving "latest" model or a vendor-specific fallback.

## 1. The four roles

Every phase is one of four roles, each an independent `(CLI, model, effort)` triple:

| Role | Phase | Default writer/reviewer |
|------|-------|-------------------------|
| `planner` | authors the plan | host CLI + host default model/effort |
| `plan-reviewer` | critiques the plan | **opposite CLI of the `planner`** |
| `builder` | implements the plan / applies fixes | host CLI + host default model/effort |
| `code-reviewer` | reviews the diff | **opposite CLI of the `builder`** |

Not every skill uses all four: `mega-plan` uses `planner` + `plan-reviewer`; `mega-build`/`mega-review` use
`builder` + `code-reviewer`; `mega-auto` uses all four across the lifecycle.

## 2. Invariants (do not violate)

- **Standalone default reviewer = the opposite CLI of the _writer of that phase_** (`plan-reviewer` with `planner`,
  `code-reviewer` with `builder`) — cross-model, so no model grades its own homework. This is the **default**, not
  an absolute; the override below is allowed. In caller-owned mode the caller's binding wins; Mega Skills validates
  independence but does not select or launch a reviewer.
- **Hard invariant: `reviewer ≠ writer` (same CLI *and* model).** A reviewer identical to its phase's writer is
  **rejected at preflight** — unless the run is explicitly in **solo** mode (the other CLI is absent, so an
  independent same-model thread reviews; see `host-adapter.md`).
- **Explicit same-CLI, different-model reviewer is allowed** (e.g. Fable plans → Opus-4.8 reviews the plan): an
  independent, stronger reviewer — **but NOT two-vendor cross-model.** Flag it as such when resolving so the user
  knows they opted out of the opposite-vendor default. Only ever pick a same-CLI reviewer when **explicitly
  requested** — never silently.
- **`planner` and `builder` are independent.** Choosing a `planner` never implies a `builder`. An unset `builder`
  stays at the host default, regardless of who planned.
- **Defaults behaviorally preserve today's behavior** — host writes, opposite CLI reviews. A run that sets no
  roles behaves as the pack always has (modulo the resolved-roles print line).

### 2a. Controlled-helper policy

In standalone mode, extra helpers launched directly by the Mega conductor have independent model, effort, and
context controls:

```text
subagent-model=<inherit|model-id> subagent-effort=<level> subagent-context=<none|all>
```

Defaults are `inherit / medium / none`. Print the run default once as
`internal-subagents: model=<model|inherit-phase> · effort=<level> · context=<none|all>`.

- `inherit` means the active phase role, not necessarily the conductor. Inside that role's native process, omit
  model. Across phases, resolve the role's concrete route and launch it explicitly; never inherit the conductor.
- Native Codex context maps to `fork_context=false|true`. Separate `codex exec`/`claude -p` routes support
  `context=none` only; `context=all` is invalid and must stop or park the run.
- Plain `gpt-*` means native Codex/OpenAI; plain `claude-*` means Claude Code. Provider-prefixed values such as
  `devin/...`, `anthropic/...`, `opencode-go/...`, and `vercel-ai-gateway/...` use separate `codex exec`.
  A literal `vercel-ai-gateway/...` is explicit opt-in to metered Vercel spend. Phase-role spellings such as
  `codex/gpt-*`, `claude/claude-*`, and `gateway/...` are invalid in this flat grammar.
- Codex effort is `low|medium|high|xhigh|max|ultra` where supported; the installed Claude CLIs expose
  `low|medium|high|xhigh|max`. Reject unsupported levels rather than mapping silently.
- A task-specific exception prints `helper-launch: phase=<role> · model=<concrete-model> · effort=<level> ·
  context=<none|all>` immediately before launch.
- The global Codex `[agents]` effort default may affect native Codex children inside CE. Mega cannot control
  hidden CE model/context choices unless CE exposes those knobs.

In caller-owned mode, the caller remains the sole controller and must carry equivalent explicit helper bindings;
Mega emits a bounded assignment request or typed missing-capability result instead of launching a second controller.

## 3. Config grammar (per-invocation; layered later)

Inline overrides use one grammar:

```
<role>=<cli>[/<model>[/<effort>]]
```

- `<role>` ∈ `planner | plan-reviewer | builder | code-reviewer`
- `<cli>` ∈ `claude | codex`
- `<model>` — a model id or manifest alias valid for that CLI; resolve it against the tested capability record at
  preflight. Do not infer a model from a vendor name or a moving catalog.
- `<effort>` — reasoning effort (`high`, `medium`, …), optional

Slash-separated, left-anchored. Examples:
`planner=claude/<planner-model>  builder=codex/<worker-model>/medium  plan-reviewer=claude/<review-model>/high`.
**No colon forms** (`codex:high` is ambiguous — model or effort?). An invalid role/cli/model → **reject at
preflight, don't guess.** (A persistent per-project config file is a later addition; until then, inline only.)

## 4. Defaults come from the resolved capability record

- **Omitted `<model>` → the host's configured default for that CLI in standalone mode**, after capability
  preflight. The resolved model id, alias, capability state, and observed version are printed and recorded; there is
  no hard-coded or implicit "latest" model.
- **Omitted `<effort>` → the host's configured effort** in standalone mode. Do not silently upgrade to `high`.
- **Omitted reviewer → the opposite CLI of the phase's writer** in standalone mode, using that CLI's configured
  default only when its capability is present. If it is absent, use the explicit solo/degraded path and report it;
  do not substitute another model or provider without an explicit override.
- **Caller-owned mode has no local defaults.** The caller's role binding is authoritative, including model, effort,
  harness, and any recipe revision. If it is incomplete or unavailable, return the typed missing-capability or
  needs-human result required by the caller contract.
- Reviewers are the natural **token-saving knob** — dial `code-reviewer` down (e.g. to a smaller model or lower
  effort) when you want a cheaper independent pass.

### 4a. Cost tiering (opt-in posture — §4's defaults are unchanged)

Nothing in this section changes a default; it documents where model strength buys the most. Writer roles inherit the
resolved host/caller binding, while reviewers use the standalone capability record or the caller's explicit binding.

- **Judgment roles earn the frontier.** `planner`, `plan-reviewer`, and `code-reviewer` are where a stronger
  model changes outcomes — decisions, catches, taste. Keep them strong.
- **The executor usually doesn't.** `builder` is the highest-token-volume role and executes a frozen spec; a
  capable mid-tier model implements a good plan nearly as well at a fraction of the spend. Downgrade the
  builder *first*.
- **Two named postures for the reviewer knob** (both legitimate — pick consciously): *recommended* — keep the
  reviewer strong and downgrade the builder first; *budget* — the existing dial-the-reviewer-down knob above,
  accepting a weaker independent pass.
- Worked examples (the normal grammar/NL front-end): `mega-build "builder=claude/<worker-model>"` · "plan with
  the configured planner, build with the bounded worker". A caller-owned run receives these bindings from its
  envelope instead of interpreting user shorthand locally.

(Usage-limit exhaustion is partly a *spend* problem, not only a waiting problem — a tiered builder stretches the
same subscription over more runs.)

Resolved standalone roles are **printed once at preflight** (CLI, resolved model/alias, effort, capability state,
and recipe revision) so every run is auditable. Caller-owned runs print the caller-supplied bindings and identify
the caller as the owner; they do not print invented local defaults.

## 5. Natural-language front-end (interpreted at preflight)

Users rarely type the grammar; map plain phrasing onto it, then **print the resolved roles for confirmation**:

- **A model name identifies its CLI:** `fable`/`opus`/`sonnet`/`haiku`/`claude` → `claude`; `codex`/`gpt` → `codex`
  (a bare model word like "fable" resolves to that CLI's matching model id — "fable" → `claude/claude-fable-5`).
- **Phase verbs pick the role:** "**plan** with X" → `planner`; "**build**/**implement** with X" → `builder`;
  "**review** … with X" → the reviewer of the active phase (plan-review when planning, code-review when building).
- **Effort words** ("high", "on high", "max") → that role's effort.
- **"delegate"** is retained *only* as a spoken synonym for **`builder=<the other CLI>`** (see §6) — it is no
  longer a flag.
- Ambiguous phrasing → fall back to asking for, or accepting, the explicit grammar. Never silently guess a model.

Worked examples (host = Codex unless noted):

| Said | Resolves to |
|------|-------------|
| (nothing) | writer = host default, reviewer = opposite CLI capability when available |
| "plan this with the configured planner" | planner resolves from the host capability record; plan-reviewer → opposite CLI capability |
| "build it with the bounded worker on medium" | builder resolves to the manifest's bounded-worker alias and `medium`; reviewer → opposite capability |
| "plan with the planner, build with the worker" | those explicit bindings; reviewers retain the standalone opposite-CLI rule |
| "review the build with the budget reviewer" | code-reviewer resolves only if that named alias is available; otherwise report unavailable |
| "caller-owned" | consume the caller's bindings and policy; do not choose a local reviewer or worker |
| "solo — only one model here" | same-model independent reviewer thread |

## 6. `delegate` is retired (roles replace it)

The old `delegate` boolean meant "use the other model as the worker" — exactly `builder=<other-cli>` (and, for
`mega-review` fixes, `builder`/fixer = the other CLI). It is **removed as a flag.** Everything it did is a role
choice now, and the reviewer still flips to the opposite of the writer automatically. The natural-language layer
keeps understanding the *word* "delegate" (§5) so habit survives, but there is a **single underlying mechanism:
roles.** When someone says "delegate," resolve it to `builder=<the CLI opposite the host>` and proceed.

In caller-owned mode the spoken synonym is not interpreted by Mega Skills; only the versioned caller binding is
accepted. This prevents a nested workflow from silently changing the caller's model or funding policy.

## 7. Cross-references

- **How each role is actually invoked** (author call, reviewer call, resume-across-rounds, the write-to-disk
  artifact contract, the verify-non-empty rule) → `host-adapter.md`.
- **Where roles are resolved + printed, and reviewer≠writer enforced** → `preflight.md`.
