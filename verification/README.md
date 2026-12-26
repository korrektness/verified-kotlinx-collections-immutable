# Verification files

Start with the [proof table](../README.md) or [run instructions](../VERIFICATION.md#running-the-verification).

- [`core/`](core/) is the standalone Kotlin/JVM verification build. `gradle.properties` pins the compiler plugin and upstream commits. `snakt.gradle` selects the files and arithmetic checks.
- [`patches/helpers.patch`](patches/helpers.patch) contains the helper contracts. [`patches/reads.patch`](patches/reads.patch) adds the small-list proof. `@NeverVerify` excludes unrelated declarations in the same files. See [Trusted facts](../VERIFICATION.md#trusted-facts) for dependencies.
- [`controls/`](controls/) contains the wrong implementations and expected postcondition failures.
- [`patches/`](patches/) also holds the diagnostic cases. Apply `v0.5.1-specs` to the release or `master-specs` to the imported revision. The latter is the base for `control-294`, `issue-356-repair` and `set-bounds`. Apply `set-bounds-lawful` after `set-bounds`.
- [`demo/Demo.kt`](demo/Demo.kt) checks suffix removal on lists before and after the diagnostic change, without the verifier.
- [`expected/`](expected/) contains the helper trust manifest and the diagnostic locations in the patched sources. After reviewing a change, `scripts/reproduce.sh --record` updates the diagnostic locations only.
