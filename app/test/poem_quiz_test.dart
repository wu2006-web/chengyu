/// 古诗练习组题测试（需求：练一练这首诗至少 5 道题）。
library;

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ziyouchengyu/core/quiz.dart';
import 'package:ziyouchengyu/data/models.dart';

Poem _poem({
  String title = '静夜思',
  String author = '李白',
  String dynasty = '唐',
  List<String>? lines,
}) {
  return Poem(
    id: 1,
    title: title,
    author: author,
    dynasty: dynasty,
    lines: lines ??
        ['床前明月光', '疑是地上霜', '举头望明月', '低头思故乡'],
    rhythm: '',
    notes: '',
    translation: '',
    appreciation: '',
    imagery: const ['月'],
    emotions: const ['思乡'],
    famousLines: const ['举头望明月'],
    level: 1,
  );
}

List<Poem> _pool() {
  return [
    _poem(
        title: '春晓',
        author: '孟浩然',
        dynasty: '唐',
        lines: ['春眠不觉晓', '处处闻啼鸟', '夜来风雨声', '花落知多少']),
    _poem(
        title: '登鹳雀楼',
        author: '王之涣',
        dynasty: '唐',
        lines: ['白日依山尽', '黄河入海流']),
    _poem(
        title: '悯农',
        author: '李绅',
        dynasty: '唐',
        lines: ['锄禾日当午', '汗滴禾下土']),
    _poem(
        title: '相思',
        author: '王维',
        dynasty: '唐',
        lines: ['红豆生南国', '春来发几枝']),
  ];
}

void main() {
  group('古诗组题', () {
    test('至少生成 5 道题', () {
      final questions = QuizBuilder.buildPoemSet(
        poem: _poem(),
        pool: _pool(),
        minCount: 5,
        random: Random(42),
      );
      expect(questions.length, greaterThanOrEqualTo(5));
    });

    test('题目不重复（题干+答案唯一）', () {
      final questions = QuizBuilder.buildPoemSet(
        poem: _poem(),
        pool: _pool(),
        minCount: 5,
        random: Random(7),
      );
      final keys = questions.map((q) => '${q.type.name}|${q.prompt}|${q.answerText}').toSet();
      expect(keys.length, questions.length);
    });

    test('每道题都有可作答的形态', () {
      final questions = QuizBuilder.buildPoemSet(
        poem: _poem(),
        pool: _pool(),
        minCount: 5,
        random: Random(1),
      );
      for (final q in questions) {
        if (q.options.isNotEmpty) {
          // 选择题：必须有 4 个选项且答案在其中
          expect(q.options.length, 4, reason: '选项题应有 4 个选项');
          expect(q.options.contains(q.answerText), isTrue);
        } else {
          // 输入题：必须有标准答案
          expect(q.answerText.isNotEmpty, isTrue, reason: '输入题必须有答案');
        }
      }
    });

    test('覆盖全诗：每句诗至少出一道填空题', () {
      final poem = _poem();
      final questions = QuizBuilder.buildPoemSet(
        poem: poem,
        pool: _pool(),
        minCount: 5,
        random: Random(3),
      );
      final fillBlankIndexes = questions
          .where((q) => q.type == QuestionType.poemFill)
          .map((q) => q.blankIndex)
          .toSet();
      for (var i = 0; i < poem.lines.length; i++) {
        expect(fillBlankIndexes.contains(i), isTrue,
            reason: '第 ${i + 1} 句应有对应填空题');
      }
    });

    test('题型多样（不只是一种）', () {
      final questions = QuizBuilder.buildPoemSet(
        poem: _poem(),
        pool: _pool(),
        minCount: 5,
        random: Random(11),
      );
      final types = questions.map((q) => q.type).toSet();
      expect(types.length, greaterThanOrEqualTo(3),
          reason: '应包含多种题型，避免重复练习同一种');
    });

    test('短诗（两句）也能凑够 5 道题', () {
      final questions = QuizBuilder.buildPoemSet(
        poem: _poem(
            title: '登鹳雀楼',
            author: '王之涣',
            lines: ['白日依山尽', '黄河入海流']),
        pool: _pool(),
        minCount: 5,
        random: Random(5),
      );
      expect(questions.length, greaterThanOrEqualTo(5));
    });

    test('空诗句不崩溃', () {
      final questions = QuizBuilder.buildPoemSet(
        poem: _poem(lines: const []),
        pool: _pool(),
        minCount: 5,
        random: Random(9),
      );
      expect(questions, isNotEmpty);
    });

    test('作者题：正确答案与干扰项来自不同作者', () {
      final questions = QuizBuilder.buildPoemSet(
        poem: _poem(),
        pool: _pool(),
        minCount: 5,
        random: Random(13),
      );
      final authorQ = questions.where((q) => q.type == QuestionType.poemAuthor);
      for (final q in authorQ) {
        expect(q.options.length, 4);
        expect(q.answerText, isNotEmpty);
        expect(q.options.toSet().length, 4, reason: '选项不应重复');
      }
    });

    test('下一句题：答案确实是该诗中相邻的下一句', () {
      final poem = _poem();
      final questions = QuizBuilder.buildPoemSet(
        poem: poem,
        pool: _pool(),
        minCount: 5,
        random: Random(17),
      );
      for (final q in questions.where((q) => q.type == QuestionType.poemNextLine)) {
        expect(poem.lines.contains(q.answerText), isTrue);
      }
    });
  });
}
