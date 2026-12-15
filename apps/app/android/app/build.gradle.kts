import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Avisos (FCM, spec 006, research R13): `google-services.json` es de cada
// proyecto de Firebase y no se sube. Sin él (CI, PC sin configurar) la app
// compila y funciona igual, sin avisos y con el servicio desactivado.
val fcmEnabled = file("google-services.json").exists()
if (fcmEnabled) {
    apply(plugin = "com.google.gms.google-services")
}

// Firma de release: apps/app/android/key.properties (ignorado por Git; plantilla en
// key.properties.example). Sin él, el build de release falla; debug y la CI no lo necesitan.
val keyPropertiesFile = rootProject.file("key.properties")
val keyProperties = Properties()
if (keyPropertiesFile.exists()) {
    keyPropertiesFile.inputStream().use { keyProperties.load(it) }
}
val pideRelease = gradle.startParameter.taskNames.any { it.contains("release", ignoreCase = true) }
if (pideRelease) {
    val faltan = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
        .filter { keyProperties.getProperty(it).isNullOrBlank() }
    if (faltan.isNotEmpty()) {
        throw GradleException(
            "Build de release sin firma: falta apps/app/android/key.properties o sus claves " +
                "(${faltan.joinToString()}). Copia key.properties.example a key.properties y " +
                "rellénalo con tu keystore (ver deploy/README.md). Nunca se firma con la clave de debug."
        )
    }
}

android {
    namespace = "dev.devkomp.taskillo"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.devkomp.taskillo"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        multiDexEnabled = true
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["fcmEnabled"] = fcmEnabled
    }

    signingConfigs {
        if (pideRelease) {
            create("release") {
                storeFile = rootProject.file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            if (pideRelease) {
                signingConfig = signingConfigs.getByName("release")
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // La misma versión que trae `workmanager_android`: el widget encola desde Kotlin.
    implementation("androidx.work:work-runtime-ktx:2.11.2")
    // Solo Gradle: sin `firebase_core` de Flutter, Windows no cambia (R13).
    implementation(platform("com.google.firebase:firebase-bom:35.3.0"))
    implementation("com.google.firebase:firebase-messaging")
    testImplementation("junit:junit:4.13.2")
    // `org.json` de verdad en los tests: el de `android.jar` solo lanza.
    testImplementation("org.json:json:20240303")
}

flutter {
    source = "../.."
}
