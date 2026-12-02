import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ziyouchengyu/core/pinyin_quiz.dart';
import 'package:ziyouchengyu/core/pinyin_util.dart';
import 'package:ziyouchengyu/data/models.dart';

Idiom mk(String text, String py, {int level = 2}) => Idiom(
      id: text.hashCode,
      text: text,
      pinyin: py,
      meaning: '',
      sourceQuote: '',
      sourceBook: '',
      example1: '',
      example2: '',
      synonyms: '',
      antonyms: '',
      tone: '中性',
      scenario: '',
      tip: '',
      level: level,
      story: '',
      keywords: '',
      person: '',
      themeIds: const [],
    );

void main() {
  final pool = [
    mk('一心一意', 'yī xīn yī yì'),
    mk('意气风发', 'yì qì fēng fā'),
    mk('发扬光大', 'fā yáng guāng dà'),
    mk('大器晚成', 'dà qì wǎn chéng'),
    mk('成千上万', 'chéng qiān shàng wàn'),
    mk('万象更新', 'wàn xiàng gēng xīn'),
  ];

  test('题面拼音与正确成语一致', () {
    final q = buildPinyinQuestion(pool: pool, rng: Random(1));
    expect(q, isNotNull);
    expect(q!.pinyin, idiomPinyin(q.answer));
    expect(q.options[q.answerIndex].text, q.answer.text);
  });

  test('干扰项首音与正确答案不同（不可蒙）', () {
    for (var seed = 0; seed < 60; seed++) {
      final q = buildPinyinQuestion(pool: pool, rng: Random(seed));
      if (q == null) continue;
      String first(String s) => stripTone(s.trim().split(' ').first);
      for (final o in q.options) {
        if (o.text == q.answer.text) continue;
        expect(first(idiomPinyin(o)), isNot(first(q.pinyin)),
            reason: 'seed=$seed 干扰项 $o 与正确答案首音相同');
      }
    }
  });

  test('选项互不重复', () {
    for (var seed = 0; seed < 40; seed++) {
      final q = buildPinyinQuestion(pool: pool, rng: Random(seed));
      if (q == null) continue;
      final texts = q.options.map((e) => e.text).toList();
      expect(texts.toSet().length, texts.length);
    }
  });

  test('词库不足时返回 null', () {
    expect(buildPinyinQuestion(pool: pool.take(2).toList(), rng: Random(1)), isNull);
  });
}