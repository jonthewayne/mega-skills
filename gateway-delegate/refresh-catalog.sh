#!/bin/bash
# Regenerate the "Name -> slug + effort" table in SKILL.md from the LIVE Vercel catalog.
#
#   ./refresh-catalog.sh          # check only: report drift, change nothing
#   ./refresh-catalog.sh --write  # print a fresh markdown table to stdout for pasting
#
# The gateway's /v1/models returns per-model `pricing` and `reasoning_options`, so the
# table is derived, not hand-maintained. Verified 2026-08-17: all 11 rows matched live.
set -u

export VERCEL_AI_GATEWAY_KEY="${VERCEL_AI_GATEWAY_KEY:-$(security find-generic-password -s VERCEL_AI_GATEWAY_KEY -w)}"
[ -n "$VERCEL_AI_GATEWAY_KEY" ] || { echo "FATAL: no gateway key in Keychain" >&2; exit 1; }

MODE="${1:-check}"

curl -sf https://ai-gateway.vercel.sh/v1/models \
  -H "Authorization: Bearer $VERCEL_AI_GATEWAY_KEY" \
| MODE="$MODE" python3 -c '
import json, os, sys

mode = os.environ["MODE"]
models = {m["id"]: m for m in json.load(sys.stdin)["data"]}

# The models this skill actually documents: (display name, slug, documented in, out)
TRACKED = [
    ("LunaMax / Luna",  "openai/gpt-5.6-luna",         0.20,  1.20),
    ("Sol",             "openai/gpt-5.6-sol",          2.50, 15.00),
    ("Terra",           "openai/gpt-5.6-terra",        2.00, 12.00),
    ("DeepSeek Pro",    "deepseek/deepseek-v4-pro",    1.74,  3.48),
    ("DeepSeek Flash",  "deepseek/deepseek-v4-flash",  0.13,  0.26),
    ("Opus 5",          "anthropic/claude-opus-5",     5.00, 25.00),
    ("Sonnet 5",        "anthropic/claude-sonnet-5",   2.00, 10.00),
    ("Gemini",          "google/gemini-3.7-flash",     0.75,  3.75),
    ("Grok",            "xai/grok-4.6",                2.00,  6.00),
    ("Kimi",            "moonshotai/kimi-k3",          3.00, 15.00),
    ("GLM",             "zai/glm-5.2",                 1.10,  3.85),
]

def efforts(m):
    """Effort ladder the model actually accepts, or None if it exposes no effort control."""
    for opt in (m.get("reasoning_options") or []):
        if opt.get("type") == "effort":
            return opt.get("values") or []
    return None

def price(m):
    p = m.get("pricing") or {}
    return float(p.get("input", 0)) * 1e6, float(p.get("output", 0)) * 1e6

if mode == "--write":
    print("| They say | `-m <slug>` | `-c model_reasoning_effort=` | $/M in -> out |")
    print("|---|---|---|---|")
    for name, slug, _, _ in TRACKED:
        m = models.get(slug)
        if not m:
            print(f"| **{name}** | `{slug}` | **GONE FROM CATALOG** | — |")
            continue
        i, o = price(m)
        e = efforts(m)
        e = "—" if e is None else "/".join(f"`{v}`" for v in e)
        print(f"| **{name}** | `{slug}` | {e} | {i:.2f} -> {o:.2f} |")
    sys.exit(0)

drift = 0
for name, slug, di, do in TRACKED:
    m = models.get(slug)
    if not m:
        print(f"GONE    {slug} — no longer in the live catalog"); drift += 1; continue
    i, o = price(m)
    if abs(i - di) > 0.005 or abs(o - do) > 0.005:
        print(f"PRICE   {slug}: doc {di}/{do} -> live {i:.2f}/{o:.2f}"); drift += 1

print(f"\n{len(TRACKED)} tracked models, {drift} drifted.")
if drift:
    print("Re-run with --write and paste the table into SKILL.md.")
sys.exit(1 if drift else 0)
'
