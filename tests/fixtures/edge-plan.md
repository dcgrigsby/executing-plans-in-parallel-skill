# Edge Case Plan

**Goal:** Exercise the plan parser.

---

### Task 1: first

**Depends on:** none

**Files:**
- Create: `a.txt`
- Modify: `shared.txt:10-20`

Body of task one.

````markdown
### Task 99: inside a fence, not a task

## Also not a section break

```bash
echo nested
```
````

Still task one after the fence.

### Task 2: second

**Depends on:** Task 3

**Files:**
- Modify: `shared.txt`

Shares `shared.txt` with Task 1 and explicitly depends on Task 3.

### Task 3: third

**Depends on:** none

**Files:**
- Create: `c.txt`

## Appendix

Not part of Task 3.
