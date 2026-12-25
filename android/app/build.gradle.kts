import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingPropertiesFile = rootProject.file("key.properties")
val signingProperties = Properties()
val signingPropertiesLoaded = signingPropertiesFile.isFile && runCatching {
    signingPropertiesFile.reader(Charsets.UTF_8).use { signingProperties.load(it) }
}.isSuccess
val uploadKeystore = signingProperties.getProperty("storeFile")
    ?.takeIf { it.isNotBlank() }
    ?.let { rootProject.file(it) }
val uploadAlias = signingProperties.getProperty("keyAlias")
val signingError = when {
    !signingPropertiesLoaded -> "Create a readable android/key.properties for release signing."
    uploadKeystore?.isFile != true -> "Set storeFile in android/key.properties to the upload keystore."
    uploadAlias != "scamurai" -> "Set keyAlias=scamurai in android/key.properties."
    signingProperties.getProperty("storePassword").isNullOrEmpty() ||
        signingProperties.getProperty("keyPassword").isNullOrEmpty() ->
        "Set storePassword and keyPassword in android/key.properties."
    else -> null
}

android {
    namespace = "com.technion.scamurai"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.technion.scamurai"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 29 // RoleManager (default SMS role) needs Android 10+
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (signingError == null) {
                storeFile = uploadKeystore
                storeType = "JKS"
                storePassword = signingProperties.getProperty("storePassword")
                keyAlias = uploadAlias
                keyPassword = signingProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

val verifyUploadSigning = tasks.register("verifyUploadSigning") {
    val error = signingError
    doLast {
        if (error != null) throw GradleException(error)
    }
}

androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        variant.lifecycleTasks.registerPreBuild(verifyUploadSigning)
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
