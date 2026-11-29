/// 统计种子内容条数：dart run tool/stats.dart
library;

import 'dart:io';

import 'package:ziyouchengyu/data/seed/loader.dart';

void main() {
  final idioms = loadSeedIdioms();
  final poems = loadSeedPoems();
  final byLevel = <int, int>{};
  for (final i in idioms) {
    final lv = (i['level'] as int?) ?? 0;
    byLevel[lv] = (byLevel[lv] ?? 0) + 1;
  }
  stdout.writeln('成语总数：${idioms.length}');
  for (final e in byLevel.entries.toList()..sort((a, b) => a.key.compareTo(b.key))) {
    stdout.writeln('  L${e.key}: ${e.value} 条');
  }
  stdout.writeln('古诗总数：${poems.length}');
}