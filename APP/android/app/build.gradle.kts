import java.net.URI
import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val playBuild = System.getenv("AUTOCARE_CHANNEL") == "play"
android {
    namespace = "com.carmaintenance.car_maintenance_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = if (playBuild) "io.github.mostafa245987.autocare" else "com.carmaintenance.car_maintenance_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("demoRelease") {
            storeFile = System.getenv("AUTOCARE_KEYSTORE")?.let { file(it) }
            storePassword = System.getenv("AUTOCARE_STORE_PASSWORD")
            keyAlias = System.getenv("AUTOCARE_KEY_ALIAS")
            keyPassword = System.getenv("AUTOCARE_KEY_PASSWORD")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("demoRelease")
            if (!playBuild) applicationIdSuffix = ".demo"
        }
    }
}

tasks.matching { it.name == "preDebugBuild" }.configureEach {
    doFirst { check(!playBuild) { "Unset AUTOCARE_CHANNEL for the local USB build." } }
}
// Keep the test APK separate from the locally installed debug app.
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst {
        val origins = project.findProperty("dart-defines")?.toString().orEmpty()
            .split(",").map { String(Base64.getDecoder().decode(it)) }
            .filter { it.startsWith("API_BASE_URL=") }
        val api = runCatching {
            URI(origins.single().substringAfter("="))
        }.getOrNull()
        check(api != null && api.scheme == "https" && !api.host.isNullOrEmpty() &&
            api.rawUserInfo == null && api.rawQuery == null && api.rawFragment == null &&
            api.path in listOf("", "/") && (api.port == -1 || api.port in 1..65535)) {
            "Release requires --dart-define=API_BASE_URL=https://<host> with no path or credentials."
        }
        check(listOf("AUTOCARE_KEYSTORE", "AUTOCARE_KEY_ALIAS", "AUTOCARE_STORE_PASSWORD",
            "AUTOCARE_KEY_PASSWORD").all { !System.getenv(it).isNullOrBlank() }) {
            "Supply the Android signing settings from a private environment."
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
