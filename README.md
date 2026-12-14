# executing-plans-in-parallel

An agent skill that runs a [Superpowers](https://github.com/obra/superpowers) implementation plan with several workers at once, coordinated through [Beads](https://github.com/steveyegge/beads).

It is a third way to execute a plan written by `writing-plans`, beside `subagent-driven-development` and `executing-plans`.

## How it works

1. `pplan init` turns the plan into a Beads epic: one bead per task, with dependency edges. Tasks that name the same file are ordered automatically.
2. Workers claim ready tasks atomically. Each works in its own git worktree, test-first.
3. Workers publish short FACT and FAIL entries to a shared context as they learn things, and read it when they start.
4. `pplan land` rebases a finished branch onto the plan's branch, runs the tests, and fast-forwards, one worker at a time.
5. The controller reviews what lands and files findings as new tasks in the same queue.

Coordination needs only `git`, `bd` and bash. There are no hooks, MCP servers or harness-specific APIs, so workers can be Claude Code subagents, headless `claude -p` or `codex exec` processes, or agents in separate terminals, mixed in one run.

## Install

```sh
npx skills add dcgrigsby/executing-plans-in-parallel-skill -g -a claude-code -a gemini-cli -a codex -a zed -a cursor -y
```

Requires `bd` 1.3 or later on `PATH`.

## Where the ideas come from

| Source | Borrowed |
| --- | --- |
| Superpowers | Plans, worktrees, test-first tasks, per-task and final review |
| Beads | Dependency graph, ready-work detection, atomic claims |
| [DeLM](https://arxiv.org/abs/2606.10662) | Shared context of typed entries, early publishing, peer visibility, workers adding tasks |
| Gas City | Beads as the coordination layer between agents |

## Development

```sh
bash tests/run-tests.sh
```

See [AGENTS.md](AGENTS.md) for the design decisions and the live-run check.

## License

Apache 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
