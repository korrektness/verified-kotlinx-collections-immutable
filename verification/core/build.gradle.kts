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
        // demo/ exists only in the variants that scripts/reproduce.sh runs.
        jvmMain { kotlin.setSrcDirs(listOf(sources.dir("core/jvmMain/src"), sources.dir("demo"))) }
    }
}

tasks.register<JavaExec>("runDemo") {
    val main = kotlin.jvm().compilations["main"]
    classpath(main.output.allOutputs, main.runtimeDependencyFiles)
    mainClass = "DemoKt"
}
