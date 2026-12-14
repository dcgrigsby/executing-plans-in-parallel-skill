---
name: executing-plans-in-parallel
description: Use when an implementation plan has tasks that could be built at the same time by several agents, when one-task-at-a-time execution is the bottleneck, or when workers from different agent harnesses must share one plan without colliding
---

# Executing Plans in Parallel

## Overview

Run a written plan with several workers at once. The plan becomes a dependency graph in Beads (`bd`); workers claim ready tasks, build each in its own git worktree, share findings through one shared context, and land one at a time.

**Core principle:** the graph decides what runs next, not you. You keep workers supplied and review what lands.

**Requires:** `git`, `bd`, bash. Nothing harness-specific: any agent that can run a shell command can be a worker.

## When to Use

- A plan from superpowers:writing-plans exists, and two or more of its tasks do not need each other's code.

Use superpowers:subagent-driven-development instead when `bd` is not installed, or when `init` reports `Max parallelism: 1` (the plan is a chain, so there is nothing to run side by side).

## The Process

`pplan` below means `bash <this skill's directory>/scripts/pplan`. Run it from the plan's worktree.

1. **Isolate.** Be on the plan's own branch in its own worktree (superpowers:using-git-worktrees). Workers land onto this branch. Commit or stash everything first; do not edit in this checkout while workers run.
2. **Declare dependencies.** Give every task a line directly under its heading: `**Depends on:** none` or `**Depends on:** Task 1, Task 3`. Task B depends on Task A only when B uses, runs, tests or documents something A creates (check B's `Consumes` against A's `Produces`). Listing order is not a dependency. Commit the plan.
3. **Build the graph.** `pplan init PLAN_FILE --test "<the project's full test command>"`. Note the `EPIC=` it prints and the `Max parallelism`. Tasks naming the same file are serialized for you. If the repository has no Beads database, `init` creates one in stealth mode, which keeps it out of git.
4. **Start workers.** Your worker count is `min(Max parallelism, 3)`. Start one worker per task that `init` listed in Wave 1, up to that count. Each worker's instructions are the output of `pplan worker-prompt EPIC NAME one|loop`, passed whole. How you start one depends on your harness:

   | You have | Start a worker by | Mode |
   | --- | --- | --- |
   | A subagent tool | One fresh subagent per worker, all in one message so they run together | `one` |
   | Only a shell | A background headless agent process per worker (`claude -p`, `codex exec`, or your harness's equivalent) | `loop` |
   | Neither | Ask your human partner to open a terminal per worker and paste the prompt | `loop` |

   Workers may be different harnesses and models in the same run.

   A worker must be able to write to the repository's `.git` directory (worktrees, commits and landing all do). A sandboxed harness may deny that by default: Codex's `workspace-write` sandbox does, and needs `--add-dir <repository>/.git`. A worker that lacks the access exits `next` with code 23 and holds nothing; restart it with the access.
5. **Each time a worker returns:**
   - Run `pplan status EPIC`.
   - On `RESULT: CONFLICT` or exit 20, preserve the claim, branch and worktree. Stop dispatching new tasks and report the conflict to the user for a decision. Never resolve it by guesswork or automatically release or retry it.
   - For any other task still listed under "In progress", check why the worker stopped. Only after confirming the worker is gone and no conflict is pending, run `pplan release BEAD -m "worker returned without landing"`.
   - If it landed, dispatch a reviewer for the commit range in its report, using superpowers:subagent-driven-development's `task-reviewer-prompt.md`. File each finding that must be fixed as a new task: `pplan add EPIC "title" --body-file FILE --from BEAD`. Do not fix it yourself.
   - While "Ready to claim" lists a task and fewer than your worker count are running, start another worker.
6. **Finish.** When `status` shows nothing open or in progress: `pplan finish EPIC`, run the full tests yourself, dispatch the final whole-branch review (superpowers:requesting-code-review), then use superpowers:finishing-a-development-branch.

**Lost your place** (compaction, restart)? `pplan status EPIC` and `pplan context EPIC` are the record. `pplan init` on the same plan returns the same epic; it never duplicates tasks.

## Quick Reference

| Command | Use |
| --- | --- |
| `pplan init PLAN --test CMD` | Plan to graph; prints `EPIC=` |
| `pplan worker-prompt EPIC NAME one\|loop` | One worker's complete instructions |
| `pplan status EPIC` | Counts, who holds what, what is ready |
| `pplan context EPIC` | The shared FACT / FAIL / DONE log |
| `pplan add EPIC TITLE --body-file F` | File discovered work or a review finding |
| `pplan release BEAD -m WHY` | Requeue a dead or stuck worker's task |
| `pplan finish EPIC` | Close out; refuses while tasks are open |

Workers use `next`, `note` and `land`; `worker-prompt.md` covers those.

## Common Mistakes

| Mistake | Instead |
| --- | --- |
| Marking every task as depending on the one before it | Depend only on tasks whose output is used. A false edge silently removes the parallelism. |
| More than 3 workers | More workers means more of each result is assembled from others' parts; accuracy drops before speed rises. |
| Telling a worker which task to take | Workers claim with `next`. Assigning by hand reintroduces the races the queue prevents. |
| Implementing or fixing in the integration checkout while workers run | File it with `pplan add`; a dirty integration checkout blocks every landing. |
| Rewriting, summarizing or hand-filling the worker prompt | Send the output of `pplan worker-prompt` unchanged. |
| Waiting for a review before starting more workers | Review runs alongside; its findings join the queue. |
