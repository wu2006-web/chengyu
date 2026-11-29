/// 每日自测新增题型（近义/反义/例句）测试。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:ziyouchengyu/core/daily_test.dart';
import 'package:ziyouchengyu/core/quiz.dart';
import 'package:ziyouchengyu/data/models.dart';
import 'package:ziyouchengyu/data/seed/loader.dart';

Idiom mk(int id, {String text = '胸有成竹', String ex1 = '他考试时胸有成竹。',
    String ex2 = '老师夸他胸有成竹。'}) =>
    Idiom(
      id: id,
      text: text,
      pinyin: 'xiong you cheng zhu',
      meaning: '比喻做事有把握。',
      sourceQuote: '',
      sourceBook: '',
      example1: ex1,
      example2: ex2,
      synonyms: '成竹在胸、心中有数',
      antonyms: '心中无数',
      tone: '褒义',
      scenario: '',
      tip: '',
      level: 2,
      story: '',
      keywords: '',
      person: '',
      themeIds: const ['quality'],
    );

void main() {
  final pool = [
    for (var i = 1; i <= 20; i++) mk(i, text: '成语$i'),
  ];

  group('题型规划', () {
    test('10 题里安排 4 道关系题与 2 道例句题', () {
      final types = DailyTestPlanner.planTypes(10,
          relationQuota: 4, exampleQuota: 2);
      expect(types.length, 10);
      expect(types.where((t) => t == QuestionType.synonymMatch).length, 2);
      expect(types.where((t) => t == QuestionType.antonymMatch).length, 2);
      expect(types.where((t) => t == QuestionType.exampleFill).length, 2);
      // 其余为基础题型
      expect(types.where((t) => t == QuestionType.exampleFill ||
          t == QuestionType.synonymMatch ||
          t == QuestionType.antonymMatch).length, 6);
    });

    test('题量少时按配额上限退让', () {
      final types = DailyTestPlanner.planTypes(3,
          relationQuota: 4, exampleQuota: 2);
      expect(types.length, 3);
      expect(types.contains(QuestionType.synonymMatch), isTrue);
    });
  });

  group('近义选词题', () {
    test('题干点名成语，选项含正确近义词', () {
      final q = QuizBuilder.buildIdiom(
        type: QuestionType.synonymMatch,
        idiom: mk(1),
        pool: pool,
        relatedWords: const ['成竹在胸'],
      );
      expect(q.options.length, 4);
      expect(q.options.contains('成竹在胸'), isTrue);
      expect(q.options[q.answerIndex], '成竹在胸');
      expect(q.prompt.contains('胸有成竹'), isTrue);
      expect(q.prompt.contains('意思最接近'), isTrue);
    });

    test('无配对时退回看义选词', () {
      final q = QuizBuilder.buildIdiom(
        type: QuestionType.synonymMatch,
        idiom: mk(1),
        pool: pool,
      );
      expect(q.type, QuestionType.meaningToWord);
      expect(q.options[q.answerIndex], '胸有成竹');
    });
  });

  group('反义选词题', () {
    test('题干点名成语，选项含正确反义词', () {
      final q = QuizBuilder.buildIdiom(
        type: QuestionType.antonymMatch,
        idiom: mk(1),
        pool: pool,
        relatedWords: const ['心中无数'],
      );
      expect(q.options.length, 4);
      expect(q.options[q.answerIndex], '心中无数');
      expect(q.prompt.contains('意思最相反'), isTrue);
    });
  });

  group('例句填空题', () {
    test('题干是挖空的例句，答案是该成语', () {
      final q = QuizBuilder.buildIdiom(
        type: QuestionType.exampleFill,
        idiom: mk(1),
        pool: pool,
      );
      expect(q.options.length, 4);
      expect(q.options[q.answerIndex], '胸有成竹');
      expect(q.prompt.contains('把句子补充完整'), isTrue);
      expect(q.prompt.contains('（　　）'), isTrue);
      expect(q.prompt.contains('他考试时胸有成竹'), isFalse,
          reason: '成语本身不应出现在挖空句中');
    });

    test('例句不含该成语时退回看义选词', () {
      final q = QuizBuilder.buildIdiom(
        type: QuestionType.exampleFill,
        idiom: mk(1, ex1: '这是一句不含成语的话。', ex2: '另一句也没有。'),
        pool: pool,
      );
      expect(q.type, QuestionType.meaningToWord);
    });
  });

  group('真实数据自洽', () {
    test('库内成语的例句大多含本词，可用于例句填空', () {
      final idioms = loadSeedIdioms();
      var usable = 0;
      for (final i in idioms) {
        final text = i['text'] as String;
        final e1 = (i['example1'] as String?) ?? '';
        final e2 = (i['example2'] as String?) ?? '';
        if (e1.contains(text) || e2.contains(text)) usable++;
      }
      final ratio = usable / idioms.length;
      expect(ratio, greaterThan(0.7),
          reason: '例句可挖空比例过低：${(ratio * 100).toStringAsFixed(1)}%');
    });
  });
}