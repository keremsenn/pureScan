import java.net.URI
import java.security.MessageDigest

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val pdfiumRelease = "chromium/7202"
val pdfiumArchives = mapOf(
    "arm64-v8a" to ("android-arm64" to "09efe62016209f6456c201591e14dcdf6c222b41b3d157f5f41df2ee4ce40b1b"),
    "armeabi-v7a" to ("android-arm" to "67d783faea256ea6c3bc7f8eedeafe4218d9cebe597fb6d75b42c6ed271e5554"),
    "x86_64" to ("android-x64" to "d16754427c72a056c7431ca707abf6ff07ff4625168e11d9220deb77ee3ce88e"),
)
val pdfiumDir = layout.buildDirectory.dir("pdfium/${pdfiumRelease.replace('/', '_')}")
val pdfiumJniLibs = pdfiumDir.map { it.dir("jniLibs") }

val preparePdfium by tasks.registering {
    outputs.dir(pdfiumJniLibs)
    doLast {
        val root = pdfiumDir.get().asFile
        pdfiumArchives.forEach { (abi, archive) ->
            val (name, expectedSha) = archive
            val target = File(pdfiumJniLibs.get().asFile, "$abi/libpdfium.so")
            if (target.exists()) return@forEach
            val tgz = File(root, "pdfium-$name.tgz")
            if (!tgz.exists()) {
                root.mkdirs()
                val url = "https://github.com/bblanchon/pdfium-binaries/releases/download/" +
                    pdfiumRelease.replace("/", "%2F") + "/pdfium-$name.tgz"
                URI(url).toURL().openStream().use { input ->
                    tgz.outputStream().use { input.copyTo(it) }
                }
            }
            val actualSha = MessageDigest.getInstance("SHA-256")
                .digest(tgz.readBytes())
                .joinToString("") { "%02x".format(it) }
            if (actualSha != expectedSha) {
                tgz.delete()
                throw GradleException("PDFium arşivi doğrulanamadı ($name): beklenmeyen SHA-256.")
            }
            target.parentFile.mkdirs()
            val lib = project.tarTree(project.resources.gzip(tgz)).matching { include("lib/libpdfium.so") }.singleFile
            lib.copyTo(target, overwrite = true)
        }
    }
}

android {
    namespace = "com.purescan.pure_scan"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.purescan.pure_scan"
        minSdk = 23
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    sourceSets {
        getByName("main").jniLibs.srcDir(pdfiumJniLibs)
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

dependencies {
    implementation("com.tom-roush:pdfbox-android:2.0.27.0")
    implementation("com.google.android.gms:play-services-mlkit-document-scanner:16.0.0")
}

tasks.named("preBuild") { dependsOn(preparePdfium) }

flutter {
    source = "../.."
}
