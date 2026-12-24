# Verification files

What is checked, the results and how to run them are in [`VERIFICATION.md`](../VERIFICATION.md) at the repository root.

- `core/`: the standalone Gradle build that compiles upstream's `core` sources for the JVM, with SnaKt
  (`-Psnakt`) or without. `gradle.properties` sets the SnaKt pin, its Kotlin version and the upstream commits checked.
  It has its own Gradle wrapper because Kotlin 2.5.0 needs Gradle 8.14 and upstream uses 8.10.
- `patches/`: changes to the upstream sources, applied to copies under `core/build/sources/`.
  - `v0.5.1-specs.patch`, `master-specs.patch`: SnaKt specifications only; no executable upstream code changes, except
    that `indexSegment` in v0.5.1 gets a block body to hold its precondition.
  - `issue-356-repair.patch`: the repair of `removeAll`.
  - `control-294.patch`: the negative control. It disables the seven guards upstream added for issue 294.
- `demo/Demo.kt`: runs `removingAll` on many lists and counts wrong results. It does not use SnaKt.
- `expected/`: the recorded errors and warnings of each SnaKt run. Line numbers refer to the patched copies.

Outside this directory, `scripts/reproduce.sh` runs everything and `scripts/snakt-pin.sh` builds the pinned SnaKt.
