# SnaKt on kotlinx.collections.immutable

[SnaKt](https://github.com/korrektness/jormungandr) is a Kotlin compiler plugin that tries to prove specifications
written in the code, and reports each one it cannot prove as a compile error. We added specifications to two files of
kotlinx.collections.immutable: the hash set's `TrieNode.kt` and the list builder's `PersistentVectorBuilder.kt`.
SnaKt's errors include two real bugs:

- **[Issue 294](https://github.com/Kotlin/kotlinx.collections.immutable/issues/294)**, fixed upstream after v0.5.1:
  bulk set operations lose or duplicate elements on hash collisions. In v0.5.1 SnaKt reports seven calls, which are the
  seven that upstream's fix changed in this file. On master it reports none of them.
- **[Issue 356](https://github.com/Kotlin/kotlinx.collections.immutable/issues/356)**, open: `removingAll` on a list
  returns nulls or throws when it removes a suffix that starts at a multiple of 32. On master SnaKt cannot prove that
  the builder's tail is non-empty when its root is non-empty. With a five-line repair it can.

Both bugs were already known when we wrote these specifications, which were chosen to expose them.

**The files as a whole are not verified.** On master 144 other errors remain, and we have not examined whether any of
them is a bug. See [What remains unproved](#what-remains-unproved).

## Results

| Sources | Shift-bound errors (294) | `removeAll` assertion (356) | All errors | Demo: wrong results |
|:--|--:|:--|--:|--:|
| v0.5.1 (`ad741d1c`) | 7 | not stated | 148 | not run |
| master (`9d76f731`) | 0 | unproved | 145 | 17292 |
| master with the repair | 0 | proved | 144 | 0 |
| master with the 294 guards disabled (control) | 7 | unproved | 152 | not run |

## Running the verification

```sh
scripts/reproduce.sh
```

It exits with 0 only if every number above and the full list of errors and warnings match the recorded ones. It needs:

- a full clone (v0.5.1 is read from the history), with network access;
- JDK 21, and Z3 4.8.7 on `PATH` or in `Z3_EXE`;
- up to 4 cores and 16 GB of memory. Builds run one at a time.

The first run builds SnaKt at the commit pinned in `verification/core/gradle.properties` (`scripts/snakt-pin.sh`) into
`~/.cache/snakt-m2`. Logs and sources go to `verification/core/build/`. The compilations with SnaKt are expected to
fail, because each unproved obligation is a compile error.

Everything in this repository except this file, `scripts/` and `verification/` is upstream's master, unmodified. The
script checks that for `core/` and applies the patches in `verification/patches/` to copies.
[`verification/README.md`](verification/README.md) describes the files.

## Issue 294: trie depth in bulk set operations

A hash set is a trie that consumes five bits of the hash per level, given by `shift`. Level 30 (`MAX_SHIFT`) is the
last; nodes below it hold colliding elements as a plain list and must be handled by the `collision*` functions.

**Specified.** `indexSegment` requires `0 <= shift <= MAX_SHIFT`, and so do the single-element operations
(`contains`, `add`, `mutableAdd`, `remove`, `mutableRemove`). The bulk operations, which check for the collision level themselves,
accept one level more. All of them require `shift` to be a multiple of 5.

**Found in v0.5.1.** In four bulk operations, a node that meets a single element calls a single-element operation with
`shift + 5`, without checking that `shift` is below 30. SnaKt reports each of these calls and no other:

| Function | Call | Line in v0.5.1 | Line in the patched copy |
|:--|:--|--:|--:|
| `mutableAddAll` | `thisCell.mutableAdd` | 392 | 400 |
| `mutableAddAll` | `otherNodeCell.mutableAdd` | 406 | 414 |
| `mutableRetainAll` | `thisCell.contains` | 487 | 496 |
| `mutableRetainAll` | `otherNodeCell.contains` | 496 | 505 |
| `mutableRemoveAll` | `thisCell.mutableRemove` | 584 | 594 |
| `mutableRemoveAll` | `otherNodeCell.contains` | 601 | 611 |
| `containsAll` | `thisCell.contains` | 673 | 684 |

Upstream's fix (`024f04c8`) guards exactly these seven calls in this file with `if (shift == MAX_SHIFT)`.

**On master** SnaKt reports none. The control shows that this is not because SnaKt misses the calls: with the seven
guards disabled, it reports all seven again.

**Not covered.** The same upstream commit fixes the hash map's `TrieNode.kt`, which we did not specify. The callers in
other files are not checked; they all pass `shift` 0.

## Issue 356: an empty tail after `removeAll`

A list builder keeps its last elements in `tail` and the others in a trie, `root`. When the tail becomes empty while the
root is not, the last leaf of the root has to become the tail.

**Specified.** `verify(newRootSize == 0 || newTailSize > 0)` before the last `return` of the private `removeAll`, and
bounds on the buffer sizes in the functions it calls.

**On master** SnaKt cannot prove the assertion. An unproved assertion need not be a bug; the demo shows that this one is.
It builds lists of 0 to 1100 elements, removes a suffix, and compares the result, and the result after adding one
element, with the expected list. 17292 results are wrong, by content or by an exception.

**The repair** (`verification/patches/issue-356-repair.patch`) pulls the last leaf into the tail, as another branch of
the same function already does. SnaKt then proves the assertion and the demo finds no wrong result. The assertion
directly follows the repair's own check for an empty tail, so its proof is immediate: it shows that this `return` is no longer
reached with an empty tail, not that `removeAll` or the repair is correct. For that the evidence is the demo.

## What remains unproved

On master, after the assertion of issue 356, 144 errors remain:

| Obligation | `PersistentVectorBuilder.kt` | `TrieNode.kt` |
|:--|--:|--:|
| An array index is in range | 61 | 58 |
| An assertion SnaKt reports on an array allocation, without naming it | 2 | 6 |
| An assertion SnaKt reports on a whole function, without naming it | 12 | 2 |
| A size passed to a function is not negative | 2 | 0 |
| The generated contract of the class is well formed | 1 | 0 |

Proving them needs specifications of the data structures' invariants, such as the length of each buffer, which we did not
write. We have not determined what the unnamed assertions are.

Two of these errors are in the private `removeAll` itself: one unnamed assertion and `tailSize >= 0` at a call. The bulk
set operations also have unproved array indices. So "proved" and "reports none" above hold for executions in which the
obligations before that point are met, not unconditionally.

SnaKt also gives 90 warnings on master. 89 are for library calls and reads that it does not model or cannot check, so it
assumes nothing about their results. The other is for `===` in `elementsIdentityEquals`, which it does not support.

SnaKt at the pinned commit, Viper and Z3 are trusted. SnaKt reports none of the errors in a declaration that exceeds its
300-second time limit, so the script fails if any does. With SnaKt's default of two workers, 2 of 6 compilations had
such a timeout, on functions that otherwise take 10 to 20 seconds. The build uses one worker, with which we have not
seen it.
