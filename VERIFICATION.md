# Verifying kotlinx.collections.immutable

The [proof table](README.md#kotlinxcollectionsimmutable-with-kotlin-proofs) links to the contracts. The runner takes the Kotlin sources from Git, checks that `core/` matches upstream and applies the specifications to copies. It checks executable integer arithmetic for overflow in the proofs and controls.

## Running the verification

Use a full Git clone with `core/` clean and unchanged from the [imported commit](verification/core/gradle.properties). A source archive lacks the history the runner needs. Use Bash, GNU command-line tools, JDK 21 and network access for the first build. Run `z3 --version` to check for 4.16.0. If that version is not on `PATH`, set `export Z3_EXE=/absolute/path/to/z3` instead.

Run either [command from the repository root](README.md#run-the-proofs). The [runner](scripts/reproduce.sh) calls [snakt-pin.sh](scripts/snakt-pin.sh) to build the pinned Jormungandr (SnaKt) plugin on a cache miss. The default cache is under `~/.cache/snakt-m2`. If the pin uses a Silicon fork, install that version in `~/.m2` as described in Jormungandr's `docs/publish-silicon.md`. The runner uses the separate `verification/core/gradlew` wrapper, not the upstream build.

### What a passing proof run looks like

`scripts/reproduce.sh --helpers` exits successfully after printing these results:

```text
SmallPersistentVector.get and list bounds passed. The wrong read and 4 spurious throws were rejected.
JVM list bounds checks passed for sizes 0..32.
All helper proofs passed. The 12 wrong results and 7 spurious throws were rejected.
```

For a first example, run `scripts/reproduce.sh --reads` to stop after the JVM bounds checks. Follow the [contract](verification/patches/reads.patch#L100): `checkElementIndex` establishes the bounds, the size getter reads the buffer length, and `it === buffer[index]` requires the very same object, not just an equal value. The [negative control](verification/controls/reads.patch) keeps the bounds check but returns slot zero. That slot is in bounds on normal return, yet the verifier must reject the [return statement](verification/controls/reads.expected.txt) because the requested slot may hold a different object.

The runner checks 8 verified declarations for `reads` and 14 for `helpers`. These counts include supporting declarations, not just the operations in the table. The two positive builds must match the [read](verification/expected/reads.trust.txt) and [helper](verification/expected/helpers.trust.txt) trust manifests. Each negative build must fail compilation with the exact expected errors. For example, simply breaking the syntax of a [helper](verification/controls/helpers.patch) would not produce the [12 required postcondition failures](verification/controls/helpers.expected.txt).

## What the exception contracts cover

A postcondition alone lets `get` throw on slot zero even in a nonempty list: it checks only what happens on normal return. The [read contract](verification/patches/reads.patch#L100) also checks `throwsOnlyIf` on every modeled exceptional exit, including the call to `checkElementIndex`. The [three bounds checks](verification/patches/helpers.patch#L286) have no input restrictions. Each pairs the condition for a normal return with its complement for an exception:

| Check | Normal return requires | Why the boundary matters |
|:--|:--|:--|
| `checkElementIndex` | `0 <= index < size` | A read at `size` has no slot. |
| `checkPositionIndex` | `0 <= index <= size` | An insertion or iterator can start at the end. |
| `checkRangeIndexes` | `0 <= fromIndex <= toIndex <= size` | A sublist can be empty, even at the end. |

The [negative tests](verification/controls/throws.patch) keep all original returns but make `get` reject slot zero, `checkElementIndex` reject slot one, `checkPositionIndex` reject the end and `checkRangeIndexes` reject empty ranges. SnaKt reports [two failures per added throw](verification/controls/throws.expected.txt): constructing the exception and throwing it are separate possible exits. The seven buffer producers use `throwsOnlyIf { false }` under their existing offset and size preconditions. For example, [rejecting a null element](verification/controls/buffer-throws.patch#L9) in `presizedBufferWith` violates that contract even though it preserves every normal result.

These are checks on exits, not termination proofs. They exclude JVM resource, linkage and asynchronous failures and do not distinguish exception classes. Throwing the wrong exception on an invalid index could still pass. The separate [JVM test](verification/checks/Bounds.kt) runs the **unpatched** import without SnaKt. For sizes 0 through 32 it checks indices from −1 through `size + 1` and both `Int` extremes, including every pair of those endpoints. It expects `IndexOutOfBoundsException` for invalid elements and positions, and for `fromIndex < 0` or `toIndex > size` before testing for a reversed range (`IllegalArgumentException`). This is finite evidence for those classes, not a proof.

## Diagnostics and demo

With no flag, the runner continues through [six diagnostic variants](verification/README.md#diagnostic-patches). `master` means the pinned import, not a moving branch. All six compilations **must fail** with verification errors. The runner compares error and warning locations, including duplicates, against the [recorded files](verification/expected/). It prints unproved node capacity assertions separately and excludes them from that comparison.

- **Set trie shifts:** the runner expects seven unproved call preconditions in `v0.5.1`, none in `master` and seven in `control-294`, which removes the guards. These counts concern calls to `mutableAdd`, `mutableRemove` and `contains`, not all errors in the file.
- **List builder:** in `removeAll`, the assertion `newRootSize == 0 || newTailSize > 0` has one unproved assertion diagnostic in `master` and none in `master-repaired`. This checks one relationship between root and tail, not the resulting list contents.
- **Set buffer bounds:** `set-bounds` and `set-bounds-lawful` check the set trie alone, first without and then with extra assumptions about equality and hashing. Both have open obligations.

The [demo](verification/demo/Demo.kt) runs **without SnaKt**. It removes suffixes from lists of sizes 0 through 1100, checks the remaining prefix and checks it again after appending `7`. It samples cut points every 32 positions for sizes 140 and above. The runner expects 17,292 cases counted as wrong on the import and zero with the [diagnostic change](verification/patches/issue-356-repair.patch). This finite comparison is not a proof.

### Inspect a mismatch

Use `verification/core/build/results/<variant>.log` for the compiler output and `verification/core/build/sources/<variant>/` for the matching patched sources. For example, the line in `wrong-reads.errors.txt` refers to `sources/wrong-reads/`, not the original `core/` tree. A skipped verification, timeout or internal verifier error fails the run even if the remaining locations match.

## Trusted facts

- The proofs rely on the Kotlin compiler, Jormungandr, Viper, Silicon and Z3. The verifier models standard operations including integer shifts, ranges, array allocation, indexing and `copyInto`. The standard library implementations are not proved here.
- The small-list proof checks `get`, its `@Pure` size getter and `checkElementIndex` together. The [read manifest](verification/expected/reads.trust.txt) lists the same seven unchecked initializers as the helpers, race-free array access and bundled `List` and `Collection` specifications. It also lists unchecked `indexOf` and `contains` and pure element equality for those operations, plus the unchecked `SmallPersistentVector` constructor. The read path calls none of these. The runner checks one warning about the `Collection.size` override in each read compilation. The proof concerns the concrete implementation, not the general collection size invariant. `as E` is erased here: slot identity does not show that the producer stored a value of the caller's expected type.
- All helpers rely on the seven unchecked companion initializers named in the [manifest](verification/expected/helpers.trust.txt). The seven array-producing helpers require race-free array access. For `replaceEntryWithNode` the trust report also lists the map node's [unchecked `hasSingleEntry` getter](core/commonMain/src/implementations/immutableMap/TrieNode.kt), which tests for a single entry with no child nodes.
- The list's `indexSegment` and `rootSize` use block bodies with explicit returns to hold the contracts. The returned expressions are upstream's. The checks cover shifts from 0 to 30 and positive vector sizes. Buffer edits require valid offsets and representable result lengths. The contracts specify slot identity, not freshness relative to every object in the heap.
- [Small-list construction and updates](core/commonMain/src/implementations/immutableList/SmallPersistentVector.kt) still need to establish the buffer length limit and element types, and show that constructing a result preserves existing objects. A read of the current buffer says nothing about whether earlier edits populated it correctly or retained a writable alias. For [large lists](core/commonMain/src/implementations/immutableList/PersistentVector.kt#L287), `bufferFor` needs a tail with enough slots and a trie whose shifts select actual child arrays down to a full leaf. The `rootSize` and `indexSegment` arithmetic alone neither establishes those facts nor connects the final slot in `PersistentVector.get` to a logical list element.
- The diagnostic cases are not whole-function proofs. In `master-specs`, calls to the internal `assert` in the list builder and set trie rely on `@OnlyRunsArgument`: the assertion can run the supplied condition but makes no other shared writes. In `set-bounds-lawful` only, `TrieNode` operations that compare or hash elements rely on stable equivalence, compatible hashes and side-effect-free, nonthrowing equality and hashing. The set's callers do not establish those laws.
- In the builder, `hasNodeLength` checks the capacity of an array read from the trie. Its callers still need to establish that property, along with the builder's entry invariant, capacity on growth, iterator bounds and preservation across callbacks. The builder contracts do not specify the full sequence after edits. The set's recursive updates, bulk loops and collision buffers still have open bounds and ownership obligations. Other public collection operations remain outside the proof table.
