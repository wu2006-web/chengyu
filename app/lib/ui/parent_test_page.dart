/// 家长「学习成果测试」：从已学过的成语里按 L1-L4 分级抽题，验证掌握程度。
///
/// 设计要点：
/// 1. 只抽「学过」的条目（review_state.reps > 0），避免变成没学过的考试；
/// 2. 题型随级别递进：L1 认读 → L2 填空 → L3 默写/排序 → L4 综合；
/// 3. 测试结果反哺记忆：答错的条目进入错题本并回退复习间隔；
/// 4. 不计入每日打卡的「新学/闯关」，避免刷分。
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/quiz.dart';
import '../core/scoring.dart';
import '../core/srs.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'theme.dart';
import 'widgets.dart';

/// 一道测试题
class _TestItem {
  _TestItem(this.idiom, this.question, this.level, {this.challenge = false});
  final Idiom idiom;
  final Question question;
  final int level;

  /// 是否为「超前挑战题」（孩子还没学过这条）
  final bool challenge;
}

/// 家长测试页
class ParentTestPage extends StatefulWidget {
  const ParentTestPage({super.key});

  @override
  State<ParentTestPage> createState() => _ParentTestPageState();
}

class _ParentTestPageState extends State<ParentTestPage> {
  final GlobalKey _reportKey = GlobalKey();

  int perLevel = 5;
  Map<int, int> available = {};
  bool loading = true;

  /// 是否加入「超前挑战题」（从还没学过的更高级别里抽）
  bool withChallenge = true;

  /// 每个挑战级别抽几题
  int challengePerLevel = 3;

  /// 可用作挑战题的级别（高于当前主学级别）
  List<int> challengeLevels = const [];

  List<_TestItem> items = [];
  int index = 0;
  int? picked;
  String input = '';
  DictationResult? dictation;
  bool answered = false;
  DateTime startedAt = DateTime.now();

  bool finished = false;
  Map<int, int> levelCorrect = {};
  Map<int, int> levelTotal = {};
  List<Idiom> wrongIdioms = [];

  /// 挑战题的对错（与「已学条目」分开统计）
  int challengeCorrect = 0;
  int challengeTotal = 0;

  /// 因处于冷却期（近期刚考过）而跳过的条目数
  int cooldownSkipped = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = context.read<AppState>();
    final map = await s.repo.learnedIdiomsByLevel();
    final levels = await s.repo.challengeLevels();
    if (!mounted) return;
    setState(() {
      available = {for (final e in map.entries) e.key: e.value.length};
      challengeLevels = levels;
      loading = false;
    });
  }

  /// 按级别组卷
  Future<void> _start() async {
    final s = context.read<AppState>();
    final pool = await s.repo.allIdioms();
    final list = <_TestItem>[];
    var cooldownSkipped = 0;
    for (final level in [1, 2, 3, 4]) {
      final pick = await s.repo.pickForParentTest(level, perLevel);
      cooldownSkipped += pick.cooldownSkipped;
      for (final idiom in pick.idioms) {
        list.add(_TestItem(idiom, _buildQuestion(idiom, level, pool), level));
      }
    }
    // 超前挑战题：来自还没学过的更高级别，用于检验真实水平
    if (withChallenge) {
      for (final level in challengeLevels) {
        final picked = await s.repo.pickChallengeForParentTest(level, challengePerLevel);
        for (final idiom in picked) {
          list.add(_TestItem(
            idiom,
            _buildChallengeQuestion(idiom, level, pool),
            level,
            challenge: true,
          ));
        }
      }
    }
    if (!mounted) return;
    if (list.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('还没有已学过的成语，先去学几条再来测试')),
      );
      return;
    }
    setState(() {
      items = list;
      index = 0;
      picked = null;
      input = '';
      dictation = null;
      answered = false;
      finished = false;
      levelCorrect = {};
      levelTotal = {};
      wrongIdioms = [];
      challengeCorrect = 0;
      challengeTotal = 0;
      startedAt = DateTime.now();
      this.cooldownSkipped = cooldownSkipped;
    });
  }

  /// 题型随级别递进
  Question _buildQuestion(Idiom idiom, int level, List<Idiom> pool) {
    final types = switch (level) {
      1 => [QuestionType.meaningToWord, QuestionType.pinyinToWord],
      2 => [QuestionType.missingChar, QuestionType.meaningToWord],
      3 => [QuestionType.dictation, QuestionType.arrange],
      _ => [QuestionType.dictation, QuestionType.missingChar, QuestionType.arrange],
    };
    final type = types[index % types.length];
    return QuizBuilder.buildIdiom(type: type, idiom: idiom, pool: pool);
  }

  /// 挑战题题型：孩子没学过这条，只能考「认读」，不能要求默写
  Question _buildChallengeQuestion(Idiom idiom, int level, List<Idiom> pool) {
    final types = switch (level) {
      1 => [QuestionType.meaningToWord, QuestionType.pinyinToWord],
      2 => [QuestionType.meaningToWord, QuestionType.missingChar],
      3 => [QuestionType.meaningToWord, QuestionType.missingChar, QuestionType.pinyinToWord],
      _ => [QuestionType.meaningToWord, QuestionType.missingChar],
    };
    final type = types[index % types.length];
    return QuizBuilder.buildIdiom(type: type, idiom: idiom, pool: pool);
  }

  String _levelName(int level) => const ['L1 启蒙', 'L2 核心', 'L3 提升', 'L4 拓展'][level - 1];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('学习成果测试'),
        actions: [
          if (finished) IconButton(icon: const Icon(Icons.ios_share), onPressed: _export),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : finished
              ? _resultView()
              : items.isEmpty
                  ? _setupView()
                  : _quizView(),
    );
  }
  // ---------------- 配置阶段 ----------------

  Widget _setupView() {
    final total = available.values.fold<int>(0, (a, b) => a + b);
    final canChallenge = challengeLevels.isNotEmpty;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('测试说明',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text(
                '已学内容按 L1→L4 难度递进出题：\n'
                'L1 认读（看义选词）｜L2 填空｜L3 默写与排序｜L4 综合\n'
                '答错的成语会自动进入错题本，并缩短复习间隔。\n'
                '本测试不计入每日打卡任务。',
                style: TextStyle(fontSize: 13, height: 1.7, color: AppColors.inkSoft),
              ),
              const SizedBox(height: 10),
              const Text(
                '出题规则：\n'
                '· 优先考最近学会的成语，趁热打铁；\n'
                '· 已经掌握得好的，会减少再考次数；\n'
                '· 7 天内刚考过的，本轮不再出现。',
                style: TextStyle(fontSize: 13, height: 1.7, color: AppColors.inkSoft),
              ),
              const SizedBox(height: 14),
              Text('已学成语：$total 条',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              for (final level in [1, 2, 3, 4])
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 68,
                        child: Text(_levelName(level),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      ),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: ((available[level] ?? 0) / 40).clamp(0, 1),
                            minHeight: 8,
                            backgroundColor: AppColors.paperDark,
                            color: AppColors.teal,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('${available[level] ?? 0}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('每个级别抽几题',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [3, 5, 10]
                    .map((n) => ChoiceChip(
                          label: Text('$n 题'),
                          selected: perLevel == n,
                          onSelected: (_) => setState(() => perLevel = n),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 6),
              Text('预计共 ${perLevel * 4} 题左右（某级别没学够时按实际抽）',
                  style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _challengeCard(),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.play_arrow),
          label: const Text('开始测试'),
          onPressed: (total > 0 || (withChallenge && canChallenge))
              ? _start
              : null,
        ),
      ],
    );
  }

  /// 超前挑战题设置
  Widget _challengeCard() {
    final canChallenge = challengeLevels.isNotEmpty;
    final challengeTotal =
        challengeLevels.length * challengePerLevel;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('超前挑战题',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            canChallenge
                ? '再从孩子「还没学过」的更高级别里抽几题，检验真实水平。\n'
                    '挑战题只认读不默写，也不计入「已学」，不影响复习计划。'
                : '孩子已经把所有级别都学完了，暂时没有可挑战的更高级别。',
            style: const TextStyle(fontSize: 13, height: 1.6, color: AppColors.inkSoft),
          ),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: withChallenge && canChallenge,
            onChanged: canChallenge ? (v) => setState(() => withChallenge = v) : null,
            title: const Text('加入超前挑战题', style: TextStyle(fontSize: 14)),
            subtitle: Text(
              canChallenge
                  ? '挑战级别：${challengeLevels.map(_levelName).join('、')}'
                  : '暂无可挑战的级别',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          if (withChallenge && canChallenge) ...[
            const SizedBox(height: 4),
            const Text('每个挑战级别抽几题',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [2, 3, 5]
                  .map((n) => ChoiceChip(
                        label: Text('$n 题'),
                        selected: challengePerLevel == n,
                        onSelected: (_) => setState(() => challengePerLevel = n),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 6),
            Text(
              '预计再加 $challengeTotal 题挑战题',
              style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
            ),
          ],
        ],
      ),
    );
  }
  // ---------------- 答题阶段 ----------------

  Widget _quizView() {
    final item = items[index];
    final q = item.question;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SmallTag(_levelName(item.level), color: AppColors.teal),
                  const SizedBox(width: 6),
                  SmallTag(q.type.label),
                  if (item.challenge) ...[
                    const SizedBox(width: 6),
                    const SmallTag('超前挑战', color: AppColors.amber),
                  ],
                  const Spacer(),
                  Text('${index + 1}/${items.length}',
                      style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (index + (answered ? 1 : 0)) / items.length,
                  minHeight: 6,
                  backgroundColor: AppColors.paperDark,
                ),
              ),
              const SizedBox(height: 14),
              Text(q.prompt,
                  style: TextStyle(
                    fontSize: q.type == QuestionType.pinyinToWord ? 22 : 18,
                    height: 1.6,
                    fontWeight: FontWeight.w700,
                  )),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (q.type == QuestionType.dictation)
          _dictationBox(q)
        else
          ...q.options.asMap().entries.map((e) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _optionTile(q, e.key, e.value),
              )),
        if (answered) ...[
          const SizedBox(height: 6),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_isCorrect(q) ? '✅ 正确' : '💡 正确答案：${q.answer}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _isCorrect(q) ? AppColors.teal : AppColors.cinnabar,
                    )),
                if (!_isCorrect(q)) ...[
                  const SizedBox(height: 6),
                  Text('${item.idiom.text}：${item.idiom.meaning}',
                      style: const TextStyle(fontSize: 13, height: 1.6)),
                ],
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _next,
                  child: Text(index + 1 < items.length ? '下一题' : '查看结果'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _optionTile(Question q, int i, String text) {
    Color bg = Colors.white;
    Color border = AppColors.line;
    Color fg = AppColors.ink;
    if (answered) {
      if (i == q.answerIndex) {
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
  Widget _dictationBox(Question q) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('用拼音输入法写出这个成语',
              style: TextStyle(fontSize: 13, color: AppColors.inkSoft)),
          const SizedBox(height: 10),
          TextField(
            enabled: !answered,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 4),
            decoration: const InputDecoration(hintText: '在这里写'),
            onChanged: (v) => input = v,
            onSubmitted: (_) => _submitDictation(q),
          ),
          if (!answered)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: FilledButton(
                onPressed: () => _submitDictation(q),
                child: const Text('提交'),
              ),
            ),
          if (dictation != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: dictation!.verdicts
                  .map((v) => Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: v.correct
                              ? AppColors.teal.withValues(alpha: 0.15)
                              : AppColors.cinnabar.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: v.correct ? AppColors.teal : AppColors.cinnabar),
                        ),
                        child: Text(v.expected,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      ))
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------- 交互 ----------------

  bool _isCorrect(Question q) {
    if (q.type == QuestionType.dictation) {
      return dictation?.allCorrectIgnoringTone ?? false;
    }
    return picked == q.answerIndex;
  }

  void _pick(int i) {
    if (answered) return;
    final q = items[index].question;
    setState(() {
      picked = i;
      answered = true;
    });
    _record(q, i == q.answerIndex);
  }

  Future<void> _submitDictation(Question q) async {
    if (answered) return;
    final result = Scorer.check(q.answerText, input.trim());
    final ok = result.allCorrectIgnoringTone;
    setState(() {
      dictation = result;
      answered = true;
    });
    _record(q, ok);
  }

  /// 记录结果：更新分级统计，答错的回退复习计划并进错题本
  Future<void> _record(Question q, bool correct) async {
    final s = context.read<AppState>();
    final item = items[index];

    // 挑战题：孩子还没学过这条，不写复习计划，避免污染「已学」统计
    if (item.challenge) {
      challengeTotal++;
      if (correct) {
        challengeCorrect++;
        await s.repo.resolveWrong(item.idiom.id, ItemKind.idiom);
      } else {
        wrongIdioms.add(item.idiom);
        await s.repo.markWrong(item.idiom.id, ItemKind.idiom, DateTime.now());
      }
      await s.repo.recordParentTest(item.idiom.id, item.level, correct);
      return;
    }

    levelTotal[item.level] = (levelTotal[item.level] ?? 0) + 1;
    if (correct) {
      levelCorrect[item.level] = (levelCorrect[item.level] ?? 0) + 1;
    } else {
      wrongIdioms.add(item.idiom);
    }
    // 反哺记忆曲线：答错则缩短间隔（进入错题本），答对则正常推进
    await s.repo.grade(item.idiom.id, ItemKind.idiom,
        correct ? Quality.good : Quality.again, DateTime.now());
    // 记录本次考查：用于冷却期与「学会的少考」的抽题策略
    await s.repo.recordParentTest(item.idiom.id, item.level, correct);
  }

  void _next() {
    if (index + 1 < items.length) {
      setState(() {
        index++;
        picked = null;
        input = '';
        dictation = null;
        answered = false;
      });
    } else {
      setState(() => finished = true);
    }
  }
  // ---------------- 结果阶段 ----------------

  Widget _resultView() {
    final total = levelTotal.values.fold<int>(0, (a, b) => a + b);
    final correct = levelCorrect.values.fold<int>(0, (a, b) => a + b);
    final allTotal = total + challengeTotal;
    final allCorrect = correct + challengeCorrect;
    final rate = allTotal == 0 ? 0 : (allCorrect * 100 / allTotal).round();
    final seconds = DateTime.now().difference(startedAt).inSeconds;
    final weakest = _weakestLevel();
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
                const Text('学习成果测试报告',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('${DateTime.now().year}-${DateTime.now().month}-${DateTime.now().day} · 用时 $seconds 秒',
                    style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    StatTile(label: '总正确率', value: '$rate%'),
                    StatTile(label: '答对', value: '$allCorrect/$allTotal'),
                    StatTile(label: '错题', value: '${wrongIdioms.length}'),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('分级掌握情况',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                for (final level in [1, 2, 3, 4])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 62,
                          child: Text(_levelName(level),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: _levelRate(level),
                              minHeight: 10,
                              backgroundColor: AppColors.paperDark,
                              color: _levelRate(level) >= 0.8
                                  ? AppColors.teal
                                  : _levelRate(level) >= 0.6
                                      ? AppColors.amber
                                      : AppColors.cinnabar,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 74,
                          child: Text('${levelCorrect[level] ?? 0}/${levelTotal[level] ?? 0}',
                              style: const TextStyle(fontSize: 11)),
                        ),
                      ],
                    ),
                  ),
                if (challengeTotal > 0) ...[
                  const SizedBox(height: 10),
                  const Text('超前挑战题（还没学过的更高级别）',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: challengeCorrect / challengeTotal,
                            minHeight: 10,
                            backgroundColor: AppColors.paperDark,
                            color: challengeCorrect / challengeTotal >= 0.6
                                ? AppColors.amber
                                : AppColors.cinnabar,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 74,
                        child: Text('$challengeCorrect/$challengeTotal',
                            style: const TextStyle(fontSize: 11)),
                      ),
                    ],
                  ),
                ],
                if (weakest != null) ...[
                  const SizedBox(height: 6),
                  Text(_conclusion(weakest, total == 0 ? 0 : correct * 100 ~/ total),
                      style: const TextStyle(fontSize: 13, height: 1.7)),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (wrongIdioms.isNotEmpty)
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('需要巩固的成语（已进错题本）',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                for (final w in wrongIdioms)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SmallTag(_levelName(w.level)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(w.text,
                                  style: const TextStyle(
                                      fontSize: 15, fontWeight: FontWeight.w700)),
                              Text(w.meaning,
                                  style: const TextStyle(
                                      fontSize: 12, color: AppColors.inkSoft)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.ios_share),
          label: const Text('分享测试报告'),
          onPressed: _export,
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.refresh),
          label: const Text('再测一次'),
          onPressed: _start,
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('返回家长中心'),
        ),
      ],
    );
  }
  double _levelRate(int level) {
    final t = levelTotal[level] ?? 0;
    if (t == 0) return 0;
    return (levelCorrect[level] ?? 0) / t;
  }

  /// 最薄弱的级别（有作答且正确率最低）
  int? _weakestLevel() {
    int? weak;
    double min = 1.1;
    for (final level in [1, 2, 3, 4]) {
      final t = levelTotal[level] ?? 0;
      if (t == 0) continue;
      final r = _levelRate(level);
      if (r < min) {
        min = r;
        weak = level;
      }
    }
    return weak;
  }

  String _conclusion(int weakest, int totalRate) {
    final buf = StringBuffer();
    if (totalRate >= 90) {
      buf.write('整体掌握得很扎实，说明平时复习跟得上。');
    } else if (totalRate >= 70) {
      buf.write('整体掌握不错，主要问题集中在高级别。');
    } else {
      buf.write('这一轮正确率偏低，建议先降低每天新学量，把复习做扎实。');
    }
    if (_levelRate(weakest) < 0.6) {
      buf.write('\n${_levelName(weakest)}是当前最薄弱的一环，'
          '可以在「错题本」里集中练这一级。');
    }
    if (challengeTotal > 0) {
      final cr = challengeCorrect * 100 ~/ challengeTotal;
      buf.write('\n超前挑战题答对 $challengeCorrect/$challengeTotal（$cr%）：'
          '${cr >= 60 ? '更高级别的内容也接得住，可以适当提高挑战比例。' : '更高级别还需要慢慢积累，建议保持当前难度配比。'}');
    }
    return buf.toString();
  }

  /// 导出报告长图并分享
  Future<void> _export() async {
    try {
      final boundary =
          _reportKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      final dir = await getTemporaryDirectory();
      final file = File(
          '${dir.path}/字有成语_测试报告_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(bytes.buffer.asUint8List());
      await Share.shareXFiles([XFile(file.path)], text: '孩子的成语学习成果测试报告');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导出失败：$e')));
    }
  }
}