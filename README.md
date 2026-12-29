# kotlinx.collections.immutable with Kotlin proofs

This repository adds [Jormungandr](https://github.com/korrektness/jormungandr) proofs to the [upstream library](#immutable-collections-library-for-kotlin) at `9d76f731`. It verifies one public operation, `SmallPersistentVector.get`, and 12 helpers on copies of the Kotlin sources. **A valid small-list read cannot throw, and an invalid one cannot return normally.** The proofs also rule out changes to existing shared objects. They do not prove termination or the exception class. See the [JVM checks and proof limits](VERIFICATION.md#what-the-exception-contracts-cover).

| Contracts | What the proof establishes | Negative tests |
|:--|:--|:--|
| [Small persistent list: `get(index)`](verification/patches/reads.patch#L100) | Normal return requires `0 <= index < size` and gives the exact reference in that slot. An exception requires an invalid index. In both cases the size equals the buffer length. | [Read slot zero](verification/controls/reads.patch#L8) or [throw at a valid index](verification/controls/throws.patch) |
| [List buffers and indexing](verification/patches/helpers.patch#L24) | `presizedBufferWith` puts the element in slot 0 and null in the other 31 slots. `indexSegment` masks the low five bits after a signed right shift of 0–30. `rootSize` returns the largest multiple of 32 strictly below a positive size. | [Move the element or return zero](verification/controls/helpers.patch#L5) |
| [Map trie buffers](verification/patches/helpers.patch#L89) | `insertEntryAtIndex`, `replaceEntryWithNode`, `removeEntryAtIndex` and `removeNodeAtIndex` put the specified references in every slot, preserving the order of the rest. | [Write the wrong reference or omit a prefix](verification/controls/helpers.patch#L34) |
| [Set trie buffers](verification/patches/helpers.patch#L216) | `addElementAtIndex` and `removeCellAtIndex` insert or delete one cell and preserve every other reference in order. | [Write null or omit a prefix](verification/controls/helpers.patch#L74) |
| [List bounds](verification/patches/helpers.patch#L286) | `checkElementIndex`, `checkPositionIndex` and `checkRangeIndexes` cannot throw on valid arguments or return on invalid ones. The end position and empty ranges are valid; the end is not an element. | [Accept invalid bounds](verification/controls/helpers.patch#L96) or [reject valid bounds](verification/controls/throws.patch#L11) |

The seven buffer-producing helpers above cannot throw under their stated preconditions. Their [exception controls](verification/controls/buffer-throws.patch) reject a null element or a legal insertion, replacement or removal.

## Run the proofs

From the root of a full clone with JDK 21 and Z3 4.16.0 on `PATH` ([setup](VERIFICATION.md#running-the-verification)), choose one:

```sh
scripts/reproduce.sh --helpers   # All proofs above and their negative tests
scripts/reproduce.sh             # Same checks, plus six diagnostics and an unverified list demo
```

Both runs must accept the original implementations and reject [one wrong read](verification/controls/reads.expected.txt), [12 wrong helper results](verification/controls/helpers.expected.txt) and spurious exceptions in [four list operations](verification/controls/throws.expected.txt) and [seven buffer edits](verification/controls/buffer-throws.expected.txt). The full run ends with `All checks passed` when the [diagnostics and demo](VERIFICATION.md#diagnostics-and-demo) also match their expected results, including unresolved proof obligations.

[Assumptions and limits](VERIFICATION.md#trusted-facts) · [Patch order and test files](verification/README.md) · [Upstream library guide](#immutable-collections-library-for-kotlin)

---

# Immutable Collections Library for Kotlin

[![Kotlin Alpha](https://kotl.in/badges/alpha.svg)](https://kotlinlang.org/docs/components-stability.html)
[![JetBrains official project](https://jb.gg/badges/official.svg)](https://confluence.jetbrains.com/display/ALL/JetBrains+on+GitHub) 
[![GitHub license](https://img.shields.io/github/license/kotlin/kotlinx.collections.immutable)](LICENSE.txt) 
[![Build status](https://teamcity.jetbrains.com/guestAuth/app/rest/builds/buildType:(id:KotlinTools_KotlinxCollectionsImmutable_Build_All)/statusIcon.svg)](https://teamcity.jetbrains.com/viewType.html?buildTypeId=KotlinTools_KotlinxCollectionsImmutable_Build_All)
[![Maven Central](https://img.shields.io/maven-central/v/org.jetbrains.kotlinx/kotlinx-collections-immutable.svg?label=Maven%20Central)](https://central.sonatype.com/artifact/org.jetbrains.kotlinx/kotlinx-collections-immutable)
[![Kotlin](https://img.shields.io/badge/kotlin-2.3.0-blue.svg?logo=kotlin)](http://kotlinlang.org)
[![KDoc link](https://img.shields.io/badge/API_reference-KDoc-blue)](https://kotlinlang.org/api/kotlinx.collections.immutable/)
[![Slack channel](https://img.shields.io/badge/chat-slack-blue.svg?logo=slack)](https://kotlinlang.slack.com/messages/kotlinx-collections-immutable/)

Immutable collection interfaces and implementation prototypes for Kotlin.

This is a multiplatform library providing implementations for `jvm`, `js`, `wasmJs`, `wasmWasi`
and all [targets supported by the Kotlin/Native compiler](https://kotlinlang.org/docs/native-target-support.html).

For further details see the [proposal](docs/proposal.md).

## What's in this library
### Interfaces and implementations

This library provides interfaces for immutable and persistent collections.

#### Immutable collection interfaces    
 
| Interface | Bases 
| ----------| ----- 
| `ImmutableCollection` | `Collection` |
| `ImmutableList` | `ImmutableCollection`, `List` | 
| `ImmutableSet` | `ImmutableCollection`, `Set` | 
| `ImmutableMap` | `Map` |

#### Persistent collection interfaces

| Interface | Bases 
| ----------| ----- 
| `PersistentCollection` | `ImmutableCollection` | 
| `PersistentList` | `PersistentCollection`, `ImmutableList` | 
| `PersistentSet` | `PersistentCollection`, `ImmutableSet` | 
| `PersistentMap` | `ImmutableMap` |

#### Persistent collection builder interfaces

| Interface | Bases 
| ----------| ----- 
| `PersistentCollection.Builder` | `MutableCollection` | 
| `PersistentList.Builder` | `PersistentCollection.Builder`, `MutableList` | 
| `PersistentSet.Builder` | `PersistentCollection.Builder`, `MutableSet` | 
| `PersistentMap.Builder` | `MutableMap` |


To instantiate an empty persistent collection or a collection with the specified elements use the functions 
`persistentListOf`, `persistentSetOf`, and `persistentMapOf`.

The default implementations of `PersistentSet` and `PersistentMap`, which are returned by `persistentSetOf` and `persistentMapOf`,
preserve the element insertion order during iteration. This comes at expense of maintaining more complex data structures.
If the order of elements doesn't matter, the more efficient implementations returned by the functions 
`persistentHashSetOf` and `persistentHashMapOf` can be used.

### Operations

#### toImmutableList/Set/Map

Converts a read-only or mutable collection to an immutable one.
If the receiver is already immutable and has the required type, returns it as is.

```kotlin
fun Iterable<T>.toImmutableList(): ImmutableList<T>
fun Iterable<T>.toImmutableSet(): ImmutableSet<T>
```

#### toPersistentList/Set/Map

Converts a read-only or mutable collection to a persistent one.
If the receiver is already persistent and has the required type, returns it as is.
If the receiver is a builder of the required persistent collection type, calls `build` on it and returns the result.

```kotlin
fun Iterable<T>.toPersistentList(): PersistentList<T>
fun Iterable<T>.toPersistentSet(): PersistentSet<T>
```

#### `+` and `-` operators

`plus` and `minus` operators on persistent collections exploit their immutability
and delegate the implementation to the collections themselves. 
The operation is performed with persistence in mind: the returned immutable collection may share storage 
with the original collection.

```kotlin
val newList = persistentListOf("a", "b") + "c"
// newList is also a PersistentList
```

> **Note:** you need to import these operators from `kotlinx.collections.immutable` package
in order for them to take the precedence over the ones from the 
standard library.

```kotlin
import kotlinx.collections.immutable.*
```
   
#### Mutate

`mutate` extension function simplifies quite common pattern of persistent collection modification: 
get a builder, apply some mutating operations on it, transform it back to a persistent collection:

```kotlin
collection.builder().apply { some_actions_on(this) }.build()
```
    
With `mutate` it transforms to:

```kotlin
collection.mutate { some_actions_on(it) }
```

## Using in your projects

> Note that the library is experimental and the API is subject to change.

The library is published to Maven Central repository.

The library depends on the Kotlin Standard Library of the version at least `2.3.0`.

### Gradle

Add the Maven Central repository:

```groovy
repositories {
    mavenCentral()
}
```

Add the library to dependencies of the platform source set, e.g.:

```groovy
kotlin {
    sourceSets {
        commonMain {
             dependencies {
                 implementation("org.jetbrains.kotlinx:kotlinx-collections-immutable:0.5.2")
             }
        }
    }
}
```

### Maven

The Maven Central repository is available for dependency lookup by default. 
Add dependencies (you can also add other modules that you need):

```xml
<dependency>
    <groupId>org.jetbrains.kotlinx</groupId>
    <artifactId>kotlinx-collections-immutable-jvm</artifactId>
    <version>0.5.2</version>
</dependency>
```

## Building from source

You can build and publish artifacts to Maven Local with:

```bash
./gradlew build publishToMavenLocal
```
