plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.magictech.nano_camera"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    // Native libraries packaged into the APK can be limited to a single ABI by
    // setting `nanoCamera.abi` in android/gradle.properties (for example
    // "arm64-v8a"). When the property is absent, every ABI is kept, which is
    // what `flutter build apk` (universal) needs.
    val targetAbis = (project.findProperty("nanoCamera.abi") as String?)
        ?.split(",")
        ?.map { it.trim() }
        ?.filter { it.isNotEmpty() }
        ?.takeIf { it.isNotEmpty() }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.magictech.nano_camera"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        ndk {
            if (targetAbis != null) {
                abiFilters += targetAbis
            }
        }
    }

    packaging {
        jniLibs {
            // AGP does not apply ndk.abiFilters to native libraries shipped
            // inside AAR-based plugins, so unwanted ABI directories are
            // excluded from the APK explicitly.
            if (targetAbis != null) {
                val keptAbis = targetAbis.toSet()
                val allAbis = setOf("arm64-v8a", "armeabi-v7a", "x86", "x86_64")
                excludes += (allAbis - keptAbis).map { "lib/$it/**" }
            }
        }
    }

    buildTypes {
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

flutter {
    source = "../.."
}
