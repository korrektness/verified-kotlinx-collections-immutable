# Verifying kotlinx.collections.immutable

The [proof table](README.md#kotlinxcollectionsimmutable-with-kotlin-proofs) links to the contracts. The runner takes the Kotlin sources from Git, checks that `core/` matches upstream and applies the specifications to copies. It checks executable integer arithmetic for overflow in the proofs and controls.

## Running the verification

Use a full Git clone with `core/` clean and unchanged from the [imported commit](verification/core/gradle.properties). A source archive lacks the history the runner needs. Use Bash, GNU command-line tools, JDK 21 and network access for the first build. Run `z3 --version` to check for 4.16.0. If that version is not on `PATH`, set `export Z3_EXE=/absolute/path/to/z3` instead.

Run either [command from the repository root](README.md#run-the-proofs). The [runner](scripts/reproduce.sh) calls [snakt-pin.sh](scripts/snakt-pin.sh) to build the pinned Jormungandr (SnaKt) plugin on a cache miss. The default cache is under `~/.cache/snakt-m2`. If the pin uses a Silicon fork, install that version in `~/.m2` as described in Jormungandr's `docs/publish-silicon.md`. The runner uses the separate `verification/core/gradlew` wrapper, not the upstream build.

### What a passing proof run looks like

`scripts/reproduce.sh --helpers` exits successfully after printing these two results:

```text
SmallPersistentVector.get passed and its control was rejected.
All helper proofs passed and all 12 controls were rejected.
```

For a first example, run `scripts/reproduce.sh --reads` to stop after the first result. Follow the [contract](verification/patches/reads.patch#L100): `checkElementIndex` establishes the bounds, the size getter reads the buffer length, and `it === buffer[index]` requires the very same object, not just an equal value. The [negative control](verification/controls/reads.patch) keeps the bounds check but returns slot zero. That slot is in bounds on normal return, yet the verifier must reject the [return statement](verification/controls/reads.expected.txt) because the requested slot may hold a different object.

The runner checks 8 verified declarations for `reads` and 14 for `helpers`. These counts include supporting declarations, not just the operations in the table. The two positive builds must match the [read](verification/expected/reads.trust.txt) and [helper](verification/expected/helpers.trust.txt) trust manifests. Each negative build must fail compilation with the exact expected errors. For example, simply breaking the syntax of a [helper](verification/controls/helpers.patch) would not produce the [12 required postcondition failures](verification/controls/helpers.expected.txt).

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
- The small-list proof checks `get`, its `@Pure` size getter and `checkElementIndex` together. The [read manifest](verification/expected/reads.trust.txt) lists the same seven unchecked initializers as the helpers, race-free array access and bundled `List` and `Collection` specifications. It also lists unchecked `indexOf` and `contains` and pure element equality for those operations, plus the unchecked `SmallPersistentVector` constructor. The read path calls none of these. The runner checks one warning about the `Collection.size` override in both compilations. The proof does not cover construction, the general collection size invariant, or `PersistentVector.get` on the tail or trie.
- All helpers rely on the seven unchecked companion initializers named in the [manifest](verification/expected/helpers.trust.txt). The seven array-producing helpers require race-free array access. For `replaceEntryWithNode` the trust report also lists the map node's [unchecked `hasSingleEntry` getter](core/commonMain/src/implementations/immutableMap/TrieNode.kt), which tests for a single entry with no child nodes.
- The list's `indexSegment` and `rootSize` use block bodies with explicit returns to hold the contracts. The returned expressions are upstream's. The checks cover shifts from 0 to 30 and positive vector sizes. Buffer edits require valid offsets and representable result lengths. The contracts specify slot identity, not freshness relative to every object in the heap. The bounds checks specify normal returns, not termination or exception types.
- The diagnostic cases are not whole-function proofs. In `master-specs`, calls to the internal `assert` in the list builder and set trie rely on `@OnlyRunsArgument`: the assertion can run the supplied condition but makes no other shared writes. In `set-bounds-lawful` only, `TrieNode` operations that compare or hash elements rely on stable equivalence, compatible hashes and side-effect-free, nonthrowing equality and hashing. The set's callers do not establish those laws.
- In the builder, `hasNodeLength` checks the capacity of an array read from the trie. Its callers still need to establish that property, along with the builder's entry invariant, capacity on growth, iterator bounds and preservation across callbacks. The builder contracts do not specify the full sequence after edits. The set's recursive updates, bulk loops and collision buffers still have open bounds and ownership obligations. Other public collection operations remain outside the proof table.
