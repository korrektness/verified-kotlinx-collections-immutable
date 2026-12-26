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
    # A Silicon version named <date>_fork-<commit> is in no remote repository: take the installed build from ~/.m2,
    # as SnaKt's docs/publish-silicon.md describes, and keep a copy beside SnaKt.
    silicon="$(sed -n 's/^silicon = "\(.*_fork-.*\)"/\1/p' "$work/snakt/gradle/libs.versions.toml")"
    if [[ -n "$silicon" ]]; then
        installed="$HOME/.m2/repository/viper/silicon_2.13/$silicon"
        if [[ ! -d "$installed" ]]; then
            echo "snakt-pin.sh: SnaKt $commit needs Silicon $silicon; install it as SnaKt's docs/publish-silicon.md says" >&2
            exit 1
        fi
        mkdir -p "$work/m2/viper/silicon_2.13"
        cp -R "$installed" "$work/m2/viper/silicon_2.13/"
    fi
    # Publish beside the target and rename, so an interrupted or concurrent publish never leaves a partial repository.
    # pinnedSilicon opts out of a host-local Gradle init script that replaces the Silicon that SnaKt pins.
    (cd "$work/snakt" && ./gradlew --no-daemon -q publishToMavenLocal -x test -PpinnedSilicon -Dmaven.repo.local="$work/m2") >&2
    mkdir -p "$(dirname "$maven_repo")"
    mv -T "$work/m2" "$maven_repo" 2>/dev/null || [[ -d "$maven_repo/org/jetbrains/kotlin/formver/formver.gradle-plugin/$version" ]]
fi
echo "$maven_repo"
