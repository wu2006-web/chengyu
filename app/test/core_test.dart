/// 核心算法单元测试：间隔重复、打卡连胜、默写判分、出题。
library;

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ziyouchengyu/core/pinyin_util.dart';
import 'package:ziyouchengyu/core/quiz.dart';
import 'package:ziyouchengyu/core/scoring.dart';
import 'package:ziyouchengyu/core/srs.dart';
import 'package:ziyouchengyu/data/models.dart';

Idiom sampleIdiom(int id, String text, String pinyin) => Idiom(
      id: id,
      text: text,
      pinyin: pinyin,
      meaning: '比喻做事有把握。',
      sourceQuote: '',
      sourceBook: '',
      example1: '他考试时胸有成竹。',
      example2: '',
      synonyms: '',
      antonyms: '',
      tone: '褒义',
      scenario: '书面',
      tip: '',
      level: 2,
      story: '画家文与可画竹前先看透竹子。',
      keywords: '竹子',
      person: '',
      themeIds: const ['quality'],
    );

void main() {
  group('间隔重复引擎', () {
    final now = DateTime(2026, 1, 1, 9);

    test('新内容 10 分钟后当日再练', () {
      final s = Srs.newItem(itemId: 1, kind: ItemKind.idiom, now: now);
      expect(s.stage, 0);
      expect(s.isNew, isTrue);
      expect(s.dueAt.difference(now).inMinutes, 10);
    });

    test('记住后按阶梯推进间隔', () {
      var s = Srs.newItem(itemId: 1, kind: ItemKind.idiom, now: now);
      const expected = [1, 2, 4, 8, 15, 30, 60];
      for (var i = 0; i < expected.length; i++) {
        s = Srs.grade(s, Quality.good, now);
        expect(s.stage, i + 1);
        expect(s.intervalDays, expected[i].toDouble());
      }
    });

    test('答错回退到 1 天并记一次遗忘', () {
      var s = Srs.newItem(itemId: 1, kind: ItemKind.idiom, now: now);
      s = Srs.grade(s, Quality.good, now);
      s = Srs.grade(s, Quality.good, now);
      expect(s.stage, 2);
      s = Srs.grade(s, Quality.again, now);
      expect(s.stage, 1);
      expect(s.intervalDays, 1);
      expect(s.lapses, 1);
      expect(s.consecutiveRight, 0);
    });

    test('有点难：前进但间隔打折', () {
      var s = Srs.newItem(itemId: 1, kind: ItemKind.idiom, now: now);
      s = Srs.grade(s, Quality.hard, now);
      expect(s.stage, 1);
      expect(s.intervalDays, lessThan(2));
      expect(s.intervalDays, greaterThanOrEqualTo(1));
    });

    test('掌握度随阶段与连续正确上升', () {
      var s = Srs.newItem(itemId: 1, kind: ItemKind.idiom, now: now);
      for (var i = 0; i < 6; i++) {
        s = Srs.grade(s, Quality.good, now);
      }
      expect(s.mastery, greaterThanOrEqualTo(80));
      expect(Srs.isMastered(s), isTrue);
      expect(Srs.rarityOf(s, 2), '传说');
    });

    test('复习状态可序列化与还原', () {
      var s = Srs.newItem(itemId: 7, kind: ItemKind.poem, now: now);
      s = Srs.grade(s, Quality.good, now);
      final restored = ReviewState.fromMap(s.toMap());
      expect(restored.itemId, 7);
      expect(restored.kind, ItemKind.poem);
      expect(restored.stage, s.stage);
      expect(restored.dueAt, s.dueAt);
    });
  });

  group('打卡与连胜', () {
    test('连续打卡累加，最长记录更新', () {
      var s = const StreakState();
      s = Streak.checkIn(s, DateTime(2026, 3, 1));
      s = Streak.checkIn(s, DateTime(2026, 3, 2));
      s = Streak.checkIn(s, DateTime(2026, 3, 3));
      expect(s.current, 3);
      expect(s.longest, 3);
    });

    test('同一天重复打卡不重复计数', () {
      var s = const StreakState();
      s = Streak.checkIn(s, DateTime(2026, 3, 1));
      s = Streak.checkIn(s, DateTime(2026, 3, 1));
      expect(s.current, 1);
    });

    test('断档一天且有护盾时保住连胜', () {
      var s = const StreakState(shieldCount: 1);
      s = Streak.checkIn(s, DateTime(2026, 3, 1));
      s = Streak.checkIn(s, DateTime(2026, 3, 2));
      s = Streak.reconcile(s, DateTime(2026, 3, 4));
      expect(s.current, 3);
      expect(s.shieldCount, 0);
      expect(s.shieldUsedDates.contains('2026-03-03'), isTrue);
    });

    test('断档且无护盾时连胜归零', () {
      var s = const StreakState();
      s = Streak.checkIn(s, DateTime(2026, 3, 1));
      s = Streak.reconcile(s, DateTime(2026, 3, 5));
      expect(s.current, 0);
      expect(s.longest, 1);
    });

    test('每月自动补充一张护盾', () {
      var s = Streak.refillShields(const StreakState(), DateTime(2026, 3, 1));
      expect(s.shieldCount, 1);
      s = Streak.refillShields(s, DateTime(2026, 3, 2));
      expect(s.shieldCount, 1);
      s = Streak.refillShields(s, DateTime(2026, 4, 1));
      expect(s.shieldCount, 2);
    });

    test('手动补签消耗一张护盾', () {
      var s = const StreakState(shieldCount: 2);
      s = Streak.makeUp(s, DateTime(2026, 3, 2));
      expect(s.current, 1);
      expect(s.shieldCount, 1);
    });
  });

  group('默写判分', () {
    test('完全正确', () {
      final r = Scorer.check('胸有成竹', '胸有成竹');
      expect(r.allCorrect, isTrue);
      expect(r.quality, Quality.good);
      expect(r.scorePercent, 100);
    });

    test('写错字标红', () {
      final r = Scorer.check('胸有成竹', '胸有成书');
      expect(r.allCorrect, isFalse);
      expect(r.verdicts[3].correct, isFalse);
      expect(r.quality, Quality.again);
    });

    test('同音不同调提示声调', () {
      final r = Scorer.check('大展宏图', '搭展宏图');
      expect(r.verdicts[0].correct, isFalse);
      expect(r.verdicts[0].toneWrong, isTrue);
      expect(r.allCorrectIgnoringTone, isTrue);
      expect(r.quality, Quality.hard);
    });

    test('同音同调但字不同判为错', () {
      final r = Scorer.check('再接再厉', '在接在厉');
      expect(r.verdicts[0].homophone, isTrue);
      expect(r.verdicts[0].correct, isFalse);
    });

    test('漏字按错误处理：能定位到漏写的那个字', () {
      final r = Scorer.check('胸有成竹', '胸成竹');
      expect(r.total, 4);
      expect(r.verdicts.any((v) => v.isMissing), isTrue);
      expect(r.verdicts.where((v) => v.isMissing).first.expected, '有');
      expect(r.quality, Quality.again);
    });
  });

  group('拼音工具', () {
    test('首字母可用于搜索', () {
      expect(pinyinInitials('胸有成竹'), 'xycz');
      expect(pinyinInitials('守株待兔'), 'szdt');
    });

    test('声调可识别', () {
      expect(toneOf('好'), 3);
      expect(toneOf('妈'), 1);
    });

    test('去声调', () {
      expect(stripTone('lǜ'), 'lv');
      expect(stripTone('zhōng'), 'zhong');
    });
  });
  group('出题引擎', () {
    final idiom = sampleIdiom(1, '胸有成竹', 'xiong you cheng zhu');
    final pool = [
      idiom,
      sampleIdiom(2, '熟能生巧', 'shu neng sheng qiao'),
      sampleIdiom(3, '精益求精', 'jing yi qiu jing'),
      sampleIdiom(4, '一丝不苟', 'yi si bu gou'),
      sampleIdiom(5, '举一反三', 'ju yi fan san'),
      sampleIdiom(6, '滴水穿石', 'di shui chuan shi'),
    ];

    test('看义选词：4 个选项且包含正确答案', () {
      final q = QuizBuilder.buildIdiom(
        type: QuestionType.meaningToWord,
        idiom: idiom,
        pool: pool,
        random: Random(1),
      );
      expect(q.options.length, 4);
      expect(q.options[q.answerIndex], '胸有成竹');
    });

    test('缺字填空：正确项在选项中', () {
      final q = QuizBuilder.buildIdiom(
        type: QuestionType.missingChar,
        idiom: idiom,
        pool: pool,
        random: Random(2),
      );
      expect(q.options.contains(q.answerText), isTrue);
      expect(q.answerText.length, 1);
    });

    test('排序成句：字块是原词条的乱序', () {
      final q = QuizBuilder.buildIdiom(
        type: QuestionType.arrange,
        idiom: idiom,
        pool: pool,
        random: Random(3),
      );
      expect(q.chars.length, 4);
      expect(q.chars.toSet().length, 4);
      expect(q.answerText, '胸有成竹');
    });

    test('默写题给出答案文本', () {
      final q = QuizBuilder.buildIdiom(
        type: QuestionType.dictation,
        idiom: idiom,
        pool: pool,
        random: Random(4),
      );
      expect(q.answerText, '胸有成竹');
      expect(q.type.isInput, isTrue);
    });

    test('题型标签齐全', () {
      for (final t in QuestionType.values) {
        expect(t.label.isNotEmpty, isTrue);
      }
    });
  });

  group('每日任务进度', () {
    test('三项完成才算打卡', () {
      const t = DailyTask(
        date: '2026-03-01',
        targetNew: 15,
        newDone: 15,
        targetReview: 20,
        reviewDone: 20,
        targetGame: 1,
        gameDone: 1,
      );
      expect(t.allDone, isTrue);
      expect(t.progress, 1.0);
    });

    test('部分完成时有学习记录但不算打卡', () {
      const t = DailyTask(date: '2026-03-01', newDone: 3, targetReview: 20);
      expect(t.hasActivity, isTrue);
      expect(t.allDone, isFalse);
    });
  });
}