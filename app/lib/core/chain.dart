/// 成语接龙的核心逻辑（纯函数，便于单元测试）。
///
/// 规则：上一条成语的**末字**，作为下一条成语的**首字**。
/// 与「末字四选一」不同，这里要求链条连贯 —— 接对的成语就是下一环的起点。
library;

import 'dart:math';

import '../data/models.dart';
import 'pinyin_util.dart';

/// 接龙难度：决定可用词库的范围。
enum ChainDifficulty {
  easy('简单', '只用常用词'),
  normal('普通', '常用词 + 进阶'),
  hard('挑战', '全部成语');

  const ChainDifficulty(this.label, this.desc);

  final String label;
  final String desc;

  /// 该难度允许的最高难度等级（1..4）。
  int get maxLevel => switch (this) {
        ChainDifficulty.easy => 2,
        ChainDifficulty.normal => 3,
        ChainDifficulty.hard => 4,
      };
}

/// 按难度过滤词库。
List<Idiom> filterByLevel(List<Idiom> all, ChainDifficulty d) =>
    all.where((e) => e.level <= d.maxLevel).toList();

/// 接龙索引：成语首字的**无声调拼音** → 以该音开头的成语列表。
///
/// 为什么按拼音而不是按字：成语末字多是「绝、缺、逊」这类**不能开头**的字，
/// 按字索引时约一半成语是死路（实测 1667 条中 49.3%），
/// 孩子接两三下就断。改用同音接龙后，可接范围大幅扩展，
/// 也能顺势用上「拼音」这个孩子正需要练的技能。
///
/// 只收录四字成语（成语以四字为主）；非四字词条不参与接龙，
/// 否则「一心一意」→「意气风发」这类链条会因字数字数参差而错位。
Map<String, List<Idiom>> buildChainIndex(List<Idiom> idioms) {
  final map = <String, List<Idiom>>{};
  for (final i in idioms) {
    if (i.text.length != 4) continue;
    final key = pinyinKey(i.text.substring(0, 1));
    (map[key] ??= <Idiom>[]).add(i);
  }
  return map;
}

/// 单字的无声调拼音，作为接龙索引的键（如「意」→ "yi"）。
String pinyinKey(String ch) => stripTone(pinyinWithTone(ch));

/// 成语的末字（接龙要接的那个字）。
String chainTail(Idiom i) => i.text.substring(i.text.length - 1);

/// 成语末字的无声调拼音，接龙时用它查候选（谐音接龙）。
String chainKey(Idiom i) => pinyinKey(chainTail(i));

/// 单字拼音（带声调），用于接龙提示。无法识别时返回空串。
String charPinyin(String ch) => pinyinWithTone(ch);

/// 一道接龙题。
class ChainQuestion {
  const ChainQuestion({
    required this.base,
    required this.targetChar,
    required this.targetPinyin,
    required this.options,
    required this.answerIndex,
  });

  /// 链条上一环（当前成语）。
  final Idiom base;

  /// 要接的字（base 的末字）。
  final String targetChar;

  /// 目标字的拼音（带声调）。
  final String targetPinyin;

  /// 四个选项，其中恰有一个首字等于 [targetChar]。
  final List<Idiom> options;

  /// 正确项在 [options] 中的下标。
  final int answerIndex;

  Idiom get answer => options[answerIndex];
}

/// 从 [base] 的末字出发，找一个可以接上的成语。
///
/// 返回 null 表示这条成语是「死路」——末字没有任何成语能接，
/// 此时游戏层应提示并另起一条链。
Idiom? pickChainNext(
  Idiom base,
  Map<String, List<Idiom>> index,
  Random rng,
) {
  final candidates = index[chainKey(base)];
  if (candidates == null || candidates.isEmpty) return null;
  return candidates[rng.nextInt(candidates.length)];
}

/// 可以作为链条起点的成语：它的末字还有后继可接。
List<Idiom> chainStarters(
  List<Idiom> pool,
  Map<String, List<Idiom>> index,
) =>
    pool
        .where((e) =>
            e.text.length == 4 &&
            (index[chainKey(e)]?.isNotEmpty ?? false))
        .toList();

/// 构造一道接龙题。
///
/// - [base] 链条上一环
/// - [index] 接龙索引
/// - [pool] 干扰项来源（通常与 [base] 同难度）
/// - [rng] 随机源
///
/// 返回 null 表示 [base] 的末字没有后继（死路）。
ChainQuestion? buildChainQuestion({
  required Idiom base,
  required Map<String, List<Idiom>> index,
  required List<Idiom> pool,
  required Random rng,
}) {
  final target = chainTail(base);
  final key = chainKey(base);
  final candidates = index[key];
  if (candidates == null || candidates.isEmpty) return null;

  final correct = candidates[rng.nextInt(candidates.length)];

  // 干扰项：首字读音不能与目标音相同（同音接龙下那也是合法答案），
  // 否则会出现两个「都算对」的选项。
  final wrong = <Idiom>[];
  final used = <String>{correct.text};
  var guard = 0;
  while (wrong.length < 3 && guard < 600) {
    guard++;
    final w = pool[rng.nextInt(pool.length)];
    if (used.contains(w.text)) continue;
    if (pinyinKey(w.text.substring(0, 1)) == key) continue;
    used.add(w.text);
    wrong.add(w);
  }
  // 词库过小时用兜底成语补齐，保证题目始终成立
  if (wrong.length < 3) {
    const fallback = [
      '一心一意',
      '三心二意',
      '五湖四海',
      '七上八下',
      '九牛一毛',
      '百发百中',
      '千方百计',
      '万紫千红',
    ];
    for (final t in fallback) {
      if (wrong.length >= 3) break;
      if (used.contains(t) || pinyinKey(t.substring(0, 1)) == key) continue;
      used.add(t);
      // 干扰项必须是库内真实成语，否则孩子点中会「查无此词」
      final hit = pool.where((e) => e.text == t);
      if (hit.isNotEmpty) wrong.add(hit.first);
    }
  }
  if (wrong.isEmpty) return null;

  final options = <Idiom>[correct, ...wrong]..shuffle(rng);
  return ChainQuestion(
    base: base,
    targetChar: target,
    targetPinyin: charPinyin(target),
    options: options,
    answerIndex: options.indexOf(correct),
  );
}