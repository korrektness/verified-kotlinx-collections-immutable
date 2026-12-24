#!/usr/bin/env bash
# Prints the private Maven repository that holds the pinned SnaKt build, publishing the build into it first when it
# is absent. The pin is in verification/core/gradle.properties; VERIFICATION.md, "Running the verification", describes it.
# SNAKT_MAVEN_REPO overrides the repository; SNAKT_SOURCE overrides the SnaKt git URL the build is cloned from.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
props="$repo_root/verification/core/gradle.properties"
commit="$(sed -n 's/^snaktCommit=//p' "$props")"
version="$(sed -n 's/^formverVersion=//p' "$props")"
maven_repo="${SNAKT_MAVEN_REPO:-${XDG_CACHE_HOME:-$HOME/.cache}/snakt-m2/$version}"

if [[ ! -d "$maven_repo/org/jetbrains/kotlin/formver/formver.gradle-plugin/$version" ]]; then
    work="$(mktemp -d)"
    trap 'rm -rf "$work"' EXIT
    git clone -q "${SNAKT_SOURCE:-https://github.com/korrektness/jormungandr.git}" "$work/snakt" >&2
    git -C "$work/snakt" checkout -q "$commit"
    sed -i "s/version = \"0.1.0-SNAPSHOT\"/version = \"$version\"/" "$work/snakt/build.gradle.kts"
    if ! grep -q "version = \"$version\"" "$work/snakt/build.gradle.kts"; then
        echo "snakt-pin.sh: SnaKt $commit's build.gradle.kts has no 'version = \"0.1.0-SNAPSHOT\"' to set to $version" >&2
        exit 1
    fi
    # Publish beside the target and rename, so an interrupted or concurrent publish never leaves a partial repository.
    (cd "$work/snakt" && ./gradlew --no-daemon -q publishToMavenLocal -x test -Dmaven.repo.local="$work/m2") >&2
    mkdir -p "$(dirname "$maven_repo")"
    mv -T "$work/m2" "$maven_repo" 2>/dev/null || [[ -d "$maven_repo/org/jetbrains/kotlin/formver/formver.gradle-plugin/$version" ]]
fi
echo "$maven_repo"
