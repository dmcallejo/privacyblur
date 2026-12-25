import com.android.build.api.variant.FilterConfiguration.FilterType.ABI
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "com.dmcallejo.privacyblur"
    // permission_handler_android needs API 37; compileSdk is backward compatible.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        resValues = true
    }

    flavorDimensions += "flavor-type"
    productFlavors {
        create("foss") {
            dimension = "flavor-type"
            applicationId = "com.dmcallejo.privacyblur"
            resValue("string", "app_name", "PrivacyBlur Revived FOSS")
        }
        create("full") {
            dimension = "flavor-type"
            applicationId = "com.dmcallejo.privacyblur"
            versionNameSuffix = "-full"
            resValue("string", "app_name", "PrivacyBlur Revived")
        }
    }

    // Google Play dependency metadata is an encrypted block that F-Droid rejects.
    dependenciesInfo {
        includeInApk = false
        includeInBundle = false
    }

    lint {
        disable += "InvalidPackage"
        checkReleaseBuilds = false
    }

    defaultConfig {
        applicationId = "com.dmcallejo.privacyblur"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String?
                keyPassword = keystoreProperties["keyPassword"] as String?
                storeFile = (keystoreProperties["storeFile"] as String?)?.let { file(it) }
                storePassword = keystoreProperties["storePassword"] as String?
            }
        }
    }

    // Release key when key.properties exists, otherwise the debug key so release
    // builds still work locally. PRIVACYBLUR_UNSIGNED leaves the APK unsigned,
    // for the release workflow, which signs it in a separate job.
    val releaseSigning = when {
        System.getenv("PRIVACYBLUR_UNSIGNED") == "true" -> null
        keystorePropertiesFile.exists() -> signingConfigs.getByName("release")
        else -> signingConfigs.getByName("debug")
    }

    buildTypes {
        release {
            // F-Droid's build server deletes this line to get an unsigned APK. It only
            // recognises a single word after the equals sign, so keep it that way.
            signingConfig = releaseSigning
            // The git revision AGP would embed is missing in F-Droid's builds,
            // which would make them differ from the published APKs.
            vcsInfo.include = false
        }
    }
}

// One version code per ABI for `--split-per-abi` builds: 43 gives 431, 432 and 433.
// F-Droid orders versions by code, so all APKs of a release must sort together,
// which Flutter's default (ABI * 1000 + code) does not do. The F-Droid recipe
// (VercodeOperation) relies on these numbers.
val baseVersionCode = flutter.versionCode
androidComponents {
    onVariants { variant ->
        variant.outputs.forEach { output ->
            val abiDigit = when (output.filters.find { it.filterType == ABI }?.identifier) {
                "armeabi-v7a" -> 1
                "arm64-v8a" -> 2
                "x86_64" -> 3
                else -> null
            }
            if (abiDigit != null) {
                output.versionCode.set(baseVersionCode * 10 + abiDigit)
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

dependencies {
    // Face detection is only part of the "full" flavor (not FOSS).
    "fullImplementation"("com.google.mlkit:face-detection:16.1.1")
}
