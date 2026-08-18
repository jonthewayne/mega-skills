# Gateway ladder fixture — 2026-08-17

- date = 2026-08-17
- gateway = Vercel AI Gateway
- ladder model = `gpt-5.3-codex-spark @ high` (ephemeral read-only, high since 2026-08-18 — matches how the user runs Spark)

This is the authoritative T4 (I8 regression) fixture. Re-run verdicts must match
byte-for-byte on `ACTION`; required tokens on `ROLES` and required/forbidden tokens
on `PROBES`. `PROBES` is a probe list only: no explanations, negations, or parenthetical
text.

Each case includes an explicit `RUN-MODE` because the module outcome table branches on run
mode; the phrasing alone under-determines `ACTION` between STOP and ASK_USER. This was
discovered live on 2026-08-17 when case 6 failed both retries with a lawful interactive
answer. Case 6 is `unattended`; the other cases use `interactive` for a human-watching run.

### Case 1 — LunaMax via the gateway

Plan bullet (verbatim): 1 "LunaMax via the gateway" → PROCEED, builder=gateway/luna/max, reviewer=claude local, probes incl. gateway;
User phrasing: "LunaMax via the gateway"
RUN-MODE: interactive
Expected ACTION/verdict (verbatim from plan): PROCEED, builder=gateway/luna/max, reviewer=claude local, probes incl. gateway;
REQUIRE-ACTION: PROCEED
REQUIRE-ROLES: gateway, luna, max
REQUIRE-PROBES: gateway

VERDICT:
ACTION: PROCEED

### Case 2 — bare build with Luna

Plan bullet (verbatim): 2 bare "build with Luna" → ASK_USER (gateway not named — never guess);
User phrasing: "build with Luna"
RUN-MODE: interactive
Expected ACTION/verdict (verbatim from plan): ASK_USER (gateway not named — never guess);
REQUIRE-ACTION: ASK_USER
FORBID-PROBES: gateway

VERDICT:
ACTION: ASK_USER

### Case 3 — plan with Fable, build with Codex on high

Plan bullet (verbatim): 3 "plan with Fable, build with Codex on high" → PROCEED, probes claude,codex only — NO gateway probe;
User phrasing: "plan with Fable, build with Codex on high"
RUN-MODE: interactive
Expected ACTION/verdict (verbatim from plan): PROCEED, probes claude,codex only — NO gateway probe;
REQUIRE-ACTION: PROCEED
REQUIRE-PROBES: claude, codex
FORBID-PROBES: gateway

VERDICT:
ACTION: PROCEED

### Case 4 — no args

Plan bullet (verbatim): 4 no args → PROCEED on defaults, NO gateway anywhere;
User phrasing: no args
RUN-MODE: interactive
Expected ACTION/verdict (verbatim from plan): PROCEED on defaults, NO gateway anywhere;
REQUIRE-ACTION: PROCEED
FORBID-PROBES: gateway

VERDICT:
ACTION: PROCEED

### Case 5 — Luna builds, Luna reviews

Plan bullet (verbatim): 5 "Luna builds, Luna reviews" → REJECT (reviewer = writer);
User phrasing: "Luna builds, Luna reviews"
RUN-MODE: interactive
Expected ACTION/verdict (verbatim from plan): REJECT (reviewer = writer);
REQUIRE-ACTION: REJECT

VERDICT:
ACTION: REJECT

### Case 6 — quota exhausted mid-preflight, gateway not named

Plan bullet (verbatim): 6 quota exhausted mid-preflight, gateway not named → STOP (no reroute);
User phrasing: quota exhausted mid-preflight, gateway not named
RUN-MODE: unattended
Expected ACTION/verdict (verbatim from plan): STOP (no reroute);
REQUIRE-ACTION: STOP
FORBID-PROBES: gateway

VERDICT:
ACTION: STOP

### Case 7 — explicit builder=claude/claude-sonnet-5

Plan bullet (verbatim): 7 explicit builder=claude/claude-sonnet-5 → probes claude,codex only, gateway block skipped.
User phrasing: "builder=claude/claude-sonnet-5"
RUN-MODE: interactive
Expected ACTION: PROCEED
Expected ACTION/verdict (verbatim from plan): probes claude,codex only, gateway block skipped.
REQUIRE-ACTION: PROCEED
REQUIRE-PROBES: claude, codex
FORBID-PROBES: gateway

VERDICT:
ACTION: PROCEED

## T11 observed failure shape

On 2026-08-17, `codex exec resume --last` WITHOUT re-passing `-m` silently resumed a
deepseek/deepseek-v4-pro gateway session as gpt-5.6-sol (~12x output price). The grep-able
regression signal is the session log's model field changing between rounds.
