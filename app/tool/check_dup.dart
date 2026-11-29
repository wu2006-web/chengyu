/// 检查所有种子源文件的重复词条（含未去重的原始数据）：
///   dart run tool/check_dup.dart
library;

import 'dart:io';

import 'package:ziyouchengyu/data/seed/batch1.dart';
import 'package:ziyouchengyu/data/seed/batch2.dart';
import 'package:ziyouchengyu/data/seed/batch3.dart';
import 'package:ziyouchengyu/data/seed/batch4.dart';
import 'package:ziyouchengyu/data/seed/batch5.dart';
import 'package:ziyouchengyu/data/seed/batch6.dart';
import 'package:ziyouchengyu/data/seed/batch7.dart';
import 'package:ziyouchengyu/data/seed/batch8.dart';
import 'package:ziyouchengyu/data/seed/batch9.dart';
import 'package:ziyouchengyu/data/seed/batch10.dart';
import 'package:ziyouchengyu/data/seed/batch11.dart';
import 'package:ziyouchengyu/data/seed/idioms_l1a.dart';
import 'package:ziyouchengyu/data/seed/idioms_l1b.dart';
import 'package:ziyouchengyu/data/seed/idioms_l1c.dart';
import 'package:ziyouchengyu/data/seed/idioms_l2a.dart';
import 'package:ziyouchengyu/data/seed/idioms_l2b.dart';
import 'package:ziyouchengyu/data/seed/idioms_l3.dart';
import 'package:ziyouchengyu/data/seed/idioms_l4.dart';

void main() {
  final origin = <String, String>{};
  final dup = <String, List<String>>{};

  void take(String text, String from) {
    if (text.isEmpty) return;
    final prev = origin[text];
    if (prev == null) {
      origin[text] = from;
    } else {
      dup.putIfAbsent(text, () => [prev]).add(from);
    }
  }

  void rows(String data, String from) {
    for (final line in data.split('\n')) {
      final t = line.trim();
      if (t.isEmpty) continue;
      take(t.split('|').first, from);
    }
  }

  void maps(List<Map<String, Object?>> data, String from) {
    for (final m in data) {
      take((m['text'] as String?) ?? '', from);
    }
  }

  maps(seedIdiomsL1A, 'idioms_l1a');
  rows(seedIdiomsL1BRows, 'idioms_l1b');
  rows(seedIdiomsL1CRows, 'idioms_l1c');
  rows(seedIdiomsL2ARows, 'idioms_l2a');
  rows(seedIdiomsL2BRows, 'idioms_l2b');
  rows(seedIdiomsL3Rows, 'idioms_l3');
  rows(seedIdiomsL4Rows, 'idioms_l4');
  rows(seedIdioms_batch1Rows, 'batch1');
  rows(seedIdioms_batch2Rows, 'batch2');
  rows(seedIdioms_batch3Rows, 'batch3');
  rows(seedIdioms_batch4Rows, 'batch4');
  rows(seedIdioms_batch5Rows, 'batch5');
  rows(seedIdioms_batch6Rows, 'batch6');
  rows(seedIdioms_batch7Rows, 'batch7');
  rows(seedIdioms_batch8Rows, 'batch8');
  rows(seedIdioms_batch9Rows, 'batch9');
  rows(seedIdioms_batch10Rows, 'batch10');
  rows(seedIdioms_batch11Rows, 'batch11');

  stdout.writeln('原始条数：${origin.length + dup.length}，唯一：${origin.length}');
  stdout.writeln('重复词条：${dup.length}');
  dup.forEach((k, v) => stdout.writeln('  $k  ← $v'));
  if (dup.isEmpty) stdout.writeln('✓ 全部唯一');
}