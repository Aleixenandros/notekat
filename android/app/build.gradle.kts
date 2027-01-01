import java.io.FileInputStream
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// La clave de subida a Google Play vive fuera del repositorio. Sin
// android/key.properties (CI, pruebas) se mantiene la firma de desarrollo.
val propiedadesFirma = Properties()
val archivoFirma = rootProject.file("key.properties")
if (archivoFirma.exists()) {
    FileInputStream(archivoFirma).use { propiedadesFirma.load(it) }
}

// Un paquete para Google Play sin los identificadores de Google deja Drive
// desactivado y solo se nota en el móvil.
if (archivoFirma.exists() &&
    gradle.startParameter.taskNames.any { it.contains("bundleRelease", true) }
) {
    val definiciones = (project.findProperty("dart-defines") as String? ?: "")
        .split(",")
        .filter { it.isNotEmpty() }
        .map { String(Base64.getDecoder().decode(it)) }
    if (definiciones.none {
            it.startsWith("NOTEKAT_GOOGLE_WEB_ID=") && it.substringAfter("=").isNotBlank()
        }
    ) {
        throw GradleException(
            "Falta NOTEKAT_GOOGLE_WEB_ID. Usa: flutter build appbundle --release " +
                "--dart-define-from-file=configuracion/google_drive.json " +
                "--dart-define=NOTEKAT_TIENDA=true"
        )
    }
    // Google Play entrega las actualizaciones: la aplicación no debe ofrecer
    // las de GitHub.
    if (definiciones.none { it == "NOTEKAT_TIENDA=true" }) {
        throw GradleException(
            "Falta NOTEKAT_TIENDA=true. Usa: flutter build appbundle --release " +
                "--dart-define-from-file=configuracion/google_drive.json " +
                "--dart-define=NOTEKAT_TIENDA=true"
        )
    }
}

android {
    namespace = "io.github.aleixenandros.notekat"
    // Los recordatorios compilan contra Android 17; Flutter irá por detrás.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Las fechas de Java que usan los recordatorios, en Android antiguos.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // Identificador de Google Play (permanente).
        applicationId = "io.github.aleixenandros.notekat"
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
        if (archivoFirma.exists()) {
            create("publicacion") {
                keyAlias = propiedadesFirma.getProperty("keyAlias")
                keyPassword = propiedadesFirma.getProperty("keyPassword")
                storeFile = file(propiedadesFirma.getProperty("storeFile"))
                storePassword = propiedadesFirma.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (archivoFirma.exists()) {
                signingConfigs.getByName("publicacion")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

flutter {
    source = "../.."
}
