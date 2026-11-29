/// 数据层集成测试：真实 SQLite（ffi），验证建表、种子写入与仓储操作。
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
    // 每个用例使用独立的内存库，互不干扰
    db = await AppDatabase.open(path: inMemoryDatabasePath);
    repo = Repository(db);
  });

  tearDown(() async {
    await db.db.close();
  });

  test('建表成功并写入种子内容', () async {
    final tables = await db.db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table'");
    final names = tables.map((e) => e['name'] as String).toSet();
    expect(names.contains('idiom'), isTrue);
    expect(names.contains('poem'), isTrue);
    expect(names.contains('review_state'), isTrue);
    expect(names.contains('daily_task'), isTrue);
    expect(names.contains('streak_state'), isTrue);
    expect(names.contains('collection'), isTrue);

    final idiomCount =
        (await db.db.rawQuery('SELECT COUNT(*) AS c FROM idiom')).first['c'];
    final poemCount =
        (await db.db.rawQuery('SELECT COUNT(*) AS c FROM poem')).first['c'];
    expect(idiomCount as int, greaterThan(50));
    expect(poemCount as int, greaterThan(10));
  });

  test('今日任务：目标与进度按规则推进', () async {
    final now = DateTime.now();
    final task = await repo.ensureToday(now);
    expect(task.targetNew, 15);
    expect(task.allDone, isFalse);

    final updated = task.copyWith(newDone: 15, reviewDone: 0, gameDone: 0);
    await repo.updateTask(updated);
    final reread = await repo.ensureToday(now);
    expect(reread.newDone, 15);
  });

  test('新学队列：取未学过的成语并随复习后减少', () async {
    final now = DateTime.now();
    final fresh = await repo.newIdioms(5);
    expect(fresh.length, 5);

    final first = fresh.first;
    await repo.grade(first.id, ItemKind.idiom, Quality.good, now);

    final again = await repo.newIdioms(5);
    expect(again.any((e) => e.id == first.id), isFalse);
  });

  test('复习队列：评分后按间隔重新排期', () async {
    final now = DateTime.now();
    final fresh = await repo.newIdioms(1);
    final item = fresh.first;
    await repo.grade(item.id, ItemKind.idiom, Quality.good, now);

    // 新内容 10 分钟后到期，暂时不在到期队列里
    final dueNow = await repo.dueIdioms(now, 10);
    expect(dueNow.any((e) => e.id == item.id), isFalse);

    final later = now.add(const Duration(days: 1, minutes: 1));
    final dueLater = await repo.dueIdioms(later, 10);
    expect(dueLater.any((e) => e.id == item.id), isTrue);
  });

  test('图鉴点亮与掌握统计', () async {
    final now = DateTime.now();
    final fresh = await repo.newIdioms(1);
    final item = fresh.first;
    var st = await repo.stateOf(item.id, ItemKind.idiom);
    for (var i = 0; i < 6; i++) {
      st = await repo.grade(item.id, ItemKind.idiom, Quality.good, now);
    }
    await repo.unlockCollection(item.id, ItemKind.idiom, item.level, st);
    expect(await repo.learnedCount(ItemKind.idiom), 1);
    expect(await repo.masteredCount(ItemKind.idiom), greaterThanOrEqualTo(1));
    final progress = await repo.themeProgress();
    expect(progress.isNotEmpty, isTrue);
  });

  test('搜索：支持词条与拼音首字母', () async {
    final byText = await repo.search('胸有成竹');
    expect(byText.isNotEmpty, isTrue);
    final byInitials = await repo.search('xycz');
    expect(byInitials.any((e) => e.text == '胸有成竹'), isTrue);
  });

  test('错题本：答错记录、答对后消解', () async {
    final now = DateTime.now();
    final fresh = await repo.newIdioms(1);
    final item = fresh.first;
    await repo.grade(item.id, ItemKind.idiom, Quality.again, now);
    final wrongs = await repo.wrongIdioms();
    expect(wrongs.any((e) => e.id == item.id), isTrue);
    await repo.grade(item.id, ItemKind.idiom, Quality.good, now);
    final after = await repo.wrongIdioms();
    expect(after.any((e) => e.id == item.id), isFalse);
  });

  test('收藏与每日一成语固定同一条', () async {
    final now = DateTime.now();
    await repo.toggleFavorite(1, ItemKind.idiom);
    expect(await repo.isFavorite(1, ItemKind.idiom), isTrue);
    await repo.toggleFavorite(1, ItemKind.idiom);
    expect(await repo.isFavorite(1, ItemKind.idiom), isFalse);

    final a = await repo.dailyIdiom(now);
    final b = await repo.dailyIdiom(now);
    expect(a.id, b.id);
  });

  test('家长测试：只抽已学过的成语，并按级别分组', () async {
    final now = DateTime.now();
    // 未学习时没有任何可测条目
    expect(await repo.learnedIdiomsByLevel(), isEmpty);

    // 学习若干条后按级别分组
    final fresh = await repo.newIdioms(6);
    for (final i in fresh) {
      await repo.grade(i.id, ItemKind.idiom, Quality.good, now);
    }
    final byLevel = await repo.learnedIdiomsByLevel();
    expect(byLevel, isNotEmpty);
    for (final e in byLevel.entries) {
      expect(e.key, inInclusiveRange(1, 4));
      expect(e.value, isNotEmpty);
      for (final i in e.value) {
        expect(i.level, e.key);
      }
    }

    // 抽样：不超过可用数量，且都是已学过的
    final sample = await repo.sampleLearnedByLevel(1, 3);
    expect(sample.length, lessThanOrEqualTo(3));
    for (final i in sample) {
      expect(i.level, 1);
      final st = await repo.stateOf(i.id, ItemKind.idiom);
      expect(st.reps, greaterThan(0));
    }

    // 抽样数量超过可用数量时返回全部
    final all = await repo.sampleLearnedByLevel(1, 999);
    expect(all.length, (byLevel[1] ?? []).length);
  });

  test('统计与成就进度可读取', () async {
    final stats = await repo.stats(DateTime.now());
    expect(stats.containsKey('learnedIdiom'), isTrue);
    expect(stats.containsKey('totalIdiom'), isTrue);
    final unlocked = await repo.refreshAchievements(DateTime.now());
    expect(unlocked, isNotNull);
  });

  test('接龙与飞花令的数据检索可用', () async {
    final chain = await repo.idiomsStartingWith('守');
    expect(chain.any((e) => e.text == '守株待兔'), isTrue);
    final poems = await repo.poemsWithImagery('月');
    expect(poems, isNotEmpty);
  });
}