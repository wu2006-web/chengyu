import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ziyouchengyu/core/app_info.dart';

/// 「关于」页信息的自检。
///
/// 关键点：正式包里版本号由 Gradle 通过 dart-define 注入，
/// 但单元测试环境没有 dart-define，只能读到 AppInfo 里的回退值。
/// 因此这里校验「回退值 == pubspec.yaml 的 version」，
/// 一旦升版时忘记同步，测试立刻失败，不会再出现
/// 「关于页写 1.1.0、实际装的是 2.5.0」这种错位。
void main() {
  group('关于页信息', () {
    test('版本回退值与 pubspec.yaml 一致', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final m = RegExp(r'^version:\s*(\S+)\s*$', multiLine: true)
          .firstMatch(pubspec);
      expect(m, isNotNull, reason: 'pubspec.yaml 里找不到 version 字段');
      final parts = m!.group(1)!.split('+');
      expect(parts.length, 2, reason: 'version 应为 "x.y.z+build" 格式');
      expect(AppInfo.version, parts[0]);
      expect(AppInfo.buildNumber, parts[1]);
    });

    test('作者与联系方式已填写', () {
      expect(AppInfo.author.trim(), isNotEmpty);
      expect(AppInfo.author, isNot(contains('待定')));
      expect(AppInfo.author, isNot(contains('开发组')));
      expect(AppInfo.contact.trim(), isNotEmpty);
      expect(AppInfo.contact, contains('@'));
    });

    test('版权信息与作者一致', () {
      expect(AppInfo.copyright, contains(AppInfo.author));
    });

    test('完整版本号含版本与构建号', () {
      final full = AppInfo.fullVersion;
      expect(full, contains(AppInfo.version));
      expect(full, contains(AppInfo.buildNumber));
    });

    test('隐私说明强调不联网与不收集信息', () {
      expect(AppInfo.privacy, contains('不联网'));
      expect(AppInfo.privacy, contains('不收集'));
    });
  });
}
