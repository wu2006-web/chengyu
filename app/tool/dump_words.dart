/// 导出现有全部词条，供写新批次时避重：dart run tool/dump_words.dart
library;

import 'dart:io';

import 'package:ziyouchengyu/data/seed/loader.dart';

void main() {
  final words = loadSeedIdioms().map((e) => e['text'] as String).toList()..sort();
  final out = File('assets/data/_existing_words.txt');
  out.writeAsStringSync(words.join('\n'));
  stdout.writeln('已导出 ${words.length} 个词条到 ${out.path}');
}