/// 成语内容导入管道（离线内容生产工具）。
///
/// 用法：
///   dart run tool/import_idioms.dart 输入.json 输出.dart
///
/// 输入 JSON 为数组，每个元素包含以下字段：
///   text, pinyin, meaning, source_quote, source_book, example1, example2,
///   synonyms, antonyms, tone, scenario, tip, level, story, keywords, person, theme_ids
///
/// 输出为管道分隔的 Dart 行数据文件，可直接放入 lib/data/seed/ 并在
/// loader.dart 中挂载。导入前会自动跑一遍字段校验，有错误则拒绝生成。
library;

import 'dart:convert';
import 'dart:io';

import 'package:ziyouchengyu/core/validate.dart';

const List<String> fields = [
  'text', 'pinyin', 'meaning', 'source_quote', 'source_book', 'example1',
  'example2', 'synonyms', 'antonyms', 'tone', 'scenario', 'tip', 'level',
  'story', 'keywords', 'person', 'theme_ids',
];

void main(List<String> args) {
  if (args.length < 2) {
    stderr.writeln('用法：dart run tool/import_idioms.dart <input.json> <output.dart>');
    exitCode = 2;
    return;
  }
  final input = File(args[0]);
  if (!input.existsSync()) {
    stderr.writeln('找不到输入文件：${args[0]}');
    exitCode = 2;
    return;
  }
  final raw = input.readAsStringSync();
  final isText = input.path.toLowerCase().endsWith('.txt');
  final List<Map<String, Object?>> rows = [];
  if (isText) {
    // 管道分隔文本格式：每行一条，字段顺序同 fields
    final rawLines = raw.split('\n');
    for (var li = 0; li < rawLines.length; li++) {
      final line = rawLines[li];
      final t = line.trim();
      if (t.isEmpty || t.startsWith('#')) continue;
      final parts = t.split('|');
      if (parts.length != fields.length) {
        stderr.writeln('跳过：第 ${li + 1} 行字段数为 ${parts.length}'
            '（应为 ${fields.length}）：${parts.first}');
        continue;
      }
      final m = <String, Object?>{};
      for (var i = 0; i < fields.length; i++) {
        m[fields[i]] = parts[i].trim();
      }
      m['level'] = int.tryParse(m['level'].toString()) ?? 1;
      rows.add(m);
    }
  } else {
  final decoded = jsonDecode(raw);
  if (decoded is! List) {
    stderr.writeln('输入必须是 JSON 数组');
    exitCode = 2;
    return;
  }

  final rows = <Map<String, Object?>>[];
  for (final item in decoded) {
    if (item is! Map) continue;
    final m = <String, Object?>{};
    for (final f in fields) {
      m[f] = item[f]?.toString() ?? '';
    }
    m['level'] = int.tryParse(m['level'].toString()) ?? 1;
    rows.add(m);
  }

  }

  final report = DataValidator.validateIdioms(rows);
  stdout.writeln(report.summary);
  for (final e in report.errors) {
    stdout.writeln('  ✗ $e');
  }
  for (final w in report.warnings.take(20)) {
    stdout.writeln('  ! $w');
  }
  if (!report.ok) {
    stderr.writeln('存在错误，未生成输出文件。请修正后重试。');
    exitCode = 1;
    return;
  }

  final base = args[1].split(RegExp(r'[/\\]')).last.replaceAll('.dart', '');
  final varName =
      'seedIdioms_${base.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_')}Rows';
  final buffer = StringBuffer()
    ..writeln('// ignore_for_file: constant_identifier_names')
    ..writeln('/// 由 tool/import_idioms.dart 自动生成，请勿手工修改。')
    ..writeln('library;')
    ..writeln()
    ..writeln("const String $varName = '''");
  for (final r in rows) {
    buffer.writeln(fields.map((f) => (r[f] ?? '').toString().replaceAll('|', '/')).join('|'));
  }
  buffer.writeln("''';");

  File(args[1]).writeAsStringSync(buffer.toString());
  stdout.writeln('已生成 ${args[1]}（${rows.length} 条）');
  stdout.writeln('请在 lib/data/seed/loader.dart 中挂载该文件。');
}