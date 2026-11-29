/// 每日自测的组卷策略（纯 Dart，可单测）。
///
/// 参考成熟学习平台的通行做法：
/// - Duolingo「每日挑战」：每天固定一次，可重做但只记最好成绩；
/// - Anki「leech」机制：反复出错的条目会被强制重现，直到稳定；
/// - 作业帮「每日一练 + 错题重做」：错题优先，重做成功才移出。
///
/// 规则：
/// 1. 生疏库条目优先（最多占总题数 40%），保证欠债优先偿还；
/// 2. 成语与古诗按 7:3 混合，古诗同样纳入自测；
/// 3. 难度尽量在 L1-L4 上均匀铺开，避免只考简单题；
/// 4. 总题量默认 10 题，题量不足时按实际可用条目缩减。
library;

import '../core/quiz.dart';
import '../data/models.dart';

/// 一份自测卷
class TestPlan {
  const TestPlan({
    required this.idioms,
    required this.poems,
    required this.unfamiliarCount,
    this.idiomTypes = const [],
  });

  /// 参与测试的成语（生疏条目排在前面）
  final List<Idiom> idioms;

  /// 参与测试的古诗
  final List<Poem> poems;

  /// 本卷包含的生疏条目数
  final int unfamiliarCount;

  /// 每条成语题对应的题型（与 idioms 一一对应）
  final List<QuestionType> idiomTypes;

  int get total => idioms.length + poems.length;

  bool get isEmpty => total == 0;
}

/// 自测组卷器
class DailyTestPlanner {
  /// 生成自测卷
  ///
  /// [total] 期望题量；[unfamiliarRatio] 生疏条目占比上限（默认 0.4）
  static TestPlan plan({
    required Map<int, List<Idiom>> learnedByLevel,
    required Map<int, List<Poem>> learnedPoems,
    List<Idiom> unfamiliarIdioms = const [],
    List<Poem> unfamiliarPoems = const [],
    int total = 10,
    double unfamiliarRatio = 0.4,
    int relationQuota = 4,
    int exampleQuota = 2,
  }) {
    // 1) 生疏条目优先（去重，取前若干）
    final unfIdioms = <Idiom>[];
    final seenIdiom = <int>{};
    for (final i in unfamiliarIdioms) {
      if (seenIdiom.add(i.id)) unfIdioms.add(i);
    }
    final unfPoems = <Poem>[];
    final seenPoem = <int>{};
    for (final p in unfamiliarPoems) {
      if (seenPoem.add(p.id)) unfPoems.add(p);
    }
    final unfQuota = (total * unfamiliarRatio).floor();
    final unfIdiomTake = unfIdioms.take(unfQuota).toList();
    var remain = unfQuota - unfIdiomTake.length;
    final unfPoemTake = <Poem>[];
    for (final p in unfPoems) {
      if (remain <= 0) break;
      unfPoemTake.add(p);
      remain--;
    }

    // 2) 剩余名额按成语:古诗 = 7:3 分配
    var left = total - unfIdiomTake.length - unfPoemTake.length;
    if (left < 0) left = 0;
    final extraIdiomQuota = (left * 0.7).round();
    final extraPoemQuota = left - extraIdiomQuota;

    // 3) 成语：按级别轮转取词，保证 L1-L4 均匀覆盖
    final idioms = <Idiom>[];
    final pickedIdiom = <int>{};
    for (final i in unfIdiomTake) {
      pickedIdiom.add(i.id);
      idioms.add(i);
    }
    final idiomQuota = unfIdiomTake.length + extraIdiomQuota;
    _takeByLevel(
      learnedByLevel,
      idiomQuota,
      pickedIdiom,
      (e) => idioms.add(e),
    );

    // 4) 古诗：同样按级别轮转
    final poems = <Poem>[];
    final pickedPoem = <int>{};
    for (final p in unfPoemTake) {
      pickedPoem.add(p.id);
      poems.add(p);
    }
    final poemQuota = unfPoemTake.length + extraPoemQuota;
    _takeByLevel(
      learnedPoems,
      poemQuota,
      pickedPoem,
      (e) => poems.add(e),
    );

    return TestPlan(
      idioms: idioms,
      poems: poems,
      unfamiliarCount: unfIdiomTake.length + unfPoemTake.length,
      idiomTypes: planTypes(
        idioms.length,
        relationQuota: relationQuota,
        exampleQuota: exampleQuota,
      ),
    );
  }

  /// 题型配比：穿插近义/反义选词与例句填空，其余按基础题型轮转。
  ///
  /// 关系题用于"加深理解"——不只是记住词义，还要知道它和哪些词接近/相反、
  /// 在句子里怎么用。
  static List<QuestionType> planTypes(
    int count, {
    int relationQuota = 4,
    int exampleQuota = 2,
  }) {
    const base = [
      QuestionType.meaningToWord,
      QuestionType.missingChar,
      QuestionType.pinyinToWord,
      QuestionType.arrange,
      QuestionType.dictation,
    ];
    final out = <QuestionType>[];
    var rel = 0;
    var ex = 0;
    var alt = 0;
    for (var i = 0; i < count; i++) {
      if (rel < relationQuota && i % 2 == 1) {
        out.add(alt % 2 == 0 ? QuestionType.synonymMatch : QuestionType.antonymMatch);
        rel++;
        alt++;
      } else if (ex < exampleQuota && i % 4 == 2) {
        out.add(QuestionType.exampleFill);
        ex++;
      } else {
        out.add(base[i % base.length]);
      }
    }
    return out;
  }

  /// 按 L1→L4 轮转取词，直到取满配额或用尽
  static void _takeByLevel<T>(
    Map<int, List<T>> byLevel,
    int quota,
    Set<int> picked,
    void Function(T) add,
  ) {
    final levels = [1, 2, 3, 4];
    final cursors = List<int>.filled(levels.length, 0);
    var count = 0;
    var progressed = true;
    while (count < quota && progressed) {
      progressed = false;
      for (var li = 0; li < levels.length; li++) {
        if (count >= quota) break;
        final pool = byLevel[levels[li]] ?? const [];
        while (cursors[li] < pool.length) {
          final item = pool[cursors[li]];
          cursors[li]++;
          final id = item is Idiom ? item.id : (item as Poem).id;
          if (picked.add(id)) {
            add(item);
            count++;
            progressed = true;
            break;
          }
        }
      }
    }
  }
}