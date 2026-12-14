# executing-plans-in-parallel

An agent skill that executes a Superpowers implementation plan with several workers at once. It sits beside `subagent-driven-development` and `executing-plans` as a third way to run a plan written by `writing-plans`.

## Layout

| Path | What it is |
| --- | --- |
| `skills/executing-plans-in-parallel/SKILL.md` | The controller's instructions. |
| `skills/executing-plans-in-parallel/worker-prompt.md` | The complete instructions a worker receives. |
| `skills/executing-plans-in-parallel/scripts/pplan` | Coordination commands (bash 3.2 compatible). |
| `tests/run-tests.sh` | Deterministic tests for `pplan`; no models involved. |
| `tests/fixtures/` | Sample `textkit` repo builder and plans used by tests and live runs. |

## Design decisions (2026-12-13)

- **Beads is the only coordination layer.** The dependency graph, atomic claims and shared context all live in `bd`. Rationale: it is a plain CLI, so any harness that can run a shell command can take part.
- **No hooks, MCP servers, or harness fork APIs.** Rationale: the DeLM plugin's fragility came from binding to those. Only DeLM's protocol is borrowed: short typed shared-context entries (FACT, FAIL, DONE), early publishing, exclusive claims, peer visibility, workers may add tasks.
- **Commands assume no shell state between calls.** Every command takes the epic or bead ID and recovers the rest from `.superpowers/pplan/<epic>/`. Rationale: many harnesses start a fresh shell per command.
- **State lives in the working tree, not under `.git/`.** Rationale: Claude Code denies agent writes under `.git/` (same reason as Superpowers' `sdd-workspace`).
- **Landing is serialized with a lock directory, not `bd merge-slot`.** Rationale: `bd merge-slot acquire` (bd 1.3.4) exits 0 even when the slot is held.
- **Tasks that name the same file are serialized automatically at `init`.** Rationale: prevents the commonest conflict without relying on the plan author.
- **Every task must carry a `**Depends on:**` line; `init` refuses a plan without them.** Rationale: a mechanical check beats a prose reminder.
- **Gas City is an optional runner, not a requirement.** Status: idea; routing a plan's beads through `gc sling` is untested.

## Testing a change

Run these before committing any change to `pplan`, `SKILL.md` or `worker-prompt.md`:

1. `bash tests/run-tests.sh` must report `failed: 0`.
2. For a change to `SKILL.md` or `worker-prompt.md`, run a live pass: build a scratch repo with `bash tests/fixtures/make-sample-repo.sh DIR`, run `pplan init docs/plans/textkit.md --test "bash tests/run.sh"` in it, start two or more fresh workers with `worker-prompt.md`, then check that every bead is closed, `bash tests/run.sh` passes on `feature/textkit`, and the shared context holds FACT or FAIL entries.

## Conventions

- Invoke bundled scripts through their interpreter (`bash scripts/pplan`), never by bare path.
- Install or update the skill only through `npx skills`; edit it here, not in the installed copy.
