/// 用真实词库体检接龙玩法：
///   dart run tool/chain_stats.dart
///
/// 关注三件事：
///   1) 各难度下有多少成语「接不下去」（死路）
///   2) 从随机起点出发，链条平均能接多长
///   3) 有多少字完全无法参与接龙（孤立字）
library;

import 'dart:io';
import 'dart:math';

import 'package:ziyouchengyu/core/chain.dart';
import 'package:ziyouchengyu/data/models.dart';
import 'package:ziyouchengyu/data/seed/loader.dart';

void main() {
  final raw = loadSeedIdioms();
  final all = <Idiom>[];
  for (var i = 0; i < raw.length; i++) {
    final m = Map<String, Object?>.from(raw[i]);
    m['id'] = i + 1; // 种子文件不含 id（入库时自增）
    all.add(Idiom.fromMap(m));
  }
  final rng = Random(42);

  for (final d in ChainDifficulty.values) {
    final pool = filterByLevel(all, d);
    final index = buildChainIndex(pool);
    final starters = chainStarters(pool, index);

    // 死路：末字无后继
    var dead = 0;
    for (final i in pool) {
      if (i.text.length != 4) continue;
      if ((index[chainKey(i)]?.isEmpty ?? true)) dead++;
    }

    // 链条长度：从随机起点一路接下去
    final lens = <int>[];
    for (var t = 0; t < 200; t++) {
      if (starters.isEmpty) break;
      var cur = starters[rng.nextInt(starters.length)];
      var len = 1;
      final seen = <String>{cur.text};
      while (true) {
        final cands =
            (index[chainKey(cur)] ?? const <Idiom>[]).where((e) => !seen.contains(e.text)).toList();
        if (cands.isEmpty) break;
        cur = cands[rng.nextInt(cands.length)];
        seen.add(cur.text);
        len++;
        if (len > 60) break;
      }
      lens.add(len);
    }
    lens.sort();
    final avg = lens.isEmpty ? 0.0 : lens.reduce((a, b) => a + b) / lens.length;
    final med = lens.isEmpty ? 0 : lens[lens.length ~/ 2];

    // 孤立字：有成语以它开头，但没有成语以它的末字开头 → 无法参与
    final heads = index.keys.toSet();
    final orphans = heads.where((h) {
      final endsWithH = pool.any((e) => e.text.length == 4 && chainKey(e) == h);
      return !endsWithH;
    }).length;

    stdout.writeln('【${d.label}】${d.desc}');
    stdout.writeln('  词库 ${pool.length} 条，索引首字 ${heads.length} 个');
    stdout.writeln('  死路（末字无后继）$dead 条，占 ${(dead / (pool.isEmpty ? 1 : pool.length) * 100).toStringAsFixed(1)}%');
    stdout.writeln('  可作起点 ${starters.length} 条');
    stdout.writeln('  链条长度：平均 ${avg.toStringAsFixed(1)}，中位 $med，最长 ${lens.isEmpty ? 0 : lens.last}');
    stdout.writeln('  孤立首字（无法参与接龙）$orphans 个');
    stdout.writeln('');
  }
}