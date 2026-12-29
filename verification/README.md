# Verification files

Start with the [proof table](../README.md#kotlinxcollectionsimmutable-with-kotlin-proofs) or [run instructions](../VERIFICATION.md#running-the-verification). The [runner](../scripts/reproduce.sh) applies the patches below from left to right to fresh copies of the [pinned sources](core/gradle.properties). There is no need to patch `core/` yourself.

## Proofs and negative tests

| Variant | Patches on the imported revision | Expected evidence |
|:--|:--|:--|
| `reads` | [Helpers](patches/helpers.patch#L286) then [small-list read](patches/reads.patch) | [Read trust manifest](expected/reads.trust.txt) |
| `wrong-reads` | Same as `reads`, then [wrong slot](controls/reads.patch) | [One postcondition failure](controls/reads.expected.txt) |
| `wrong-throws` | Same as `reads`, then [four throws on valid inputs](controls/throws.patch) | [Eight failures of `throwsOnlyIf`](controls/throws.expected.txt) |
| `bounds` | No patch; run [JVM bounds checks](checks/Bounds.kt) without SnaKt | [Expected exception classes](../VERIFICATION.md#what-the-exception-contracts-cover) |
| `helpers` | [Helpers](patches/helpers.patch) | [Helper trust manifest](expected/helpers.trust.txt) |
| `wrong-helpers` | Same as `helpers`, then [12 wrong implementations](controls/helpers.patch) | [12 postcondition failures](controls/helpers.expected.txt) |
| `wrong-buffer-throws` | Same as `helpers`, then [seven extra `require` calls](controls/buffer-throws.patch) | [Seven failures of `throwsOnlyIf`](controls/buffer-throws.expected.txt) |

`--reads` runs through `bounds`. `--helpers` runs all seven rows. The [standalone Kotlin/JVM build](core/build.gradle.kts) uses [snakt.gradle](core/snakt.gradle) to select files and enable overflow checks at the runner's request. `@NeverVerify` excludes declarations within selected files. See [Trusted facts](../VERIFICATION.md#trusted-facts) for what the proofs assume.

## Diagnostic patches

| Variant | Base and patch | Expected locations |
|:--|:--|:--|
| `v0.5.1` | Release + [release specs](patches/v0.5.1-specs.patch) | [Errors](expected/v0.5.1.errors.txt) · [Warnings](expected/v0.5.1.warnings.txt) |
| `master` | Import + [import specs](patches/master-specs.patch) | [Errors](expected/master.errors.txt) · [Warnings](expected/master.warnings.txt) |
| `control-294` | `master` + [remove shift guards](patches/control-294.patch) | [Errors](expected/control-294.errors.txt) · [Warnings](expected/control-294.warnings.txt) |
| `master-repaired` | `master` + [change suffix removal](patches/issue-356-repair.patch) | [Errors](expected/master-repaired.errors.txt) · [Warnings](expected/master-repaired.warnings.txt) |
| `set-bounds` | `master` + [set bounds](patches/set-bounds.patch) | [Errors](expected/set-bounds.errors.txt) · [Warnings](expected/set-bounds.warnings.txt) |
| `set-bounds-lawful` | `set-bounds` + [equality laws](patches/set-bounds-lawful.patch) | [Errors](expected/set-bounds-lawful.errors.txt) · [Warnings](expected/set-bounds-lawful.warnings.txt) |

The [unverified demo](demo/Demo.kt) uses the import **without** the specs, first alone (`demo-master`) and then with only the [suffix removal change](patches/issue-356-repair.patch) (`demo-repaired`). See [expected results](../VERIFICATION.md#diagnostics-and-demo).

For maintainers: `scripts/reproduce.sh --record` overwrites the diagnostic locations instead of comparing them. Use it only after reviewing a change. It does not update the trust manifests or negative tests.
