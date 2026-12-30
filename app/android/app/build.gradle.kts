import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Kept outside the app's source. Without it, release builds fail on purpose.
val keyFolder = rootProject.file("../../signing-keys")
val keyFile = keyFolder.resolve("key.properties")
val keys = Properties().apply { if (keyFile.exists()) keyFile.inputStream().use { load(it) } }

val defines = (project.findProperty("dart-defines") as String? ?: "").split(",")
    .filter { it.isNotEmpty() }.map { String(Base64.getDecoder().decode(it)) }
    .associate { it.substringBefore("=") to it.substringAfter("=") }

// The server whose invite links this build opens: --dart-define=DOMAIN=...
val inviteHost = defines["DOMAIN"] ?: "localhost"

// For trying things out beside the real app: --dart-define=TEST_APP=1
val testApp = defines["TEST_APP"] == "1"

android {
    namespace = "com.fastapps.nudge"
    compileSdk = 37 // androidx.core needs it
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true // for flutter_local_notifications
    }

    defaultConfig {
        // Can never change once people have installed it.
        applicationId = "com.fastapps.nudge" + if (testApp) ".test" else ""
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26 // notification channels
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["inviteHost"] = inviteHost
        // Custom builds only claim their own domain.
        manifestPlaceholders["legacyInviteHost"] =
            if (!testApp && inviteHost == "nudge.turningkeys.app") "nudge.fastapps.workers.dev" else inviteHost
        manifestPlaceholders["appName"] = if (testApp) "Nudge Test" else "Nudge"
    }

    signingConfigs {
        if (keyFile.exists()) create("release") {
            storeFile = keyFolder.resolve(keys.getProperty("storeFile"))
            storePassword = keys.getProperty("storePassword")
            keyAlias = keys.getProperty("keyAlias")
            keyPassword = keys.getProperty("keyPassword")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    implementation("androidx.core:core-ktx:1.16.0")
    implementation("androidx.webkit:webkit:1.15.0") // the version webview_flutter brings
}
