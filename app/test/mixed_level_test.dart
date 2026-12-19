/// 难度混合抽题测试。
///
/// 对应家长诉求「每天学的都是 L1/L2，能不能混一些 L3/L4」：
/// - 每天新学：主粮取当前级别 + 挑战题取更高级别（可配比）；
/// - 家长测试：能抽到「还没学过」的更高级别条目（超前挑战题）；
/// - 挑战题不写入学习状态，不污染「已学」统计。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ziyouchengyu/core/daily_test.dart';
import 'package:ziyouchengyu/core/srs.dart';
import 'package:ziyouchengyu/data/db.dart';
import 'package:ziyouchengyu/data/models.dart';
import 'package:ziyouchengyu/data/repository.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase db;
  late Repository repo;

  setUp(() async {
    db = await AppDatabase.open(path: inMemoryDatabasePath);
    repo = Repository(db);
  });

  tearDown(() async {
    await db.db.close();
  });

  /// 把某个级别的成语全部标记为「学过」
  Future<void> learnIdiomLevel(int level) async {
    final rows =
        await db.db.rawQuery('SELECT id FROM idiom WHERE level = ?', [level]);
    for (final r in rows) {
      await repo.grade(r['id'] as int, ItemKind.idiom, Quality.good,
          DateTime.now());
    }
  }

  group('难度混合的新学抽题', () {
    test('初始前沿级别是 L1', () async {
      expect(await repo.frontierLevel(), 1);
    });

    test('不混入挑战题时只出当前级别', () async {
      final list = await repo.newIdiomsMixed(10, challengeRatio: 0);
      expect(list.length, 10);
      expect(list.every((e) => e.level == 1), isTrue,
          reason: '关闭挑战题后不应该出现更高级别');
    });

    test('混入挑战题后跨多个级别，且 L3/L4 都有机会出现', () async {
      final list = await repo.newIdiomsMixed(20, challengeRatio: 0.3);
      final levels = list.map((e) => e.level).toSet();
      expect(levels.contains(1), isTrue, reason: '主粮仍应是当前级别');
      expect(levels.length, greaterThanOrEqualTo(3),
          reason: '挑战题应横跨多个更高级别，实际：$levels');
      expect(levels.contains(3), isTrue, reason: 'L3 应该出现');
      expect(levels.contains(4), isTrue, reason: 'L4 应该出现');
    });

    test('挑战题数量符合设定比例', () async {
      final list = await repo.newIdiomsMixed(10, challengeRatio: 0.3);
      final challenge = list.where((e) => e.level > 1).length;
      expect(challenge, 3, reason: '10 条里应有 3 条挑战题');
      expect(list.length, 10);
    });

    test('挑战题不与已学条目重复', () async {
      final rows = await db.db.rawQuery(
          'SELECT id FROM idiom WHERE level = 2 ORDER BY id LIMIT 5');
      final learnedIds = rows.map((r) => r['id'] as int).toList();
      for (final id in learnedIds) {
        await repo.grade(id, ItemKind.idiom, Quality.good, DateTime.now());
      }
      final list = await repo.newIdiomsMixed(20, challengeRatio: 0.5);
      expect(list.any((e) => learnedIds.contains(e.id)), isFalse,
          reason: '已经学过的条目不应再作为新学内容出现');
    });

    test('当前级别学完后前沿上移', () async {
      await learnIdiomLevel(1);
      expect(await repo.frontierLevel(), 2);
      final list = await repo.newIdiomsMixed(10, challengeRatio: 0.2);
      expect(list.where((e) => e.level == 1).any((e) => true), isFalse);
      expect(list.where((e) => e.level > 2).length, 2,
          reason: '挑战题应来自 L3/L4');
    });

    test('古诗同样可以混入更高级别', () async {
      final poems = await repo.newPoemsMixed(4, challengeRatio: 0.25);
      expect(poems.length, 4);
      expect(poems.where((p) => p.level > 1).length, 1,
          reason: '4 首诗里应有 1 首挑战题');
    });
  });

  group('家长测试的超前挑战题', () {
    test('只抽该级别且还没学过的条目', () async {
      final list = await repo.pickChallengeForParentTest(4, 5);
      expect(list.length, 5);
      expect(list.every((e) => e.level == 4), isTrue);
    });

    test('抽挑战题不会把条目算作「已学」', () async {
      final list = await repo.pickChallengeForParentTest(3, 3);
      expect(list, isNotEmpty);
      final learned = await repo.learnedIdiomsByLevel();
      expect(learned[3] ?? const <Idiom>[], isEmpty,
          reason: '挑战题不应写入学习状态');
    });

    test('7 天内刚考过的条目不再出现', () async {
      final now = DateTime.now();
      final list = await repo.pickChallengeForParentTest(3, 3);
      final target = list.first;
      await repo.recordParentTest(target.id, 3, true);
      await db.db.update(
        'parent_test',
        {'tested_at': now.subtract(const Duration(days: 2)).millisecondsSinceEpoch},
        where: 'item_id = ?',
        whereArgs: [target.id],
      );
      final again = await repo.pickChallengeForParentTest(3, 20);
      expect(again.any((e) => e.id == target.id), isFalse,
          reason: '刚考过的挑战题本轮不应再出现');
    });

    test('挑战级别高于当前前沿级别', () async {
      expect(await repo.challengeLevels(), [2, 3, 4]);
      await learnIdiomLevel(1);
      expect(await repo.challengeLevels(), [3, 4]);
    });
  });

  group('每日自测跨级组卷', () {
    test('已学内容跨级别时，自测卷覆盖 L1-L4', () async {
      // 模拟混合学习后的已学内容
      final learned = <int, List<Idiom>>{};
      for (var level = 1; level <= 4; level++) {
        learned[level] = [
          for (var i = 1; i <= 5; i++)
            Idiom(
              id: level * 100 + i,
              text: '成语${level * 100 + i}',
              pinyin: 'a b',
              meaning: '释义',
              sourceQuote: '出处',
              sourceBook: '书',
              example1: '例句一',
              example2: '例句二',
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
            )
        ];
      }
      final plan = DailyTestPlanner.plan(
        learnedByLevel: learned,
        learnedPoems: const {},
        total: 8,
      );
      final levels = plan.idioms.map((e) => e.level).toSet();
      expect(levels.length, greaterThanOrEqualTo(3),
          reason: '自测卷应覆盖多个难度级别，实际：$levels');
    });

    test('端到端：混合学习后，自测与家长测试都能覆盖 L3/L4', () async {
      // 一天的新学内容（家长默认 15 条 + 6 条余量）
      final today = await repo.newIdiomsMixed(21, challengeRatio: 0.2);
      expect(today.where((e) => e.level >= 3).isNotEmpty, isTrue,
          reason: '每天的新学内容里应出现 L3/L4');

      // 孩子把今天的都学完
      for (final e in today) {
        await repo.grade(e.id, ItemKind.idiom, Quality.good, DateTime.now());
      }

      // 每日自测：卷面跨多个难度
      final learned = await repo.learnedIdiomsByLevel();
      final plan = DailyTestPlanner.plan(
        learnedByLevel: learned,
        learnedPoems: const {},
        total: 10,
      );
      final levels = plan.idioms.map((e) => e.level).toSet();
      expect(levels.length, greaterThanOrEqualTo(3),
          reason: '自测卷应跨难度，实际：$levels');
      expect(levels.any((l) => l >= 3), isTrue,
          reason: '自测卷里应有 L3/L4，实际：$levels');

      // 家长测试：已学条目里能抽到 L3/L4
      final picks = <int, List<Idiom>>{};
      for (final level in [1, 2, 3, 4]) {
        picks[level] = (await repo.pickForParentTest(level, 5)).idioms;
      }
      expect(picks[3]!.isNotEmpty || picks[4]!.isNotEmpty, isTrue,
          reason: '家长测试应能抽到已学的 L3/L4');

      // 家长测试：挑战题能从更高级别里抽
      final challenge = await repo.pickChallengeForParentTest(4, 3);
      expect(challenge.length, 3);
      expect(challenge.every((e) => e.level == 4), isTrue);
    });
  });
}
