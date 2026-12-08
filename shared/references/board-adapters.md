# Shared module (mega-auto): Board adapters (list-ready · claim · comment · close)

The loop (`loop-runbook.md`) and `setup.md` talk to a task board through **one small interface** so a new board is
an addition, not a rewrite. Every adapter implements the same four operations; the **claim** is always the
git-ref CAS (proven in `loop-runbook.md`), independent of the board — the board only supplies *which tasks are
ready* and *where to comment/close*.

## The interface

| Op | Contract |
|----|----------|
| **list-ready** | return the ready tasks: `{id, title, body, repo?}` for each task bearing the ready marker |
| **claim** | the atomic git ref-lock from `loop-runbook.md` (`refs/agent-claims/<id>`, unique claim commit) — **board-independent**; the board label move is visibility only |
| **comment** | post (create) a status/escalation comment on task `<id>` |
| **close** | mark task `<id>` done (or move it to a done column) |

`comment` is **create-only** — not every board exposes delete/edit-comment, so a setup *test* comment is
best-effort to remove (leave it if the board can't delete). An adapter that can't do an op degrades loudly (a
read-only board → comment/close become no-ops + a log line).

## Default adapters

### 1. GitHub Issues — the concrete, zero-setup default

- **Prereq:** setup checks `gh` (GitHub CLI) is installed — if absent, that's a **blocking prereq** (install
  `gh`) or fall back to the **GitHub REST API** with a token. Then `gh auth status`; nothing else to store.
- **list-ready:** `gh issue list --repo <owner/repo> --label ready-for-agent --state open --json number,title,body`
- **claim:** the git ref CAS against the repo's remote — `refs/agent-claims/<issue-number>` (see `loop-runbook.md`).
- **comment / close:** `gh issue comment <n> --body "…"` · `gh issue close <n>`.
- **Ready marker:** the `ready-for-agent` label (configurable). A plain private repo (e.g. `my-agent-tasks`)
  whose Issues *are* the board works with zero extra setup.

### 2. Linear — API, needs a key

- **Auth:** a **personal API key** from Linear's developer/API settings (the exact UI path varies by version —
  don't hardcode it; point the user at Linear's API settings). Store as `LINEAR_API_KEY` in the host secret store
  (by name only; never committed).
- **list-ready / comment / close:** Linear's GraphQL API — `issues` filtered by state or label,
  `commentCreate`, `issueUpdate` to a Done state. **Verify the exact filter + mutation shapes live** (a quick
  schema introspection / a test query) before emitting them — Linear's schema evolves, so treat the specific
  filter syntax as to-confirm-at-setup, not fixed.
- **claim:** git ref CAS on the code repo (the lock is git-side, not Linear-side); optionally move the Linear
  state to "In Progress" for visibility.
- **Scoping:** ask which **team/workspace** and which **state or label** means ready.

### 3. fizzy.do — best self-hosted

- **Hosted fizzy.do:** a clean public *agent* API isn't clearly documented as of this writing — **setup should
  confirm current availability** (check fizzy's docs at setup time); if there's still no scripted API, prefer
  self-hosting.
- **Self-hosted (Docker/Kamal; Basecamp/37signals, open source):** the agent has **direct access** — read the
  local DB / hit local endpoints, no API keys. `setup.md` collects the base URL + how "ready" is marked (a
  column), and (if needed) helps read the Rails routes to wire list-ready/comment/close.
- **claim:** git ref CAS on the code repo, as always.

## Anything else — the research-assisted path

For a board not above (Trello, Jira, Asana, Notion, …), `setup.md` runs a **research step**: look up that board's
API + auth model, then tell the user exactly what's needed ("Trello uses an API key **and** a token — generate
them at trello.com/app-key"), collect the credential, store it in the host secret store, and implement the four
ops against that API. The **claim stays the git ref CAS** — only list-ready/comment/close are board-specific.

## Invariant

**The claim is always git-ref based, never board-native.** Board labels/states are for humans; the single-winner
lock is the `refs/agent-claims/<id>` CAS. This keeps concurrency correctness identical across every board.
