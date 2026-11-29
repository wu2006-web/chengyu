import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ziyouchengyu/core/quiz.dart';
import 'package:ziyouchengyu/data/models.dart';

/// 针对两个线上问题的回归测试：
///   1. 听音选成语：播放的语音必须与当前题的选项一致
///      （曾因播放 targets.first 而导致第一题之后全部错位）
///   2. 缺字填空：题干必须给出「挖掉一字的成语」
///      （曾只给释义、选项是孤立单字，孩子无从判断）
Idiom _mk(int id, String text, String meaning) => Idiom(
      id: id,
      text: text,
      pinyin: text,
      meaning: meaning,
      sourceQuote: '',
      sourceBook: '',
      example1: '这句话里有$text这个词。',
      example2: '再说一遍$text。',
      synonyms: '',
      antonyms: '',
      tone: '中性',
      scenario: '',
      tip: '',
      level: 2,
      story: '',
      keywords: '',
      person: '',
      themeIds: const [],
    );

void main() {
  final pool = <Idiom>[
    _mk(1, '事半功倍', '花费少而收效大。'),
    _mk(2, '一表人才', '相貌俊秀，气度不凡。'),
    _mk(3, '胸有成竹', '做事前心里很有把握。'),
    _mk(4, '精益求精', '已经很好还要求更好。'),
    _mk(5, '津津有味', '形容特别有兴趣。'),
    _mk(6, '勤学好问', '勤奋学习，爱好提问。'),
    _mk(7, '风和日丽', '天气温和晴朗。'),
    _mk(8, '安居乐业', '安定生活，愉快工作。'),
  ];

  group('听音选成语', () {
    test('每道题的正确答案都在选项里，且 answer 就是本成语', () {
      for (final idiom in pool) {
        final q = QuizBuilder.buildIdiom(
          type: QuestionType.listenToMeaning,
          idiom: idiom,
          pool: pool,
          random: Random(7),
        );
        expect(q.options, contains(idiom.text),
            reason: '${idiom.text} 的正确项必须出现在选项中');
        expect(q.answer, idiom.text,
            reason: '播放内容取自 q.answer，必须与本成语一致');
        expect(q.options[q.answerIndex], idiom.text);
      }
    });

    test('不同题目播出的内容互不相同（不会一直播第一个词）', () {
      final spoken = <String>{};
      for (final idiom in pool) {
        final q = QuizBuilder.buildIdiom(
          type: QuestionType.listenToMeaning,
          idiom: idiom,
          pool: pool,
          random: Random(7),
        );
        spoken.add(q.answer);
      }
      expect(spoken.length, pool.length,
          reason: '每题应朗读各自的成语，不能固定播放同一个');
    });
  });

  group('缺字填空', () {
    test('题干给出挖空后的成语，而不只是释义', () {
      for (final idiom in pool) {
        final q = QuizBuilder.buildIdiom(
          type: QuestionType.missingChar,
          idiom: idiom,
          pool: pool,
          random: Random(11),
        );
        expect(q.prompt, contains('（　）'),
            reason: '题干应含挖空占位');
        expect(q.prompt, contains(idiom.meaning),
            reason: '释义应作为提示保留');
        // 挖空后剩下的字应与原成语一致
        final shown = q.prompt.split('\n').first.replaceAll('（　）', '');
        expect(shown, idiom.text.substring(0, q.blankIndex) +
            idiom.text.substring(q.blankIndex + 1));
      }
    });

    test('选项是单字，且正确答案就是被挖掉的那个字', () {
      for (final idiom in pool) {
        final q = QuizBuilder.buildIdiom(
          type: QuestionType.missingChar,
          idiom: idiom,
          pool: pool,
          random: Random(11),
        );
        expect(q.options.length, 4);
        for (final o in q.options) {
          expect(o.length, 1, reason: '缺字填空的选项应是单个字');
        }
        final correct = idiom.text[q.blankIndex];
        expect(q.options[q.answerIndex], correct);
        expect(q.answerText, correct);
      }
    });

    test('干扰项不与本成语其余用字重复（避免多解）', () {
      for (final idiom in pool) {
        final q = QuizBuilder.buildIdiom(
          type: QuestionType.missingChar,
          idiom: idiom,
          pool: pool,
          random: Random(3),
        );
        final used = idiom.text.split('').toSet();
        final correct = idiom.text[q.blankIndex];
        for (final o in q.options) {
          if (o == correct) continue;
          expect(used.contains(o), isFalse,
              reason: '干扰项「$o」与「${idiom.text}」的用字重复，会造成多解');
        }
      }
    });
  });
}
