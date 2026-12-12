/// 为成语词表自动补全拼音列。
///
/// 用法：
///   dart run tool/fill_pinyin.dart 输入.txt 输出.txt
///
/// 输入格式（每行一条）：
///   词条|释义|难度[|近义词|反义词]
///   或已含拼音的完整格式（则原样透传）
///
/// 输出格式：词条|拼音|释义|难度|近义词|反义词
///
/// 拼音由 `pinyin` 包按字生成，音节数必然等于字数，
/// 从根上避免「拼音音节数与字数不一致」导致整批内容被校验拦截。
library;

import 'dart:io';

import 'package:ziyouchengyu/core/pinyin_util.dart';

void main(List<String> args) {
  if (args.length < 2) {
    stderr.writeln('用法：dart run tool/fill_pinyin.dart <输入.txt> <输出.txt>');
    exitCode = 2;
    return;
  }
  final src = File(args[0]);
  if (!src.existsSync()) {
    stderr.writeln('找不到输入文件：${args[0]}');
    exitCode = 2;
    return;
  }

  final out = StringBuffer();
  var count = 0;
  var skipped = 0;
  for (final raw in src.readAsLinesSync()) {
    final t = raw.trim();
    if (t.isEmpty || t.startsWith('#')) {
      out.writeln(raw);
      continue;
    }
    final p = t.split('|').map((e) => e.trim()).toList();

    // 已有拼音（6 字段：词条|拼音|释义|难度|近义|反义）则直接透传
    if (p.length >= 6 && p[1].contains(' ')) {
      out.writeln(p.take(6).join('|'));
      count++;
      continue;
    }

    if (p.length < 3) {
      stderr.writeln('跳过（字段不足 3）：$t');
      skipped++;
      continue;
    }

    final word = p[0];
    final meaning = p[1];
    final level = p[2];
    final syn = p.length > 3 ? p[3] : '';
    final ant = p.length > 4 ? p[4] : '';

    final py = pinyinWithTone(word);
    if (py.isEmpty) {
      stderr.writeln('跳过（无法转拼音）：$word');
      skipped++;
      continue;
    }
    final syllables = py.split(' ').where((e) => e.isNotEmpty).length;
    if (syllables != word.split('').length) {
      stderr.writeln('跳过（音节数不符 $syllables/${word.split('').length}）：$word');
      skipped++;
      continue;
    }

    out.writeln([word, py, meaning, level, syn, ant].join('|'));
    count++;
  }

  File(args[1]).writeAsStringSync(out.toString());
  stdout.writeln('已生成 ${args[1]}（$count 条，跳过 $skipped 条）');
}
