plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services") apply false
}

val voiceBenchmark = providers.environmentVariable("BUDGETWISE_VOICE_BENCHMARK").orNull == "1"
if (!voiceBenchmark) apply(plugin = "com.google.gms.google-services")

android {
    namespace = "com.example.budget_wise"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion
    buildFeatures { buildConfig = true }

    // AARs can contribute libraries for ABIs omitted by Flutter's target list.
    providers.gradleProperty("target-platform").orNull?.split(",")?.let { targets ->
        val flutterAbis = mapOf(
            "android-arm" to "armeabi-v7a",
            "android-arm64" to "arm64-v8a",
            "android-x64" to "x86_64",
        )
        for ((target, abi) in flutterAbis) {
            if (target !in targets) packaging.jniLibs.excludes.add("lib/$abi/**")
        }
    }

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        multiDexEnabled = true
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.budget_wise"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(flutter.minSdkVersion, 26)
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        debug {
            if (voiceBenchmark) applicationIdSuffix = ".voice_benchmark"
        }
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
  compilerOptions {
      jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
  }
}


dependencies {
    implementation("ai.moonshine:moonshine-voice:0.1.6")
    implementation("androidx.window:window:1.0.0")
    implementation("androidx.window:window-java:1.0.0")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation(platform("com.google.firebase:firebase-bom:34.7.0"))
    implementation("com.google.firebase:firebase-auth")
    implementation("com.google.firebase:firebase-firestore")    
    implementation("androidx.core:core-splashscreen:1.0.1")
    implementation("androidx.annotation:annotation:1.7.1")
}

flutter {
    source = "../.."
}
