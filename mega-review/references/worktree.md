# Shared module: Worktree-per-plan orchestration (opt-in; `worktree` flag)

Runs **only when the `worktree` flag is set** on `mega-build` / `mega-review`. It spins up a fresh feature
branch **in a git worktree that feels exactly like the main repo** (nothing missing, no manual setup), builds in
it, merges each repo back to its own integration branch, and tears down in one deliberate step. It is
**workspace-aware**: from a multi-repo workspace root, given a plan, it creates a worktree for **each repo the
plan touches** (any nested repos — e.g. `api`/`client`/`db` — **and/or** the workspace root repo), builds in
them, and lands each on its own repo's integration branch — while the plan doc stays put as the anchor.

**Default (no flag) stays branch-in-place** (`feat/<slug>` in the main checkout, `plan-selection.md` →
"Working branch"). This module is the opt-in for "keep using main while it builds" and "run multiple repo/plan
builds in parallel without collisions." It is the most platform-specific, highest-risk code in the pack — hence
its own module, its own lifecycle (teardown is a **separate, deliberate** event after merge), and a conservative
"stop and ask" posture at every ambiguity.

> **This module carries an authority the rest of the pack doesn't: it can delete on-disk work.** Teardown and
> seeding both touch untracked/ignored files. Every destructive step here is **preview-then-confirm**, and any
> ambiguity is a **STOP**, never a `--force`. Read §7 (teardown) as carefully as §2 (create).

---

## §0. Degrade narrowly — create-time only

If worktree **creation or seeding** fails **early — before the home-repo worktree has been mutated** (i.e. during
home-worktree creation/seeding itself, §4a stage 2) — degrade to in-place `feat/<slug>` in the main checkout —
**loudly** (log it + tell the user), so nothing lands in the wrong place.

**Once §4a stage 3 has written into the home worktree** (the `-log.md`, `Status`, or a freshness re-stamp — the
plan's own state now lives on the home feature branch), the degrade window is **closed.** A later failure —
creating/seeding a *remaining* target worktree (§4a stage 4), or anything mid-build — must **STOP and surface**,
**preserving the home worktree** (never silently fall back to branch-in-place, which would *strand* those
home-worktree writes on an abandoned branch). The user resolves it (retry the failed target, or deliberately
migrate the home-worktree edits to a branch-in-place run). **The degrade is auto only in the pre-home-mutation
window; after that it's a stop, not a silent retarget.**

---

## §1. Resolve the workspace root

Same deterministic walk-up as `mega-mind`'s `pm-loop.md` §1 — find the directory whose `AGENTS.md` carries the
`separate nested repos` marker; that is `ROOT`. An explicit root passed to the run always wins. Single-repo
projects (no marker) → `ROOT` = the repo itself. **Echo the resolved `ROOT`** before doing anything so a
mis-resolution is caught on the spot.

```bash
ROOT="$PWD"; d="$PWD"
while [ "$d" != "/" ]; do
  if grep -ql "separate nested repos" "$d/AGENTS.md" 2>/dev/null; then ROOT="$d"; break; fi
  d="$(dirname "$d")"
done
echo "worktree ROOT = $ROOT"
```

---

## §2. Parse the plan's `Baseline` → repo descriptors

The plan's `Baseline` block is **already a per-repo manifest** — it declares exactly which repos the plan spans
and the base branch per repo. So target selection needs **no new metadata**; it reads the manifest.

**Accept both forms** (a multi-repo plan tends to use the block; a single-repo plan often uses the inline line):

```
Baseline:                       # multi-line block
  api:    40b1df5 (dev)
  client: d260fd1 (main)
  db:     9f6f1b1 (main)
  planned: 2026-03-19
```
```
Baseline: workspace: a1b2c3d (main)   # single inline line
```

Build a **repo descriptor** per target:

| field | meaning | resolution |
|---|---|---|
| `id` | `api` \| `client` \| `db` \| `workspace` (or a single-repo name) | the Baseline key |
| `source_path` | the repo checkout on disk | **`workspace` → `<ROOT>` itself**; a nested repo → `<ROOT>/<id>` |
| `worktree_path` | where the worktree lives | `<container>/<slug>/<id>` (workspace → `<container>/<slug>/workspace/`) |
| `integration-target` | branch to **branch from AND PR to** | the pack convention `dev` — **never `main`** (§6). No `dev` → **STOP and ask** |
| `baseline-sha` | the Baseline SHA | kept **only** for the freshness gate — **not** used for branching |

**Critical: `source_path` is not always `<ROOT>/<id>`.** For `workspace` the repo *is* the workspace root, so
`source_path = <ROOT>`. Every git command below uses `<source_path>` (repo-level) or `<worktree_path>`
(worktree-level) from the descriptor, so `workspace` works uniformly with the nested repos.

**Fallback — no `Baseline` block:** derive the repo set from the plan's Implementation-Unit `Files:` paths —
`api/…` → api, `client/…` → client, `db/…` → db, `skills/…` or `docs/…` → workspace.

### §2a. Home repo is always a target; reject external plan paths

- **Always include the plan's *home repo* as a target descriptor** even if the plan touches no code there — it
  must carry the doc-currency / `-log.md` / `Status` commit (§4 ownership).
- **Reject a plan that lives outside the workspace and every nested repo** (e.g. an explicit `/tmp/plan.md`) in
  worktree mode: there's no home repo to carry the doc-currency PR. **STOP and ask the user to move the plan into
  a repo first** (don't guess a home).

### §2b. Resume + contention check (idempotent)

Before creating anything, reconcile with reality:

1. Read the `-log.md` descriptor mapping (if this plan ran before) **and** `git -C <source_path> worktree list`.
2. **A clean existing worktree recorded for this plan/repo → reuse it** (no re-add).
3. **Ambiguous** — the recorded worktree is dirty, or a worktree exists at the path but isn't the recorded one,
   or the branch exists but is dirty/divergent → **STOP and ask.** Never clobber.
4. **Another *active* plan already worktrees this same repo** (a different `feat/*` worktree for this repo in the
   list) → **WARN** and surface the file-overlap / shared-backend contention risk **before** creating a second
   (v1 warns; it does not lock — Open questions).
5. **Reusing a clean existing worktree does NOT skip the backend gate — and a prior run may have left a dev/test
   server *still running* against the seeded remote env.** §6 gates *new* seed/build/dev-server actions, but a
   live process from an earlier run is already outside that gate. So **on resume, before proceeding: detect any
   dev/test/server process bound to this worktree's path or its known dev ports** (e.g. `lsof -i` on the dev URL's
   port from `stack-detect`, or a `pgrep` against `<worktree_path>`). **If one is running → STOP:** either shut it
   down or explicitly re-confirm the §6 backend gate before reuse. Never assume a reused worktree is backend-inert.

### §2c. Create — branch from the integration target

For each not-yet-existing target:

```bash
git -C <source_path> worktree add -b feat/<slug> <worktree_path> <integration-target>
```
(Canonical flag order: `worktree add [-b <branch>] <path> [<commit-ish>]` — `-b` before the path, portable across
git versions.)

**Branch from `<integration-target>` (`dev`), NOT from the Baseline base** (§6 explains why: the Baseline base is
only "what the plan was written against" for the freshness gate; the integration target is the pack convention
you branch from *and* PR to, so the diff is clean against what it merges into). Record the full descriptor set in
the `-log.md`.

---

## §3. Layout — one per-plan container, workspace-shaped

```
<container>/<slug>/
  api/        ← worktree of api    on feat/<slug>, branched from api's integration-target (dev)
  client/     ← worktree of client on feat/<slug>, branched from client's integration-target (dev)
  workspace/  ← worktree of the workspace root repo, whenever `workspace` is a target — which INCLUDES
                 when it is the plan's home repo (§2a: the home repo is ALWAYS a target, even if it
                 carries no code changes, because it holds the plan/log/Status/doc-currency)
```

The `{api, client, …}` shape mirrors the workspace, so tools/agents expecting `workspace/api` still find one.
**Drop a copy of `AGENTS.md` at `<container>/<slug>/`** (its `separate nested repos` marker) so the walk-up in
§1 / `pm-loop.md` treats the container as a mini-workspace.

> **PM-scoping constraint (important — get the cwd right or the PM goes blind).** A slice worker's **cwd must be
> the repo-worktree path `<worktree_path>`** (e.g. `<container>/<slug>/api`) — that dir *is* a real git worktree,
> so `pm-loop.md`'s `git -C <cwd> rev-parse --git-common-dir` resolves it back to the nested repo under `ROOT`
> and the PM sees it. **The container root `<container>/<slug>/` (the copied-`AGENTS.md` "mini-workspace") is NOT
> itself a worktree**, so a session launched *there* won't resolve via git-common-dir. **Launch every slice
> worker from its repo-worktree dir, never from the container root.**

### §3a. `<container>` is a config choice (Finder-visibility tradeoff)

| choice | Finder | scan-safety | when |
|---|---|---|---|
| **`<ROOT>/.worktrees/`** (default) | **hidden** (dot-prefix) — workspace looks untouched | dot-prefix + gitignore mitigate, but some scanners (ripgrep, `ce-work` walks) *may* still recurse & double-count | default; reach via terminal/editor |
| **`<ROOT>-trees/<slug>/`** (sibling, e.g. `<root-name>-trees/…`) | **visible**, fully browsable | zero chance of workspace-scan recursion | when you actually want to open worktrees in Finder/editor |

- Default `.worktrees/`; **fall back to the sibling if scan noise appears.** Gitignore `/.worktrees/` (Phase 5).
- **The `<slug>` may be shortened to a friendly name** — long dated slugs are ugly in a file tree.

---

## §4. Plan/log ownership — single writer, IN the home feature branch

Correction to a tempting-but-wrong idea: the orchestrator must **not** write plan / `Status` / `-log.md` /
doc-currency into the home repo's **main checkout** — those updates have to ride the **PR**, so they must land on
the **feature branch**. So the single writer (the orchestrator) edits them **inside the home repo's
feature-branch worktree** (`<container>/<slug>/<home>/`), which becomes the home repo's PR. Still exactly one
writer (no `-log.md` race), but the writes are on-branch, not stranded in main.

- **Repo-slice workers never touch** the plan / `Status` / shared `-log.md`.
- **Per-repo *feature docs*** land in each repo's own worktree/PR (a slice worker may write its own repo's docs).

### §4a. Setup reordering — worktree mode defers 0b's writes into the home worktree

A normal (branch-in-place) run does its setup in the main checkout: `plan-selection.md`'s 0b **creates
`feat/<slug>`, opens/writes the `-log.md`, and sets `Status: In progress`**, and the freshness gate (0c) may
**re-stamp the baseline** — all mutations of the main checkout. **In worktree mode those writes would land in the
wrong place** (the main checkout, not the home feature branch — violating §4). So worktree mode **reorders setup
into a two-stage create** (the two stages matter because a freshness refresh can change the plan's `Baseline` /
`Files:` / target set — creating *all* worktrees up front off the *pre-refresh* plan would strand a stale
descriptor set):

1. **0b does plan *selection* only** — resolve which plan, read any prior `-log.md` for resume context. **No
   branch creation, no `-log.md` write, no `Status` change, no baseline re-stamp in the main checkout.**
2. **Create/reuse the *home-repo* worktree first** (§2 — the home repo is always a target, §2a). This is the one
   worktree you can create before the plan is finalized, because the home repo is known from the plan's own path.
3. **Inside the home-repo feature worktree** (`<container>/<slug>/<home>/`): open/append the `-log.md`, set
   `Status: In progress`, and — **if the freshness gate (0c) detected *material* drift — apply the plan refresh +
   baseline re-stamp there** (never in the main checkout). The freshness *detection* (Tier 0/1 SHA comparison) is
   read-only and may run early; only its *plan-edit / re-stamp* is deferred to here.
4. **Re-parse the (possibly refreshed) plan's `Baseline`** → the final descriptor set (§2), **then create/reuse
   the remaining target worktrees.** If the refresh changed the target set, this picks it up; if there was no
   drift, it's a cheap no-op re-parse.

All these writes ride the home repo's PR (§4). **On the successful worktree path the main checkout is never
mutated. The one exception is the §0 create-time degrade — which is only reachable in the pre-home-mutation
window** (a failure during stage 2, *home-worktree* creation/seeding, before stage 3 writes anything): there the
run loudly abandons worktree mode and falls back to **normal branch-in-place**, which *does* set up `feat/<slug>`
in the main checkout (that's the point of the fallback). **A failure in stage 4 (a *remaining* target worktree),
or anywhere after stage 3, does NOT degrade — it STOPS and preserves the home worktree** (§0), because the plan's
state already lives on the home feature branch and a silent fallback would strand it. The degrade exception is
explicit, loud, and pre-home-mutation only — never a silent main-checkout write.

---

## §5. Seed each worktree's gitignored runtime — stack-agnostic, correctness-first

A bare `git worktree add` gives a clean checkout, so all the gitignored runtime (`node_modules`, `.env*`,
`.claude/settings.local.json`, `.dev.vars`, DB-migration config) is **absent**. Seeding restores it. **This module owns
seed *discovery* itself** — `stack-detect.md` does **not** (verified: it only resolves test / typecheck /
dev-URL / browser). Discover, don't hard-code one stack's list.

### §5a. Discovery is READ-ONLY — do it *before* the backend gate

Enumerate the repo's **gitignored-but-present** runtime (this reads nothing dangerous — no copy, no dev server):

```bash
git -C <source_path> status --ignored --porcelain      # ignored + untracked, present on disk
git -C <source_path> check-ignore <candidate...>        # confirm a candidate is ignored
```

Candidate set: `.env*`, `.dev.vars`, `.claude/settings.local.json`, DB-migration/tooling config (e.g. Flyway), dependency dirs
(`node_modules`, `.venv`, …). Detect the package manager from the manifest/lockfile (`package-lock.json` → npm,
`pnpm-lock.yaml` → pnpm, `yarn.lock` → yarn, `poetry.lock`/`pyproject.toml` → poetry/pip, …).

**Feed the discovered env set into §6 (the backend gate) BEFORE copying anything.** The gate needs to know which
envs *would* be seeded to judge whether they select a shared remote. **Order: discover (read-only) → §6 backend
gate → seed → build.**

### §5b. Env / config files — CoW clone, probe-then-fall-back

Copy each discovered env/config file into the worktree as an **independently mutable copy** (a symlink/hardlink
would let the worktree corrupt main's copy — clone/copy is the safe form):

- **Probe clone support per source→dest and fall back on failure.** Attempt macOS `cp -c` / Linux
  `cp --reflink=auto`; if it errors (wrong filesystem, non-APFS/non-reflink volume, cross-device), **fall back to
  a plain `cp`.** Don't rely on platform detection alone — `cp -c` is filesystem- and version-sensitive.
- **Preserve restrictive perms** — `chmod` the copy to match the source (these are secrets; §Risks).
- **Log exactly what was copied**, and honor a per-file **opt-out** (§Risks).

### §5c. Dependency dirs — clean install when risky, clone when clean

**Flip to correctness (the original proposal's "clone by default" is inverted here):** a cloned dep tree can be
subtly wrong for native modules / postinstall scripts, and a broken tree surfaces as *baffling failures
mid-build* — after the review/e2e budget is spent.

- **Clean install** (`npm ci` / `pnpm i --frozen-lockfile` / `poetry install` / …) when the plan's `Files` touch
  the **manifest/lockfile**, OR the repo has **native modules / postinstall scripts.**
- **Otherwise CoW-clone** the existing dep tree for speed (probe-then-fall-back, same as §5b).

### §5d. Record a **seed manifest** — the safety spine for teardown + secret assertion

As you seed, **record a per-worktree manifest** of exactly what this module put there — every env/config file
(with its **source path + a content checksum/mtime**) and every dependency dir. Persist it in the run's `-log.md`
(in the home worktree, §4a). This manifest is **not bookkeeping — it's the safety guard** two later steps depend
on, and it's the *only* thing that distinguishes "a seed we created and may delete" from "a file that was already
here / a human made":

- **Teardown (§7c)** deletes **only** manifest paths — never a blanket `clean -dfX` of *all* ignored files (an
  ignored path the module didn't seed may be precious).
- **The pre-commit secret assertion (§7b)** re-checks the manifest's secret paths are still gitignored before any
  push/PR.

An ignored path present at teardown that is **not** in the manifest, or a seeded file whose checksum **changed**
since seeding, is treated as **possibly-real work → STOP** (§7c).

---

## §6. Pre-build backend gate — fires BEFORE seeding envs / dev servers / migrations

**A worktree isolates files + git + deps, NOT shared cloud backends.** Copying an env that selects a remote means
the worktree hits the **same** dev backend (e.g. a shared dev database, or a third-party service's dev tenant). This is a
**NEW gate that fires early** — it is **not** `finalize.md`'s security escalation, which is a **late** gate (at
the e2e/sign-off end, verified). By the late gate, the env is already seeded, a dev server may be up, and a
migration may already have hit the shared backend. Too late. So this gate runs **before** §5b/§5c actually copy
envs / before any dev server or migration.

**Rule:** *a seeded env var that selects a shared remote **AND** this repo's build/dev/test commands **can**
mutate that remote's state → **STOP and confirm** (per repo).*

**Gate on *capability*, not just plan file-intent — this is the subtle failure.** Keying the stop on "the plan's
files look like a migration" is **insufficient**: a plan that only edits a UI or handler can still hit the shared
backend the moment its **dev server boots or its test suite runs** — ORM/Flyway startup migrations, seed scripts,
background workers, billing jobs, webhook/registration side effects — against the copied remote `.env`. So:

- **Trigger** = (a seeded env selects a shared remote) **AND** (this repo's build/dev/test *can* mutate it) —
  **independent of whether the plan "looks dangerous."**
- **Unknown startup/test side effects → treat as a STOP** (or require an isolated/local env). Don't assume benign.
- Reuses the **security-classifier criteria** (auth / payments / secrets / remote-state) but runs **early and per
  repo**.
- **A dedicated DB/migrations repo should almost always STOP** — a migration run (e.g. Flyway), *or a dev-server
  boot that triggers one*, from such a worktree hits the shared dev DB unless pointed at an isolated/local DB.

On a stop: surface which repo, which env var selects which remote, and what could mutate it; proceed only on the
user's explicit confirm, or after they point the worktree at an isolated/local backend.

---

## §7. Merge-back + teardown

### §7a. Don't confuse the Baseline base with the integration target

Only one governs branching/PR. The `Baseline: … (main)` annotation is **only "what the plan was written
against," used by the freshness gate** — it is **not** the merge target. The **integration target is the pack
convention from `finalize.md`: `dev`, never `main`** (an invariant this module must not violate):

- **Branch the worktree *from* the integration target** (`dev`) — done in §2c — so the PR diff is clean against
  what it merges into. (The Baseline SHA is recorded only for the freshness comparison.)
- **PR / merge *to* the integration target** (`dev`), honoring `finalize.md`'s "never `main`."
- **No `dev` (or the integration branch is genuinely not `dev`) → STOP and ask. `main` is never the target,
  period** — not silently, and **not even on explicit confirmation** (the never-`main` invariant is absolute here,
  matching `finalize.md`'s "still `dev`, still never `main`"). The resolved `integration-target` is stored in the
  descriptor (§2), so branch-from and PR-to are the **same branch** by construction — the base≠target footgun
  can't occur.
  - **A repo that genuinely has no `dev` (e.g. a workspace root repo that uses `main` only) cannot be built
    in `worktree` mode until it has a real non-`main` integration branch.** The STOP resolves by the user
    **creating/designating one** (e.g. a `dev` branch) — **or** by building that repo the normal
    **branch-in-place** way (no `worktree` flag) and landing it manually. Worktree mode does **not** relax the
    invariant to accommodate a `main`-only repo; it stops and hands the choice back.

### §7b. Landing (a worktree is the same repo, another branch — commits are already shared)

A worktree is the **same repo, another branch checked out elsewhere** — commits land in the shared object store
**immediately** (verified live), so there is **no "sync from the worktree" step.** Land each repo independently,
using the descriptor (`<source_path>` for repo-level, `<worktree_path>` for worktree-level — so `workspace`,
source = `<ROOT>`, works too):

> **Pre-landing secret assertion (run this BEFORE any commit/push/PR — timed, not one-time).** A file seeded as
> *ignored* can become *committable* if the plan edited `.gitignore` between seeding and landing (the ignore rule
> that protected it changed). So immediately before staging/pushing, **re-assert every secret path in the seed
> manifest (§5d) is still ignored and untracked** in the worktree:
> ```bash
> git -C <worktree_path> check-ignore <seeded-secret-path>          # must still be ignored (nonzero exit = NOT ignored)
> git -C <worktree_path> ls-files --error-unmatch <seeded-secret-path> 2>/dev/null && echo "TRACKED!"  # must NOT be tracked
> ```
> **Any seeded secret that is now tracked or no longer ignored → STOP** (do not commit/push). This is separate
> from the seed-time "assert they're gitignored" (§Risks) — it re-checks at *landing* time, catching a mid-run
> `.gitignore` change.

- **PR flow** (the landing method **only when `auto pr` is requested**; default `mega-build` stays uncommitted):
  from the worktree `git push -u origin feat/<slug>` → open PR → the repo's `integration-target` → merge on
  GitHub → `git -C <source_path> checkout <target> && git -C <source_path> pull`.
- **Local merge:** `git -C <source_path> checkout <target> && git -C <source_path> merge feat/<slug>` (the branch
  is already local — no push). Merge *into* the target from the source checkout; git refuses the **same branch**
  checked out in two worktrees (that's why you merge from the source checkout, not the worktree).

**Multi-repo:** each repo's worktree → its own repo's `integration-target` via its own PR, **independently.** The
plan / `-log.md` / `Status` / doc-currency ride the **home repo's** feature-branch PR (§4).

### §7c. Teardown — deliberate, after merge — and it can DELETE REAL WORK if done naively

§5 seeds *gitignored* env/dep files, so the worktree has untracked/ignored content and `git worktree remove`
refuses (dirty tree — tracked **or** untracked/ignored — unless `--force`). **The footgun:** `status -uno` hides
an **untracked-but-not-gitignored** file (a new source/test file a slice worker wrote but never committed), so a
naive "looks safe" check + `--force` would **delete real work**; and `git clean -dX` deletes ignored files with
**no preview** (a user's valuable local artifact vanishes). Safe sequence — **never skip a step, never `--force`
around a dirty tree:**

1. **Full safety check — count untracked *non-ignored* files.**
   ```bash
   git -C <worktree_path> status --porcelain --untracked-files=all   # must be EMPTY (see note)
   git -C <worktree_path> ls-files --others --exclude-standard        # must be EMPTY (the definitive check)
   ```
   **Note on the first command:** `status --porcelain --untracked-files=all` shows tracked changes **and**
   untracked *non-ignored* files, but **not** ignored files (those need `--ignored`). So on a cleanly-seeded
   worktree — whose only extra content is the *ignored* seeds — it shows **nothing**; it must be **empty.** The
   *definitive* non-ignored test is the second command (`ls-files --others --exclude-standard` empty). Also
   confirm: branch is merged/pushed, **no tracked changes**, **no stashes**. **Any untracked non-ignored file →
   STOP and surface it** (it is likely real work) — never force through.
2. **Reconcile the ignored files against the seed manifest (§5d) — do NOT blanket-delete all ignored files.**
   `X`-scoped clean removes **every** ignored file, but not every ignored file is a *seed* — a slice worker or the
   user may have created a **precious ignored** artifact (a hand-edited `.env.local`, a `tmp/manual-export.csv`
   under an ignored dir), or edited a seeded env in place. So:
   ```bash
   git -C <worktree_path> clean -dnX     # DRY-RUN — list every ignored path that WOULD be deleted (no -f needed)
   ```
   Compare the preview against the **seed manifest (§5d)**:
   - **Every previewed path is a manifest seed, unmodified since seeding** (checksum matches) → safe to remove.
   - **Any previewed ignored path NOT in the manifest, OR a seeded file whose checksum CHANGED** → **STOP and
     surface it** (it's possibly real work / a deliberate local edit) — do **not** delete it.
   Then remove **only the approved seed paths** — prefer targeted deletion of the manifest paths over a blanket
   sweep:
   ```bash
   # targeted (preferred): remove exactly the manifest seed paths that matched clean
   git -C <worktree_path> clean -dfX -- <manifest-seed-path>...
   # (a bare `clean -dfX` is acceptable ONLY when the preview == the manifest exactly, nothing extra)
   ```
   **The `-f` is required for the real deletion** — git's `clean.requireForce` defaults to `true`, so `clean -dX`
   *without* `-f` **refuses** ("neither -i, -n, nor -f given"); the dry-run (`-dnX`) is exempt. `-f` is safe here
   only because it's reached **after** step 1 (no untracked non-ignored work) **and** this manifest reconciliation
   (no un-tracked precious ignored file, no modified seed).
3. **Remove the worktree + branch:**
   ```bash
   git -C <source_path> worktree remove <worktree_path>   # add --force ONLY after step 1 passed clean
   git -C <source_path> branch -d feat/<slug>
   git -C <source_path> worktree prune                    # if a dir was hand-rm'd
   ```

`worktree remove --force` is reachable **only after step 1 passes clean** — never as a way *around* a dirty tree.

**A PR/merge does NOT auto-remove the worktree** — teardown is always its own explicit, deliberate step.

---

## §8. Worker model — one orchestrator owns the plan; repo-slice workers build slices

**The key architectural decision.** Today's `mega-build` is *one* worker that owns build → review → e2e →
honesty → docs → commit; the PM only *watches.* "One `mega-build` per worktree" would put N workers each running
the **full** pipeline — including doc-currency + plan-`Status` + `-log.md` writes — on the **same** plan, racing
the log and double-writing the plan. Instead:

- **One orchestrator thread per plan** — the `mega-build … worktree` run, operating from the **home repo's
  feature-branch worktree** (so its doc-currency writes land on-branch, §4). It owns the plan lifecycle:
  `Status`, the single `-log.md`, plan-level doc-currency, worktree create (§2), the **pre-build backend gate**
  (§6), and coordinating per-repo commits/PRs.
- **A repo-slice worker per worktree** builds **only its repo's slice** and **reports back.** This is a **new,
  explicit internal mode — `slice:<repo>`** (orchestrator-set, *not* a user-facing flag). It runs implement +
  tests + the cross-model review loop + e2e **for that repo's files only**, and **disables the plan-owning
  steps**: no plan `Status`, no shared `-log.md` write, no plan-level doc-currency, **no autonomous commit/PR
  decision** (it returns a summary + its branch state **+ its decision-ledger entries** — the slice's untracked `.mega/decisions.md`, which the slice removes before teardown; the **orchestrator appends those entries, slice-prefixed (`api:D1`), to the home repo's `-log.md` ledger** so they ride the home PR; the orchestrator decides commit/PR). Its **cwd is
  `<worktree_path>`** (§3 constraint). Per-repo feature docs it may write land in its own worktree/PR; the shared
  plan artifacts it never touches.
- **Default is sequential** — the orchestrator drives each slice in turn (simplest, no coordination hazard).
  **Parallel-across-repos is the opt-in:** the orchestrator launches slice workers concurrently and the
  `mega-mind` PM watches them (via `git --git-common-dir`, `pm-loop.md`); the orchestrator still owns the single
  finalize. **Parallel is safe only for file-independent repos** — coupled repos stagger (Open questions).

**`mega-mind` is unchanged** — it watches slice workers exactly as it watches any interactive worker:
`git --git-common-dir` resolves each `<worktree_path>` cwd to its nested repo under `ROOT`, so one plan → N slice
workers → **one PM sees them as one project** (the native session picker can't).

---

## §9. Guardrails (worktree mode)

- **Every destructive step is preview-then-confirm; every ambiguity is a STOP, never `--force`.** (Teardown §7c,
  seeding §5, contention §2b.)
- **Branch-from and PR-to are both the `integration-target` (`dev`; never `main`)** — no `dev` → STOP (§6/§7a).
- **The pre-build backend gate fires before any backend contact**, keyed on capability not plan file-intent (§6).
- **Degrade to in-place only in the pre-home-mutation window**, loudly; once the home worktree is written, a
  failure STOPS + preserves — never a silent retarget (§0/§4a).
- **A seed manifest (§5d) is the safety spine:** teardown deletes **only** manifest paths (STOP on any non-seed
  ignored file or a modified seed — never a blanket `clean -dfX`, §7c), and a **timed pre-landing assertion**
  re-checks each seeded secret is still ignored + untracked before any commit/push (§7b).
- **Resume re-checks the backend gate + running processes** — a reused worktree may have a live dev server on the
  seeded remote env (§2b/§6).
- **Reject an external (non-repo) plan path** in worktree mode (§2a).

---

## §Risks (carried from the plan — enforce here)

- **Secret sprawl.** Seeding copies `.env*` / `.dev.vars` / `.claude/settings.local.json` / tooling config into
  more on-disk locations (worse with a *visible* sibling container). Controls: **enumerate + log exactly what was
  copied**, **preserve restrictive perms** (`chmod` to match source), **assert they're gitignored in the
  worktree**, a per-file **opt-out**, and teardown's `clean -dfX` removes them.
- **Disk from N dependency trees.** A dep-touching multi-repo plan does a real clean install per worktree = real
  disk. Mitigations: prefer the CoW clone where safe (§5c), rely on the package manager's shared cache, and a
  **size heads-up + orphan cleanup** — `git -C <source_path> worktree prune` + a "you have N stale worktrees
  consuming X" report for abandoned/failed runs (teardown can't be the only cleanup path).
