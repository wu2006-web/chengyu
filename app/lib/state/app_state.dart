/// 全局状态：今日任务、连胜、偏好设置、成就。
library;

import 'package:flutter/material.dart';

import '../core/srs.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../services/notify.dart';
import '../services/services.dart';
import '../ui/theme.dart';

class AppState extends ChangeNotifier {
  AppState(this.repo);

  final Repository repo;

  StreakState streak = const StreakState();
  DailyTask task = const DailyTask(date: '');
  bool loading = true;

  bool showPinyin = true;
  FontScale fontScale = FontScale.standard;
  ThemeMode themeMode = ThemeMode.light;
  int dailyNewTarget = 15;
  bool reminderOn = false;

  /// 新解锁的成就（用于弹窗）
  List<Achievement> unlocked = [];

  /// 刚刚完成打卡（首页据此庆祝）
  bool justCheckedIn = false;

  // ============ 用户档案 ============

  /// 全部档案
  List<Profile> profiles = [];

  /// 当前登录的档案
  Profile? profile;

  /// 生疏条目数量
  int unfamiliarCount = 0;

  /// 今日自测是否已完成
  bool testDoneToday = false;

  /// 今日自测得分（未做为 null）
  int? testScore;

  /// 及格线
  int passLine = 80;

  /// 每日新学里「挑战题」（更高级别内容）的占比，0 表示不混入。
  ///
  /// 用来解决「每天学的都是同一个级别」：默认 20% 的新学内容
  /// 从更高级别里抽，让孩子提前接触 L3/L4。
  double challengeRatio = 0.2;

  /// 家长中心口令（本地保存，可自行修改）
  String parentPin = '1234';

  bool get isLoggedIn => profile != null;

  /// 载入档案列表
  Future<void> loadProfiles() async {
    profiles = await repo.profiles();
    notifyListeners();
  }

  /// 登录（切换档案）
  Future<void> login(Profile p) async {
    profile = p;
    repo.useProfile(p.id);
    await repo.setSetting('current_profile_id', '');
    await repo.touchLogin(p.id);
    dailyNewTarget = p.targetNew;
    await repo.setSetting('daily_new_target', '');
    streak = await repo.reconcileStreak(now);
    task = await repo.ensureToday(now, targetNew: dailyNewTarget);
    await _refreshExtras();
    notifyListeners();
  }

  /// 退出登录
  Future<void> logout() async {
    profile = null;
    notifyListeners();
  }

  Future<void> _refreshExtras() async {
    unfamiliarCount = await repo.unfamiliarCount();
    final t = await repo.testOf(now);
    testDoneToday = t != null;
    testScore = t?.score;
  }

  DateTime get now => DateTime.now();

  /// 初始化失败时的错误信息（用于在界面上提示，而不是一直转圈）
  String? initError;

  /// 启动初始化。任何异常都不会让 App 卡在加载态。
  Future<void> init() async {
    try {
      await _initInner();
    } catch (e, st) {
      debugPrint('初始化失败：$e');
      debugPrintStack(stackTrace: st);
      initError = '$e';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> _initInner() async {
    showPinyin = await repo.getBoolSetting('show_pinyin', true);
    final scaleName = await repo.getSetting('font_scale');
    fontScale = FontScale.values.firstWhere(
      (e) => e.name == scaleName,
      orElse: () => FontScale.standard,
    );
    final dark = await repo.getBoolSetting('dark_mode', false);
    themeMode = dark ? ThemeMode.dark : ThemeMode.light;
    dailyNewTarget = await repo.getIntSetting('daily_new_target', 15);
    reminderOn = await repo.getBoolSetting('reminder_on', false);
    passLine = await repo.getIntSetting('test_pass_line', 80);
    challengeRatio = (await repo.getIntSetting('challenge_ratio', 20)) / 100;
    parentPin = await repo.getSetting('parent_pin') ?? '1234';

    // 恢复上次登录的档案
    profiles = await repo.profiles();
    final savedId = int.tryParse(await repo.getSetting('current_profile_id') ?? '');
    Profile? target;
    if (savedId != null) {
      for (final p in profiles) {
        if (p.id == savedId) target = p;
      }
    }
    target ??= profiles.isNotEmpty ? profiles.first : null;
    if (target != null) {
      profile = target;
      repo.useProfile(target.id);
      dailyNewTarget = target.targetNew;
    }

    streak = await repo.reconcileStreak(now);
    task = await repo.ensureToday(now, targetNew: dailyNewTarget);
    await SpeechService.instance.init();
    await SpeechService.instance.scanPacks();
    if (reminderOn) await ReminderService.instance.scheduleDaily();
    await _refreshExtras();
  }

  Future<void> refreshTask() async {
    task = await repo.ensureToday(now, targetNew: dailyNewTarget);
    streak = await repo.loadStreak();
    await _refreshExtras();
    notifyListeners();
  }

  /// 完整重载（从备份恢复后调用）。
  ///
  /// 恢复会重建档案，profile_id 可能与恢复前不同，
  /// 因此不能只刷新任务，要重新走一遍初始化流程。
  Future<void> reloadAll() async {
    try {
      await _initInner();
    } catch (e) {
      debugPrint('恢复后重载失败：$e');
      initError = '$e';
    }
    notifyListeners();
  }

  /// 记录"新学"完成
  Future<void> recordNewLearned(int count) async {
    task = task.copyWith(newDone: task.newDone + count);
    await repo.updateTask(task);
    notifyListeners();
    await _autoCheckIn();
  }

  /// 记录"复习"完成
  Future<void> recordReviewed(int count) async {
    task = task.copyWith(reviewDone: task.reviewDone + count);
    await repo.updateTask(task);
    notifyListeners();
    await _autoCheckIn();
  }

  /// 学完一首古诗。
  ///
  /// 与成语一致：首次学完计入「学新」进度，并在今日待学列表中消失。
  /// 已在复习队列里的（wasNew 为 false）计入「复习」进度。
  Future<void> learnPoem(Poem poem, {required int quality}) async {
    final before = await repo.stateOf(poem.id, ItemKind.poem);
    final wasNew = before.isNew;
    final next = await repo.grade(poem.id, ItemKind.poem, quality, now);
    await repo.unlockCollection(poem.id, ItemKind.poem, poem.level, next);
    if (wasNew) {
      await recordNewLearned(1);
    } else {
      await recordReviewed(1);
    }
  }

  /// 复习一条内容：更新掌握度、生疏状态（连对 2 次移出生疏库）
  Future<void> reviewOne(int itemId, String kind, int quality) async {
    await repo.grade(itemId, kind, quality, now);
    await repo.bumpUnfamiliar(itemId, kind, quality != Quality.again);
    await _refreshExtras();
  }

  /// 每日自测完成：记录成绩；不及格把涉及的条目加入生疏库
  Future<void> finishDailyTest({
    required int score,
    required int total,
    required bool passed,
    required List<int> failedIdiomIds,
    required List<int> failedPoemIds,
    List<int> allTestedIdiomIds = const [],
  }) async {
    await repo.saveTest(DailyTestRecord(
      date: dateKey(now),
      score: score,
      total: total,
      passed: passed,
    ));
    if (!passed) {
      // 不及格：本次抽到的条目全部进入生疏库，次日加强
      for (final id in allTestedIdiomIds) {
        await repo.markUnfamiliar(id, ItemKind.idiom, source: 'test');
        // 加强：立即到期，缩短复习间隔
        await repo.grade(id, ItemKind.idiom, Quality.again, now);
      }
      for (final id in failedPoemIds) {
        await repo.markUnfamiliar(id, ItemKind.poem, source: 'test');
        await repo.grade(id, ItemKind.poem, Quality.again, now);
      }
    }
    task = task.copyWith(testDone: true);
    await repo.updateTask(task);
    await _refreshExtras();
    notifyListeners();
  }

  /// 设置家长中心口令
  Future<void> setParentPin(String pin) async {
    parentPin = pin;
    await repo.setSetting('parent_pin', pin);
    notifyListeners();
  }

  /// 设置及格线
  Future<void> setPassLine(int v) async {
    passLine = v;
    await repo.setSetting('test_pass_line', '');
    notifyListeners();
  }

  /// 设置每日新学里的挑战题占比（0 ~ 1）
  Future<void> setChallengeRatio(double v) async {
    challengeRatio = v.clamp(0, 1);
    await repo.setSetting('challenge_ratio', '${(challengeRatio * 100).round()}');
    notifyListeners();
  }

  /// 记录"闯关"完成
  Future<void> recordGameDone() async {
    task = task.copyWith(gameDone: task.gameDone + 1);
    await repo.updateTask(task);
    notifyListeners();
    await _autoCheckIn();
  }

  /// 三项任务完成即自动打卡
  Future<void> _autoCheckIn() async {
    if (!task.allDone || task.checkedIn) return;
    final ok = await tryCheckIn();
    if (ok) justCheckedIn = true;
  }

  Future<void> addMinutes(int minutes) async {
    task = task.copyWith(minutes: task.minutes + minutes);
    await repo.updateTask(task);
  }

  /// 三项任务全部完成 → 打卡
  Future<bool> tryCheckIn() async {
    if (!task.allDone || task.checkedIn) return false;
    final updated = task.copyWith(checkedIn: true);
    await repo.updateTask(updated);
    task = updated;
    streak = Streak.checkIn(await repo.loadStreak(), now);
    await repo.saveStreak(streak);
    final got = await repo.refreshAchievements(now);
    if (got.isNotEmpty) unlocked = got;
    notifyListeners();
    return true;
  }

  Future<void> setShowPinyin(bool v) async {
    showPinyin = v;
    await repo.setSetting('show_pinyin', v ? '1' : '0');
    notifyListeners();
  }

  Future<void> setFontScale(FontScale v) async {
    fontScale = v;
    await repo.setSetting('font_scale', v.name);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode v) async {
    themeMode = v;
    await repo.setSetting('dark_mode', v == ThemeMode.dark ? '1' : '0');
    notifyListeners();
  }

  Future<void> setDailyTarget(int v) async {
    dailyNewTarget = v;
    await repo.setSetting('daily_new_target', '$v');
    await refreshTask();
  }

  Future<void> setReminder(bool v) async {
    reminderOn = v;
    await repo.setSetting('reminder_on', v ? '1' : '0');
    if (v) {
      await ReminderService.instance.scheduleDaily();
    } else {
      await ReminderService.instance.cancel();
    }
    notifyListeners();
  }

  void clearUnlocked() {
    unlocked = [];
    justCheckedIn = false;
    notifyListeners();
  }
}