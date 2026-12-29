// -Pvariant=NAME compiles build/sources/NAME, a copy of upstream's core/ with patches applied. -Psnakt verifies it.
val variant = providers.gradleProperty("variant").get()
val sources = layout.projectDirectory.dir("build/sources/$variant")

plugins {
    kotlin("multiplatform")
    id("org.jetbrains.kotlin.formver") apply false
}

layout.buildDirectory = layout.projectDirectory.dir("build/gradle/$variant")

if (providers.gradleProperty("snakt").isPresent) apply(from = "snakt.gradle")

kotlin {
    jvmToolchain(21)
    jvm()
    sourceSets {
        commonMain { kotlin.setSrcDirs(listOf(sources.dir("core/commonMain/src"))) }
        // The JVM checks and the demo each run in a separate copy of the library without SnaKt.
        jvmMain { kotlin.setSrcDirs(listOf(sources.dir("core/jvmMain/src"), sources.dir("checks"), sources.dir("demo"))) }
    }
}

fun registerRunner(name: String, entryPoint: String) {
    tasks.register<JavaExec>(name) {
        val main = kotlin.jvm().compilations["main"]
        classpath(main.output.allOutputs, main.runtimeDependencyFiles)
        mainClass = entryPoint
    }
}

registerRunner("runBounds", "BoundsKt")
registerRunner("runDemo", "DemoKt")
