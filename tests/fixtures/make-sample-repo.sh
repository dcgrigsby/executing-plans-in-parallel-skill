#!/usr/bin/env bash
# Create the sample "textkit" repository the tests and live runs execute a
# plan against. Usage: make-sample-repo.sh TARGET_DIR
# Leaves the repo on branch feature/textkit with the plan committed.
set -euo pipefail
[ $# -eq 1 ] || { echo "usage: make-sample-repo.sh TARGET_DIR" >&2; exit 2; }
here="$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)"
target=$1
mkdir -p "$target"
cd "$target"
git init -q -b main
git config user.name "Sample Test"
git config user.email "pplan-test@example.invalid"

mkdir -p bin lib tests docs/plans
cat >lib/common.sh <<'EOF'
# Shared helpers for textkit commands. Source this file.

# die MESSAGE: print to stderr and exit 1.
die() {
  echo "textkit: $1" >&2
  exit 1
}
EOF
cat >tests/run.sh <<'EOF'
#!/usr/bin/env bash
# Run every tests/test_*.sh; exit non-zero if any fails.
cd "$(dirname "$0")/.."
status=0
for t in tests/test_*.sh; do
  [ -e "$t" ] || continue
  if bash "$t"; then echo "ok   $t"; else echo "FAIL $t"; status=1; fi
done
exit $status
EOF
cat >README.md <<'EOF'
# textkit

Small text utilities.
EOF
cp "$here/sample-plan.md" docs/plans/textkit.md
git add bin lib tests docs README.md 2>/dev/null || git add lib tests docs README.md
git commit -q -m "Initial textkit skeleton and plan"
git checkout -q -b feature/textkit
