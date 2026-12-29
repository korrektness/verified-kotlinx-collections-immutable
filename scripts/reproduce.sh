#!/usr/bin/env bash
# Run the helper proofs and their controls, then the diagnostic cases and demo.
# --reads checks small-vector reads and list bounds. --helpers checks the proof table. --record updates only diagnostic locations.
set -euo pipefail
export LC_ALL=C # stable sort order in the recorded lists

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"
build=verification/core/build
expected=verification/expected
record="${1:-}"
prop() { sed -n "s/^$1=//p" verification/core/gradle.properties; }
case "$record" in ''|--reads|--helpers|--record) ;; *) echo 'Usage: scripts/reproduce.sh [--reads|--helpers|--record]' >&2; exit 2 ;; esac
v051="$(prop upstreamV051)"
master="$(prop upstreamMaster)"
failures=0
check() { # description, actual, expected
    if [[ "$2" == "$3" ]]; then echo "ok    $1: $2"; else echo "FAIL  $1: $2, expected $3"; failures=$((failures + 1)); fi
}

z3="${Z3_EXE:-z3}"
if ! command -v "$z3" >/dev/null || [[ "$("$z3" --version)" != *" 4.16.0 "* ]]; then
    echo "reproduce.sh: needs Z3 4.16.0 on PATH or in Z3_EXE" >&2; exit 2
fi
for commit in "$master" "$v051"; do
    if [[ ( "$record" == --helpers || "$record" == --reads ) && "$commit" == "$v051" ]]; then continue; fi
    git cat-file -e "$commit^{commit}" 2>/dev/null ||
        { echo "reproduce.sh: upstream commit $commit is missing; use a full clone, not a shallow one" >&2; exit 2; }
done
if [[ -n "$(git status --porcelain -- core)" ]] || ! git diff --quiet "$master" HEAD -- core; then
    echo "reproduce.sh: core/ differs from upstream $master" >&2; exit 2
fi

maven_repo="$(scripts/snakt-pin.sh)"
mkdir -p "$build/results"

prepare() { # variant, upstream commit, patches...
    local sources="$build/sources/$1" commit="$2"
    shift 2
    rm -rf "$sources"
    mkdir -p "$sources"
    git archive "$commit" core/commonMain/src core/jvmMain/src | tar -x -C "$sources"
    for patch in "$@"; do git apply --directory="$sources" "verification/patches/$patch"; done
}

run_gradle() { # variant, arguments...
    local variant="$1"
    shift
    # The build has its own wrapper because Kotlin 2.5.0 needs a newer Gradle than upstream uses.
    # Not incremental: compiling only a changed caller of an inline function would skip its verification with a warning.
    # In-process, so that the compiler gets the stack SnaKt needs. The command line wins over ~/.gradle/gradle.properties.
    verification/core/gradlew -p verification/core --no-daemon --console=plain --max-workers=4 -Dmaven.repo.local="$maven_repo" \
        -Pkotlin.compiler.execution.strategy=in-process -Pkotlin.incremental=false \
        "-Dorg.gradle.jvmargs=-Xmx5g -Xss30m -XX:MaxMetaspaceSize=2g -XX:ActiveProcessorCount=4" \
        -Pvariant="$variant" "$@"
}

# Require the expected outcome of the compiler as well as the expected diagnostics.
verify() { # variant, arguments...
    local variant="$1" log="$build/results/$1.log"
    shift
    echo "== SnaKt on $variant"
    local rc=0
    run_gradle "$variant" -Psnakt "$@" compileKotlinJvm --rerun >"$log" 2>&1 || rc=$?
    if grep -Eq 'Verification skipped|did not finish within|Internal (compiler|verification) error' "$log"; then
        echo "FAIL  incomplete verification; see $log"; exit 1
    fi
    local kind name
    for kind in e:errors w:warnings; do
        name="$build/results/$variant.${kind#*:}.txt"
        { grep "^${kind%%:*}: file://" "$log" || true; } | sed "s#^.: file://.*/sources/$variant/##" | sort -t: -k1,1 -k2,2n -k3,3n -k4 >"$name"
    done
    local count=14
    case "$variant" in
        reads|wrong-reads|wrong-throws)
            count=8
            # The collection size override has one diagnostic in each read compilation.
            local warnings="$build/results/$variant.warnings.txt"
            if [[ $(wc -l <"$warnings") != 1 ]] || ! grep -q "^core/commonMain/src/implementations/immutableList/SmallPersistentVector.kt:15:1 Unsupported construct: the property 'size'," "$warnings"; then
                echo "FAIL  unexpected warnings; see $log"; exit 1
            fi ;;
        helpers|wrong-helpers|wrong-buffer-throws)
            [[ ! -s "$build/results/$variant.warnings.txt" ]] || { echo "FAIL  warnings in $log"; exit 1; } ;;
    esac
    if [[ "$variant" == helpers || "$variant" == reads ]]; then
        if ((rc != 0)) || ! grep -q "SnaKt verified $count declarations;" "$log"; then
            tail -n 30 "$log"; echo "FAIL  $variant verification; see $log"; exit 1
        fi
        grep '^  ' "$build/gradle/$variant/formver/compileKotlinJvm/trust-report.txt" | sort -u >"$build/results/$variant.trust.txt"
        diff -u "$expected/$variant.trust.txt" "$build/results/$variant.trust.txt"
        return
    fi
    if ((rc == 0)) || [[ ! -s "$build/results/$variant.errors.txt" ]] || ! grep -q "Task :compileKotlinJvm FAILED" "$log"; then
        echo "FAIL  $variant: the compilation did not end with SnaKt errors; see $log"
        tail -n 30 "$log"
        exit 1
    fi
    if [[ "$variant" == wrong-* ]]; then
        diff -u "verification/controls/${variant#wrong-}.expected.txt" "$build/results/$variant.errors.txt"
    fi
}

run_jvm() { # variant, task
    local log="$build/results/$1.log"
    run_gradle "$1" -q "$2" >"$log" 2>&1 || { tail -n 30 "$log" >&2; exit 1; }
}

demo() {
    run_jvm "$1" runDemo
    sed -n 's/^wrong results: //p' "$build/results/$1.log"
}

# Prints the source positions in TrieNode.kt where a call of a single-element operation fails its precondition, which is
# the bound on `shift` and that `shift` is a multiple of 5. SnaKt's message names the callee, not the clause.
shift_sites() {
    { grep -E "/immutableSet/TrieNode\\.kt:.*Could not establish the precondition of '(mutableAdd|mutableRemove|contains)' at this call" \
        "$build/results/$1.errors.txt" || true; } | sed -E 's#^.*TrieNode\.kt:([0-9]+):.*#\1#'
}

# Counts the unproved assertions on the line of removeAll's `verify`.
verify_errors() {
    local file=core/commonMain/src/implementations/immutableList/PersistentVectorBuilder.kt line
    line="$(grep -n 'verify(newRootSize == 0 || newTailSize > 0)' "$build/sources/$1/$file" | cut -d: -f1)"
    grep -c "^$file:$line:.*Could not establish the assertion" "$build/results/$1.errors.txt" || true
}

proof() { # variant, files, extra patches...
    local variant="$1" files="$2"
    shift 2
    prepare "$variant" "$master" helpers.patch "$@"
    if [[ "$variant" == wrong-* ]]; then
        git apply --directory="$build/sources/$variant" "verification/controls/${variant#wrong-}.patch"
    fi
    verify "$variant" -PoverflowChecks=all "-PverifyOnly=$files"
}

for variant in reads wrong-reads wrong-throws; do
    proof "$variant" '**/immutableList/SmallPersistentVector.kt;**/internal/ListImplementation.kt' reads.patch
done
echo 'SmallPersistentVector.get and list bounds passed. The wrong read and 4 spurious throws were rejected.'
prepare bounds "$master"
cp -R verification/checks "$build/sources/bounds/checks"
run_jvm bounds runBounds
grep -Fx 'JVM list bounds checks passed for sizes 0..32.' "$build/results/bounds.log"
if [[ "$record" == --reads ]]; then exit 0; fi

for variant in helpers wrong-helpers wrong-buffer-throws; do
    proof "$variant" '**/immutableList/Utils.kt;**/immutableSet/TrieNode.kt;**/immutableMap/TrieNode.kt;**/internal/ListImplementation.kt'
done
echo 'All helper proofs passed. The 12 wrong results and 7 spurious throws were rejected.'
if [[ "$record" == --helpers ]]; then exit 0; fi

prepare v0.5.1 "$v051" v0.5.1-specs.patch
prepare master "$master" master-specs.patch
prepare master-repaired "$master" master-specs.patch issue-356-repair.patch
prepare control-294 "$master" master-specs.patch control-294.patch
prepare set-bounds "$master" master-specs.patch set-bounds.patch
prepare set-bounds-lawful "$master" master-specs.patch set-bounds.patch set-bounds-lawful.patch
prepare demo-master "$master"
prepare demo-repaired "$master" issue-356-repair.patch
for variant in demo-master demo-repaired; do cp -R verification/demo "$build/sources/$variant/demo"; done

for variant in v0.5.1 master master-repaired control-294; do verify "$variant"; done
verify set-bounds "-PverifyOnly=**/immutableSet/TrieNode.kt"
verify set-bounds-lawful "-PverifyOnly=**/immutableSet/TrieNode.kt"
echo "== removeAll demo"
wrong_master="$(demo demo-master)"
wrong_repaired="$(demo demo-repaired)"

echo "== Results"
check "#294: calls breaking the shift bound in v0.5.1" "$(shift_sites v0.5.1 | wc -l)" 7
check "#294: calls breaking the shift bound on master" "$(shift_sites master | wc -l)" 0
check "#294 control: the same on master without the guards upstream added" "$(shift_sites control-294 | wc -l)" 7
check "#356: removeAll's assertion unproved on master" "$(verify_errors master)" 1
check "#356: removeAll's assertion unproved with the repair" "$(verify_errors master-repaired)" 0
check "#356 demo: wrong results on master" "$wrong_master" 17292
check "#356 demo: wrong results with the repair" "$wrong_repaired" 0
for variant in v0.5.1 master master-repaired control-294 set-bounds set-bounds-lawful; do
    echo "$variant: $(wc -l <"$build/results/$variant.errors.txt") unproved obligations"
    for kind in errors warnings; do
        sites="$build/results/$variant.$kind.sites"
        # Compare locations, including multiplicity, independently of diagnostic wording.
        # Report capacity assertions separately from the older diagnostic baseline.
        builder="core/commonMain/src/implementations/immutableList/PersistentVectorBuilder.kt"
        awk -v file="$builder" '
            NR == FNR { if (/verify\(hasNodeLength\(/) capacity[FNR] = 1; next }
            { split($1, pos, ":") }
            pos[1] == file && pos[2] in capacity && /Could not establish the assertion/ {
                print "Unproved node capacity: " $1 > "/dev/stderr"; next
            }
            { print $1 }
        ' "$build/sources/$variant/$builder" "$build/results/$variant.$kind.txt" >"$sites"
        if [[ "$record" == --record ]]; then cp "$sites" "$expected/$variant.$kind.txt"; continue; fi
        if diff -u "$expected/$variant.$kind.txt" "$sites"; then
            echo "ok    $variant: $kind match $expected/$variant.$kind.txt"
        else
            echo "FAIL  $variant: $kind differ from $expected/$variant.$kind.txt"; failures=$((failures + 1))
        fi
    done
done
if ((failures > 0)); then echo "$failures checks failed"; exit 1; fi
echo "All checks passed"
