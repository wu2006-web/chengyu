/// 种子数据加载与解析。
///
/// 成语行格式（以 | 分隔）：
/// 词条|拼音|释义|出处原文|出处书名|例句1|例句2|近义|反义|色彩|场景|易错提示|难度|记忆故事|画面关键词|人物|主题
///
/// 古诗行格式（以 § 分隔，诗句以 ¦ 分隔）：
/// 标题|作者|朝代|难度|诗句|节奏|注释|译文|赏析|意象|情感|名句
library;

import 'batch1.dart';
import 'batch2.dart';
import 'batch3.dart';
import 'batch4.dart';
import 'batch5.dart';
import 'batch6.dart';
import 'batch7.dart';
import 'batch8.dart';
import 'batch9.dart';
import 'batch10.dart';
import 'batch11.dart';
import 'batch12.dart';
import 'batch13.dart';
import 'batch14.dart';
import 'batch15.dart';
import 'batch16.dart';
import 'batch17.dart';
import 'batch18.dart';
import 'batch19.dart';
import 'batch20.dart';
import 'batch21.dart';
import 'batch22.dart';
import 'batch23.dart';
import 'batch24.dart';
import 'batch25.dart';
import 'batch26.dart';
import 'batch27.dart';
import 'batch28.dart';
import 'batch29.dart';
import 'batch30.dart';
import 'batch31.dart';
import 'batch32.dart';
import 'batch33.dart';
import 'batch34.dart';
import 'batch35.dart';
import 'batch36.dart';
import 'batch37.dart';
import 'batch38.dart';
import 'batch39.dart';
import 'batch40.dart';
import 'batch41.dart';
import 'batch42.dart';
import 'batch43.dart';
import 'batch44.dart';
import 'batch45.dart';
import 'batch46.dart';
import 'batch47.dart';
import 'batch48.dart';
import 'batch49.dart';
import 'batch50.dart';
import 'batch51.dart';
import 'batch52.dart';
import 'idioms_l1a.dart';
import 'idioms_l1b.dart';
import 'idioms_l1c.dart';
import 'idioms_l2a.dart';
import 'idioms_l2b.dart';
import 'idioms_l3.dart';
import 'idioms_l4.dart';
import 'poems_a.dart';
import 'poems_b.dart';
import 'poems_c.dart';
import 'poems_d.dart';
import 'poems_e.dart';

List<String> _split(String row, String sep) =>
    row.split(sep).map((e) => e.trim()).toList();

Map<String, Object?> _idiomFromRow(List<String> f) {
  String at(int i) => i < f.length ? f[i] : '';
  return {
    'text': at(0),
    'pinyin': at(1),
    'meaning': at(2),
    'source_quote': at(3),
    'source_book': at(4),
    'example1': at(5),
    'example2': at(6),
    'synonyms': at(7),
    'antonyms': at(8),
    'tone': at(9),
    'scenario': at(10),
    'tip': at(11),
    'level': int.tryParse(at(12)) ?? 1,
    'story': at(13),
    'keywords': at(14),
    'person': at(15),
    'theme_ids': at(16),
  };
}

Map<String, Object?> _poemFromRow(List<String> f) {
  String at(int i) => i < f.length ? f[i] : '';
  return {
    'title': at(0),
    'author': at(1),
    'dynasty': at(2),
    'level': int.tryParse(at(3)) ?? 1,
    'lines': at(4).replaceAll('~', '|'),
    'rhythm': at(5),
    'notes': at(6),
    'translation': at(7),
    'appreciation': at(8),
    'imagery': at(9),
    'emotions': at(10),
    'famous_lines': at(11).replaceAll('~', '|'),
  };
}

List<Map<String, Object?>> loadSeedIdioms() {
  final list = <Map<String, Object?>>[];
  list.addAll(seedIdiomsL1A);
  for (final row in [
    seedIdiomsL1BRows,
    seedIdiomsL1CRows,
    seedIdiomsL2ARows,
    seedIdiomsL2BRows,
    seedIdiomsL3Rows,
    seedIdiomsL4Rows,
    seedIdioms_batch1Rows,
    seedIdioms_batch2Rows,
    seedIdioms_batch3Rows,
    seedIdioms_batch4Rows,
    seedIdioms_batch5Rows,
    seedIdioms_batch6Rows,
    seedIdioms_batch7Rows,
    seedIdioms_batch8Rows,
    seedIdioms_batch9Rows,
    seedIdioms_batch10Rows,
    seedIdioms_batch11Rows,
    seedIdioms_batch12Rows,
    seedIdioms_batch13Rows,
    seedIdioms_batch14Rows,
    seedIdioms_batch15Rows,
    seedIdioms_batch16Rows,
    seedIdioms_batch17Rows,
    seedIdioms_batch18Rows,
    seedIdioms_batch19Rows,
    seedIdioms_batch20Rows,
    seedIdioms_batch21Rows,
    seedIdioms_batch22Rows,
    seedIdioms_batch23Rows,
    seedIdioms_batch24Rows,
    seedIdioms_batch25Rows,
    seedIdioms_batch26Rows,
    seedIdioms_batch27Rows,
    seedIdioms_batch28Rows,
    seedIdioms_batch29Rows,
    seedIdioms_batch30Rows,
    seedIdioms_batch31Rows,
    seedIdioms_batch32Rows,
    seedIdioms_batch33Rows,
    seedIdioms_batch34Rows,
    seedIdioms_batch35Rows,
    seedIdioms_batch36Rows,
    seedIdioms_batch37Rows,
    seedIdioms_batch38Rows,
    seedIdioms_batch39Rows,
    seedIdioms_batch40Rows,
    seedIdioms_batch41Rows,
    seedIdioms_batch42Rows,
    seedIdioms_batch43Rows,
    seedIdioms_batch44Rows,
    seedIdioms_batch45Rows,
    seedIdioms_batch46Rows,
    seedIdioms_batch47Rows,
    seedIdioms_batch48Rows,
    seedIdioms_batch49Rows,
    seedIdioms_batch50Rows,
    seedIdioms_batch51Rows,
    seedIdioms_batch52Rows,
  ]) {
    for (final line in row.split('\n')) {
      final t = line.trim();
      if (t.isEmpty) continue;
      list.add(_idiomFromRow(_split(t, '|')));
    }
  }
  // 去重（后加入的同名词条以先出现的为准）并把近义/反义关系双向化
  final seen = <String>{};
  final unique = list
      .where((e) => seen.add(e['text'] as String))
      .toList(growable: true);
  _linkRelations(unique);
  return unique;
}

/// 把近义词/反义词关系补成双向。
///
/// 种子数据里常只在一侧写了关系（例如 A 的近义词里有 B，但 B 没写 A），
/// 这里统一补齐，使得「近义配对 / 反义配对」游戏能直接用库内词条配对。
void _linkRelations(List<Map<String, Object?>> list) {
  final byText = <String, Map<String, Object?>>{};
  for (final e in list) {
    byText[e['text'] as String] = e;
  }

  void link(String field) {
    // 记录每个词条「自己写出来的」关系，回填时区分对待：
    // 原始声明一律保留，只裁剪自动回填的部分。
    final declared = <String, Set<String>>{};
    for (final e in list) {
      final text = e['text'] as String;
      declared[text] = ((e[field] as String?) ?? '')
          .split(RegExp(r'[,，、]'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toSet();
    }

    for (final a in list) {
      final text = a['text'] as String;
      final words = ((a[field] as String?) ?? '')
          .split(RegExp(r'[,，、]'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      for (final w in words) {
        final b = byText[w];
        if (b == null || b['text'] == text) continue;
        final back = ((b[field] as String?) ?? '')
            .split(RegExp(r'[,，、]'))
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        if (back.contains(text)) continue;
        back.add(text);
        b[field] = back.join('、');
      }
    }

    _trimRelation(list, byText, field, declared);
  }

  link('synonyms');
  link('antonyms');
}

/// 近义/反义字段的最大长度（字符数）。
///
/// 词条详情页会整段展示这个字段，过长既挤占版面也不利于阅读；
/// 种子数据里「一成不变」「半途而废」这类通用词被大量词条声明为反义，
/// 双向化回填后长度会明显超标，这里做一次对称裁剪把它压回上限内。
const int _kMaxRelationLength = 80;

/// 对称裁剪近义/反义字段：只裁剪「回填」出来的关系，且两端同时移除，
/// 保证「A 里有 B ⇒ B 里有 A」的双向不变量不被破坏。
void _trimRelation(
  List<Map<String, Object?>> list,
  Map<String, Map<String, Object?>> byText,
  String field,
  Map<String, Set<String>> declared,
) {
  List<String> split(Object? v) => ((v as String?) ?? '')
      .split(RegExp(r'[,，、]'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  for (final a in list) {
    final text = a['text'] as String;
    final own = split(a[field]);
    while (own.length > 1 && own.join('、').length > _kMaxRelationLength) {
      // 优先裁掉「自己没写、只是被回填」的关系；作者原始声明尽量保留。
      var idx = own.indexWhere((w) => !declared[text]!.contains(w));
      if (idx < 0) idx = own.length - 1;
      final dropped = own.removeAt(idx);
      final b = byText[dropped];
      if (b != null) {
        final back = split(b[field]);
        if (back.remove(text)) b[field] = back.join('、');
      }
    }
    a[field] = own.join('、');
  }
}

List<Map<String, Object?>> loadSeedPoems() {
  final list = <Map<String, Object?>>[];
  for (final row in [
    seedPoemsARows,
    seedPoemsBRows,
    seedPoemsCRows,
    seedPoemsDRows,
    seedPoemsERows,
  ]) {
    for (final line in row.split('\n')) {
      final t = line.trim();
      if (t.isEmpty) continue;
      list.add(_poemFromRow(_split(t, '|')));
    }
  }
  return list;
}
