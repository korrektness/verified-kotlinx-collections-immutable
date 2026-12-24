// Standalone build that compiles kotlinx.collections.immutable's core sources for the JVM, with or without SnaKt.
// scripts/reproduce.sh prepares the sources and passes the Maven repository holding the pinned SnaKt build as
// -Dmaven.repo.local (scripts/snakt-pin.sh).
pluginManagement {
    repositories {
        mavenLocal { content { includeGroupByRegex("org\\.jetbrains\\.kotlin\\.formver.*") } }
        gradlePluginPortal()
        mavenCentral()
    }
    plugins {
        kotlin("multiplatform") version providers.gradleProperty("kotlinVersion").get()
        id("org.jetbrains.kotlin.formver") version providers.gradleProperty("formverVersion").get()
    }
}

dependencyResolutionManagement {
    repositories {
        mavenLocal { content { includeGroupByRegex("org\\.jetbrains\\.kotlin\\.formver.*") } }
        mavenCentral()
    }
}

rootProject.name = "verified-core"
