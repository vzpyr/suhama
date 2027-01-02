import java.net.URI
import java.util.zip.ZipInputStream

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val ncnnVersion = "20261020"
val ncnnZipName = "ncnn-$ncnnVersion-android-vulkan-shared.zip"
val ncnnUrl = "https://github.com/Tencent/ncnn/releases/download/$ncnnVersion/$ncnnZipName"
val ncnnRootDir = layout.buildDirectory.dir("ncnn").get().asFile
val ncnnDir = File(ncnnRootDir, "ncnn-$ncnnVersion-android-vulkan-shared")
val ncnnJniLibsDir = File(ncnnRootDir, "jniLibs")

val downloadNcnn by tasks.registering {
    outputs.dir(ncnnDir)
    outputs.dir(ncnnJniLibsDir)
    doLast {
        val marker = File(ncnnDir, "arm64-v8a/lib/cmake/ncnn/ncnnConfig.cmake")
        val soMarker = File(ncnnJniLibsDir, "arm64-v8a/libncnn.so")
        if (marker.exists() && soMarker.exists()) {
            return@doLast
        }
        ncnnRootDir.mkdirs()
        val zipFile = File(ncnnRootDir, ncnnZipName)
        if (!zipFile.exists() || zipFile.length() == 0L) {
            URI(ncnnUrl).toURL().openStream().use { input ->
                zipFile.outputStream().use { output -> input.copyTo(output) }
            }
        }
        ZipInputStream(zipFile.inputStream().buffered()).use { zip ->
            var entry = zip.nextEntry
            while (entry != null) {
                val outFile = File(ncnnRootDir, entry.name)
                if (!outFile.canonicalPath.startsWith(ncnnRootDir.canonicalPath)) {
                    throw SecurityException("Blocked zip slip entry: ${entry.name}")
                }
                if (entry.isDirectory) {
                    outFile.mkdirs()
                } else {
                    outFile.parentFile?.mkdirs()
                    outFile.outputStream().use { output -> zip.copyTo(output) }
                }
                zip.closeEntry()
                entry = zip.nextEntry
            }
        }
        zipFile.delete()
        listOf("arm64-v8a", "armeabi-v7a").forEach { abi ->
            val srcSo = File(ncnnDir, "$abi/lib/libncnn.so")
            val dstSo = File(ncnnJniLibsDir, "$abi/libncnn.so")
            if (srcSo.exists()) {
                dstSo.parentFile?.mkdirs()
                srcSo.copyTo(dstSo, overwrite = true)
            }
        }
    }
}

tasks.named("preBuild") {
    dependsOn(downloadNcnn)
}

android {
    namespace = "com.vzpyr.suhama"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    packaging {
        jniLibs {
            useLegacyPackaging = true
            excludes += "**/libVkLayer_khronos_validation.so"
        }
    }

    defaultConfig {
        applicationId = "com.vzpyr.suhama"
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
        externalNativeBuild {
            cmake {
                arguments += listOf(
                    "-DNCNN_DIR=${ncnnDir.absolutePath}",
                    "-DANDROID_STL=c++_shared",
                )
            }
        }
    }

    sourceSets {
        getByName("main") {
            jniLibs.srcDir(ncnnJniLibsDir)
        }
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }
    }

    signingConfigs {
        create("release") {
            val keystoreFile = System.getenv("KEYSTORE_FILE")
            if (!keystoreFile.isNullOrBlank()) {
                storeFile = file(keystoreFile)
            }
            storePassword = System.getenv("KEYSTORE_PASSWORD")
            keyAlias = System.getenv("KEY_ALIAS")
            keyPassword = System.getenv("KEY_PASSWORD")
            storeType = "PKCS12"
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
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
