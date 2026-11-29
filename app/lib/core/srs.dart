/// 间隔重复引擎（SM-2 变体，针对儿童学习调参）+ 掌握度 + 打卡连胜。
/// 本文件为纯 Dart 逻辑，不依赖任何平台插件，可直接单元测试。
library;

/// 复习项类型
class ItemKind {
  static const String idiom = 'idiom';
  static const String poem = 'poem';
}

/// 质量分（对应学习卡上的三个按钮）
class Quality {
  /// 再看一遍 —— 没记住
  static const int again = 1;

  /// 有点难 —— 记得但不牢
  static const int hard = 2;

  /// 记住了 —— 秒答
  static const int good = 3;
}

/// 一条内容（成语或古诗）的复习状态
class ReviewState {
  const ReviewState({
    required this.itemId,
    required this.kind,
    this.stage = 0,
    this.ease = 2.5,
    this.intervalDays = 0,
    required this.dueAt,
    this.reps = 0,
    this.lapses = 0,
    this.consecutiveRight = 0,
    this.mastery = 0,
    this.lastResult,
    this.lastReviewAt,
  });

  final int itemId;
  final String kind;

  /// 阶梯阶段（0 表示新内容）
  final int stage;

  /// 难度系数（保留扩展空间，V1 不参与计算）
  final double ease;

  /// 当前间隔（天）
  final double intervalDays;

  /// 下次到期时间
  final DateTime dueAt;

  /// 累计复习次数
  final int reps;

  /// 累计遗忘次数
  final int lapses;

  /// 连续答对次数
  final int consecutiveRight;

  /// 掌握度 0-100
  final int mastery;

  /// 最近一次质量分
  final int? lastResult;

  /// 最近一次复习时间
  final DateTime? lastReviewAt;

  bool get isNew => stage == 0 && reps == 0;

  ReviewState copyWith({
    int? stage,
    double? ease,
    double? intervalDays,
    DateTime? dueAt,
    int? reps,
    int? lapses,
    int? consecutiveRight,
    int? mastery,
    int? lastResult,
    DateTime? lastReviewAt,
  }) {
    return ReviewState(
      itemId: itemId,
      kind: kind,
      stage: stage ?? this.stage,
      ease: ease ?? this.ease,
      intervalDays: intervalDays ?? this.intervalDays,
      dueAt: dueAt ?? this.dueAt,
      reps: reps ?? this.reps,
      lapses: lapses ?? this.lapses,
      consecutiveRight: consecutiveRight ?? this.consecutiveRight,
      mastery: mastery ?? this.mastery,
      lastResult: lastResult ?? this.lastResult,
      lastReviewAt: lastReviewAt ?? this.lastReviewAt,
    );
  }

  Map<String, Object?> toMap() => {
        'item_id': itemId,
        'kind': kind,
        'stage': stage,
        'ease': ease,
        'interval_days': intervalDays,
        'due_at': dueAt.millisecondsSinceEpoch,
        'reps': reps,
        'lapses': lapses,
        'consecutive_right': consecutiveRight,
        'mastery': mastery,
        'last_result': lastResult,
        'last_review_at': lastReviewAt?.millisecondsSinceEpoch,
      };

  factory ReviewState.fromMap(Map<String, Object?> m) => ReviewState(
        itemId: m['item_id']! as int,
        kind: m['kind']! as String,
        stage: (m['stage'] as int?) ?? 0,
        ease: (m['ease'] as num?)?.toDouble() ?? 2.5,
        intervalDays: (m['interval_days'] as num?)?.toDouble() ?? 0,
        dueAt: DateTime.fromMillisecondsSinceEpoch((m['due_at'] as int?) ?? 0),
        reps: (m['reps'] as int?) ?? 0,
        lapses: (m['lapses'] as int?) ?? 0,
        consecutiveRight: (m['consecutive_right'] as int?) ?? 0,
        mastery: (m['mastery'] as int?) ?? 0,
        lastResult: m['last_result'] as int?,
        lastReviewAt: m['last_review_at'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(m['last_review_at']! as int),
      );
}

/// 间隔重复引擎
class Srs {
  /// 阶梯间隔（天）
  static const List<int> intervals = [1, 2, 4, 8, 15, 30, 60];

  /// 掌握判定阈值
  static const int masteryThreshold = 80;

  /// 进入"已掌握"所需的最小阶段
  static const int masteredStage = 5;

  /// 新内容首次到期：10 分钟后当日再练一次
  static Duration get firstDueGap => const Duration(minutes: 10);

  /// 创建一个新的待学项
  static ReviewState newItem({
    required int itemId,
    required String kind,
    required DateTime now,
  }) {
    return ReviewState(
      itemId: itemId,
      kind: kind,
      stage: 0,
      dueAt: now.add(firstDueGap),
    );
  }

  /// 计算掌握度
  static int computeMastery({
    required int stage,
    required int consecutiveRight,
    required int lapses,
  }) {
    final penalty = (lapses * 8).clamp(0, 40);
    final value = stage * 12 + consecutiveRight * 5 - penalty;
    return value.clamp(0, 100);
  }

  /// 依据质量分推进复习状态
  static ReviewState grade(ReviewState s, int quality, DateTime now) {
    int stage = s.stage;
    int consecutiveRight = s.consecutiveRight;
    int lapses = s.lapses;
    double interval;
    DateTime due;

    if (quality == Quality.again) {
      // 没记住：阶段回退一档，1 天后再来
      stage = (stage - 1).clamp(0, intervals.length - 1);
      consecutiveRight = 0;
      lapses += 1;
      interval = 1;
    } else if (quality == Quality.hard) {
      // 有点难：仍然前进，但间隔打折
      stage = (stage + 1).clamp(0, intervals.length);
      interval = intervals[(stage - 1).clamp(0, intervals.length - 1)] * 0.6;
      if (interval < 1) interval = 1;
      consecutiveRight = s.consecutiveRight + 1;
    } else {
      stage = (stage + 1).clamp(0, intervals.length);
      interval = intervals[(stage - 1).clamp(0, intervals.length - 1)].toDouble();
      consecutiveRight = s.consecutiveRight + 1;
    }

    due = now.add(Duration(hours: (interval * 24).round()));

    final mastery = computeMastery(
      stage: stage,
      consecutiveRight: consecutiveRight,
      lapses: lapses,
    );

    return s.copyWith(
      stage: stage,
      intervalDays: interval,
      dueAt: due,
      reps: s.reps + 1,
      lapses: lapses,
      consecutiveRight: consecutiveRight,
      mastery: mastery,
      lastResult: quality,
      lastReviewAt: now,
    );
  }

  /// 是否已掌握
  static bool isMastered(ReviewState s) =>
      s.mastery >= masteryThreshold && s.stage >= masteredStage;

  /// 稀有度（可解释，不随机）：普通 / 稀有 / 传说
  static String rarityOf(ReviewState s, int level) {
    if (isMastered(s) && s.consecutiveRight >= 5) return '传说';
    if (level >= 3) return '稀有';
    return '普通';
  }
}

/// 打卡连胜状态
class StreakState {
  const StreakState({
    this.current = 0,
    this.longest = 0,
    this.shieldCount = 0,
    this.lastCheckInDate,
    this.shieldUsedDates = const <String>{},
  });

  /// 当前连续天数
  final int current;

  /// 历史最长连续天数
  final int longest;

  /// 剩余护盾数
  final int shieldCount;

  /// 最近一次打卡日期（yyyy-MM-dd）
  final String? lastCheckInDate;

  /// 已消耗护盾的日期
  final Set<String> shieldUsedDates;

  StreakState copyWith({
    int? current,
    int? longest,
    int? shieldCount,
    String? lastCheckInDate,
    Set<String>? shieldUsedDates,
  }) {
    return StreakState(
      current: current ?? this.current,
      longest: longest ?? this.longest,
      shieldCount: shieldCount ?? this.shieldCount,
      lastCheckInDate: lastCheckInDate ?? this.lastCheckInDate,
      shieldUsedDates: shieldUsedDates ?? this.shieldUsedDates,
    );
  }

  Map<String, Object?> toMap() => {
        'current': current,
        'longest': longest,
        'shield_count': shieldCount,
        'last_checkin_date': lastCheckInDate,
        'shield_used_dates': shieldUsedDates.join(','),
      };

  factory StreakState.fromMap(Map<String, Object?> m) => StreakState(
        current: (m['current'] as int?) ?? 0,
        longest: (m['longest'] as int?) ?? 0,
        shieldCount: (m['shield_count'] as int?) ?? 0,
        lastCheckInDate: m['last_checkin_date'] as String?,
        shieldUsedDates: ((m['shield_used_dates'] as String?) ?? '')
            .split(',')
            .where((e) => e.isNotEmpty)
            .toSet(),
      );
}

/// 连胜与护盾逻辑
class Streak {
  /// 每月自动补充护盾数
  static const int shieldsPerMonth = 1;

  /// 打卡
  static StreakState checkIn(StreakState s, DateTime today) {
    final key = dateKey(today);
    if (s.lastCheckInDate == key) return s; // 今天已打卡
    final current = (s.current + 1);
    return s.copyWith(
      current: current,
      longest: current > s.longest ? current : s.longest,
      lastCheckInDate: key,
    );
  }

  /// 判断某天是否"保住"了连胜（打卡或消耗护盾）
  static bool isProtected(StreakState s, DateTime day) =>
      s.lastCheckInDate == dateKey(day) ||
      s.shieldUsedDates.contains(dateKey(day));

  /// 在打开 App 时调用：若昨天没有打卡且今天还没打卡，
  /// 则消耗一张护盾把断掉的一天补上；没有护盾则连胜归零。
  static StreakState reconcile(StreakState s, DateTime today) {
    if (s.lastCheckInDate == null || s.current == 0) return s;
    final last = DateTime.parse(s.lastCheckInDate!);
    final gap = daysBetween(last, today);
    // gap == 0 今天还没打卡（不算断）；gap == 1 连续；gap >= 2 断了
    if (gap <= 1) return s;

    final brokenDays = gap - 1; // 中间断掉的天数
    final used = {...s.shieldUsedDates};
    var shields = s.shieldCount;
    var consumed = 0;
    for (var i = 1; i <= brokenDays && shields > 0; i++) {
      final d = dateKey(last.add(Duration(days: i)));
      if (used.contains(d)) continue;
      used.add(d);
      shields -= 1;
      consumed += 1;
    }
    if (consumed < brokenDays) {
      // 护盾不够，连胜彻底中断
      return s.copyWith(current: 0, shieldCount: shields, shieldUsedDates: used);
    }
    return s.copyWith(
      current: s.current + consumed,
      longest: s.current + consumed > s.longest ? s.current + consumed : s.longest,
      shieldCount: shields,
      shieldUsedDates: used,
    );
  }

  /// 手动补签（消耗 1 张护盾）
  static StreakState makeUp(StreakState s, DateTime day) {
    if (s.shieldCount <= 0) return s;
    final key = dateKey(day);
    if (s.lastCheckInDate == key) return s;
    final used = {...s.shieldUsedDates, key};
    final current = s.current + 1;
    return s.copyWith(
      current: current,
      longest: current > s.longest ? current : s.longest,
      shieldCount: s.shieldCount - 1,
      lastCheckInDate: key,
      shieldUsedDates: used,
    );
  }

  /// 每月补充护盾
  static StreakState refillShields(StreakState s, DateTime today) {
    final key = dateKey(today).substring(0, 7); // yyyy-MM
    final marker = 'refill_$key';
    final used = {...s.shieldUsedDates};
    if (used.contains(marker)) return s;
    used.add(marker);
    return s.copyWith(
      shieldCount: s.shieldCount + shieldsPerMonth,
      shieldUsedDates: used,
    );
  }
}

/// 日期工具
String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// b - a 的天数差（按自然日计算）
int daysBetween(DateTime a, DateTime b) {
  final da = DateTime(a.year, a.month, a.day);
  final db = DateTime(b.year, b.month, b.day);
  return db.difference(da).inHours ~/ 24;
}

/// 当月天数
int daysInMonth(DateTime d) => DateTime(d.year, d.month + 1, 0).day;

/// 周一为一周第一天
int weekdayOf(DateTime d) => DateTime(d.year, d.month, d.day).weekday;
