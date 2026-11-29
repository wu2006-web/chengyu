/// 古诗种子导入管道。
///
/// 用法：
///   dart run tool/import_poems.dart assets/data/poems_c.txt lib/data/seed/poems_c.dart
///
/// 输入为管道分隔文本，每行一首，12 个字段：
///   标题|作者|朝代|难度|诗句|节奏|注释|译文|赏析|意象|情感|名句
/// 诗句内部用 ~ 分隔；名句用 ~ 分隔；节奏用 / 分隔。
///
/// 字段缺失、难度越界、标题重复都会拒绝生成文件，并报告行号。
library;

import 'dart:io';

const List<String> fields = [
  'title', 'author', 'dynasty', 'level', 'lines', 'rhythm',
  'notes', 'translation', 'appreciation', 'imagery', 'emotions', 'famous_lines',
];

void main(List<String> args) {
  if (args.length < 2) {
    stderr.writeln('用法：dart run tool/import_poems.dart <输入.txt> <输出.dart>');
    exitCode = 2;
    return;
  }
  final input = File(args[0]);
  if (!input.existsSync()) {
    stderr.writeln('找不到输入文件：${input.path}');
    exitCode = 2;
    return;
  }
  final raw = input.readAsStringSync();
  final lines = <String>[];
  final titles = <String>{};
  var errors = 0;

  final rawLines = raw.split('\n');
  for (var li = 0; li < rawLines.length; li++) {
    final t = rawLines[li].trim();
    if (t.isEmpty || t.startsWith('#')) continue;
    final p = t.split('|');
    if (p.length != fields.length) {
      stderr.writeln(
          '跳过：第 ${li + 1} 行字段数为 ${p.length}（应为 ${fields.length}）：${p.first}');
      errors++;
      continue;
    }
    final title = p[0].trim();
    final level = int.tryParse(p[3].trim()) ?? 0;
    if (level < 1 || level > 4) {
      stderr.writeln('  ✗ [error] $title：难度：必须是 1-4，实际 "${p[3].trim()}"');
      errors++;
      continue;
    }
    if (title.isEmpty || p[1].trim().isEmpty) {
      stderr.writeln('  ✗ [error] 第 ${li + 1} 行：标题与作者不能为空');
      errors++;
      continue;
    }
    if (!titles.add(title)) {
      stderr.writeln('  ✗ [error] $title：标题重复');
      errors++;
      continue;
    }
    if (p[4].trim().isEmpty || p[6].trim().isEmpty || p[7].trim().isEmpty) {
      stderr.writeln('  ✗ [error] $title：诗句、注释、译文不能为空');
      errors++;
      continue;
    }
    lines.add(t);
  }

  stderr.writeln('共检查 ${lines.length + errors} 条，发现 $errors 个错误');
  if (errors > 0) {
    stderr.writeln('存在错误，未生成文件');
    exitCode = 1;
    return;
  }

  final out = File(args[1]);
  out.parent.createSync(recursive: true);
  final sb = StringBuffer()
    ..writeln('/// 古诗种子数据（由 tool/import_poems.dart 生成，请勿手工修改）。')
    ..writeln('///')
    ..writeln('/// 字段以 | 分隔，诗句以 ~ 分隔。')
    ..writeln('library;')
    ..writeln()
    ..writeln('const String ${_constName(out.path)} = \'\'\'')
    ..writeln(lines.join('\n'))
    ..writeln("''';");
  out.writeAsStringSync(sb.toString());
  stdout.writeln('已生成 ${out.path}（${lines.length} 首）');
}

String _constName(String path) {
  final name = path.split(RegExp(r'[/\\]')).last.replaceAll('.dart', '');
  // poems_c -> seedPoemsCRows；poems_d -> seedPoemsDRows
  final suffix = name.startsWith('poems_')
      ? name.substring('poems_'.length)
      : name;
  final head = suffix.isEmpty
      ? ''
      : suffix[0].toUpperCase() + suffix.substring(1);
  return 'seedPoems${head}Rows';
}