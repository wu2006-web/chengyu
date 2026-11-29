/// 导出库外近义/反义词候选： dart run tool/relations.dart
library;

import 'dart:io';

import 'package:ziyouchengyu/data/seed/loader.dart';

void main() {
  final idioms = loadSeedIdioms();
  final byText = <String>{};
  for (final i in idioms) {
    byText.add(i['text'] as String);
  }

  final syn = <String, Set<String>>{};
  final ant = <String, Set<String>>{};
  for (final i in idioms) {
    final text = i['text'] as String;
    for (final raw in ((i['synonyms'] as String?) ?? '').split(',')) {
      final w = raw.trim();
      if (w.isEmpty || byText.contains(w)) continue;
      syn.putIfAbsent(w, () => <String>{}).add(text);
    }
    for (final raw in ((i['antonyms'] as String?) ?? '').split(',')) {
      final w = raw.trim();
      if (w.isEmpty || byText.contains(w)) continue;
      ant.putIfAbsent(w, () => <String>{}).add(text);
    }
  }

  stdout.writeln('=== 库外近义词候选（被引用的库内词） ===');
  final sk = syn.keys.toList()..sort();
  for (final k in sk) {
    stdout.writeln('$k  <-  ${syn[k]!.join("、")}');
  }
  stdout.writeln('');
  stdout.writeln('=== 库外反义词候选 ===');
  final ak = ant.keys.toList()..sort();
  for (final k in ak) {
    stdout.writeln('$k  <-  ${ant[k]!.join("、")}');
  }
}