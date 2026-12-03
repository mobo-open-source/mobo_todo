import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing is configured through android/key.properties, which is
// deliberately not in the repository — it points at a keystore that lives on
// the machine doing the release.
val keyPropertiesFile = rootProject.file("key.properties")
val keyProperties = Properties()
if (keyPropertiesFile.exists()) {
    keyProperties.load(FileInputStream(keyPropertiesFile))
}

val releaseStoreFilePath = keyProperties.getProperty("storeFile")
val releaseStoreFile = releaseStoreFilePath?.let { file(it) }

// Every part has to be present *and* the keystore has to actually exist.
// Without this guard a missing key.properties left storeFile null and the
// build failed deep inside packageRelease with
// `SigningConfig "release" is missing required property "storeFile"`.
val hasReleaseSigning =
    !keyProperties.getProperty("keyAlias").isNullOrBlank() &&
    !keyProperties.getProperty("keyPassword").isNullOrBlank() &&
    !keyProperties.getProperty("storePassword").isNullOrBlank() &&
    releaseStoreFile?.exists() == true

android {
    namespace = "com.cybrosys.mobo_todo"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.cybrosys.mobo_todo"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (hasReleaseSigning) {
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
                storeFile = releaseStoreFile
                storePassword = keyProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            // With no usable key.properties the release config above has no
            // storeFile, and packageRelease fails. Fall back to the debug key
            // so a local `flutter build apk --release` still produces an
            // installable APK; it is NOT valid for the Play Store.
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                logger.warn(
                    "android/key.properties is missing or incomplete: " +
                        "signing the release build with the DEBUG key."
                )
                signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}
