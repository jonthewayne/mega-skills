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

In this factory `model-routing` owns current model slugs and routes. The compatibility manifest records the
tested workflow revision, dependencies, and capability states for caller-owned use. Neither is copied into this
file, and it must not encode a moving "latest" model or a vendor-specific fallback.

## Factory routing authority

In standalone mode, when the factory `model-routing` skill is installed, read it before resolving any role. It owns current model
slugs, subscription/pool interpretation, helper transport, effort/context policy, and route verification. This
module owns Mega-specific role grammar and enforcement. When `factory-workflow` is installed, it owns the
portable one-owner plan/build/review/convergence method used with or without Mega. Provider examples here are
illustrative; `model-routing` wins when they drift, and provider catalogs must not be copied into this file.

In this factory, unqualified Codex/GPT names use the ChatGPT Codex subscription; unqualified
Claude/Fable/Opus names use the native Claude Code subscription. A gateway or prefixed provider is selected
only when named explicitly. Bare DeepSeek is unresolved and must ask for a provider. Adapter-specific effort
preferences live in `model-routing`'s provider table. Detailed bounded-worker and resume templates live in
`model-routing/references/exec-workers.md`.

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

### 2a. Controlled internal-helper policy

The four phase roles above are separate worker sessions. In standalone mode, any additional helper the Mega
conductor controls has independent model, effort, and parent-context choices. Users can set them per run with companion keys:

```text
subagent-model=<inherit|model-id> subagent-effort=<level> subagent-context=<none|all>
```

Natural language is equivalent: “subagents inherit the phase model at medium with no parent context.” Defaults
are **`inherit / medium / none`**. At preflight print the resolved run default once as
`internal-subagents: model=<model|inherit-phase> · effort=<level> · context=<none|all>`.

- `inherit` means the active phase role, not necessarily the conductor. Inside that role's native process, omit
  the spawn model. If conductor and phase differ, resolve `inherit` to the phase role's concrete CLI/model/effort
  and launch through that transport explicitly; never inherit the conductor accidentally. Before a cross-phase
  launch or task-specific effort exception, print `helper-launch: phase=<role> · model=<concrete-model> ·
  effort=<level> · context=<none|all>`.
- Under a Codex phase, native `context=none|all` maps to `fork_context=false|true`. Under OpenCodex, **any**
  in-app model override spends the ChatGPT Codex subscription, even from a routed controller.
- A different adapter-resolved route is a separate
  external worker using that adapter's verified launcher, model id, and effort. Under a Claude phase, a
  controlled helper may use a native Agent only when it can express and verify model, effort, and context;
  otherwise use `claude -p --model <model> --effort <resolved-effort>` with task-appropriate tools/permissions.
  Separate processes support `context=none` only. `context=all` with such a route is invalid: stop at preflight
  (or park an unattended run) and never downgrade it silently.
- Never silently inherit high-end effort. Use an adapter-specific owner preference only after the route is
  explicit; otherwise use `low` for mechanical scans, `medium` for normal helpers, and `high` or above only
  when the task or user warrants it. Resolve only a level the selected model/CLI supports.
- The global Codex `[agents]` effort default may still affect native Codex children launched inside CE. Mega's
  `subagent-*` model/context contract does not govern hidden fan-out unless CE exposes and receives those knobs.
- Send one complete task and wait. Follow up only with new facts, a correction, or a changed requirement—not
  routine status chatter.

Core planner, builder, and reviewer launches are already self-contained processes; this companion grammar
governs only extra conductor-controlled helpers, not the four phase-role assignments themselves.

In caller-owned mode, the caller remains the sole controller and must carry equivalent explicit helper bindings;
Mega emits a bounded assignment request or typed missing-capability result instead of launching a second controller.

## 3. Config grammar (per-invocation; layered later)

Phase-role overrides use one grammar:

```
<role>=<cli>[/<model>[/<effort>]]
```

- `<role>` ∈ `planner | plan-reviewer | builder | code-reviewer`
- `<cli>` ∈ `claude | codex | gateway`
- `<model>` — a model id or manifest alias valid for that CLI, resolved at preflight. For `gateway`, the
  **full slug including vendor prefix** (`<vendor>/<model>`). Do not infer a model from a vendor name or a
  moving catalog.
- `<effort>` — reasoning effort (`high`, `medium`, …), optional

Slash-separated, left-anchored. Examples:
`planner=claude/<planner-model>  builder=codex/<builder-model>/high  plan-reviewer=claude/<review-model>/high`.
**No colon forms** (`codex:high` is ambiguous — model or effort?). An invalid role/cli/model → **reject at
preflight, don't guess.** (A persistent per-project config file is a later addition; until then, inline only.)

The three `subagent-*` companion keys in §2a are a separate flat grammar; they are not phase-role strings:

- `inherit` means the active phase route.
- Plain `gpt-*` selects the native Codex/OpenAI pool; unprefixed `claude-*` selects Claude Code.
- `<provider>/<model>` is adapter-specific syntax. Under OpenCodex it selects a verified external `codex exec`
  route; another router may use a different identifier or launcher.
- A literal `vercel-ai-gateway/...` value is itself an explicit opt-in to metered Vercel spend, equivalent to
  saying “via the gateway.” The phase-role spelling `gateway/<vendor>/<model>` is not valid in this flat grammar.
- `codex/gpt-*` and `claude/claude-*` belong only to the phase-role grammar above and are invalid as
  `subagent-model` values. Reject ambiguous or invalid values; never guess.

For `subagent-effort`, Codex accepts `low|medium|high|xhigh|max|ultra` only where the selected model supports the
level; the installed Claude Code CLIs expose `low|medium|high|xhigh|max`. Reject unsupported values at preflight;
do not silently choose a neighboring level.

## 4. Defaults resolve through the installed route + high

- **Omitted `<model>` (reviewers and explicit roles) → the current default/latest model resolved by the installed
  `model-routing` skill or host CLI.** Do not hardcode a "latest" id here; if the resolver cannot prove one, ask rather than guess.
- **Omitted `<effort>` → `high`** for reviewers and for explicit roles that name a CLI or model without an effort.
  A writer role that is not set at all keeps the host session's model and effort; do not silently upgrade it to
  `high`.
- **Omitted reviewer → the opposite CLI of the phase's writer**, resolved default + high (so cross-model review is
  automatic whenever both CLIs are installed). When the opposite CLI is absent, use the explicit solo/degraded
  path and report it; never substitute another model or provider without an explicit override.
- **Caller-owned mode has no local defaults.** The caller's role binding is authoritative, including model, effort,
  harness, and any recipe revision. If it is incomplete or unavailable, return the typed missing-capability or
  needs-human result required by the caller contract.
- Reviewers are the natural **token-saving knob** — dial `code-reviewer` down (e.g. to a smaller model or lower
  effort) when you want a cheaper independent pass.

### 4a. Cost tiering (opt-in posture — §4's defaults are unchanged)

Nothing in this section changes a default; it documents where model strength buys the most. Two semantics
apply: **writer roles inherit the host's model/effort** (the caller's binding in caller-owned mode), while
**reviewers and partially specified explicit roles** resolve the routed default + `high` in standalone mode (the
caller's explicit binding otherwise).

- **Judgment roles earn the frontier.** `planner`, `plan-reviewer`, and `code-reviewer` are where a stronger
  model changes outcomes — decisions, catches, taste. Keep them strong.
- **The executor usually doesn't.** `builder` is the highest-token-volume role and executes a frozen spec; a
  capable mid-tier model implements a good plan nearly as well at a fraction of the spend. Downgrade the
  builder *first*.
- **Two named postures for the reviewer knob** (both legitimate — pick consciously): *recommended* — keep the
  reviewer strong and downgrade the builder first; *budget* — the existing dial-the-reviewer-down knob above,
  accepting a weaker independent pass.
- Worked examples (the normal grammar/NL front-end): `mega-build "builder=claude/<resolved-sonnet>"` · "plan
  with Fable, build with Sonnet" · `mega-auto "<issue>" builder=codex/<resolved-model>
  plan-reviewer=claude/<resolved-opus>`. A caller-owned run receives these bindings from its envelope instead of
  interpreting user shorthand locally.

(Usage-limit exhaustion is partly a *spend* problem, not only a waiting problem — a tiered builder stretches the
same subscription over more runs.)

### 4b. The `gateway` CLI — explicit opt-in only, never a fallback

`gateway` is a third `<cli>` that routes a role through the **Vercel AI Gateway** (billed to Vercel credits,
a pool entirely separate from the ChatGPT and Claude.ai subscriptions). It exists so a run can continue when a
subscription is exhausted, and so the high-volume `builder` role can be moved off subscription spend deliberately.

**Name resolution lives in the `gateway-delegate` skill**, which ships with this pack and installs
alongside it — each skill is symlinked individually, so reach it as a sibling *skill*, not a sibling
path. It holds the slugs, pricing, and effort ladders, plus `refresh-catalog.sh`, which checks that
table against the live gateway catalog and exits non-zero on drift. Consult it whenever the user
names a model in plain language ("LunaMax", "DeepSeek Pro", "Sol"): that mapping goes stale as
vendors reprice, so it is kept in exactly one place and is never copied into these modules. The
gateway *mechanics* below stay self-contained — this module resolves an explicit
`gateway/<slug>/<effort>` role with no catalog present, so the pack still ships standalone.

**The three rules that keep the factory's subscription-only guarantee intact:**

1. **Local subscriptions are the default. Always.** `gateway` is selected **only** when the user names it
   explicitly — in the grammar (`builder=gateway/openai/gpt-5.6-luna/max`) or in plain language ("build with Luna
   on max **via the gateway**"). It is never inferred, never auto-selected, and never the resolution of an
   omitted role.
2. **Never a fallback.** `preflight.md` §5's rule stands verbatim: a subscription auth failure, quota exhaustion,
   or rate limit **must checkpoint and stop**. It must **not** silently reroute to the gateway. If the user wants
   the gateway after seeing that stop, they say so and re-run. The guard exists to prevent *surprise* billing;
   an explicitly requested route is not a surprise.
3. **A `gateway` role still obeys every other invariant** — notably `reviewer ≠ writer` (§2). Gateway-Luna
   building and gateway-Fable reviewing is a legitimate cross-vendor pair; gateway-Luna building and gateway-Luna
   reviewing is **rejected**, exactly as the same-model case is on any other CLI.

**Default reviewer when the builder is on the gateway → `claude` (local subscription).** A gateway builder does
not have an "opposite CLI" in the two-CLI sense, so resolve `code-reviewer` to the local Claude subscription at
latest + high — i.e. today's Fable/Opus review path, unchanged. This preserves the existing behavior: the
adversarial reviewer stays on the subscription the user already pays for, and only the builder moves.

**When the local reviewer is also unavailable** (Claude subscription exhausted), do not auto-substitute. Stop,
say which subscription is out, and let the user restate — e.g. "review with Fable via the gateway." Resolve the
exact gateway model id, price, and supported effort through `gateway-delegate`; do not copy its catalog here.
"LunaMax" means the gateway resolver's current Luna route at effort `max`, not a separate model.

Resolved standalone roles are **printed once at preflight** (e.g. `planner: claude <planner-model>/high ·
plan-reviewer: codex <review-model>/high · builder: codex <builder-model>/high · code-reviewer: claude
<review-model>/high`) so every run is auditable. Caller-owned runs print the caller-supplied bindings and identify
the caller as the owner; they do not print invented local defaults.

## 5. Natural-language front-end (interpreted at preflight)

Users rarely type the grammar; map plain phrasing onto it, then **print the resolved roles for confirmation**:

- **A model name identifies its CLI:** `fable`/`opus`/`sonnet`/`haiku`/`claude` → `claude`; `codex`/`gpt` → `codex`.
  Resolve a bare family name to the installed route's current model id; do not pin a stale id in this grammar.
- **The gateway must be said out loud.** Only the explicit phrases "**via the gateway**", "**on the gateway**",
  "**through Vercel**", or the literal `gateway/` grammar select `<cli>=gateway`. A bare model name **never**
  does. Unqualified Luna/Sol/Terra resolve to the native Codex subscription. Bare DeepSeek has no native
  subscription route: ask for a provider unless the current work order already resolved one explicitly.
  Never silently bill Vercel credits.
- **"LunaMax" = `openai/gpt-5.6-luna` at effort `max`**, not a distinct model. Same for "Luna on max".
- **Phase verbs pick the role:** "**plan** with X" → `planner`; "**build**/**implement** with X" → `builder`;
  "**review** … with X" → the reviewer of the active phase (plan-review when planning, code-review when building).
- **Effort words** ("high", "on high", "max") → that role's effort.
- **"delegate"** is retained *only* as a spoken synonym for **`builder=<the other CLI>`** (see §6) — it is no
  longer a flag.
- Ambiguous phrasing → fall back to asking for, or accepting, the explicit grammar. Never silently guess a model.

Worked examples (host = Codex unless noted):

| Said | Resolves to |
|------|-------------|
| (nothing) | writer = host, reviewer = opposite CLI, resolved default/high |
| "plan this with Fable" | `planner=claude/<resolved-fable>` · plan-reviewer → opposite CLI, resolved default/high |
| "build it with Codex on high" | `builder=codex/<resolved-model>/high` · code-reviewer → Claude, resolved default/high |
| "plan with Fable, build with Codex" | those two; reviewers auto-default cross-model |
| "review the build with Sonnet to save tokens" | `code-reviewer=claude/<resolved-sonnet>` |
| "have Fable review the build" | `code-reviewer=claude/<resolved-fable>` (allowed; distinct from a non-Fable writer) |
| "let Opus review the plan" (after Fable planned) | `plan-reviewer=claude/<resolved-opus>` — same-vendor, cross-model |
| "caller-owned" | consume the caller's bindings and policy; do not choose a local reviewer or worker |
| "solo — only one model here" | same-model independent reviewer thread |
| "build with LunaMax via the gateway" | `builder=gateway/<resolved-luna>/max` · code-reviewer → `claude/claude-opus-5/high` (**local subscription**) |
| "build with Luna on the gateway, have Fable review" | `builder=gateway/<resolved-luna>/high` · `code-reviewer=claude/claude-fable-5-1` (**local**) |
| "use Fable via the gateway for review too" | `code-reviewer=gateway/anthropic/claude-fable-5` — explicit, so allowed |
| "build with Luna" *(gateway not named)* | `builder=codex/gpt-5.6-luna/high` on the native Codex subscription |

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
