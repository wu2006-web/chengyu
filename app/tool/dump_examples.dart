/// 导出「模板例句」条目清单，供人工替换：
///   dart run tool/dump_examples.dart
///
/// 模板特征：例句含「这正是「…的意思」或「用「…」来形容最贴切」等自动生成句式。
library;

import 'dart:io';

import 'package:ziyouchengyu/data/seed/loader.dart';

void main() {
  final rows = loadSeedIdioms()
      .where((e) {
        final ex = (e['example1'] as String?) ?? '';
        return ex.contains('这正是「') || ex.contains('来形容最贴切');
      })
      .toList()
    ..sort((a, b) {
      final l = (a['level'] as int).compareTo(b['level'] as int);
      return l != 0 ? l : (a['text'] as String).compareTo(b['text'] as String);
    });
  final out = File('assets/data/_template_examples.txt');
  out.writeAsStringSync(rows
      .map((e) => '${e['text']}|${e['level']}|${e['meaning']}')
      .join('\n'));
  final byLevel = <int, int>{};
  for (final e in rows) {
    byLevel[e['level'] as int] = (byLevel[e['level'] as int] ?? 0) + 1;
  }
  stdout.writeln('模板例句条目：${rows.length} 条');
  byLevel.forEach((k, v) => stdout.writeln('  L$k: $v 条'));
  stdout.writeln('已导出到 ${out.path}');
}