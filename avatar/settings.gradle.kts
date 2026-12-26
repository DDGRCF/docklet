pluginManagement {
    repositories { mavenCentral(); gradlePluginPortal() }
    resolutionStrategy.eachPlugin {
        if (requested.id.id == "org.jetbrains.kotlin.multiplatform") {
            useModule("org.jetbrains.kotlin:kotlin-gradle-plugin:${requested.version}")
        }
    }
}
dependencyResolutionManagement {
    repositories { mavenCentral() }
    versionCatalogs { create("libs") { from(files("../android/gradle/libs.versions.toml")) } }
}
rootProject.name = "DockletAvatar"
