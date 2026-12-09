import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

configurations.all {
    // Use the latest version published: https://central.sonatype.com/artifact/com.google.crypto.tink/tink-android
    val tink = "com.google.crypto.tink:tink-android:1.17.0"
    // You can also use the library declaration catalog
    // val tink = libs.google.tink
    resolutionStrategy {
        force(tink)
        dependencySubstitution {
            substitute(module("com.google.crypto.tink:tink")).using(module(tink))
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // Glance widget dependencies
    implementation("androidx.glance:glance-appwidget:1.1.1")
    implementation("androidx.glance:glance-material3:1.1.1")
}

android {
    namespace = "com.danield.plusly.app"
    compileSdk = 37
    ndkVersion = "28.2.13676358"  // NDK r28 — required by several plugins

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    val keystoreProperties = Properties()
    val keystorePropertiesFile = rootProject.file("key.properties")
    if (keystorePropertiesFile.exists()) {
        signingConfigs {
            create("release") {
                keystoreProperties.load(FileInputStream(keystorePropertiesFile))
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = keystoreProperties["storeFile"]?.let { file(it) }
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    // Support for 16KB page size on Android 15+ / Android 17
    // See: https://developer.android.com/guide/practices/page-sizes
    defaultConfig {
        applicationId = "com.danield.plusly.app"
        minSdk = 24  // Required for modern features
        targetSdk = flutter.targetSdkVersion
        // The CI passes --build-number / --build-name to `flutter build`, so
        // flutter.versionCode is already the exact value (== release tag).
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Only use release signing if key.properties was found
            if (signingConfigs.findByName("release") != null) {
                signingConfig = signingConfigs.getByName("release")
            }
            // R8 aan: shrinking + optimalisatie + obfuscatie (kleinere APK's
            // en de Play-"Vermomming"-drempel). De zware pass die eerder OOM
            // gooide draait nu met -Xmx12g + R8-compat-mode (gradle.properties);
            // de keep-regels staan in proguard-rules.pro.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            // Speed up R8: use compat mode (less aggressive, faster)
            // Configured via gradle.properties: android.enableR8.fullMode=false
        }
    }

    flavorDimensions += "distribution"
    productFlavors {
        create("github") {
            dimension = "distribution"
            // Keep REQUEST_INSTALL_PACKAGES for in-app APK updates.
        }
        create("playstore") {
            dimension = "distribution"
            // REQUEST_INSTALL_PACKAGES is removed via src/playstore/AndroidManifest.xml.
        }
    }

    // 16KB page size support — extract native libs uncompressed
    packaging {
        jniLibs {
            useLegacyPackaging = false
        }
    }

    // Play Store requires app bundles instead of APKs
    bundle {
        language {
            enableSplit = false
        }
        density {
            enableSplit = false
        }
        abi {
            enableSplit = false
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


// Patch ELF alignment to 16KB for Android 15+/17 compatibility
// Run scripts/patch_elf_alignment.py after build to fix third-party .so files
// that were compiled with 4KB page size alignment
