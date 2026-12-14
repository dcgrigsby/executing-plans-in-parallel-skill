#!/usr/bin/env bash
# Deterministic tests for scripts/pplan. No models involved: this script plays
# the workers itself. Requires git and bd. Usage: bash tests/run-tests.sh
set -uo pipefail

here="$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)"
PPLAN="$here/../skills/executing-plans-in-parallel/scripts/pplan"
FIX="$here/fixtures"
ROOT=$(mktemp -d "${TMPDIR:-/tmp}/pplan-tests.XXXXXX")
ROOT=$(CDPATH='' cd -- "$ROOT" && pwd -P)
trap 'rm -rf "$ROOT"' EXIT

pass=0
fail=0
ok() { pass=$((pass + 1)); echo "ok   $1"; }
no() { fail=$((fail + 1)); echo "FAIL $1"; [ $# -lt 2 ] || printf '     %s\n' "$2"; }
check() { # check NAME COMMAND...
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then ok "$name"; else no "$name" "command failed: $*"; fi
}
is() { # is NAME ACTUAL EXPECTED
  if [ "$2" = "$3" ]; then ok "$1"; else no "$1" "expected '$3', got '$2'"; fi
}
has() { # has NAME HAYSTACK NEEDLE
  case "$2" in *"$3"*) ok "$1" ;; *) no "$1" "missing '$3' in: $(printf '%s' "$2" | head -5)" ;; esac
}
lacks() {
  case "$2" in *"$3"*) no "$1" "unexpected '$3'" ;; *) ok "$1" ;; esac
}
sw() { bash "$PPLAN" "$@"; }
epic_from() { sed -n 's/^EPIC=//p'; }
bead_from() { sed -n 's/^CLAIMED \([^ ]*\) .*/\1/p'; }
wt_from() { sed -n 's/^Worktree:  *//p'; }
commit_in() { # commit_in DIR MESSAGE
  git -C "$1" add -- README.md bin lib tests && git -C "$1" commit -q -m "$2"
}

echo "== plan parsing and validation"
R1="$ROOT/edge"
bash "$FIX/make-sample-repo.sh" "$R1"
cd "$R1"
cp "$FIX/edge-plan.md" "$FIX/no-deps-plan.md" docs/plans/

out=$(sw init docs/plans/no-deps-plan.md 2>&1); rc=$?
is "init rejects a task with no Depends on line" "$rc" 2
has "rejection names the task" "$out" "Depends on:**' line: 2"
[ ! -d .beads ] && ok "rejected plan creates nothing" || no "rejected plan creates nothing"

git checkout -q main
out=$(sw init docs/plans/edge-plan.md 2>&1); rc=$?
is "init refuses the default branch" "$rc" 2
has "refusal explains why" "$out" "refusing to integrate onto 'main'"
git checkout -q feature/textkit

out=$(sw init docs/plans/edge-plan.md 2>&1); rc=$?
is "init accepts the edge plan" "$rc" 0
EE=$(printf '%s\n' "$out" | epic_from)
[ -n "$EE" ] && ok "init prints an epic ID" || no "init prints an epic ID" "$out"
is "fenced heading is not a task (3 tasks)" "$(wc -l <".superpowers/pplan/$EE/tasks.tsv" | tr -d ' ')" 3
body1=$(bd show "$EE.1")
has "task body continues past a fence" "$body1" "Still task one after the fence"
has "fenced text stays in the task body" "$body1" "Task 99"
lacks "a level-2 heading ends the last task" "$(bd show "$EE.3")" "Not part of Task 3"
has "shared file adds an ordering edge" "$(cat ".superpowers/pplan/$EE/serialized")" "Task 2 waits for Task 1 (both touch shared.txt)"
ready=$(sw status "$EE" | sed -n '/Ready to claim/,$p')
has "independent task 1 is ready" "$ready" "$EE.1"
has "independent task 3 is ready" "$ready" "$EE.3"
lacks "task 2 waits on its dependencies" "$ready" "$EE.2"
is "state directory is ignored by git" "$(git status --porcelain | grep -c superpowers)" 0
is "stealth beads stay out of git status" "$(git status --porcelain | grep -c beads)" 0

echo "== sample plan: graph"
R2="$ROOT/sample"
bash "$FIX/make-sample-repo.sh" "$R2"
cd "$R2"
out=$(sw init docs/plans/textkit.md --test "bash tests/run.sh" 2>&1); rc=$?
is "init accepts the sample plan" "$rc" 0
E=$(printf '%s\n' "$out" | epic_from)
is "sample plan has 5 tasks" "$(wc -l <".superpowers/pplan/$E/tasks.tsv" | tr -d ' ')" 5
has "tasks 2 and 3 are serialized" "$(cat ".superpowers/pplan/$E/serialized")" "Task 3 waits for Task 2 (both touch lib/common.sh)"
out2=$(sw init docs/plans/textkit.md 2>/dev/null | epic_from)
is "init is idempotent" "$out2" "$E"
is "idempotent init adds no beads" "$(bd list --parent "$E" --all --limit 0 --json | grep -c '^    "id"')" 5

echo "== claiming"
for i in 1 2 3 4; do
  (sw next "$E" --as "w$i" >"$ROOT/next$i.out" 2>&1; echo $? >"$ROOT/next$i.rc") &
done
wait
won=0; waiting=0
for i in 1 2 3 4; do
  case "$(cat "$ROOT/next$i.rc")" in 0) won=$((won + 1)) ;; 10) waiting=$((waiting + 1)) ;; esac
done
is "four racing workers: two claims succeed" "$won" 2
is "four racing workers: two are told to wait" "$waiting" 2
claimed=$(cat "$ROOT"/next*.out | bead_from | sort | tr '\n' ' ')
is "the two claims are distinct ready tasks" "$claimed" "$E.1 $E.2 "
W1="$R2/.superpowers/pplan/$E/wt/$E.1"
W2="$R2/.superpowers/pplan/$E/wt/$E.2"
check "task 1 worktree exists" test -d "$W1"
is "worktree is on its own branch" "$(git -C "$W1" symbolic-ref --short HEAD)" "pplan/$E.1"
brief=$(cat "$ROOT"/next*.out)
has "brief includes the task text" "$brief" "Write the failing test"
has "brief shows peers" "$brief" "is working on"

echo "== worker prompt"
wp=$(sw worker-prompt "$E" codex-1 loop)
has "worker prompt names the worker" "$wp" "You are worker **codex-1**"
has "worker prompt carries the script path, repository and epic" "$wp" "scripts/pplan -C $R2 next $E --as codex-1 --wait 600"
out=$(cd "$ROOT" && bash "$PPLAN" -C "$R2" status "$E" 2>&1); rc=$?
is "-C works from outside the repository" "$rc" 0
out=$(cd "$ROOT" && bash "$PPLAN" status "$E" 2>&1); rc=$?
is "without -C, outside the repository fails clearly" "$rc" 2
has "worker prompt sets the mode" "$wp" "Mode: **UNTIL DONE**"
has "conflict overrides loop mode" "$wp" "Stop even in loop mode"
has "conflicted worker reports a held task" "$wp" "RESULT: CONFLICT"
lacks "worker never starts a manual rebase" "$wp" "git rebase "
lacks "worker prompt leaves no placeholder" "$wp" "[PPLAN]"
lacks "worker prompt omits the controller preamble" "$wp" "Do not fill it in by hand"
out=$(sw worker-prompt "$E" w1 sometimes 2>&1); is "worker prompt rejects an unknown mode" "$?" 2

echo "== shared context"
sw note "$E.1" fact "upper uses tr; no helper needed" >/dev/null
sw note "$E.2" fail "wc -w pads its output on macOS; trim it" >/dev/null
ctx=$(sw context "$E")
has "fact is published" "$ctx" "FACT [$E.1] upper uses tr"
has "fail is published" "$ctx" "FAIL [$E.2] wc -w pads"
out=$(sw note "$E.1" opinion "x" 2>&1); is "note rejects other kinds" "$?" 2

echo "== landing"
out=$(sw land "$E.1" -m "nothing yet" 2>&1); rc=$?
is "land refuses a branch with no commits" "$rc" 2
mkdir -p "$W1/bin"
printf '#!/usr/bin/env bash\n. "$(dirname "$0")/../lib/common.sh"\ntr "[:lower:]" "[:upper:]"\n' >"$W1/bin/upper"
printf '#!/usr/bin/env bash\nout=$(printf "hello\\n" | bash bin/upper)\n[ "$out" = "HELLO" ]\n' >"$W1/tests/test_upper.sh"
out=$(sw land "$E.1" -m "upper" 2>&1); rc=$?
is "land refuses uncommitted changes" "$rc" 2
echo "from task 1" >>"$W1/README.md"
commit_in "$W1" "feat: upper"
before=$(git rev-parse feature/textkit)
printf '%s\n' 'bash tests/run.sh && echo generated > test-output.txt' >".superpowers/pplan/$E/test-cmd"
out=$(sw land "$E.1" -m "upper with generated output" 2>&1); rc=$?
is "land stops if testing dirties the worker" "$rc" 2
check "test output survives" test -f "$W1/test-output.txt"
is "dirty tests leave integration untouched" "$(git rev-parse feature/textkit)" "$before"
if [ -f "$W1/test-output.txt" ] && [ "$(cat "$W1/test-output.txt")" = generated ]; then
  rm "$W1/test-output.txt"
fi
printf '%s\n' 'bash tests/run.sh' >".superpowers/pplan/$E/test-cmd"
out=$(sw land "$E.1" -m "upper command" 2>&1); rc=$?
is "land succeeds" "$rc" 0
has "land reports the range" "$out" "LANDED $E.1 ${before:0:10}.."
check "landed file is on the integration branch" test -f "$R2/bin/upper"
check "worktree is removed after landing" test ! -d "$W1"
is "task branch is deleted after landing" "$(git branch --list "pplan/$E.1" | wc -l | tr -d ' ')" 0
has "bead is closed" "$(bd show "$E.1")" "CLOSED"
has "landing is recorded in shared context" "$(sw context "$E")" "DONE [$E.1]"

echo "== landing: conflict"
mkdir -p "$W2/bin"
printf '#!/usr/bin/env bash\n. "$(dirname "$0")/../lib/common.sh"\nwc -w | trim\n' >"$W2/bin/count"
printf 'trim() { sed "s/^[[:space:]]*//;s/[[:space:]]*$//"; }\n' >>"$W2/lib/common.sh"
printf '#!/usr/bin/env bash\n[ "$(printf "a b\\n" | bash bin/count)" = "2" ]\n' >"$W2/tests/test_count.sh"
echo "from task 2" >>"$W2/README.md" # collides with task 1's README line
commit_in "$W2" "feat: count"
tip=$(git rev-parse feature/textkit)
worker_tip=$(git -C "$W2" rev-parse HEAD)
out=$(sw land "$E.2" -m "count command" 2>&1); rc=$?
is "land reports a rebase conflict" "$rc" 20
has "conflict message says what to do" "$out" "Stop and report"
has "conflict identifies the worker" "$out" "$W2"
lacks "conflict does not recommend rebasing" "$out" "git rebase "
is "worker commit survives" "$(git -C "$W2" rev-parse HEAD)" "$worker_tip"
has "claim survives until review" "$(sw status "$E")" "$E.2  held by"
is "conflict lands nothing" "$(git rev-parse feature/textkit)" "$tip"
check "conflict releases the lock" test ! -d "$R2/.superpowers/pplan/$E/land.lock"
is "conflict leaves the worktree clean" "$(git -C "$W2" status --porcelain | wc -l | tr -d ' ')" 0
# Simulate a maintainer's explicit resolution in the disposable fixture.
git -C "$W2" rebase -q feature/textkit >/dev/null 2>&1
printf '# textkit\n\nSmall text utilities.\nfrom task 1\nfrom task 2\n' >"$W2/README.md"
git -C "$W2" add README.md && GIT_EDITOR=true git -C "$W2" rebase --continue >/dev/null 2>&1
out=$(sw land "$E.2" -m "count command" 2>&1); rc=$?
is "land succeeds after resolving" "$rc" 0

echo "== landing: failing tests, stale lock"
out=$(sw next "$E" --as w3 2>&1); rc=$?
is "task 3 becomes ready once task 2 lands" "$(printf '%s\n' "$out" | bead_from)" "$E.3"
W3=$(printf '%s\n' "$out" | wt_from)
printf '#!/usr/bin/env bash\nexit 1\n' >"$W3/tests/test_reverse.sh"
commit_in "$W3" "test: reverse (failing)"
tip=$(git rev-parse feature/textkit)
out=$(sw land "$E.3" -m "reverse" 2>&1); rc=$?
is "land reports failing tests" "$rc" 21
has "failure shows test output" "$out" "FAIL tests/test_reverse.sh"
is "failing tests land nothing" "$(git rev-parse feature/textkit)" "$tip"
mkdir "$R2/.superpowers/pplan/$E/land.lock"
echo 999999 >"$R2/.superpowers/pplan/$E/land.lock/pid"
out=$(sw land "$E.3" -m "reverse" 2>&1); rc=$?
is "a dead worker's lock is taken over (tests then fail as before)" "$rc" 21

echo "== waiting for work"
(sleep 4; printf '#!/usr/bin/env bash\n. "$(dirname "$0")/../lib/common.sh"\nrev\n' >"$W3/bin/reverse"
  printf '#!/usr/bin/env bash\n[ "$(printf "ab\\n" | bash bin/reverse)" = "ba" ]\n' >"$W3/tests/test_reverse.sh"
  commit_in "$W3" "feat: reverse"; sw land "$E.3" -m "reverse command" >/dev/null 2>&1) &
out=$(sw next "$E" --as w4 2>&1); rc=$?
is "next without --wait reports nothing ready" "$rc" 10
out=$(sw next "$E" --as w4 --wait 120 2>&1); rc=$?
wait
is "next --wait blocks until a task is ready" "$(printf '%s\n' "$out" | bead_from)" "$E.4"
W4=$(printf '%s\n' "$out" | wt_from)

echo "== worktree failure undoes the claim"
R3="$ROOT/nowt"
bash "$FIX/make-sample-repo.sh" "$R3"
E3=$(cd "$R3" && sw init docs/plans/textkit.md 2>/dev/null | epic_from)
: >"$R3/.git/refs/heads/pplan" # a file where the branch directory must go
out=$(cd "$R3" && sw next "$E3" --as blocked 2>&1); rc=$?
is "next reports that no worktree could be created" "$rc" 23
has "the message says the claim was undone" "$out" "The claim was undone"
is "the failed claim leaves nothing in progress" "$(cd "$R3" && bd list --parent "$E3" --type task --status in_progress --limit 0 --json | grep -c '^    "id"')" 0
rm "$R3/.git/refs/heads/pplan"
out=$(cd "$R3" && sw next "$E3" --as unblocked 2>&1); rc=$?
is "the task is claimable again afterwards" "$rc" 0
cd "$R2"

echo "== missing bd"
NOBD="$ROOT/nobd-bin"
mkdir -p "$NOBD"
ln -s "$(command -v git)" "$NOBD/git"
out=$(cd "$R2" && PATH="$NOBD:/usr/bin:/bin" bash "$PPLAN" status "$E" 2>&1); rc=$?
is "a missing bd exits 24" "$rc" 24
has "the message names the missing command" "$out" "required command not found: bd"
has "the message says where to get Beads" "$out" "https://github.com/steveyegge/beads"
has "the message offers the fallback" "$out" "subagent-driven-development"

echo "== release and resume"
echo "half done" >"$W4/bin/textkit"
out=$(sw release "$E.4" -m "out of time" 2>&1); rc=$?
is "release refuses uncommitted work" "$rc" 2
commit_in "$W4" "wip: textkit checkpoint"
out=$(sw release "$E.4" -m "out of time" 2>&1); rc=$?
is "release succeeds with a checkpoint" "$rc" 0
has "release keeps the checkpoint branch" "$out" "Checkpoint commits kept"
has "release is visible in shared context" "$(sw context "$E")" "released by w4: out of time"
out=$(sw next "$E" --as w5 2>&1)
is "released task can be claimed again" "$(printf '%s\n' "$out" | bead_from)" "$E.4"
W4=$(printf '%s\n' "$out" | wt_from)
is "new worker resumes from the checkpoint" "$(cat "$W4/bin/textkit")" "half done"
printf '#!/usr/bin/env bash\n. "$(dirname "$0")/../lib/common.sh"\ncase "${1:-}" in upper|count|reverse) exec bash "$(dirname "$0")/$1" ;; *) die "unknown command: ${1:-}" ;; esac\n' >"$W4/bin/textkit"
commit_in "$W4" "feat: textkit"
check "task 4 lands" sw land "$E.4" -m "dispatcher"

echo "== added work and finish"
echo "Fix the README typo found in review." >"$ROOT/extra.md"
out=$(sw add "$E" "Fix README typo" --body-file "$ROOT/extra.md" --from "$E.4" 2>&1); rc=$?
is "add files a new task" "$rc" 0
X=$(printf '%s\n' "$out" | sed -n 's/^ADDED //p')
out=$(sw finish "$E" 2>&1); rc=$?
is "finish refuses while tasks are open" "$rc" 2
for want in "$E.5" "$X"; do
  # Two tasks are ready (5 and the added one); claim both, in either order.
  out=$(sw next "$E" --as "w-$want" 2>&1)
  b=$(printf '%s\n' "$out" | bead_from); w=$(printf '%s\n' "$out" | wt_from)
  echo "note for $b" >>"$w/README.md"
  commit_in "$w" "docs: $b"
  check "task $b lands" sw land "$b" -m "docs"
done
out=$(sw next "$E" --as w9 2>&1); rc=$?
is "next reports all done" "$rc" 11
out=$(sw finish "$E" 2>&1); rc=$?
is "finish succeeds when everything is closed" "$rc" 0
check "integration branch passes its tests" bash "$R2/tests/run.sh"
is "no task worktrees remain" "$(git worktree list | wc -l | tr -d ' ')" 1
is "integration checkout is clean" "$(git status --porcelain | wc -l | tr -d ' ')" 0

echo
echo "passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
