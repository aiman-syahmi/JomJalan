allprojects {
    repositories {
        google()
        mavenCentral()
        maven { url = uri("https://developer.magiclane.com/packages/android") }
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// Paste this block inside `android { ... }` in `android/app/build.gradle.kts` (not at the root level):
// buildTypes {
//     release {
//         signingConfig = signingConfigs.getByName("debug")
//         isMinifyEnabled = false
//         isShrinkResources = false
//     }
// }