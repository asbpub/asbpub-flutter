allprojects {
    repositories {
        google()
        mavenCentral()
    }
    repositories.whenObjectAdded {
        if (this is org.gradle.api.artifacts.repositories.MavenArtifactRepository) {
            val u = url.toString()
            if (u.contains("download.flutter.io") || u.contains("storage.flutter-io.cn")) {
                content {
                    includeGroup("io.flutter")
                }
            }
        }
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

subprojects {
    val applyCompileSdk: (Project) -> Unit = { proj ->
        if (proj.plugins.hasPlugin("com.android.library")) {
            val androidExt = proj.extensions.findByName("android")
            if (androidExt != null) {
                val setCompileSdk = androidExt.javaClass.methods.firstOrNull {
                    it.name == "setCompileSdk" && it.parameterCount == 1 &&
                        (it.parameterTypes[0] == Int::class.javaPrimitiveType ||
                            it.parameterTypes[0] == Integer::class.java)
                }
                val setCompileSdkVersion = androidExt.javaClass.methods.firstOrNull {
                    it.name == "setCompileSdkVersion" && it.parameterCount == 1 &&
                        it.parameterTypes[0] == Int::class.javaPrimitiveType
                }
                if (setCompileSdk != null) {
                    setCompileSdk.invoke(androidExt, 36)
                } else {
                    setCompileSdkVersion?.invoke(androidExt, 36)
                }
            }
        }
    }
    if (project.state.executed) {
        applyCompileSdk(project)
    } else {
        project.afterEvaluate(applyCompileSdk)
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
