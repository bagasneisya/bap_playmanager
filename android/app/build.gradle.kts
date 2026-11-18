
plugins {
    id("com.android.application")

    // Firebase Configuration
    id("com.google.gms.google-services")

    id("kotlin-android")

    // Flutter Gradle Plugin harus setelah Android dan Kotlin.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.bap_playmanager"

    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Mengaktifkan Core Library Desugaring.
        isCoreLibraryDesugaringEnabled = true

        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.example.bap_playmanager"

        minSdk = 24
        targetSdk = flutter.targetSdkVersion

        // Mendukung multidex.
        multiDexEnabled = true

        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Sementara menggunakan debug signing.
            // Nanti diganti dengan release signing sebelum distribusi.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

dependencies {
    // Dibutuhkan flutter_local_notifications untuk penjadwalan notifikasi.
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
