plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.jianzhang.ledger"
    compileSdk = 36
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.jianzhang.ledger"
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    sourceSets.named("main") {
        java.srcDir("../../../shared/java")
        assets.srcDir("../../../shared/ledger")
    }

    buildTypes.named("release") {
        proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
    }
}

kotlin {
    jvmToolchain(17)
}

androidComponents {
    finalizeDsl { config ->
        val arm64Only = providers.gradleProperty("target-platform").orNull == "android-arm64"
        val splitByAbi = providers.gradleProperty("split-per-abi").orNull == "true"
        if (arm64Only && !splitByAbi) {
            config.defaultConfig.ndk.abiFilters.apply {
                clear()
                add("arm64-v8a")
            }
        }
    }
}

dependencies {
    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")
    implementation("net.lingala.zip4j:zip4j:2.11.6")
}

flutter {
    source = "../.."
}
