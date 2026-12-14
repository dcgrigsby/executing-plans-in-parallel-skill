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
- **Generated worker prompts pass `-C <repository>` on every command.** Rationale: a worker's shell may start in any directory; a live run on 2026-12-13 had a worker fail with "unknown epic" for exactly that reason.
- **The repository folder is `executing-plans-in-parallel-skill`; the skill inside is `executing-plans-in-parallel`.** Dan's convention: a repository that holds a skill ends in `-skill`.
- **A failed worktree creation undoes the claim (`next` exits 23).** Rationale: a Codex worker whose sandbox made `.git` read-only was left holding a task with no claim record, so `release` could not free it.
- **The skill never installs Beads.** When `bd` (or `git`) is missing, every command exits 24 with a message saying what Beads is, where to get it, and to use `subagent-driven-development` instead; a worker stops and reports. Rationale (Dan, 2026-12-13): installing software unasked is the wrong default. Live-checked with one worker whose environment had no `bd`: it ran one command, installed nothing, and reported the error.
- **No Gas City runner.** Status: decision (Dan, 2026-12-13). Rationale: the skill already starts workers, hands out tasks and recovers dead ones from the session driving the plan; a city's supervisor would only matter for running a plan with no session open, which is not how Superpowers is used. The beads `pplan` creates are ordinary Beads tasks, so routing them through a city later would not need changes here.

## Testing a change

Run these before committing any change to `pplan`, `SKILL.md` or `worker-prompt.md`:

1. `bash tests/run-tests.sh` must report `failed: 0`.
2. For a change to `SKILL.md` or `worker-prompt.md`, run a live pass: build a scratch repo with `bash tests/fixtures/make-sample-repo.sh DIR`, run `pplan init docs/plans/textkit.md --test "bash tests/run.sh"` in it, start two or more fresh workers with `worker-prompt.md`, then check that every bead is closed, `bash tests/run.sh` passes on `feature/textkit`, and the shared context holds a DONE entry per task. FACT and FAIL entries appear only when a task leaves the worker a choice or a surprise; the `textkit` plan is fully specified, so expect none from it.

## Verification record

- 2026-12-13, conflict handling. Exit 20 pauses the worker and preserves the claim so the controller can seek a decision. Two Codex workers completed all five textkit tasks with five DONE entries and green tests. In a second scratch repo a loop worker encountered a competing README edit, reported CONFLICT and stopped. Verified both commits, the clean worker checkout and the held claim. The deterministic suite passed 96 checks.

- 2026-12-13, Claude Sonnet subagents as workers, `textkit` plan: 5 of 5 tasks landed, tests green on `feature/textkit`, tasks 1 and 2 claimed in the same second by different workers, both `one` and `loop` modes used. Still not exercised by any live run: a landing conflict, FAIL publishing, and the controller's per-task review with `pplan add`. The script tests cover those mechanically.
- 2026-12-13, mixed harnesses, `textkit` plan: one Codex worker (`codex exec -s workspace-write --add-dir <repo>/.git`, gpt-6.2-sol) and one Claude Sonnet subagent, both in `loop` mode. 5 of 5 tasks landed, interleaved (Codex took tasks 2 and 4, Claude 1, 3 and 5), tests green. Codex published three FACT entries and the Claude worker cited one of them. Without `--add-dir`, Codex could not create a worktree at all.
- 2026-12-13, baseline without the worker prompt (two agents given only the `bd` epic): both claimed atomically with `bd update --claim`, but both edited the one shared checkout, each saw the other's half-written files in its test runs, and neither shared anything beyond the claim.

## Conventions

- Invoke bundled scripts through their interpreter (`bash scripts/pplan`), never by bare path.
- Install or update the skill only through `npx skills`; edit it here, not in the installed copy.
