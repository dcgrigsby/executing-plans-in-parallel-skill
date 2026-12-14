# Textkit Commands Implementation Plan

**Goal:** Add three text commands (`upper`, `count`, `reverse`), a `textkit` dispatcher that runs them by name, and usage documentation.

**Architecture:** Each command is a standalone bash script in `bin/` that reads stdin and writes stdout. Shared helpers live in `lib/common.sh`, which every command sources. `bin/textkit NAME` runs `bin/NAME`.

**Global constraints:**
- Bash only; no external dependencies beyond POSIX tools (`tr`, `wc`, `rev`, `awk`).
- Every command sources `lib/common.sh` relative to its own location.
- Tests are bash scripts named `tests/test_*.sh` that exit non-zero on failure. Run all of them with `bash tests/run.sh`.

---

### Task 1: upper command

**Depends on:** none

**Files:**
- Create: `bin/upper`
- Test: `tests/test_upper.sh`

**Interfaces:**
- Produces: `bin/upper` reads stdin, writes it upper-cased to stdout, exits 0.

- [ ] **Step 1: Write the failing test** in `tests/test_upper.sh`

```bash
#!/usr/bin/env bash
out=$(printf 'hello World\n' | bash bin/upper)
[ "$out" = "HELLO WORLD" ] || { echo "upper: got '$out'"; exit 1; }
```

- [ ] **Step 2: Run `bash tests/run.sh`**. Expected: `FAIL tests/test_upper.sh`
- [ ] **Step 3: Implement `bin/upper`** with `tr '[:lower:]' '[:upper:]'`, sourcing `lib/common.sh`.
- [ ] **Step 4: Run `bash tests/run.sh`**. Expected: `ok   tests/test_upper.sh`
- [ ] **Step 5: Commit** `bin/upper` and `tests/test_upper.sh`.

### Task 2: count command

**Depends on:** none

**Files:**
- Create: `bin/count`
- Modify: `lib/common.sh`
- Test: `tests/test_count.sh`

**Interfaces:**
- Produces: `trim` in `lib/common.sh`: reads stdin, strips leading and trailing whitespace from each line.
- Produces: `bin/count` reads stdin and prints the number of words as a bare integer (no padding), exits 0.

- [ ] **Step 1: Write the failing test** in `tests/test_count.sh`

```bash
#!/usr/bin/env bash
out=$(printf 'one two  three\nfour\n' | bash bin/count)
[ "$out" = "4" ] || { echo "count: got '$out'"; exit 1; }
```

- [ ] **Step 2: Run `bash tests/run.sh`**. Expected: `FAIL tests/test_count.sh`
- [ ] **Step 3: Add `trim` to `lib/common.sh`** and implement `bin/count` as `wc -w | trim`.
- [ ] **Step 4: Run `bash tests/run.sh`**. Expected: all `ok`.
- [ ] **Step 5: Commit** `bin/count`, `lib/common.sh` and `tests/test_count.sh`.

### Task 3: reverse command

**Depends on:** none

**Files:**
- Create: `bin/reverse`
- Modify: `lib/common.sh`
- Test: `tests/test_reverse.sh`

**Interfaces:**
- Produces: `require_cmd NAME` in `lib/common.sh`: calls `die "missing command: NAME"` when `NAME` is not on PATH.
- Produces: `bin/reverse` reads stdin and writes each line reversed character by character, exits 0.

- [ ] **Step 1: Write the failing test** in `tests/test_reverse.sh`

```bash
#!/usr/bin/env bash
out=$(printf 'abc\nxyz\n' | bash bin/reverse)
[ "$out" = "$(printf 'cba\nzyx')" ] || { echo "reverse: got '$out'"; exit 1; }
```

- [ ] **Step 2: Run `bash tests/run.sh`**. Expected: `FAIL tests/test_reverse.sh`
- [ ] **Step 3: Add `require_cmd` to `lib/common.sh`** and implement `bin/reverse` as `require_cmd rev` then `rev`.
- [ ] **Step 4: Run `bash tests/run.sh`**. Expected: all `ok`.
- [ ] **Step 5: Commit** `bin/reverse`, `lib/common.sh` and `tests/test_reverse.sh`.

### Task 4: textkit dispatcher

**Depends on:** Task 1, Task 2, Task 3

**Files:**
- Create: `bin/textkit`
- Test: `tests/test_textkit.sh`

**Interfaces:**
- Consumes: `bin/upper`, `bin/count`, `bin/reverse`, and `die` from `lib/common.sh`.
- Produces: `bin/textkit NAME` runs `bin/NAME` with stdin passed through. An unknown or missing NAME calls `die "unknown command: NAME"` (exit 1).

- [ ] **Step 1: Write the failing test** in `tests/test_textkit.sh`

```bash
#!/usr/bin/env bash
[ "$(printf 'ab\n' | bash bin/textkit upper)" = "AB" ] || { echo "textkit upper"; exit 1; }
[ "$(printf 'a b\n' | bash bin/textkit count)" = "2" ] || { echo "textkit count"; exit 1; }
[ "$(printf 'ab\n' | bash bin/textkit reverse)" = "ba" ] || { echo "textkit reverse"; exit 1; }
if printf 'x\n' | bash bin/textkit nope 2>/dev/null; then echo "textkit: unknown command must fail"; exit 1; fi
```

- [ ] **Step 2: Run `bash tests/run.sh`**. Expected: `FAIL tests/test_textkit.sh`
- [ ] **Step 3: Implement `bin/textkit`**. Accept only the names `upper`, `count`, `reverse`.
- [ ] **Step 4: Run `bash tests/run.sh`**. Expected: all `ok`.
- [ ] **Step 5: Commit** `bin/textkit` and `tests/test_textkit.sh`.

### Task 5: usage documentation

**Depends on:** Task 4

**Files:**
- Modify: `README.md`
- Test: `tests/test_readme.sh`

- [ ] **Step 1: Write the failing test** in `tests/test_readme.sh`

```bash
#!/usr/bin/env bash
for name in upper count reverse; do
  grep -q "textkit $name" README.md || { echo "README lacks textkit $name"; exit 1; }
done
```

- [ ] **Step 2: Add a `## Usage` section to `README.md`** with one example per command, in this form:

````markdown
## Usage

```bash
echo hello | bin/textkit upper
```
````

- [ ] **Step 3: Run `bash tests/run.sh`**. Expected: all `ok`.
- [ ] **Step 4: Commit** `README.md` and `tests/test_readme.sh`.
