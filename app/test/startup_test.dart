/// 启动流程回归测试：防止"打开一直转圈"这类问题再次发生。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ziyouchengyu/data/db.dart';
import 'package:ziyouchengyu/data/repository.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('启动流程', () {
    late AppDatabase db;
    late Repository repo;

    setUp(() async {
      db = await AppDatabase.open(path: inMemoryDatabasePath);
      repo = Repository(db);
    });

    tearDown(() async {
      await db.db.close();
    });

    test('连胜读写不抛异常（历史缺陷：写入多余 id 列导致 SQL 失败）', () async {
      final streak = await repo.reconcileStreak(DateTime.now());
      expect(streak.current, 0);
      // 再写一次，验证 upsert 路径同样正常
      final again = await repo.reconcileStreak(DateTime.now());
      expect(again.current, 0);
      expect(again.shieldCount, greaterThanOrEqualTo(1));
    });

    test('今日任务创建与更新不抛异常', () async {
      final task = await repo.ensureToday(DateTime.now());
      expect(task.date, isNotEmpty);
      final updated = task.copyWith(newDone: 3);
      await repo.updateTask(updated);
      final reread = await repo.ensureToday(DateTime.now());
      expect(reread.newDone, 3);
    });

    test('首次安装有默认档案，可直接登录', () async {
      final list = await repo.profiles();
      expect(list, isNotEmpty);
      expect(list.first.pin, isEmpty);
    });

    test('统计接口在空库下可用', () async {
      final stats = await repo.stats(DateTime.now());
      expect(stats['totalIdiom'], greaterThan(0));
      expect(stats['totalPoem'], greaterThan(0));
      expect(stats['unfamiliar'], 0);
    });
  });

  group('从旧版本升级', () {
    test('v1 旧库升级到 v2 不报错，且档案与内容可用', () async {
      final dir = await databaseFactoryFfi.getDatabasesPath();
      final path = p.join(dir, 'upgrade_test.db');
      for (final suffix in ['', '-journal', '-wal', '-shm']) {
        final f = File('$path$suffix');
        if (f.existsSync()) f.deleteSync();
      }

      // 造一个 v1 结构的旧库
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (d, v) async {
            await d.execute('CREATE TABLE idiom ('
                'id INTEGER PRIMARY KEY AUTOINCREMENT,'
                'text TEXT NOT NULL UNIQUE,'
                'pinyin TEXT NOT NULL,'
                'meaning TEXT NOT NULL)');
            await d.execute('CREATE TABLE review_state ('
                'item_id INTEGER NOT NULL, kind TEXT NOT NULL,'
                'stage INTEGER NOT NULL DEFAULT 0, ease REAL NOT NULL DEFAULT 2.5,'
                'interval_days REAL NOT NULL DEFAULT 0, due_at INTEGER NOT NULL,'
                'reps INTEGER NOT NULL DEFAULT 0, lapses INTEGER NOT NULL DEFAULT 0,'
                'consecutive_right INTEGER NOT NULL DEFAULT 0,'
                'mastery INTEGER NOT NULL DEFAULT 0,'
                'last_result INTEGER, last_review_at INTEGER,'
                'PRIMARY KEY (item_id, kind))');
            await d.execute('CREATE TABLE streak_state ('
                'id INTEGER PRIMARY KEY CHECK (id = 1),'
                'current INTEGER NOT NULL DEFAULT 0, longest INTEGER NOT NULL DEFAULT 0,'
                'shield_count INTEGER NOT NULL DEFAULT 0,'
                'last_checkin_date TEXT, shield_used_dates TEXT)');
            await d.insert('streak_state',
                {'id': 1, 'current': 5, 'longest': 5, 'shield_count': 1});
          },
        ),
      );
      await old.close();

      // 用 AppDatabase 打开，应走 onUpgrade 且不抛异常
      final db = await AppDatabase.open(path: path);
      final repo = Repository(db);
      final profiles = await repo.profiles();
      expect(profiles, isNotEmpty, reason: '升级后必须有可用档案');
      // 升级不得清空学习数据：v1 库里写入的连续打卡 5 天必须保留。
      // （历史缺陷：onUpgrade 曾 DROP 学习表，升级即清空进度。）
      final streak = await repo.reconcileStreak(DateTime.now());
      expect(streak.current, 5, reason: '升级后连续打卡天数必须保留');
      final task = await repo.ensureToday(DateTime.now());
      expect(task.date, isNotEmpty);
      await db.db.close();
    });
  });
}