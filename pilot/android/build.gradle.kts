allprojects {
    repositories {
        providers.environmentVariable("JIANZHANG_FLUTTER_MAVEN").orNull?.let { mirror ->
            maven {
                url = uri(mirror)
                content { includeGroup("io.flutter") }
            }
        }
        google()
        mavenCentral()
    }
}

val flutterBuild = rootProject.layout.projectDirectory.dir("../build")
rootProject.layout.buildDirectory.set(flutterBuild)
subprojects {
    layout.buildDirectory.set(flutterBuild.dir(name))
}
subprojects {
    evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(flutterBuild)
}
