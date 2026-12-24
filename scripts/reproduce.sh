#!/usr/bin/env bash
# Reproduces the results in VERIFICATION.md: runs SnaKt on the annotated upstream sources and the removeAll demo on the
# unannotated ones, then compares both with the recorded outcome. Exits 0 only when everything matches.
# With --record, rewrites verification/expected/ from this run instead of comparing the full error lists.
set -euo pipefail
export LC_ALL=C # stable sort order in the recorded lists

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"
build=verification/core/build
expected=verification/expected
record="${1:-}"
prop() { sed -n "s/^$1=//p" verification/core/gradle.properties; }
v051="$(prop upstreamV051)"
master="$(prop upstreamMaster)"
failures=0
check() { # description, actual, expected
    if [[ "$2" == "$3" ]]; then echo "ok    $1: $2"; else echo "FAIL  $1: $2, expected $3"; failures=$((failures + 1)); fi
}

z3="${Z3_EXE:-z3}"
if ! command -v "$z3" >/dev/null || [[ "$("$z3" --version)" != *" 4.8.7 "* ]]; then
    echo "reproduce.sh: needs Z3 4.8.7 on PATH or in Z3_EXE" >&2; exit 2
fi
for commit in "$v051" "$master"; do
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
    # In-process, so that the compiler gets the stack SnaKt needs. The command line wins over ~/.gradle/gradle.properties.
    verification/core/gradlew -p verification/core --no-daemon --console=plain --max-workers=4 -Dmaven.repo.local="$maven_repo" \
        -Pkotlin.compiler.execution.strategy=in-process \
        "-Dorg.gradle.jvmargs=-Xmx9g -Xss30m -XX:MaxMetaspaceSize=2g -XX:ActiveProcessorCount=4" \
        -Pvariant="$variant" "$@"
}

# Compiles a variant with SnaKt. Unproved obligations are compile errors, so the compilation is expected to fail;
# the errors are written to results/<variant>.errors.txt, and the warnings to results/<variant>.warnings.txt.
verify() {
    local variant="$1" log="$build/results/$1.log"
    echo "== SnaKt on $variant"
    run_gradle "$variant" -Psnakt compileKotlinJvm >"$log" 2>&1 || true
    local kind name
    for kind in e:errors w:warnings; do
        name="$build/results/$variant.${kind#*:}.txt"
        { grep "^${kind%%:*}: file://" "$log" || true; } | sed "s#^.: file://.*/sources/$variant/##" | sort -t: -k1,1 -k2,2n -k3,3n -k4 >"$name"
    done
    if [[ ! -s "$build/results/$variant.errors.txt" ]] || ! grep -q "Task :compileKotlinJvm FAILED" "$log"; then
        echo "FAIL  $variant: the compilation did not end with SnaKt errors; see $log"
        tail -n 30 "$log"
        exit 1
    fi
    if [[ "$record" == --record ]]; then
        mkdir -p "$expected"
        cp "$build/results/$variant."{errors,warnings}.txt "$expected/"
    fi
}

demo() {
    run_gradle "$1" -q runDemo >"$build/results/$1.log" 2>&1 || { tail -n 30 "$build/results/$1.log"; exit 1; }
    sed -n 's/^wrong results: //p' "$build/results/$1.log"
}

# Prints the source positions in TrieNode.kt where a call breaks its callee's bound on `shift`.
shift_sites() {
    { grep '/immutableSet/TrieNode\.kt:.*might not hold\. Assertion intFromRef(boundedplusIntInt(shift, intToRef(5))) <= 30' \
        "$build/results/$1.errors.txt" || true; } | sed -E 's#^.*TrieNode\.kt:([0-9]+):.*#\1#'
}

# Counts the unproved assertions on the line of removeAll's `verify`.
verify_errors() {
    local file=core/commonMain/src/implementations/immutableList/PersistentVectorBuilder.kt line
    line="$(grep -n 'verify(newRootSize == 0 || newTailSize > 0)' "$build/sources/$1/$file" | cut -d: -f1)"
    grep -c "^$file:$line:.*Could not establish the assertion" "$build/results/$1.errors.txt" || true
}

prepare v0.5.1 "$v051" v0.5.1-specs.patch
prepare master "$master" master-specs.patch
prepare master-repaired "$master" master-specs.patch issue-356-repair.patch
prepare control-294 "$master" master-specs.patch control-294.patch
prepare demo-master "$master"
prepare demo-repaired "$master" issue-356-repair.patch
for variant in demo-master demo-repaired; do cp -r verification/demo "$build/sources/$variant/demo"; done

for variant in v0.5.1 master master-repaired control-294; do verify "$variant"; done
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
for variant in v0.5.1 master master-repaired control-294; do
    # A declaration that times out reports none of its unproved obligations, so its other counts would mean nothing.
    check "$variant: declarations that timed out" "$(grep -c 'did not finish within' "$build/results/$variant.errors.txt" || true)" 0
    echo "      $variant: $(wc -l <"$build/results/$variant.errors.txt") errors in total"
    [[ "$record" == --record ]] && continue
    for kind in errors warnings; do
        if diff -u "$expected/$variant.$kind.txt" "$build/results/$variant.$kind.txt"; then
            echo "ok    $variant: $kind match $expected/$variant.$kind.txt"
        else
            echo "FAIL  $variant: $kind differ from $expected/$variant.$kind.txt"; failures=$((failures + 1))
        fi
    done
done
if ((failures > 0)); then echo "$failures checks failed"; exit 1; fi
echo "All checks passed"
