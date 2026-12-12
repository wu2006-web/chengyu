/// 答题页：四选一 / 排序成句 / 默写判分，即时反馈。
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/quiz.dart';
import '../core/scoring.dart';
import '../core/srs.dart';
import '../data/models.dart';
import '../services/services.dart';
import '../state/app_state.dart';
import 'theme.dart';
import 'widgets.dart';

class QuizPage extends StatefulWidget {
  const QuizPage({super.key, this.idiomIds, this.practiceMode = false, this.poemIds});

  /// 指定成语（学习卡"练一题"）
  final List<int>? idiomIds;

  /// 练习场：随机抽题
  final bool practiceMode;

  /// 指定古诗
  final List<int>? poemIds;

  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> {
  final Random _rng = Random();
  List<Question> questions = [];
  List<Idiom> targets = [];
  List<Poem> poemTargets = [];
  List<Idiom> pool = [];
  int index = 0;
  int correct = 0;
  bool answered = false;
  bool finished = false;
  int? picked;
  String input = '';
  DictationResult? dictation;
  List<String> arranged = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _build());
  }

  Future<void> _build() async {
    final s = context.read<AppState>();
    final repo = s.repo;
    pool = await repo.allIdioms();
    final allPoems = await repo.allPoems();

    if (widget.idiomIds != null && widget.idiomIds!.isNotEmpty) {
      for (final id in widget.idiomIds!) {
        final i = await repo.findIdiom(id);
        if (i != null) targets.add(i);
      }
    } else if (widget.poemIds != null && widget.poemIds!.isNotEmpty) {
      for (final id in widget.poemIds!) {
        final p = await repo.findPoem(id);
        if (p != null) poemTargets.add(p);
      }
    } else {      // 练习场：优先挑已学过的（巩固），不足再补新词
      final learned = await repo.allIdioms();
      learned.shuffle(_rng);
      targets = learned.take(10).toList();
    }

    for (final t in targets) {
      questions.add(QuizBuilder.buildIdiom(
        type: QuizBuilder.pickType(_rng),
        idiom: t,
        pool: pool,
        random: _rng,
      ));
    }
    for (final p in poemTargets) {
      // 一首诗出成一组题（至少 5 道），练完一首才算练透
      questions.addAll(QuizBuilder.buildPoemSet(
        poem: p,
        pool: allPoems,
        minCount: 5,
        random: _rng,
      ));
    }
    questions.shuffle(_rng);
    if (!mounted) return;
    setState(() {});
    if (questions.isNotEmpty) _speakPrompt();
  }

  void _speakPrompt() {
    final q = questions[index];
    if (q.type == QuestionType.listenToMeaning) {
      // 必须朗读「当前题的正确项」，而不是练习目标列表的第一个词。
      // 否则第一题之后，播放的成语与选项完全对不上。
      final target = q.answer;
      if (target.isNotEmpty) SpeechService.instance.speak(target);
    }
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.practiceMode ? '练习场' : '练一练'),
        bottom: questions.isEmpty
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(4),
                child: LinearProgressIndicator(
                  value: (index + (answered ? 1 : 0)) / questions.length,
                  minHeight: 4,
                ),
              ),
      ),
      body: questions.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : finished
              ? _ResultView(
                  correct: correct,
                  total: questions.length,
                  onAgain: () => Navigator.of(context).pop(),
                )
              : _buildQuestion(),
    );
  }

  Widget _buildQuestion() {
    final q = questions[index];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SmallTag(q.type.label, color: AppColors.teal),
                  const Spacer(),
                  Text('${index + 1}/${questions.length}',
                      style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                ],
              ),
              const SizedBox(height: 12),
              Text(q.prompt,
                  style: TextStyle(
                    fontSize: q.type == QuestionType.pinyinToWord ? 22 : 18,
                    height: 1.6,
                    fontWeight: FontWeight.w700,
                  )),
              if (q.type == QuestionType.listenToMeaning) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.volume_up),
                  label: const Text('再听一次'),
                  onPressed: _speakPrompt,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (q.type == QuestionType.arrange)
          _buildArrange(q)
        else if (q.type == QuestionType.dictation)
          _buildDictation(q)
        else
          _buildOptions(q),
        const SizedBox(height: 16),
        if (answered) _feedback(q),
      ],
    );
  }

  Widget _buildOptions(Question q) {
    return Column(
      children: [
        for (var i = 0; i < q.options.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _OptionButton(
              text: q.options[i],
              state: !answered
                  ? _OptionState.idle
                  : i == q.answerIndex
                      ? _OptionState.correct
                      : (picked == i ? _OptionState.wrong : _OptionState.idle),
              onTap: () {
                if (answered) return;
                setState(() {
                  picked = i;
                  answered = true;
                  if (i == q.answerIndex) correct++;
                });
                _applyResult(q, i == q.answerIndex ? Quality.good : Quality.again);
              },
            ),
          ),
      ],
    );
  }

  Widget _buildArrange(Question q) {
    final remaining = q.chars.where((c) => !arranged.contains(c)).toList();
    return Column(
      children: [
        SectionCard(
          child: SizedBox(
            height: 78,
            child: arranged.isEmpty
                ? const Center(child: Text('点击下面的字，按顺序拼成成语',
                    style: TextStyle(color: AppColors.inkSoft)))
                : Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: arranged
                        .map((c) => _CharChip(
                              text: c,
                              onTap: answered
                                  ? null
                                  : () => setState(() => arranged.remove(c)),
                            ))
                        .toList(),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: remaining
              .map((c) => _CharChip(
                    text: c,
                    muted: true,
                    onTap: answered
                        ? null
                        : () => setState(() => arranged.add(c)),
                  ))
              .toList(),
        ),
        if (!answered && arranged.length == q.chars.length)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: FilledButton(
              onPressed: () {
                final ok = arranged.join() == q.answerText;
                setState(() {
                  answered = true;
                  if (ok) correct++;
                });
                _applyResult(q, ok ? Quality.good : Quality.again);
              },
              child: const Text('提交'),
            ),
          ),
      ],
    );
  }

  Widget _buildDictation(Question q) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('用拼音输入法写出这个成语（可只写一部分）',
              style: TextStyle(fontSize: 13, color: AppColors.inkSoft)),
          const SizedBox(height: 10),
          TextField(
            enabled: !answered,
            autofocus: true,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: 4),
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
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final v in dictation!.verdicts)
                  Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: v.correct
                          ? AppColors.teal.withValues(alpha: 0.15)
                          : AppColors.cinnabar.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: v.correct ? AppColors.teal : AppColors.cinnabar,
                      ),
                    ),
                    child: Text(
                      v.expected,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(Scorer.describe(dictation!),
                style: const TextStyle(fontSize: 13, color: AppColors.cinnabar)),
          ],
        ],
      ),
    );
  }
  Future<void> _submitDictation(Question q) async {
    if (answered) return;
    final result = Scorer.check(q.answerText, input.trim());
    final ok = result.allCorrectIgnoringTone;
    setState(() {
      dictation = result;
      answered = true;
      if (ok) correct++;
    });
    _applyResult(q, ok ? Quality.good : Quality.again);
  }

  Future<void> _applyResult(Question q, int quality) async {
    final s = context.read<AppState>();
    if (widget.practiceMode) {
      await s.recordGameDone();
      await s.repo.recordGame('quiz', correct, correct, questions.length, null);
    }
    // 关联到具体词条时推进复习计划
    if (targets.isNotEmpty && q.type != QuestionType.poemFill) {
      final target = targets.first;
      final before = await s.repo.stateOf(target.id, ItemKind.idiom);
      final st = await s.repo.grade(target.id, ItemKind.idiom, quality, DateTime.now());
      await s.repo.unlockCollection(target.id, ItemKind.idiom, target.level, st);
      if (!before.isNew) await s.recordReviewed(1);
    }
    // 古诗：一组题（5 道）全部答完后**只结算一次**，
    // 否则每答一题就推进一次复习进度、重复计数，
    // 掌握度会被虚增好几倍。
    if (poemTargets.isNotEmpty) {
      final isLast = index + 1 >= questions.length;
      if (isLast) {
        final p = poemTargets.first;
        // 用整组正确率折算质量分
        final rate = questions.isEmpty ? 0 : correct / questions.length;
        final finalQuality = rate >= 0.8
            ? Quality.good
            : (rate >= 0.5 ? Quality.hard : Quality.again);
        final before = await s.repo.stateOf(p.id, ItemKind.poem);
        final st = await s.repo
            .grade(p.id, ItemKind.poem, finalQuality, DateTime.now());
        await s.repo.unlockCollection(p.id, ItemKind.poem, p.level, st);
        // 首次学完这首诗 → 计入「学新」；已在复习中 → 计入「复习」
        if (before.isNew) {
          await s.recordNewLearned(1);
        } else {
          await s.recordReviewed(1);
        }
      }
    }
  }

  Widget _feedback(Question q) {
    final ok = picked == q.answerIndex ||
        (q.type == QuestionType.dictation && (dictation?.allCorrectIgnoringTone ?? false)) ||
        (q.type == QuestionType.arrange && arranged.join() == q.answerText);
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(ok ? '✅ 答对了' : '💡 再看一眼',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: ok ? AppColors.teal : AppColors.cinnabar,
                  )),
              const Spacer(),
              if (q.hint.isNotEmpty)
                Text('提示：${q.hint}',
                    style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
            ],
          ),
          const SizedBox(height: 10),
          if (!ok) ...[
            Text('正确答案：${q.answer}',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
          ],
          FilledButton(
            onPressed: _next,
            child: Text(index + 1 < questions.length ? '下一题' : '看结果'),
          ),
        ],
      ),
    );
  }

  void _next() {
    if (index + 1 < questions.length) {
      setState(() {
        index++;
        answered = false;
        picked = null;
        input = '';
        dictation = null;
        arranged = [];
      });
      _speakPrompt();
    } else {
      setState(() => finished = true);
    }
  }
}

enum _OptionState { idle, correct, wrong }

class _OptionButton extends StatelessWidget {
  const _OptionButton({required this.text, required this.state, required this.onTap});

  final String text;
  final _OptionState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Color bg = Colors.white;
    Color border = AppColors.line;
    Color fg = AppColors.ink;
    switch (state) {
      case _OptionState.correct:
        bg = AppColors.teal.withValues(alpha: 0.12);
        border = AppColors.teal;
        fg = AppColors.teal;
        break;
      case _OptionState.wrong:
        bg = AppColors.cinnabar.withValues(alpha: 0.10);
        border = AppColors.cinnabar;
        fg = AppColors.cinnabar;
        break;
      case _OptionState.idle:
        break;
    }
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border, width: 1.5),
        ),
        child: Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: fg)),
      ),
    );
  }
}

class _CharChip extends StatelessWidget {
  const _CharChip({required this.text, this.onTap, this.muted = false});
  final String text;
  final VoidCallback? onTap;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        width: 54,
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: muted ? AppColors.paperDark : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.line, width: 1.4),
        ),
        child: Text(text, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

/// 结果页
class _ResultView extends StatelessWidget {
  const _ResultView({required this.correct, required this.total, required this.onAgain});

  final int correct;
  final int total;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    final rate = total == 0 ? 0 : (correct * 100 / total).round();
    final word = rate >= 90
        ? '太棒了！几乎全对'
        : rate >= 70
            ? '不错，继续保持'
            : rate >= 40
                ? '有点小问题，再练一遍'
                : '别灰心，明天再来';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ProgressRing(value: rate / 100, size: 130, label: '$rate%', color: AppColors.cinnabar),
            const SizedBox(height: 18),
            Text(word, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('答对 $correct / $total 题',
                style: const TextStyle(color: AppColors.inkSoft)),
            const SizedBox(height: 22),
            FilledButton(onPressed: onAgain, child: const Text('返回')),
          ],
        ),
      ),
    );
  }
}