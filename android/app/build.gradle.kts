import java.io.File
import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.hihusky.gotit"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.hihusky.gotit"
        // Android 8.0+ is the supported mobile baseline.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "env"

    productFlavors {
        create("dev") {
            dimension = "env"
            applicationIdSuffix = ".dev"
            versionNameSuffix = "-dev"
            manifestPlaceholders["appName"] = "GotIt Dev"
            // Dev builds always share the debug signing certificate so
            // `flutter run --flavor dev` and `flutter build apk --flavor dev`
            // can be installed interchangeably on development devices without
            // needing production release secrets.
            signingConfig = signingConfigs.getByName("debug")
        }
        create("prod") {
            dimension = "env"
            manifestPlaceholders["appName"] = "GotIt"
            // The local release tool binds the signed APK to the source commit.
            manifestPlaceholders["gotitRevision"] =
                providers.environmentVariable("GOTIT_RELEASE_REVISION").orElse("local").get()
        }
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // Never fall back to the debug certificate for prod. Prod release
            // tasks are validated below and fail when signing material is absent.
            isDebuggable = false
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
            if (keystorePropertiesFile.exists()) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

androidComponents {
    onVariants(selector().withFlavor("env" to "dev")) { variant ->
        variant.signingConfig.setConfig(android.signingConfigs.getByName("debug"))
    }
}

val repoRootDir = project.file("../..").canonicalFile

fun matchesFlutterTarget(actualTarget: String, expectedRelativePath: String): Boolean {
    val expectedFile = File(repoRootDir, expectedRelativePath).canonicalFile
    val candidate = File(actualTarget)
    val resolvedFile = if (candidate.isAbsolute) {
        candidate.canonicalFile
    } else {
        File(repoRootDir, actualTarget).canonicalFile
    }
    return resolvedFile == expectedFile
}

fun isIntegrationTestTarget(actualTarget: String, debug: Boolean): Boolean {
    val integrationDir = File(repoRootDir, "integration_test").canonicalFile
    val candidate = File(actualTarget)
    val resolvedFile = if (candidate.isAbsolute) {
        candidate.canonicalFile
    } else {
        File(repoRootDir, actualTarget).canonicalFile
    }
    // Flutter test wraps each device suite in a generated Dart entrypoint.
    // Only the debug dev variant can build this exact listener path.
    if (debug && resolvedFile.parentFile == File(repoRootDir, "build/test").canonicalFile &&
        Regex("""listener_[0-9]+\.dart""").matches(resolvedFile.name)
    ) {
        return true
    }
    val rootPrefix = integrationDir.path + File.separator
    return resolvedFile.path.startsWith(rootPrefix) && resolvedFile.name.endsWith(".dart")
}

// Fail production release packaging explicitly and enforce strict flavor <->
// Dart entrypoint matching so dev code can never enter a prod artifact.
tasks.configureEach {
    if (name == "assembleProdRelease" || name == "bundleProdRelease" || name == "packageProdRelease") {
        doFirst {
            if (!keystorePropertiesFile.exists()) {
                throw GradleException(
                    "Production release signing is not configured. Create android/key.properties " +
                        "from android/key.properties.example and provide a private keystore."
                )
            }
        }
    }
    if (name.startsWith("compileFlutterBuildDev")) {
        doFirst {
            val target = project.findProperty("target")?.toString()
                ?: flutter.target
                ?: "lib/main.dart"
            val allowIntegrationTarget = !name.endsWith("Release") &&
                isIntegrationTestTarget(target, debug = name == "compileFlutterBuildDevDebug")
            if (!matchesFlutterTarget(target, "lib/main_dev.dart") && !allowIntegrationTarget) {
                throw GradleException(
                    "The dev flavor must be built with '-t lib/main_dev.dart' (got '$target')."
                )
            }
        }
    }
    if (name.startsWith("compileFlutterBuildProd")) {
        doFirst {
            val target = project.findProperty("target")?.toString()
                ?: flutter.target
                ?: "lib/main.dart"
            if (!matchesFlutterTarget(target, "lib/main_prod.dart")) {
                throw GradleException(
                    "The prod flavor must be built with '-t lib/main_prod.dart' (got '$target')."
                )
            }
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
