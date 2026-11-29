/// v2 新功能测试：多档案隔离、生疏库闭环、每日自测组卷。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ziyouchengyu/core/daily_test.dart';
import 'package:ziyouchengyu/core/srs.dart';
import 'package:ziyouchengyu/data/db.dart';
import 'package:ziyouchengyu/data/models.dart';
import 'package:ziyouchengyu/data/repository.dart';

Idiom mkIdiom(int id, int level, [String? text]) => Idiom(
      id: id,
      text: text ?? '成语$id',
      pinyin: 'cheng yu $id',
      meaning: '释义$id',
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
      themeIds: const ['study'],
    );

Poem mkPoem(int id, int level) => Poem(
      id: id,
      title: '诗$id',
      author: '作者',
      dynasty: '唐',
      lines: const ['第一句', '第二句'],
      rhythm: '',
      notes: '',
      translation: '',
      appreciation: '',
      imagery: const ['月'],
      emotions: const ['思乡'],
      famousLines: const [],
      level: level,
    );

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

  group('多档案隔离', () {
    test('默认档案已创建', () async {
      final list = await repo.profiles();
      expect(list.length, 1);
      expect(list.first.name, '小朋友');
    });

    test('两个档案的学习数据互不干扰', () async {
      final a = await repo.createProfile(
          name: '小明', avatar: '👦', grade: '四年级');
      final b = await repo.createProfile(
          name: '小红', avatar: '👧', grade: '五年级');
      expect((await repo.profiles()).length, 3);

      // 小明学 2 条
      repo.useProfile(a.id);
      final now = DateTime.now();
      final fresh = await repo.newIdioms(2);
      for (final i in fresh) {
        await repo.grade(i.id, ItemKind.idiom, Quality.good, now);
      }
      expect((await repo.learnedIdiomsByLevel()).isNotEmpty, isTrue);
      final learnedMap = await repo.learnedIdiomsByLevel();
      expect(learnedMap.values.fold<int>(0, (a, b) => a + b.length), 2);

      // 小红没有任何学习记录
      repo.useProfile(b.id);
      expect((await repo.learnedIdiomsByLevel()).isEmpty, isTrue);
      expect((await repo.newIdioms(2)).length, 2);
    });

    test('删除档案不影响其他档案', () async {
      final a = await repo.createProfile(
          name: '临时', avatar: '🐼', grade: '四年级');
      repo.useProfile(a.id);
      await repo.grade(1, ItemKind.idiom, Quality.good, DateTime.now());
      final removed = await repo.deleteProfile(a.id);
      expect(removed, isTrue);
      expect((await repo.profiles()).any((p) => p.name == '临时'), isFalse);
      // 默认档案的数据仍完好
      repo.useProfile(1);
      expect((await repo.profiles()).length, greaterThanOrEqualTo(1));
    });
  });

  group('生疏库', () {
    test('标记后计数增加，连续答对 2 次自动移出', () async {
      await repo.markUnfamiliar(5, ItemKind.idiom, source: 'test');
      expect(await repo.unfamiliarCount(), 1);
      final list = await repo.unfamiliarIdioms();
      expect(list.first.id, 5);

      await repo.bumpUnfamiliar(5, ItemKind.idiom, true);
      expect(await repo.unfamiliarCount(), 1, reason: '只连对 1 次仍在生疏库');
      await repo.bumpUnfamiliar(5, ItemKind.idiom, true);
      expect(await repo.unfamiliarCount(), 0, reason: '连对 2 次移出生疏库');
    });

    test('再次答错会重置连对计数', () async {
      await repo.markUnfamiliar(7, ItemKind.idiom);
      await repo.bumpUnfamiliar(7, ItemKind.idiom, true);
      await repo.bumpUnfamiliar(7, ItemKind.idiom, false);
      await repo.bumpUnfamiliar(7, ItemKind.idiom, true);
      expect(await repo.unfamiliarCount(), 1);
    });

    test('生疏库按档案隔离', () async {
      final b = await repo.createProfile(
          name: '小红', avatar: '👧', grade: '四年级');
      await repo.markUnfamiliar(3, ItemKind.idiom);
      expect(await repo.unfamiliarCount(), 1);
      repo.useProfile(b.id);
      expect(await repo.unfamiliarCount(), 0);
    });
  });

  group('每日自测', () {
    test('记录保存与读取', () async {
      expect(await repo.testOf(DateTime.now()), isNull);
      await repo.saveTest(DailyTestRecord(
        date: dateKey(DateTime.now()),
        score: 85,
        total: 10,
        passed: true,
      ));
      final rec = await repo.testOf(DateTime.now());
      expect(rec, isNotNull);
      expect(rec!.score, 85);
      expect(rec.passed, isTrue);
    });

    test('组卷：生疏优先且占比受限', () {
      final learned = {
        1: [for (var i = 1; i <= 10; i++) mkIdiom(i, 1)],
        2: [for (var i = 11; i <= 20; i++) mkIdiom(i, 2)],
      };
      final unf = [mkIdiom(101, 1), mkIdiom(102, 2)];
      final plan = DailyTestPlanner.plan(
        learnedByLevel: learned,
        learnedPoems: const {},
        unfamiliarIdioms: unf,
        total: 10,
      );
      expect(plan.unfamiliarCount, lessThanOrEqualTo(4));
      expect(plan.total, lessThanOrEqualTo(10));
      // 生疏条目排在最前
      expect(plan.idioms.first.id, 101);
    });

    test('组卷：难度覆盖多个级别', () {
      final learned = {
        1: [for (var i = 1; i <= 6; i++) mkIdiom(i, 1)],
        2: [for (var i = 11; i <= 16; i++) mkIdiom(i, 2)],
        3: [for (var i = 21; i <= 26; i++) mkIdiom(i, 3)],
      };
      final plan = DailyTestPlanner.plan(
        learnedByLevel: learned,
        learnedPoems: const {},
        total: 9,
      );
      final levels = plan.idioms.map((e) => e.level).toSet();
      expect(levels.length, greaterThanOrEqualTo(2));
    });

    test('组卷：古诗与成语混合', () {
      final learned = {1: [for (var i = 1; i <= 20; i++) mkIdiom(i, 1)]};
      final poems = {1: [for (var i = 1; i <= 5; i++) mkPoem(i, 1)]};
      final plan = DailyTestPlanner.plan(
        learnedByLevel: learned,
        learnedPoems: poems,
        total: 10,
      );
      expect(plan.poems, isNotEmpty);
      expect(plan.idioms, isNotEmpty);
      expect(plan.total, 10);
    });

    test('组卷：无可测内容时返回空卷', () {
      final plan = DailyTestPlanner.plan(
        learnedByLevel: const {},
        learnedPoems: const {},
      );
      expect(plan.isEmpty, isTrue);
    });
  });
}