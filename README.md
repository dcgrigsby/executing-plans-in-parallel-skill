# executing-plans-in-parallel

An agent skill that lets several AI coding agents execute one implementation plan at the same time, coordinated through [Beads](https://github.com/steveyegge/beads). It is built to sit beside the [Superpowers](https://github.com/obra/superpowers) skills as a third way to run a plan written by `writing-plans`, next to `subagent-driven-development` and `executing-plans`.

> **Experimental.** This is a personal project with limited testing. Read [Status](#status) and the [Disclaimer](#disclaimer) before pointing it at a repository you care about.

## Why

AI coding agents are good at working through a written plan, but they usually do it one task at a time, even when half the tasks do not depend on each other. Running several agents at once is the obvious fix, and it tends to go wrong in the same ways: two agents take the same task, edit the same files, or break each other's tests. Tools that solve this are often tied to one agent product's internals and break when that product changes.

## What

A set of instructions plus one bash script, `pplan`. Any agent that can run a shell command can take part, so workers from different products can share a plan. There are no hooks, MCP servers or harness-specific APIs.

## How

1. `pplan init` turns the plan into a Beads epic: one bead per task, with dependency edges. Tasks that name the same file are ordered automatically.
2. Workers claim ready tasks atomically. Each works in its own git worktree, test-first.
3. Workers publish short FACT and FAIL entries to a shared context as they learn things, and read it when they start.
4. `pplan land` rebases a finished branch onto the plan's branch, runs the tests, and fast-forwards, one worker at a time behind a lock. On a rebase conflict, the worker stops and keeps the claim, branch and worktree for review.
5. The controller reviews what lands and files findings as new tasks in the same queue.

Workers can be subagents of the controlling session, headless processes such as `claude -p` or `codex exec`, or agents in separate terminals, mixed in one run.

## Requirements

- `git` 2.31 or later and bash 3.2 or later.
- [`bd`](https://github.com/steveyegge/beads) 1.3 or later on `PATH`.
- A plan in the Superpowers format (`### Task N: ...` headings), with a `**Depends on:**` line under each task heading. `pplan init` refuses a plan without them.
- Every worker must be able to write to the repository's `.git` directory. Some sandboxes deny this by default; Codex's `workspace-write` sandbox needs `--add-dir <repository>/.git`.

## Install

```sh
npx skills add dcgrigsby/executing-plans-in-parallel-skill -g
```

Add `-a <agent>` flags to choose which agents it is installed for. The skill's own instructions are in [`SKILL.md`](skills/executing-plans-in-parallel/SKILL.md); a worker's are in [`worker-prompt.md`](skills/executing-plans-in-parallel/worker-prompt.md).

## Status

Tested on macOS only, against one small sample plan.

| Covered | How |
| --- | --- |
| Plan parsing, dependency graph, claim races, landing conflicts, failing tests at landing, dead-worker recovery, missing Beads | Deterministic script tests (`bash tests/run-tests.sh`) |
| Two Codex workers completed five tasks. In a separate test, a worker stopped on a conflicting edit and preserved both commits. | Live runs |
| A five-task plan run to completion by Claude workers | Live run |
| The same plan shared by one Codex worker and one Claude worker | Live run |

The live conflict test used a simulated peer edit. A FAIL entry and the controller's review of each landing still need live testing. Larger plans, other agent products, Linux and Windows are untested.

## Where the ideas come from

| Source | Borrowed |
| --- | --- |
| [Superpowers](https://github.com/obra/superpowers) | Plans, worktrees, test-first tasks, per-task and final review |
| [Beads](https://github.com/steveyegge/beads) | Dependency graph, ready-work detection, atomic claims |
| [DeLM](https://arxiv.org/abs/2606.10662) | Shared context of typed entries, early publishing, peer visibility, workers adding tasks |
| [Gas City](https://github.com/gastownhall/gascity) | Beads as the coordination layer between agents |

No code from any of these projects is included. This project is not affiliated with or endorsed by them.

## Development

```sh
bash tests/run-tests.sh
```

See [AGENTS.md](AGENTS.md) for the design decisions and how to run a live check.

## Disclaimer

This software is provided "as is", without warranty of any kind. Use it at your own risk.

- It directs AI agents to run git commands in your repository: creating worktrees and branches, rebasing, and fast-forwarding the plan's branch. Agents can and do make mistakes. Use it on a dedicated branch, in a repository that is backed up or pushed elsewhere.
- Workers need write access to `.git`. If your agent's sandbox blocks that, widening it is your decision and your responsibility.
- Running several agents at once multiplies usage and cost with whichever providers you use.
- It creates a `.beads/` database (in stealth mode, if the repository has none) and a `.superpowers/pplan/` state directory in the repository. Both are kept out of git.

The authors accept no liability for lost work, damaged repositories, costs incurred, or any other damages arising from its use. See [NOTICE](NOTICE) for the full notice.

## License

[Apache License 2.0](LICENSE).
