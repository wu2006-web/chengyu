/// 每日自测：每天一次，从已学内容（成语 + 古诗 + 生疏条目）抽题评分，
/// 80 分及格；不及格则相关条目进入生疏库，次日加强复习。
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/daily_test.dart';
import '../core/quiz.dart';
import '../core/scoring.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'theme.dart';
import 'widgets.dart';

/// 自测题目（成语或古诗）
class _Q {
  _Q({
    required this.question,
    required this.label,
    required this.kind,
    required this.itemId,
    required this.level,
    required this.title,
  });

  final Question question;
  final String label;
  final int kind; // 0 成语 / 1 古诗
  final int itemId;
  final int level;
  final String title;
}

class DailyTestPage extends StatefulWidget {
  const DailyTestPage({super.key});

  @override
  State<DailyTestPage> createState() => _DailyTestPageState();
}

class _DailyTestPageState extends State<DailyTestPage> {
  final GlobalKey _reportKey = GlobalKey();

  List<_Q> questions = [];
  int index = 0;
  int? picked;
  String input = '';
  DictationResult? dictation;
  bool answered = false;
  bool finished = false;
  bool loading = true;

  int correct = 0;
  int idiomCorrect = 0;
  int idiomTotal = 0;
  int poemCorrect = 0;
  int poemTotal = 0;
  int understandingCorrect = 0;
  int understandingTotal = 0;
  int unfamiliarInPaper = 0;
  List<String> failedTitles = [];
  DateTime startedAt = DateTime.now();

  DailyTestRecord? lastRecord;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = context.read<AppState>();
    final repo = s.repo;
    lastRecord = await repo.testOf(DateTime.now());

    final learnedByLevel = await repo.learnedIdiomsByLevel();
    final learnedPoems = await repo.learnedPoemsByLevel();
    final unfIdioms = await repo.unfamiliarIdioms();
    final unfPoems = await repo.unfamiliarPoems();

    final synPairs = await repo.synonymPairs();
    final antPairs = await repo.antonymPairs();

    final plan = DailyTestPlanner.plan(
      learnedByLevel: learnedByLevel,
      learnedPoems: learnedPoems,
      unfamiliarIdioms: unfIdioms,
      unfamiliarPoems: unfPoems,
      total: 10,
      relationQuota: 4,
      exampleQuota: 2,
    );

    final pool = await repo.allIdioms();
    final poems = await repo.allPoems();
    final unfIdiomIds = unfIdioms.map((e) => e.id).toSet();
    final unfPoemIds = unfPoems.map((e) => e.id).toSet();

    // 能出"近义/反义"题的已学成语
    final relationReady = plan.idioms
        .where((e) => (synPairs[e.text] ?? const []).isNotEmpty ||
            (antPairs[e.text] ?? const []).isNotEmpty)
        .toList();

    final list = <_Q>[];
    for (var idx = 0; idx < plan.idioms.length; idx++) {
      var idiom = plan.idioms[idx];
      var type = idx < plan.idiomTypes.length
          ? plan.idiomTypes[idx]
          : QuestionType.meaningToWord;

      // 关系题需要该词条确有配对，否则换一个有配对的已学词条
      if (type == QuestionType.synonymMatch || type == QuestionType.antonymMatch) {
        final has = type == QuestionType.synonymMatch
            ? (synPairs[idiom.text] ?? const []).isNotEmpty
            : (antPairs[idiom.text] ?? const []).isNotEmpty;
        if (!has && relationReady.isNotEmpty) {
          idiom = relationReady[(idx + 1) % relationReady.length];
        }
      }

      final question = _idiomQuestion(idiom, pool, type, synPairs, antPairs);
      list.add(_Q(
        question: question,
        label: '${idiom.levelName} 成语 · ${question.type.label}',
        kind: 0,
        itemId: idiom.id,
        level: idiom.level,
        title: idiom.text,
      ));
      if (unfIdiomIds.contains(idiom.id)) {
        list[list.length - 1] = _Q(
          question: question,
          label: '${idiom.levelName} 成语 · 生疏',
          kind: 0,
          itemId: idiom.id,
          level: idiom.level,
          title: idiom.text,
        );
      }
    }
    for (final p in plan.poems) {
      list.add(_Q(
        question: _poemQuestion(p, poems, list.length),
        label: '${p.levelName} 古诗'
            '${unfPoemIds.contains(p.id) ? ' · 生疏' : ''}',
        kind: 1,
        itemId: p.id,
        level: p.level,
        title: p.title,
      ));
    }

    if (!mounted) return;
    setState(() {
      questions = list;
      unfamiliarInPaper = plan.unfamiliarCount;
      loading = false;
    });
  }

  /// 按规划题型出题；不适用时退回「看义选词」
  Question _idiomQuestion(
    Idiom idiom,
    List<Idiom> pool,
    QuestionType planned,
    Map<String, List<String>> synPairs,
    Map<String, List<String>> antPairs,
  ) {
    var type = planned;
    var related = const <String>[];
    if (type == QuestionType.synonymMatch) {
      related = synPairs[idiom.text] ?? const [];
      if (related.isEmpty) type = QuestionType.meaningToWord;
    } else if (type == QuestionType.antonymMatch) {
      related = antPairs[idiom.text] ?? const [];
      if (related.isEmpty) type = QuestionType.meaningToWord;
    } else if (type == QuestionType.exampleFill) {
      final hasExample = idiom.example1.contains(idiom.text) ||
          idiom.example2.contains(idiom.text);
      if (!hasExample) type = QuestionType.meaningToWord;
    }
    return QuizBuilder.buildIdiom(
      type: type,
      idiom: idiom,
      pool: pool,
      relatedWords: related,
    );
  }

  /// 古诗题型
  Question _poemQuestion(Poem poem, List<Poem> pool, int seq) {
    final types = [QuestionType.poemFill, QuestionType.poemListen];
    return QuizBuilder.buildPoem(
      type: types[seq % types.length],
      poem: poem,
      pool: pool,
    );
  }
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('每日自测'),
        actions: [
          if (finished)
            IconButton(icon: const Icon(Icons.ios_share), onPressed: _export),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : finished
              ? _resultView(s)
              : questions.isEmpty
                  ? _emptyView(s)
                  : _quizView(s),
    );
  }

  Widget _emptyView(AppState s) {
    final rec = lastRecord;
    return EmptyState(
      icon: '📝',
      text: rec == null
          ? '还没有学过的内容，先去学几条再来自测吧'
          : '今天已经测过了\n成绩 ${rec.score} 分（${rec.passed ? '及格' : '未及格'}）',
      action: rec == null
          ? FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('返回'),
            )
          : FilledButton(
              onPressed: _restart,
              child: const Text('再测一次'),
            ),
    );
  }

  Widget _quizView(AppState s) {
    final q = questions[index];
    final question = q.question;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SmallTag(q.label,
                      color: q.kind == 1 ? AppColors.teal : AppColors.cinnabar),
                  const Spacer(),
                  Text('${index + 1}/${questions.length}',
                      style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (index + (answered ? 1 : 0)) / questions.length,
                  minHeight: 6,
                  backgroundColor: AppColors.paperDark,
                ),
              ),
              const SizedBox(height: 14),
              Text(question.prompt,
                  style: TextStyle(
                    fontSize: question.type == QuestionType.pinyinToWord ? 22 : 18,
                    height: 1.6,
                    fontWeight: FontWeight.w700,
                  )),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (question.type == QuestionType.dictation)
          _dictationBox(question)
        else
          ...question.options.asMap().entries.map((e) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _optionTile(question, e.key, e.value),
              )),
        if (answered) ...[
          const SizedBox(height: 6),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_isCorrect ? '✅ 正确' : '💡 正确答案：${question.answer}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _isCorrect ? AppColors.teal : AppColors.cinnabar,
                    )),
                if (!_isCorrect) ...[
                  const SizedBox(height: 6),
                  Text(q.title,
                      style: const TextStyle(fontSize: 13, color: AppColors.inkSoft)),
                ],
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _next,
                  child: Text(index + 1 < questions.length ? '下一题' : '查看结果'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _optionTile(Question question, int i, String text) {
    Color bg = Colors.white;
    Color border = AppColors.line;
    Color fg = AppColors.ink;
    if (answered) {
      if (i == question.answerIndex) {
        bg = AppColors.teal.withValues(alpha: 0.12);
        border = AppColors.teal;
        fg = AppColors.teal;
      } else if (picked == i) {
        bg = AppColors.cinnabar.withValues(alpha: 0.10);
        border = AppColors.cinnabar;
        fg = AppColors.cinnabar;
      }
    }
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: answered ? null : () => _pick(i),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border, width: 1.5),
        ),
        child: Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: fg)),
      ),
    );
  }

  Widget _dictationBox(Question question) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('用拼音输入法写出答案',
              style: TextStyle(fontSize: 13, color: AppColors.inkSoft)),
          const SizedBox(height: 10),
          TextField(
            enabled: !answered,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 3),
            decoration: const InputDecoration(hintText: '在这里写'),
            onChanged: (v) => input = v,
            onSubmitted: (_) => _submitDictation(question),
          ),
          if (!answered)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: FilledButton(
                onPressed: () => _submitDictation(question),
                child: const Text('提交'),
              ),
            ),
        ],
      ),
    );
  }
  // ---------------- 交互 ----------------

  bool get _isCorrect {
    final q = questions[index].question;
    if (q.type == QuestionType.dictation) {
      return dictation?.allCorrectIgnoringTone ?? false;
    }
    return picked == q.answerIndex;
  }

  void _pick(int i) {
    if (answered) return;
    setState(() {
      picked = i;
      answered = true;
    });
    _record(i == questions[index].question.answerIndex);
  }

  Future<void> _submitDictation(Question question) async {
    if (answered) return;
    final result = Scorer.check(question.answerText, input.trim());
    final ok = result.allCorrectIgnoringTone;
    setState(() {
      dictation = result;
      answered = true;
    });
    _record(ok);
  }

  void _record(bool ok) {
    final q = questions[index];
    if (ok) {
      correct++;
      _rightList.add(index);
      if (q.kind == 0) {
        idiomCorrect++;
      } else {
        poemCorrect++;
      }
    } else {
      failedTitles.add(q.title);
    }
    if (q.kind == 0) {
      idiomTotal++;
    } else {
      poemTotal++;
    }
    // 理解题（近义/反义/例句）单独统计
    final type = q.question.type;
    final isUnderstanding = type == QuestionType.synonymMatch ||
        type == QuestionType.antonymMatch ||
        type == QuestionType.exampleFill;
    if (isUnderstanding) {
      understandingTotal++;
      if (ok) understandingCorrect++;
    }
  }

  void _next() {
    if (index + 1 < questions.length) {
      setState(() {
        index++;
        picked = null;
        input = '';
        dictation = null;
        answered = false;
      });
    } else {
      _finish();
    }
  }

  /// 结算：算出分数、判定及格、不及格则把条目丢进生疏库
  Future<void> _finish() async {
    final s = context.read<AppState>();
    final total = questions.length;
    final score = total == 0 ? 0 : (correct * 100 / total).round();
    final passed = score >= s.passLine;

    final failedIdiomIds = <int>[];
    final failedPoemIds = <int>[];
    for (var i = 0; i < questions.length; i++) {
      final q = questions[i];
      final wasRight = _wasCorrect(i);
      if (!wasRight) {
        if (q.kind == 0) {
          failedIdiomIds.add(q.itemId);
        } else {
          failedPoemIds.add(q.itemId);
        }
      }
    }
    final allIdiomIds =
        questions.where((q) => q.kind == 0).map((q) => q.itemId).toList();

    await s.finishDailyTest(
      score: score,
      total: total,
      passed: passed,
      failedIdiomIds: failedIdiomIds,
      failedPoemIds: failedPoemIds,
      allTestedIdiomIds: allIdiomIds,
    );

    if (!mounted) return;
    setState(() {
      finished = true;
      lastRecord = DailyTestRecord(
        date: '',
        score: score,
        total: total,
        passed: passed,
      );
    });
  }

  /// 复算某题是否正确（结算时用）
  bool _wasCorrect(int i) {
    if (i == index) return _isCorrect;
    return _rightList.contains(i);
  }

  /// 记录每题结果
  final Set<int> _rightList = {};

  void _restart() {
    setState(() {
      index = 0;
      picked = null;
      input = '';
      dictation = null;
      answered = false;
      finished = false;
      correct = 0;
      idiomCorrect = 0;
      idiomTotal = 0;
      poemCorrect = 0;
      understandingCorrect = 0;
      understandingTotal = 0;
      failedTitles = [];
      _rightList.clear();
      startedAt = DateTime.now();
    });
    _load();
  }
  // ---------------- 结果 ----------------

  Widget _resultView(AppState s) {
    final total = questions.length;
    final score = total == 0 ? 0 : (correct * 100 / total).round();
    final passed = score >= s.passLine;
    final seconds = DateTime.now().difference(startedAt).inSeconds;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        RepaintBoundary(
          key: _reportKey,
          child: Container(
            color: Colors.white,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('每日自测报告',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const Spacer(),
                    SmallTag(passed ? '及格' : '未及格',
                        color: passed ? AppColors.teal : AppColors.cinnabar),
                  ],
                ),
                const SizedBox(height: 4),
                Text('${DateTime.now().year}-${DateTime.now().month}-${DateTime.now().day} · 用时 $seconds 秒 · 及格线 ${s.passLine} 分',
                    style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    StatTile(label: '得分', value: '$score'),
                    StatTile(label: '答对', value: '$correct/$total'),
                    StatTile(label: '生疏题', value: '$unfamiliarInPaper'),
                  ],
                ),
                const SizedBox(height: 16),
                _rateRow('成语', idiomCorrect, idiomTotal),
                const SizedBox(height: 8),
                _rateRow('古诗', poemCorrect, poemTotal),
                const SizedBox(height: 8),
                _rateRow('理解题（近义/反义/例句）', understandingCorrect, understandingTotal),
                const SizedBox(height: 14),
                Text(
                  passed
                      ? '这一轮达标了！继续保持每天的自测习惯，掌握度会越来越稳。'
                      : '未达到 ${s.passLine} 分。本次涉及的 ${failedTitles.length} 条已加入「生疏库」，'
                          '明天会优先出现并加强复习；连续答对 2 次后自动移出。',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.7,
                    color: passed ? AppColors.teal : AppColors.cinnabar,
                  ),
                ),
                if (failedTitles.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('本次错题：${failedTitles.join('、')}',
                      style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.ios_share),
          label: const Text('分享成绩'),
          onPressed: _export,
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.refresh),
          label: const Text('再测一次'),
          onPressed: _restart,
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('返回首页'),
        ),
      ],
    );
  }

  Widget _rateRow(String label, int right, int total) {
    final rate = total == 0 ? 0.0 : right / total;
    return Row(
      children: [
        SizedBox(
          width: 44,
          child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: rate,
              minHeight: 10,
              backgroundColor: AppColors.paperDark,
              color: rate >= 0.8
                  ? AppColors.teal
                  : rate >= 0.6
                      ? AppColors.amber
                      : AppColors.cinnabar,
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 62,
          child: Text('$right/$total', style: const TextStyle(fontSize: 11)),
        ),
      ],
    );
  }

  Future<void> _export() async {
    try {
      final boundary =
          _reportKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/字有成语_每日自测_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(bytes.buffer.asUint8List());
      await Share.shareXFiles([XFile(file.path)], text: '孩子今天的成语自测成绩');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导出失败：$e')));
    }
  }
}