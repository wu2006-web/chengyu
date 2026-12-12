/// 学习数据备份导出/恢复测试。
///
/// 核心保证：
/// - 备份只含学习数据，内容库由种子再生；
/// - 备份以词条文本作键，**内容库增删条目后仍能正确映射**（不按 id 记）；
/// - 多档案结构与数据隔离在恢复后保持不变。
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ziyouchengyu/core/srs.dart';
import 'package:ziyouchengyu/data/backup.dart';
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

  /// 造一份「孩子学了不少内容」的状态
  Future<void> seedLearningProgress() async {
    final now = DateTime.now();
    // 两个档案
    final p2 = await repo.createProfile(name: '妹妹', avatar: '👧', grade: '三年级');
    repo.useProfile(1);

    final fresh = await repo.newIdioms(5);
    for (final item in fresh) {
      await repo.grade(item.id, ItemKind.idiom, Quality.good, now);
    }
    await repo.markWrong(fresh[0].id, ItemKind.idiom, now);
    await repo.toggleFavorite(fresh[1].id, ItemKind.idiom);
    await repo.markUnfamiliar(fresh[2].id, ItemKind.idiom);
    await repo.updateTask(
      (await repo.ensureToday(now)).copyWith(newDone: 5, checkedIn: true),
    );
    await repo.saveStreak(const StreakState(current: 7, longest: 9, shieldCount: 1));
    await repo.setSetting('font_scale', 'large');

    // 第二个档案也写一点数据，验证隔离
    repo.useProfile(p2.id);
    await repo.grade(fresh[0].id, ItemKind.idiom, Quality.good, now);
    await repo.saveStreak(const StreakState(current: 2, longest: 2));
  }

  group('备份导出', () {
    test('导出内容含学习数据与设置，且不含内容库', () async {
      await seedLearningProgress();
      final json = await LearningBackup.instance.exportJson(db.db);
      final decoded = jsonDecode(json) as Map<String, Object?>;

      expect(decoded['format'], 'ziyou-backup');
      expect(decoded['formatVersion'], kBackupFormatVersion);
      expect(decoded['profiles'], isA<List>());
      expect(decoded['settings'], isA<Map>());

      // 不应包含内容库（体积极小、可再生）
      expect(json.contains('"meaning"'), isFalse,
          reason: '备份不应包含成语释义等内容库字段');
      expect(json.contains('"translation"'), isFalse,
          reason: '备份不应包含古诗译文等内容库字段');

      final profiles = decoded['profiles'] as List;
      expect(profiles.length, 2);
      final first = profiles[0] as Map<String, Object?>;
      expect(first['reviewState'], isA<List>());
      expect((first['reviewState'] as List).length, greaterThan(0));
    });

    test('备份以词条文本作键，而非数据库 id', () async {
      await seedLearningProgress();
      final json = await LearningBackup.instance.exportJson(db.db);
      final decoded = jsonDecode(json) as Map<String, Object?>;
      final profiles = decoded['profiles'] as List;
      final reviewState = (profiles[0]['reviewState'] as List);

      for (final e in reviewState) {
        final m = e as Map<String, Object?>;
        expect(m['key'], isA<String>(), reason: '键必须是词条文本');
        expect(m.containsKey('itemId'), isFalse, reason: '不应记录数据库 id');
      }
      // 键应是真实的成语文本
      final keys = reviewState.map((e) => (e as Map)['key'] as String).toSet();
      expect(keys.any((k) => k.isNotEmpty), isTrue);
    });
  });

  group('备份恢复', () {
    test('恢复后学习进度完整还原', () async {
      await seedLearningProgress();

      // 记下恢复前的状态
      final beforeStates =
          await db.db.query('review_state', where: 'profile_id = 1');
      final beforeStreak = await repo.loadStreak();
      final beforeWrongs = await db.db.query('wrong_book');
      final beforeFavs = await db.db.query('favorite');
      final beforeUnfamiliar = await db.db.query('unfamiliar');

      final json = await LearningBackup.instance.exportJson(db.db);

      // 清空后恢复
      final report =
          await LearningBackup.instance.restoreFromJson(db.db, json);
      expect(report.profiles, 2);
      expect(report.records, greaterThan(0));

      final afterStates =
          await db.db.query('review_state', where: 'profile_id = 1');
      expect(afterStates.length, beforeStates.length);
      // 关键：恢复后的 stage/mastery 必须与原来一致（证明映射正确）
      final beforeByKey = <String, Map<String, Object?>>{};
      for (final s in beforeStates) {
        beforeByKey['${s['item_id']}'] = s;
      }
      for (final s in afterStates) {
        final b = beforeByKey['${s['item_id']}'];
        expect(b, isNotNull);
        expect(s['stage'], b!['stage']);
        expect(s['mastery'], b['mastery']);
        expect(s['reps'], b['reps']);
      }

      final afterStreak = await repo.loadStreak();
      expect(afterStreak.current, beforeStreak.current);
      expect(afterStreak.longest, beforeStreak.longest);
      expect(afterStreak.shieldCount, beforeStreak.shieldCount);

      expect((await db.db.query('wrong_book')).length, beforeWrongs.length);
      expect((await db.db.query('favorite')).length, beforeFavs.length);
      expect((await db.db.query('unfamiliar')).length, beforeUnfamiliar.length);

      expect(await repo.getSetting('font_scale'), 'large');
    });

    test('恢复后多档案隔离仍然成立', () async {
      await seedLearningProgress();
      final json = await LearningBackup.instance.exportJson(db.db);

      await LearningBackup.instance.restoreFromJson(db.db, json);

      final profiles = await repo.profiles();
      expect(profiles.length, 2);

      // 两个档案的连胜天数不同，恢复后仍应不同
      final streaks = await db.db.query('streak_state', orderBy: 'profile_id ASC');
      expect(streaks.length, 2);
      final currents = streaks.map((s) => s['current']).toSet();
      expect(currents.length, 2, reason: '不同档案的连胜天数不应被合并');

      // 档案 1 的复习记录数应与恢复前一致，档案 2 独立
      final p1States = await db.db.query('review_state',
          where: 'profile_id = ?', whereArgs: [1]);
      final p2States = await db.db.query('review_state',
          where: 'profile_id = ?', whereArgs: [2]);
      expect(p1States.length, greaterThan(p2States.length));
    });

    test('内容库变动后恢复仍然正确映射（不按 id 记）', () async {
      await seedLearningProgress();
      final json = await LearningBackup.instance.exportJson(db.db);

      // 模拟「内容库变了」：删掉前几条成语，导致后续 id 位移。
      // 若备份按 id 记录，恢复后进度就会张冠李戴。
      await db.db.execute('DELETE FROM idiom WHERE id <= 3');

      final report = await LearningBackup.instance.restoreFromJson(db.db, json);
      expect(report.skipped, greaterThan(0),
          reason: '已删除的词条应被计入跳过数');

      // 关键校验：恢复后的复习记录，其词条文本必须与备份里记录的一致
      final decoded = jsonDecode(json) as Map<String, Object?>;
      final profiles = decoded['profiles'] as List;
      final src = profiles[0] as Map<String, Object?>;
      final srcStates = (src['reviewState'] as List)
          .map((e) => (e as Map)['key'] as String)
          .toSet();

      final rows = await db.db.rawQuery(
          'SELECT i.text AS text FROM review_state r '
          'JOIN idiom i ON i.id = r.item_id WHERE r.profile_id = 1');
      for (final r in rows) {
        expect(srcStates.contains(r['text'] as String), isTrue,
            reason: '恢复后的词条必须属于备份里的原文，不能错位');
      }
    });

    test('恢复后可继续正常学习，不抛异常', () async {
      await seedLearningProgress();
      final json = await LearningBackup.instance.exportJson(db.db);
      await LearningBackup.instance.restoreFromJson(db.db, json);

      final now = DateTime.now();
      repo.useProfile(1);
      final fresh = await repo.newIdioms(3);
      expect(fresh.length, 3);
      final st = await repo.grade(fresh.first.id, ItemKind.idiom, Quality.good, now);
      expect(st.reps, greaterThan(0));
    });

    test('非本应用的备份文件被拒绝', () async {
      expect(
        () => LearningBackup.instance
            .restoreFromJson(db.db, jsonEncode({'format': 'other'})),
        throwsA(isA<FormatException>()),
      );
    });

    test('版本过新的备份文件被拒绝', () async {
      expect(
        () => LearningBackup.instance.restoreFromJson(db.db, jsonEncode({
          'format': 'ziyou-backup',
          'formatVersion': kBackupFormatVersion + 1,
          'profiles': [],
        })),
        throwsA(isA<FormatException>()),
      );
    });

    test('合并模式不清空现有数据', () async {
      await seedLearningProgress();
      final json = await LearningBackup.instance.exportJson(db.db);
      final before = await db.db.query('review_state');

      await LearningBackup.instance.restoreFromJson(db.db, json,
          replaceExisting: false);

      final after = await db.db.query('review_state');
      expect(after.length, greaterThanOrEqualTo(before.length));
    });
  });
}
