import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

val signingProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
fun signingValue(key: String, env: String): String? =
    signingProperties.getProperty(key)?.takeIf { it.isNotBlank() }
        ?: System.getenv(env)?.takeIf { it.isNotBlank() }
val signingPath = signingValue("storeFile", "KYORA_KEYSTORE_FILE")
val signingPassword = signingValue("storePassword", "KYORA_STORE_PASSWORD")
val signingAlias = signingValue("keyAlias", "KYORA_KEY_ALIAS")
val signingKeyPassword = signingValue("keyPassword", "KYORA_KEY_PASSWORD") ?: signingPassword
val signingReady = signingPath != null && rootProject.file(signingPath).exists() &&
    signingPassword != null && signingAlias != null && signingKeyPassword != null

// A release must NEVER silently use a new/debug certificate. It would break
// the existing OAuth Android client and prevent upgrading the Kotlin app.
if (gradle.startParameter.taskNames.any { it.contains("Release", ignoreCase = true) } && !signingReady) {
    throw GradleException("Release requires the ORIGINAL Kyora keystore and KYORA_* signing credentials. See docs/SIGNING.md")
}

android {
    namespace = "com.kyora.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion
    compileOptions {
        // Dibutuhkan flutter_local_notifications.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = JavaVersion.VERSION_17.toString() }
    defaultConfig {
        applicationId = "com.kyora.app"
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }
    signingConfigs {
        create("kyora") {
            if (signingReady) {
                storeFile = rootProject.file(signingPath!!)
                storePassword = signingPassword
                keyAlias = signingAlias
                keyPassword = signingKeyPassword
            }
        }
    }
    buildTypes {
        debug {
            if (signingReady) signingConfig = signingConfigs.getByName("kyora")
        }
        release {
            if (signingReady) signingConfig = signingConfigs.getByName("kyora")
        }
    }
}
dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // FileProvider untuk menyerahkan APK pembaruan ke pemasang Android
    // (plugin lain hanya membawanya sebagai implementation, tidak terekspos).
    implementation("androidx.core:core:1.13.1")
}

flutter { source = "../.." }
