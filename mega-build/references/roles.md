# Shared module: Roles (who does each phase — model, effort, and how you say it)

The one place that resolves **which CLI + model + effort** performs each phase of a run, and how a user selects
that in plain language. Replaces the old single `delegate` boolean with an explicit, per-phase choice. The actual
CLI *invocation* (author call, reviewer call, resume) lives in `host-adapter.md`; this module is the **model** and
the **config surface**.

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

- **Default reviewer = the opposite CLI of the _writer of that phase_** (`plan-reviewer` with `planner`,
  `code-reviewer` with `builder`) — cross-model, so no model grades its own homework. This is the **default**, not
  an absolute; the override below is allowed.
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

## 3. Config grammar (per-invocation; layered later)

Inline overrides use one grammar:

```
<role>=<cli>[/<model>[/<effort>]]
```

- `<role>` ∈ `planner | plan-reviewer | builder | code-reviewer`
- `<cli>` ∈ `claude | codex`
- `<model>` — a model id valid for that CLI (`claude-fable-5`, `claude-opus-4-8`, `claude-sonnet-5` … / `gpt-5.5` …)
- `<effort>` — reasoning effort (`high`, `medium`, …), optional

Slash-separated, left-anchored. Examples:
`planner=claude/claude-fable-5  builder=codex/gpt-5.5/high  plan-reviewer=claude/claude-opus-4-8/high`.
**No colon forms** (`codex:high` is ambiguous — model or effort?). An invalid role/cli/model → **reject at
preflight, don't guess.** (A persistent per-project config file is a later addition; until then, inline only.)

## 4. Defaults resolve to latest + high

- **Omitted `<model>` → that CLI's _latest_ model** (Claude → `claude-opus-4-8`; Codex → `gpt-5.5`; update as new
  models ship). "Use the latest" is the default posture.
- **Omitted `<effort>` → `high`.**
- **Omitted reviewer → the opposite CLI of the phase's writer**, latest + high (so cross-model review is automatic
  whenever both CLIs are installed; **solo** only when the other CLI is absent).
- Reviewers are the natural **token-saving knob** — dial `code-reviewer` down (e.g. to a smaller model or lower
  effort) when you want a cheaper independent pass.

### 4a. Cost tiering (opt-in posture — §4's defaults are unchanged)

Nothing in this section changes a default; it documents where model strength buys the most. Note the two default
semantics above: **writer roles inherit the host's default** model/effort, while **reviewers (and partially-
specified explicit roles) resolve latest + high** — tiering advice has to be read against both.

- **Judgment roles earn the frontier.** `planner`, `plan-reviewer`, and `code-reviewer` are where a stronger
  model changes outcomes — decisions, catches, taste. Keep them strong.
- **The executor usually doesn't.** `builder` is the highest-token-volume role and executes a frozen spec; a
  capable mid-tier model implements a good plan nearly as well at a fraction of the spend. Downgrade the
  builder *first*.
- **Two named postures for the reviewer knob** (both legitimate — pick consciously): *recommended* — keep the
  reviewer strong and downgrade the builder first; *budget* — the existing dial-the-reviewer-down knob above,
  accepting a weaker independent pass.
- Worked examples (the normal grammar/NL front-end): `mega-build "builder=claude/claude-sonnet-5"` · "plan with
  Fable, build with Sonnet" · `mega-auto "<issue>" builder=codex/gpt-5.5-mini plan-reviewer=claude/claude-opus-4-8`.

(Usage-limit exhaustion is partly a *spend* problem, not only a waiting problem — a tiered builder stretches the
same subscription over more runs.)

Resolved roles are **printed once at preflight** (e.g. `planner: claude claude-fable-5/high · plan-reviewer:
codex gpt-5.5/high · builder: codex gpt-5.5/high · code-reviewer: claude claude-opus-4-8/high`) so every run is
auditable.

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
| (nothing) | writer = host, reviewer = opposite CLI, latest/high |
| "plan this with Fable" | `planner=claude/claude-fable-5` · plan-reviewer → `codex/gpt-5.5/high` |
| "build it with Codex on high" | `builder=codex/gpt-5.5/high` · code-reviewer → `claude/claude-opus-4-8/high` |
| "plan with Fable, build with Codex" | those two; reviewers auto-default cross-model |
| "review the build with Sonnet to save tokens" | `code-reviewer=claude/claude-sonnet-5` |
| "have Fable review the build" | `code-reviewer=claude/claude-fable-5` (allowed; pricier than the Opus default) |
| "let Opus review the plan" (after Fable planned) | `plan-reviewer=claude/claude-opus-4-8` — same-vendor, not cross-model (your call) |
| "solo — only one model here" | same-model independent reviewer thread |

## 6. `delegate` is retired (roles replace it)

The old `delegate` boolean meant "use the other model as the worker" — exactly `builder=<other-cli>` (and, for
`mega-review` fixes, `builder`/fixer = the other CLI). It is **removed as a flag.** Everything it did is a role
choice now, and the reviewer still flips to the opposite of the writer automatically. The natural-language layer
keeps understanding the *word* "delegate" (§5) so habit survives, but there is a **single underlying mechanism:
roles.** When someone says "delegate," resolve it to `builder=<the CLI opposite the host>` and proceed.

## 7. Cross-references

- **How each role is actually invoked** (author call, reviewer call, resume-across-rounds, the write-to-disk
  artifact contract, the verify-non-empty rule) → `host-adapter.md`.
- **Where roles are resolved + printed, and reviewer≠writer enforced** → `preflight.md`.
