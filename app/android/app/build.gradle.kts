import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.ziyou.ziyouchengyu"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    // release 构建不跑 lint：lint 的中间产物（lint-cache/*.jar）在 Windows 上
    // 常被杀毒/索引服务占用，导致构建随机失败（FileSystemException: 另一个
    // 程序正在使用此文件）。静态检查已由 flutter analyze 覆盖，
    // release 阶段没必要再跑一遍。
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }

    compileOptions {
        // flutter_local_notifications 需要 core library desugaring
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    dependencies {
        coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    }

    // 通过 -PabiFilters=arm64-v8a 可只打包指定 ABI（体积可降到约 1/3）
    val abiFiltersProp = (project.findProperty("abiFilters") as String?)
        ?.split(",")?.map { it.trim() }?.filter { it.isNotEmpty() }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.ziyou.ziyouchengyu"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // 版本号直接取自 pubspec.yaml。
        // 不用 flutter.versionCode：它来自 local.properties，而 local.properties
        // 不参与 Gradle task 的输入追踪，改了版本号不会触发重新打包，
        // 结果是"改了版本却仍打出旧包"。pubspec 变化会改变 manifest 输入，必然重打包。
        val pubspecVersion = rootProject.file("../pubspec.yaml")
            .readLines()
            .first { it.trimStart().startsWith("version:") }
            .substringAfter(":")
            .trim()
        versionCode = pubspecVersion.substringAfter("+").toInt()
        versionName = pubspecVersion.substringBefore("+")
    }

    // 只保留指定 ABI 的原生库（Flutter 插件会自行设置 abiFilters，这里用 excludes 兜底剔除）
    packaging {
        jniLibs {
            if (abiFiltersProp != null && abiFiltersProp.isNotEmpty()) {
                val keep = abiFiltersProp.map { "lib/$it/" }
                val allAbi = listOf("lib/arm64-v8a/", "lib/armeabi-v7a/", "lib/x86_64/")
                excludes += allAbi
                    .filter { dir -> keep.none { dir.startsWith(it) } }
                    .map { dir -> "$dir*.so" }
            }
        }
    }

    // 正式签名配置：读取 android/key.properties
    signingConfigs {
        create("release") {
            val props = Properties()
            val keyFile = rootProject.file("key.properties")
            if (keyFile.exists()) {
                props.load(keyFile.inputStream())
                storeFile = file(props.getProperty("storeFile"))
                storePassword = props.getProperty("storePassword")
                keyAlias = props.getProperty("keyAlias")
                keyPassword = props.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = false
            isShrinkResources = false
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

    // 说明：版本号与构建时间通过 Gradle 属性 / flutter --dart-define 注入
    // （FlutterPlugin 读取的是 project.findProperty("dart-defines")，
    //   它不是 flutter{} 块的属性，写在这里无效且会导致脚本编译失败）。
    // 注入值由构建脚本 build_final.ps1 统一传入，保证两处一致。
}
