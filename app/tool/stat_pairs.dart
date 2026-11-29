/// 统计库内互指的近义对与反义对： dart run tool/stat_pairs.dart
library;

import 'dart:io';

import 'package:ziyouchengyu/data/seed/loader.dart';

void main() {
  final idioms = loadSeedIdioms();
  final byText = <String, Map<String, Object?>>{};
  for (final i in idioms) {
    byText[i['text'] as String] = i;
  }

  final syn = <String>[];
  final ant = <String>[];
  for (final i in idioms) {
    final text = i['text'] as String;
    for (final raw in ((i['synonyms'] as String?) ?? '').split(RegExp(r'[,，、]'))) {
      final w = raw.trim();
      if (w.isEmpty || !byText.containsKey(w)) continue;
      final back = ((byText[w]!['synonyms'] as String?) ?? '').split(RegExp(r'[,，、]')).map((e) => e.trim()).toSet();
      if (!back.contains(text)) continue;
      final pair = text.compareTo(w) <= 0 ? '$text ≈ $w' : '$w ≈ $text';
      if (!syn.contains(pair)) syn.add(pair);
    }
    for (final raw in ((i['antonyms'] as String?) ?? '').split(RegExp(r'[,，、]'))) {
      final w = raw.trim();
      if (w.isEmpty || !byText.containsKey(w)) continue;
      final back = ((byText[w]!['antonyms'] as String?) ?? '').split(RegExp(r'[,，、]')).map((e) => e.trim()).toSet();
      if (!back.contains(text)) continue;
      final pair = text.compareTo(w) <= 0 ? '$text ↔ $w' : '$w ↔ $text';
      if (!ant.contains(pair)) ant.add(pair);
    }
  }

  stdout.writeln('库内成语：${idioms.length} 条');
  stdout.writeln('互为近义的对：${syn.length}');
  for (final p in syn) {
    stdout.writeln('  $p');
  }
  stdout.writeln('互为反义的对：${ant.length}');
  for (final p in ant) {
    stdout.writeln('  $p');
  }
}