/// 「拼音谜」出题逻辑：给出成语的拼音，让孩子选出对应成语。
///
/// 与已有的「听音选成语」互补 —— 那个练耳朵（TTS 读成语），
/// 这个练眼睛（看拼音认字）。
library;

import 'dart:math';

import '../data/models.dart';
import 'pinyin_util.dart';

/// 一道拼音题。
class PinyinQuestion {
  const PinyinQuestion({
    required this.answer,
    required this.pinyin,
    required this.options,
    required this.answerIndex,
  });

  /// 正确成语。
  final Idiom answer;

  /// 题面显示的拼音（带声调，空格分隔）。
  final String pinyin;

  /// 四个选项（成语）。
  final List<Idiom> options;

  /// 正确项下标。
  final int answerIndex;
}

/// 取成语拼音：优先用词库自带的（与孩子学的一致），缺失时按拼音库生成。
String idiomPinyin(Idiom i) {
  final raw = i.pinyin.trim();
  if (raw.isNotEmpty) return raw;
  return pinyinWithTone(i.text);
}

/// 构造一道拼音题。
///
/// 干扰项规则：**首字拼音不得与正确答案相同**，否则孩子按首音猜就能蒙对，
/// 练习失去意义。
PinyinQuestion? buildPinyinQuestion({
  required List<Idiom> pool,
  required Random rng,
}) {
  if (pool.length < 4) return null;
  final answer = pool[rng.nextInt(pool.length)];
  final answerFirstPinyin = _firstPinyin(idiomPinyin(answer));

  final wrong = <Idiom>[];
  final used = <String>{answer.text};
  var guard = 0;
  while (wrong.length < 3 && guard < 400) {
    guard++;
    final w = pool[rng.nextInt(pool.length)];
    if (used.contains(w.text)) continue;
    if (w.text == answer.text) continue;
    // 首音相同 → 排除，避免可蒙
    if (_firstPinyin(idiomPinyin(w)) == answerFirstPinyin) continue;
    used.add(w.text);
    wrong.add(w);
  }
  if (wrong.length < 3) return null;

  final options = <Idiom>[answer, ...wrong]..shuffle(rng);
  return PinyinQuestion(
    answer: answer,
    pinyin: idiomPinyin(answer),
    options: options,
    answerIndex: options.indexOf(answer),
  );
}

/// 取拼音串的第一个音节（去掉声调，用于比较）。
String _firstPinyin(String pinyin) {
  if (pinyin.trim().isEmpty) return '';
  final first = pinyin.trim().split(RegExp(r'\s+')).first;
  return stripTone(first);
}