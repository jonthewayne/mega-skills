# Shared module: orchestration ownership

Resolve the execution envelope before any role, loop, worktree, dogfood, or provider launch.

## Standalone envelope

With no caller-owned envelope, Mega Skills is the workflow conductor. It may resolve roles from the current
capability record, launch the writer and independent reviewer through `host-adapter.md`, own the bounded
convergence loops, and apply the selected serial/parallel policy. Existing standalone behavior and output stay
unchanged.

## Caller-owned envelope

An envelope with schema `prism.caller-owned-workflow/v1` names exactly one owner: `prism`. Validate its
`caller_id`, `run_id`, `workflow_id`, `workflow_revision`, exact role bindings, and execution policy before doing
anything else. Then:

- Mega Skills returns phase state, unit graphs, bounded prompts, findings, typed handoffs, and assignment
  requests using `prism.workflow-result/v1`.
- Prism alone resolves role bindings, launches or resumes sessions, chooses serial versus dependency-safe
  parallel execution, owns worktrees/integration, and records durable run state.
- Never launch a controller, writer, reviewer, dogfood agent, worktree worker, PM, or provider process from a
  caller-owned run. A requested role without an exact binding is a typed assignment request, not permission to
  choose a fallback. A named but unavailable model is surfaced unchanged; never substitute silently.
- Preserve `caller_id`, `run_id`, `phase_id`, and `attempt` in every result. Re-emitting an already accepted
  phase must be byte-equivalent; a conflicting duplicate fails closed.
- Prism Off revokes continuation. Return the current typed handoff and stop without altering personal Skills.

The independent reviewer remains separate from the writer, and the iterate-until-clean acceptance rule remains
the same. Only launch authority changes.

## `mega-mind`

`mega-mind` is a standalone, sidecar PM. It must reject a caller-owned envelope with a typed
`capability_unavailable` handoff. It never creates a second supervisor beside Prism.
