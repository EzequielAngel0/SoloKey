import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Nucleo Rust (ADR-0008, NUC-1): libsolokey_core.so por ABI, de .\tool\build.ps1 -Nucleo -Salida rust\dist.
val solokeyCoreLibs = file("../../rust/dist/jniLibs")
if (!solokeyCoreLibs.isDirectory) {
    throw GradleException("Falta $solokeyCoreLibs: corre .\\tool\\build.ps1 -Nucleo -Salida rust\\dist")
}

android {
    namespace = "com.angelezequiel.solokey"
    // flutter_local_notifications 23 compila contra la 37; Flutter 3.50 trae la 36 (pla-10).
    compileSdk = maxOf(flutter.compileSdkVersion, 37)

    // Con flutter_local_notifications 23 (compileSdk 37, y el plugin trae su AGP 9.1.1 en el classpath) el lint vital
    // del release revienta dentro de lint (NoSuchMethodError en JavaDocParser, analizando url_launcher_android) (pla-10).
    lint {
        checkReleaseBuilds = false
    }
    ndkVersion = flutter.ndkVersion

    sourceSets["main"].jniLibs.srcDir(solokeyCoreLibs)

    compileOptions {
        // Required by flutter_local_notifications (uses java.time APIs).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    // APK "SoloKey develop" (PLA-15): con SOLOKEY_DEVELOP=1 (tool/build.ps1 -Develop) sale otra app, id .develop y su
    // propia boveda, que se instala junto a la publicada. Sin la variable, el id y el nombre de siempre.
    val develop = System.getenv("SOLOKEY_DEVELOP") == "1"

    defaultConfig {
        applicationId = "com.angelezequiel.solokey"
        if (develop) applicationIdSuffix = ".develop"
        manifestPlaceholders["appLabel"] = if (develop) "SoloKey develop" else "SoloKey"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Llave de release (PLA-1): vive fuera del repo (%USERPROFILE%\SoloKey-firma) y solo la monta
    // tool/build.ps1, que exporta SOLOKEY_KEY_PROPERTIES. Sin ella, release se firma con la debug
    // (flutter run --release en el host). Los APK los re-firma build.ps1 con la rotacion desde la debug.
    val firma = System.getenv("SOLOKEY_KEY_PROPERTIES")?.let { file(it) }?.takeIf { it.exists() }
    signingConfigs {
        if (firma != null) {
            val p = Properties().apply { firma.inputStream().use { load(it) } }
            create("release") {
                storeFile = File(firma.parentFile, p.getProperty("storeFile"))
                storePassword = p.getProperty("storePassword")
                keyAlias = p.getProperty("keyAlias")
                keyPassword = p.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (firma != null) "release" else "debug")
        }
    }
}

// AGP 9 (pla-10): Kotlin sin el plugin kotlin-android en la app, como la plantilla de Flutter 3.50.
kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("androidx.credentials:credentials:1.2.2")
    implementation("androidx.credentials:credentials-play-services-auth:1.2.2")
    // Inline autofill suggestions (chips inside the keyboard, Android 11+).
    implementation("androidx.autofill:autofill:1.1.0")
    // Biometric gate before injecting credentials into the target field.
    implementation("androidx.biometric:biometric:1.1.0")
    // PLA-21: aviso diario de rotacion sin el plugin workmanager (la misma version que traia).
    implementation("androidx.work:work-runtime:2.11.2")
}
