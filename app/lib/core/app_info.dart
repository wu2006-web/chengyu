/// 应用元信息：名称、作者、版本、构建时间。
///
/// 构建时间通过编译期常量注入（build.gradle.kts 里 -PBUILD_TIME=...），
/// 改版本号或作者只需改这一处。
library;

/// 编译期注入的构建时间（毫秒时间戳），未注入时回退到空串
const String kBuildTimeMs = String.fromEnvironment('BUILD_TIME_MS');

/// 编译期注入的版本号（来自 pubspec.yaml）
const String kAppVersion = String.fromEnvironment('APP_VERSION');

/// 编译期注入的构建号
const String kAppBuild = String.fromEnvironment('APP_BUILD');

class AppInfo {
  const AppInfo._();

  /// 应用名
  static const String name = '字有成语';

  /// 英文名
  static const String englishName = 'Ziyou Chengyu';

  /// 副标题
  static const String subtitle = '每天十分钟，把成语和古诗真正记住';

  /// 作者 / 开发者
  static const String author = '红星闪闪';

  /// 版权方
  static const String copyright = '© 2026 红星闪闪';

  /// 联系方式（留空则不显示）
  static const String contact = '421611347@qq.com';

  /// 应用版本（与 pubspec.yaml 的 version 一致，由构建脚本注入）
  /// 回退值必须与 pubspec.yaml 同步 —— test/app_info_test.dart 会校验这一点，
  /// 避免出现「关于页写的版本与实际安装包不一致」。
  static String get version => kAppVersion.isEmpty ? '2.10.0' : kAppVersion;

  /// 构建号
  static String get buildNumber => kAppBuild.isEmpty ? '21' : kAppBuild;

  /// 一句话介绍
  static const String description = '''
完全离线的成语与古诗学习工具：
· 间隔重复复习，把生词记得更牢
· 每日自测 80 分及格，不及格自动加强
· 近义反义成对记忆，配合五种练习玩法
· 多孩子档案独立记录，数据只存在本机
''';

  /// 隐私说明（离线应用，无网络权限）
  static const String privacy = '''
本应用不联网、不申请网络权限、不收集任何个人信息。
学习记录、打卡数据、错题本全部保存在本机应用中；
卸载应用即全部清除，不会上传到任何服务器。
''';

  /// 技术栈致谢
  static const List<Map<String, String>> credits = [
    {'name': 'Flutter', 'desc': '跨平台界面框架'},
    {'name': 'SQLite (sqflite)', 'desc': '本地数据存储'},
    {'name': 'provider', 'desc': '状态管理'},
    {'name': 'flutter_tts', 'desc': '语音朗读'},
    {'name': 'flutter_local_notifications', 'desc': '每日提醒'},
    {'name': 'share_plus / file_picker / archive / audioplayers', 'desc': '周报分享、语音包导入与播放'},
  ];

  /// 授权许可
  static const String license = '''
本应用内容与图标均为原创：

· 成语的释义、例句、记忆故事、画面关键词，以及古诗的译文、注释与赏析，
  均为本应用自行编写，未复制任何商业出版物；
· 出处引用的古籍原文与唐诗宋词原文属公有领域；
· 应用图标由代码以矢量笔画绘制，未使用任何字体文件，不涉及字体版权；
· 应用界面文字使用系统内置开源字体。

本应用不联网、不收集任何个人信息，学习数据仅保存在本机。
''';

  /// 格式化构建时间
  static String get buildTimeText {
    final ms = int.tryParse(kBuildTimeMs);
    if (ms == null || ms <= 0) return '本地开发版';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} '
        '${two(d.hour)}:${two(d.minute)}';
  }

  /// 完整版本号
  static String get fullVersion => 'v$version ($buildNumber)';
}