/// 家长「学习成果测试」抽题策略测试。
///
/// 核心保证（对应家长诉求「学会的少考、尽量考最近学的」）：
/// - 7 天内刚考过的，本轮不再出现（冷却期）；
/// - 优先抽最近学会的成语；
/// - 已经掌握得好的，排在后面，减少再考。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ziyouchengyu/core/srs.dart';
import 'package:ziyouchengyu/data/db.dart';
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

  /// 直接写一条学习状态（可控掌握度与时间）
  Future<void> seedState(
    int itemId, {
    required int mastery,
    required int stage,
    required DateTime lastReviewAt,
  }) async {
    await db.db.insert('review_state', {
      'profile_id': 1,
      'item_id': itemId,
      'kind': ItemKind.idiom,
      'stage': stage,
      'ease': 2.5,
      'interval_days': 1,
      'due_at': lastReviewAt.millisecondsSinceEpoch,
      'reps': 1,
      'lapses': 0,
      'consecutive_right': 1,
      'mastery': mastery,
      'last_result': 3,
      'last_review_at': lastReviewAt.millisecondsSinceEpoch,
    });
  }

  Future<List<int>> l1Ids() async {
    final rows = await db.db.rawQuery(
        "SELECT id FROM idiom WHERE level = 1 ORDER BY id LIMIT 10");
    return rows.map((r) => r['id'] as int).toList();
  }

  group('家长测试抽题策略', () {
    test('冷却期：7 天内刚考过的条目本轮不再出现', () async {
      final now = DateTime.now();
      final ids = await l1Ids();
      // 前 3 条标记为「3 天前刚考过」
      for (final id in ids.take(3)) {
        await repo.recordParentTest(id, 1, true);
        await db.db.update('parent_test',
            {'tested_at': now.subtract(const Duration(days: 3)).millisecondsSinceEpoch},
            where: 'item_id = ?', whereArgs: [id]);
      }
      // 其余条目都学过了
      for (final id in ids) {
        await seedState(id,
            mastery: 30,
            stage: 1,
            lastReviewAt: now.subtract(const Duration(days: 10)));
      }

      final pick = await repo.pickForParentTest(1, 3, now: now);
      final pickedIds = pick.idioms.map((e) => e.id).toSet();
      for (final id in ids.take(3)) {
        expect(pickedIds.contains(id), isFalse,
            reason: '3 天前刚考过的条目不应再出现');
      }
      expect(pick.cooldownSkipped, greaterThan(0));
    });

    test('冷却期过后（超过 7 天）可以再考', () async {
      final now = DateTime.now();
      final ids = await l1Ids();
      for (final id in ids.take(2)) {
        await repo.recordParentTest(id, 1, true);
        await db.db.update('parent_test',
            {'tested_at': now.subtract(const Duration(days: 10)).millisecondsSinceEpoch},
            where: 'item_id = ?', whereArgs: [id]);
      }
      for (final id in ids) {
        await seedState(id,
            mastery: 30,
            stage: 1,
            lastReviewAt: now.subtract(const Duration(days: 10)));
      }

      final pick = await repo.pickForParentTest(1, 3, now: now);
      expect(pick.cooldownSkipped, 0);
      final pickedIds = pick.idioms.map((e) => e.id).toSet();
      expect(pickedIds.contains(ids[0]), isTrue);
    });

    test('优先抽最近学会的成语', () async {
      final now = DateTime.now();
      final ids = await l1Ids();
      // ids[0] 是 30 天前学的，ids[1] 是昨天学的
      await seedState(ids[0],
          mastery: 30, stage: 1, lastReviewAt: now.subtract(const Duration(days: 30)));
      await seedState(ids[1],
          mastery: 30, stage: 1, lastReviewAt: now.subtract(const Duration(days: 1)));
      await seedState(ids[2],
          mastery: 30, stage: 1, lastReviewAt: now.subtract(const Duration(days: 20)));

      final pick = await repo.pickForParentTest(1, 1, now: now);
      expect(pick.idioms.length, 1);
      expect(pick.idioms.first.id, ids[1],
          reason: '应该优先考最近学会的那条');
    });

    test('已掌握的排在后面，减少再考机会', () async {
      final now = DateTime.now();
      final ids = await l1Ids();
      // ids[0] 已掌握（掌握度 90、阶段 6），但学习时间更近
      await seedState(ids[0],
          mastery: 90, stage: 6, lastReviewAt: now.subtract(const Duration(days: 1)));
      await seedState(ids[1],
          mastery: 20, stage: 1, lastReviewAt: now.subtract(const Duration(days: 5)));
      await seedState(ids[2],
          mastery: 25, stage: 1, lastReviewAt: now.subtract(const Duration(days: 6)));

      final pick = await repo.pickForParentTest(1, 1, now: now);
      expect(pick.idioms.first.id, ids[1],
          reason: '已掌握的条目应让位给还没掌握的');
    });

    test('题量不足时用冷却条目补齐，保证家长拿到足量题目', () async {
      final now = DateTime.now();
      final ids = await l1Ids();
      // 只有 2 条学过，且都被标记为刚考过
      for (final id in ids.take(2)) {
        await seedState(id,
            mastery: 30, stage: 1, lastReviewAt: now.subtract(const Duration(days: 2)));
        await repo.recordParentTest(id, 1, true);
      }

      final pick = await repo.pickForParentTest(1, 5, now: now);
      expect(pick.idioms.length, 2,
          reason: '题目不足时也应把已学的都抽出来，而不是返回空');
    });

    test('只抽该级别且已学过的成语', () async {
      final now = DateTime.now();
      final ids = await l1Ids();
      await seedState(ids[0],
          mastery: 30, stage: 1, lastReviewAt: now.subtract(const Duration(days: 2)));
      // 未学的条目不应被抽到
      final pick = await repo.pickForParentTest(1, 5, now: now);
      expect(pick.idioms.length, 1);
      expect(pick.idioms.first.id, ids[0]);
    });

    test('未学过的成语不出题', () async {
      final pick = await repo.pickForParentTest(1, 5);
      expect(pick.idioms, isEmpty);
    });

    test('不同档案的测试记录互不影响', () async {
      final now = DateTime.now();
      final ids = await l1Ids();
      final p2 = await repo.createProfile(name: '妹妹', avatar: '👧', grade: '三年级');

      // 档案 1 学过并考过 ids[0]
      repo.useProfile(1);
      await seedState(ids[0],
          mastery: 30, stage: 1, lastReviewAt: now.subtract(const Duration(days: 1)));
      await repo.recordParentTest(ids[0], 1, true);

      // 档案 2 学了同一条，但没考过
      repo.useProfile(p2.id);
      await db.db.insert('review_state', {
        'profile_id': p2.id,
        'item_id': ids[0],
        'kind': ItemKind.idiom,
        'stage': 1,
        'ease': 2.5,
        'interval_days': 1,
        'due_at': now.millisecondsSinceEpoch,
        'reps': 1,
        'lapses': 0,
        'consecutive_right': 1,
        'mastery': 30,
        'last_review_at': now.millisecondsSinceEpoch,
      });

      final pick = await repo.pickForParentTest(1, 5, now: now);
      expect(pick.idioms.length, 1,
          reason: '档案 2 没有考过，不应受档案 1 的冷却期影响');
      expect(pick.cooldownSkipped, 0);
    });
  });
}
