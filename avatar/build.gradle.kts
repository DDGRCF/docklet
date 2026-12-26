plugins {
    kotlin("multiplatform") version "2.4.21"
}

val motion = file("../android/core/motion/src/main")
val stack = file("../android/core/stack/src/main/kotlin")
val apple = System.getProperty("os.name").startsWith("Mac")
val embedMotion = tasks.register("embedMotion") {
    val table = motion.resolve("resources/docklet/bot_motion.json")
    val dir = layout.buildDirectory.dir("generated/motion")
    inputs.file(table)
    outputs.dir(dir)
    doLast {
        val json = table.readText().replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\r", "\\r").replace("$", "\\$")
        dir.get().asFile.resolve("MotionTable.kt").writeText(
            "package dev.ddgrcf.sidekick.motion\ninternal const val motionTable = \"$json\"\n"
        )
    }
}

kotlin {
    jvmToolchain(21)
    jvm()
    if (apple) {
        val targets = listOf(iosArm64(), iosSimulatorArm64(), iosX64(), macosArm64(), macosX64())
        targets.forEach { target ->
            target.binaries.framework {
                baseName = "DockletAvatar"
                isStatic = true
            }
        }
    }
    sourceSets {
        commonMain {
            kotlin.srcDirs(stack, motion.resolve("kotlin"))
            kotlin.exclude("**/JvmPlatform.kt", "**/AndroidPlatform.kt")
            dependencies { implementation(libs.kotlinx.serialization.json) }
        }
        jvmMain {
            kotlin.srcDir(motion.resolve("kotlin/dev/ddgrcf/sidekick/motion/platform"))
            resources.srcDir(motion.resolve("resources"))
        }
        jvmTest {
            kotlin.srcDirs("../android/core/stack/src/test/kotlin", "../android/core/motion/src/test/kotlin")
            dependencies { implementation(kotlin("test-junit")) }
        }
        if (apple) named("appleMain") { kotlin.srcDir(embedMotion) }
    }
}

for (entry in listOf("preview", "desktop", "benchmark", "smoke")) {
    tasks.register<JavaExec>(entry) {
        val main = kotlin.targets.getByName("jvm").compilations.getByName("main")
        classpath(main.output.allOutputs, main.runtimeDependencyFiles)
        mainClass.set(when (entry) {
            "preview" -> "PreviewKt"
            "benchmark" -> "BenchmarkKt"
            else -> "DesktopKt"
        })
        if (entry == "preview") args(layout.buildDirectory.file("avatars.png").get().asFile.absolutePath)
        if (entry == "smoke") systemProperty("java.awt.headless", "true")
    }
}
