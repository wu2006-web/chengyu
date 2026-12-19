---
description: 出包与发版流程——构建前置、dart-defines 注入、产物校验清单、dist/ 目录规则。执行 flutter build、gradlew assembleRelease、打包、升版本号、准备交付时参考
alwaysApply: false
enabled: true
---

# 出包与发版

> **出包前先读 `docs/03-构建与出包说明.md`**——那里有 11 个踩过的坑，本文是速查版，不是替代品。

---

## 1. 铁律

1. **「构建 exit=0」≠ 产物正确。** 出包后必须 `aapt2 dump badging` 核 `versionCode` / `versionName`。
   本项目在配置缓存、`local.properties`、task input 追踪上连续栽了三次，都是「构建成功但包是旧的」。
2. **`flutter build` 与 `gradlew` 写同一个输出路径**，后建的覆盖先建的。
   要同时产出 arm64 单架构包和三架构通用包，**必须分两次构建并立即归档**。
3. **升版本号要改四处**，漏一处就错位：

   | 位置 | 改什么 |
   |---|---|
   | `app/pubspec.yaml` | `version: x.y.z+build` |
   | `app/lib/core/app_info.dart` | 回退值 `version` 与 `buildNumber`（`app_info_test.dart` 校验两者一致） |
   | `app/android/local.properties` | `flutter.versionName` / `flutter.versionCode`（`flutter clean` 不会清它） |
   | 构建参数 | dart-defines 的 `APP_VERSION` / `APP_BUILD` / `BUILD_TIME_MS` |

---

## 2. 构建前必备步骤

```bash
cd app
flutter clean
# 再删配置缓存与 .dart_tool（flutter clean 不清这两个）
rm -rf android/.gradle .dart_tool
flutter pub get
```

再把 `pubspec.yaml` 里的版本同步进 `android/local.properties`（见上表）。

> Gradle wrapper 的 `distributionUrl` 必须保持 `gradle-8.11.1-all`（本机有完整缓存）。
> 改成未缓存的版本会卡在下载发行包上，表现为「构建很慢但 CPU 占用为 0」。

---

## 3. dart-defines 注入

「关于」页的版本号与构建时间靠它注入。**Gradle 链路与 flutter 工具链路写法不同**，两边都要给。

```powershell
function B64([string]$s) { [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($s)) }
$ts = [DateTimeOffset]::Now.ToUnixTimeMilliseconds()   # 两个包必须用同一个
$defines = (B64 "APP_VERSION=2.11.0") + ',' + (B64 "APP_BUILD=23") + ',' + (B64 "BUILD_TIME_MS=$ts")

# Gradle 链路：base64 三段，逗号连接
& .\gradlew.bat assembleRelease "-PabiFilters=arm64-v8a" "-Ptarget-platform=android-arm64" "-Pdart-defines=$defines" --no-configuration-cache

# flutter 工具链路：工具自己做 base64
flutter build apk --release --dart-define=APP_VERSION=2.11.0 --dart-define=APP_BUILD=23 --dart-define=BUILD_TIME_MS=$ts
```

**坑**：`dart-defines` 不是 `flutter { }` 块的属性，写进去会导致 Kotlin 脚本编译失败（`Unresolved reference: dart`）。

---

## 4. 产物校验清单（逐项实测，不看退出码）

```bash
BT="C:/tools/android-sdk/build-tools/36.0.0"

# 版本号 / 架构 / 权限
"$BT/aapt2.exe" dump badging xxx.apk | grep -E "^package:|native-code|sdkVersion|uses-permission"
#   期望：versionCode=<build> versionName=x.y.z；权限只有 POST_NOTIFICATIONS / VIBRATE /
#   DYNAMIC_RECEIVER_NOT_EXPORTED；**无 android.permission.INTERNET**

# 签名
"$BT/apksigner.bat" verify --print-certs xxx.apk | grep "certificate DN"
#   期望：CN=Ziyou Chengyu

# 对齐
"$BT/zipalign.exe" -c 4 xxx.apk      # 期望无输出、退出码 0
```

**包内内容抽查**（确认是全新编译、不是旧包重打）：

```python
import zipfile
z = zipfile.ZipFile('xxx.apk')
d = z.read('lib/arm64-v8a/libapp.so')
# ASCII 版本串在 AOT 里按 Latin-1 存，直接搜字节；
# 中文串按 UTF-16LE 存且起始偏移可能是奇数，要偏移 0 和 1 各搜一次
print(d.find(b'2.11.0'), d.find(b'<BUILD_TIME_MS>'))
```

期望：能找到新版本串与构建时间戳，**找不到旧版本串**。

---

## 5. `dist/` 目录规则

| 路径 | 是否入库 | 说明 |
|---|---|---|
| `dist/README-交付说明.md` | ✅ 入库 | 唯一需要提交的交付文档，随版本更新 |
| `dist/*.apk` `dist/*.aab` `dist/*.zip` | ❌ 忽略 | 体积大，靠 README 代替 |
| `dist/_stage/` | ❌ 忽略 | 交付包的暂存目录 |

**交付包 zip = `dist/_stage/` 的内容打包**（顶层为 `LICENSE`、`文档/`、`源码/app/`、`签名密钥/`、arm64 安装包）。

打包注意：

- 用 `zipfile` / `Compress-Archive` 时要**包含点文件**（`.dart_tool`、`.idea`、`.metadata`），
  PowerShell 5.1 的 `Compress-Archive` 会漏掉隐藏文件；
- **排除构建缓存**：`app/build`、`app/android/build`、`app/android/.gradle`、
  `app/.dart_tool/flutter_build`、`app/.dart_tool/hooks_runner`。
  实测带上 `.dart_tool/flutter_build` 会让交付包从 16.5 MB 膨胀到 68.3 MB；
- 打包后从 zip 里解出安装包再验一次 `versionCode`，确保交付物本身没问题。

---

## 6. 交付说明要更新什么

`dist/README-交付说明.md` 随版本更新，至少包含：

- 版本号、versionCode、生成时间、正式签名声明
- 安装包清单（文件名 / 实际体积 / 架构）
- 内容规模（成语与古诗的分级条数，用 `dart run tool/stats.dart` 实测）
- **自检结果**：贴实际命令输出（`flutter test` 的真实项数、aapt2 / apksigner / zipalign 结果）
- 本版本新增了什么（新增章节）

体积这类数字要用**实测值**，不要沿用上一版的。

---

## 7. 环境（本机已装好）

| 组件 | 位置 |
|---|---|
| Flutter | `D:\Flutter`（3.44.1 stable） |
| JDK | `C:\tools\jdkroot\jdk-17.0.2`（Temurin 17） |
| Android SDK | `C:\tools\android-sdk` |
| Gradle 缓存 | `D:\.gradle`（`GRADLE_USER_HOME`） |
| 签名密钥 | `C:/tools/ziyou-release.jks` + `app/android/key.properties`（口令不入库） |

> shell 里可能存在**无效的环境变量**（例如 `ANDROID_HOME` 指向不存在的目录）。
> 构建前显式设 `JAVA_HOME`、`ANDROID_HOME`、`ANDROID_SDK_ROOT` 为上表路径。
