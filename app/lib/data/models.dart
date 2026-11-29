/// 成语、古诗、用户档案、每日任务与成就的数据模型。
library;

/// 成语主数据
class Idiom {
  const Idiom({
    required this.id,
    required this.text,
    required this.pinyin,
    required this.meaning,
    required this.sourceQuote,
    required this.sourceBook,
    required this.example1,
    required this.example2,
    required this.synonyms,
    required this.antonyms,
    required this.tone,
    required this.scenario,
    required this.tip,
    required this.level,
    required this.story,
    required this.keywords,
    required this.person,
    required this.themeIds,
  });

  final int id;
  final String text;
  final String pinyin;
  final String meaning;
  final String sourceQuote;
  final String sourceBook;
  final String example1;
  final String example2;
  final String synonyms;
  final String antonyms;
  final String tone;
  final String scenario;
  final String tip;
  final int level;
  final String story;
  final String keywords;
  final String person;
  final List<String> themeIds;

  /// 难度名
  String get levelName =>
      const ['L1 启蒙', 'L2 核心', 'L3 提升', 'L4 拓展'][level - 1];

  factory Idiom.fromMap(Map<String, Object?> m) => Idiom(
        id: m['id'] as int,
        text: m['text'] as String,
        pinyin: m['pinyin'] as String,
        meaning: m['meaning'] as String,
        sourceQuote: m['source_quote'] as String? ?? '',
        sourceBook: m['source_book'] as String? ?? '',
        example1: m['example1'] as String? ?? '',
        example2: m['example2'] as String? ?? '',
        synonyms: m['synonyms'] as String? ?? '',
        antonyms: m['antonyms'] as String? ?? '',
        tone: m['tone'] as String? ?? '中性',
        scenario: m['scenario'] as String? ?? '',
        tip: m['tip'] as String? ?? '',
        level: (m['level'] as int?) ?? 1,
        story: m['story'] as String? ?? '',
        keywords: m['keywords'] as String? ?? '',
        person: m['person'] as String? ?? '',
        themeIds: ((m['theme_ids'] as String?) ?? '')
            .split(',')
            .where((e) => e.isNotEmpty)
            .toList(),
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'text': text,
        'pinyin': pinyin,
        'meaning': meaning,
        'source_quote': sourceQuote,
        'source_book': sourceBook,
        'example1': example1,
        'example2': example2,
        'synonyms': synonyms,
        'antonyms': antonyms,
        'tone': tone,
        'scenario': scenario,
        'tip': tip,
        'level': level,
        'story': story,
        'keywords': keywords,
        'person': person,
        'theme_ids': themeIds.join(','),
      };
}

/// 古诗数据模型
class Poem {
  const Poem({
    required this.id,
    required this.title,
    required this.author,
    required this.dynasty,
    required this.lines,
    required this.rhythm,
    required this.notes,
    required this.translation,
    required this.appreciation,
    required this.imagery,
    required this.emotions,
    required this.famousLines,
    required this.level,
  });

  final int id;
  final String title;
  final String author;
  final String dynasty;
  final List<String> lines;
  final String rhythm;
  final String notes;
  final String translation;
  final String appreciation;
  final List<String> imagery;
  final List<String> emotions;
  final List<String> famousLines;
  final int level;

  String get levelName =>
      const ['L1 必背', 'L2 课内', 'L3 拓展', 'L4 课外'][level - 1];

  factory Poem.fromMap(Map<String, Object?> m) => Poem(
        id: m['id'] as int,
        title: m['title'] as String,
        author: m['author'] as String,
        dynasty: m['dynasty'] as String,
        lines: ((m['lines'] as String?) ?? '')
            .split('|')
            .where((e) => e.isNotEmpty)
            .toList(),
        rhythm: m['rhythm'] as String? ?? '',
        notes: m['notes'] as String? ?? '',
        translation: m['translation'] as String? ?? '',
        appreciation: m['appreciation'] as String? ?? '',
        imagery: ((m['imagery'] as String?) ?? '')
            .split(',')
            .where((e) => e.isNotEmpty)
            .toList(),
        emotions: ((m['emotions'] as String?) ?? '')
            .split(',')
            .where((e) => e.isNotEmpty)
            .toList(),
        famousLines: ((m['famous_lines'] as String?) ?? '')
            .split('|')
            .where((e) => e.isNotEmpty)
            .toList(),
        level: (m['level'] as int?) ?? 1,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'author': author,
        'dynasty': dynasty,
        'lines': lines.join('|'),
        'rhythm': rhythm,
        'notes': notes,
        'translation': translation,
        'appreciation': appreciation,
        'imagery': imagery.join(','),
        'emotions': emotions.join(','),
        'famous_lines': famousLines.join('|'),
        'level': level,
      };
}
/// 用户档案（本地多账号：家长可为多个孩子分别建档，学习数据互不干扰）
class Profile {
  const Profile({
    required this.id,
    required this.name,
    required this.avatar,
    required this.grade,
    this.targetNew = 15,
    this.pin = '',
    required this.createdAt,
    this.lastLoginAt,
  });

  final int id;

  /// 昵称（孩子的名字）
  final String name;

  /// 头像 emoji
  final String avatar;

  /// 年级，如「四年级」
  final String grade;

  /// 每日新学条数
  final int targetNew;

  /// 进入口令（可为空表示不需要）
  final String pin;

  final DateTime createdAt;
  final DateTime? lastLoginAt;

  Profile copyWith({
    String? name,
    String? avatar,
    String? grade,
    int? targetNew,
    String? pin,
    DateTime? lastLoginAt,
  }) =>
      Profile(
        id: id,
        name: name ?? this.name,
        avatar: avatar ?? this.avatar,
        grade: grade ?? this.grade,
        targetNew: targetNew ?? this.targetNew,
        pin: pin ?? this.pin,
        createdAt: createdAt,
        lastLoginAt: lastLoginAt ?? this.lastLoginAt,
      );

  factory Profile.fromMap(Map<String, Object?> m) => Profile(
        id: m['id'] as int,
        name: m['name'] as String,
        avatar: m['avatar'] as String? ?? '🙂',
        grade: m['grade'] as String? ?? '四年级',
        targetNew: (m['target_new'] as int?) ?? 15,
        pin: m['pin'] as String? ?? '',
        createdAt:
            DateTime.fromMillisecondsSinceEpoch((m['created_at'] as int?) ?? 0),
        lastLoginAt: m['last_login_at'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(m['last_login_at']! as int),
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'avatar': avatar,
        'grade': grade,
        'target_new': targetNew,
        'pin': pin,
        'created_at': createdAt.millisecondsSinceEpoch,
        'last_login_at': lastLoginAt?.millisecondsSinceEpoch,
      };
}

/// 主题
class Theme {
  const Theme(this.id, this.name, this.icon);
  final String id;
  final String name;
  final String icon;
}

const List<Theme> kThemes = [
  Theme('study', '学习', '📖'),
  Theme('quality', '品质', '💎'),
  Theme('animal', '动物', '🐼'),
  Theme('person', '人物', '🧑‍🚀'),
  Theme('number', '数字', '🔢'),
  Theme('color', '颜色', '🎨'),
  Theme('place', '地点', '🗺️'),
  Theme('action', '动作', '🏃'),
  Theme('behavior', '行为', '🧭'),
  Theme('emotion', '心情', '😊'),
  Theme('nature', '自然', '🌿'),
  Theme('festival', '节日', '🏮'),
];
/// 每日任务与打卡记录
class DailyTask {
  const DailyTask({
    required this.date,
    this.targetNew = 15,
    this.newDone = 0,
    this.targetReview = 0,
    this.reviewDone = 0,
    this.targetGame = 1,
    this.gameDone = 0,
    this.minutes = 0,
    this.checkedIn = false,
    this.testDone = false,
  });

  final String date;
  final int targetNew;
  final int newDone;
  final int targetReview;
  final int reviewDone;
  final int targetGame;
  final int gameDone;
  final int minutes;
  final bool checkedIn;

  /// 今日自测是否已完成（每天一次，80 分及格）
  final bool testDone;

  bool get newDoneEnough => newDone >= targetNew;
  bool get reviewDoneEnough => reviewDone >= targetReview;
  bool get gameDoneEnough => gameDone >= targetGame;

  /// 三项全部完成才算打卡成功
  bool get allDone => newDoneEnough && reviewDoneEnough && gameDoneEnough;

  /// 有学习记录（部分完成也算）
  bool get hasActivity => newDone > 0 || reviewDone > 0 || gameDone > 0;

  double get progress => [
        newDoneEnough ? 1.0 : (targetNew == 0 ? 1.0 : newDone / targetNew),
        reviewDoneEnough ? 1.0 : (targetReview == 0 ? 1.0 : reviewDone / targetReview),
        gameDoneEnough ? 1.0 : gameDone / targetGame,
      ].fold<double>(0, (a, b) => a + b) /
      3;

  DailyTask copyWith({
    int? newDone,
    int? targetReview,
    int? reviewDone,
    int? gameDone,
    int? minutes,
    bool? checkedIn,
    bool? testDone,
  }) =>
      DailyTask(
        date: date,
        targetNew: targetNew,
        newDone: newDone ?? this.newDone,
        targetReview: targetReview ?? this.targetReview,
        reviewDone: reviewDone ?? this.reviewDone,
        targetGame: targetGame,
        gameDone: gameDone ?? this.gameDone,
        minutes: minutes ?? this.minutes,
        checkedIn: checkedIn ?? this.checkedIn,
        testDone: testDone ?? this.testDone,
      );

  factory DailyTask.fromMap(Map<String, Object?> m) => DailyTask(
        date: m['date'] as String,
        targetNew: (m['target_new'] as int?) ?? 15,
        newDone: (m['new_done'] as int?) ?? 0,
        targetReview: (m['target_review'] as int?) ?? 0,
        reviewDone: (m['review_done'] as int?) ?? 0,
        targetGame: (m['target_game'] as int?) ?? 1,
        gameDone: (m['game_done'] as int?) ?? 0,
        minutes: (m['minutes'] as int?) ?? 0,
        checkedIn: ((m['checked_in'] as int?) ?? 0) == 1,
        testDone: ((m['test_done'] as int?) ?? 0) == 1,
      );

  Map<String, Object?> toMap() => {
        'date': date,
        'target_new': targetNew,
        'new_done': newDone,
        'target_review': targetReview,
        'review_done': reviewDone,
        'target_game': targetGame,
        'game_done': gameDone,
        'minutes': minutes,
        'checked_in': checkedIn ? 1 : 0,
        'test_done': testDone ? 1 : 0,
      };
}

/// 每日自测记录
class DailyTestRecord {
  const DailyTestRecord({
    required this.date,
    required this.score,
    required this.total,
    required this.passed,
    this.detail = '',
  });

  final String date;

  /// 得分（百分制）
  final int score;
  final int total;

  /// 是否达到及格线（默认 80 分）
  final bool passed;

  /// 明细 JSON
  final String detail;

  factory DailyTestRecord.fromMap(Map<String, Object?> m) => DailyTestRecord(
        date: m['date'] as String,
        score: (m['score'] as int?) ?? 0,
        total: (m['total'] as int?) ?? 0,
        passed: ((m['passed'] as int?) ?? 0) == 1,
        detail: m['detail'] as String? ?? '',
      );
}
/// 成就定义
class Achievement {
  const Achievement({
    required this.code,
    required this.name,
    required this.description,
    required this.target,
    this.kind = 'count',
  });

  final String code;
  final String name;
  final String description;
  final int target;

  /// 计数口径：streak / learned / poem / game
  final String kind;
}

const List<Achievement> kAchievements = [
  Achievement(code: 'streak3', name: '三天起步', description: '连续打卡 3 天', target: 3, kind: 'streak'),
  Achievement(code: 'streak7', name: '一周不断', description: '连续打卡 7 天', target: 7, kind: 'streak'),
  Achievement(code: 'streak21', name: '习惯养成', description: '连续打卡 21 天', target: 21, kind: 'streak'),
  Achievement(code: 'streak50', name: '五十天坚持', description: '连续打卡 50 天', target: 50, kind: 'streak'),
  Achievement(code: 'streak100', name: '百日之功', description: '连续打卡 100 天', target: 100, kind: 'streak'),
  Achievement(code: 'learned100', name: '初识百词', description: '累计学会 100 条成语', target: 100, kind: 'learned'),
  Achievement(code: 'learned500', name: '五百条达成', description: '累计学会 500 条成语', target: 500, kind: 'learned'),
  Achievement(code: 'learned1000', name: '千条大家', description: '累计学会 1000 条成语', target: 1000, kind: 'learned'),
  Achievement(code: 'poem10', name: '出口成章', description: '学会 10 首古诗', target: 10, kind: 'poem'),
  Achievement(code: 'poem50', name: '诗心朗朗', description: '学会 50 首古诗', target: 50, kind: 'poem'),
  Achievement(code: 'game10', name: '玩中记', description: '完成 10 次练习游戏', target: 10, kind: 'game'),
  Achievement(code: 'game100', name: '闯关高手', description: '完成 100 次练习游戏', target: 100, kind: 'game'),
];