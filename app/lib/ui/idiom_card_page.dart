/// 成语学习卡：逐层揭示 + 三档评分 + 立刻练一题。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/queue.dart';
import '../core/srs.dart';
import '../data/models.dart';
import '../services/services.dart';
import '../state/app_state.dart';
import 'quiz_page.dart';
import 'theme.dart';
import 'widgets.dart';

class IdiomCardPage extends StatefulWidget {
  const IdiomCardPage({super.key, required this.idiomId, this.queue});

  final int idiomId;

  /// 今日待学队列（按学习顺序）。传入后顶部会出现「下一条」，
  /// 孩子学完当前这条可以直接跳到下一条，不必返回列表再点。
  final List<int>? queue;

  @override
  State<IdiomCardPage> createState() => _IdiomCardPageState();
}

class _IdiomCardPageState extends State<IdiomCardPage> {
  Idiom? idiom;
  ReviewState? state;
  int revealed = 1;
  bool graded = false;
  bool favorite = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = context.read<AppState>();
    final i = await s.repo.findIdiom(widget.idiomId);
    final st = await s.repo.stateOf(widget.idiomId, ItemKind.idiom);
    final fav = await s.repo.isFavorite(widget.idiomId, ItemKind.idiom);
    if (!mounted) return;
    setState(() {
      idiom = i;
      state = st;
      favorite = fav;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final i = idiom;
    if (i == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('成语卡'),
        actions: [
          if (_nextId != null)
            IconButton(
              icon: const Icon(Icons.skip_next),
              tooltip: '下一条',
              onPressed: _goNext,
            ),
          IconButton(
            icon: Icon(favorite ? Icons.star : Icons.star_border,
                color: favorite ? AppColors.amber : null),
            onPressed: () async {
              await s.repo.toggleFavorite(i.id, ItemKind.idiom);
              setState(() => favorite = !favorite);
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SectionCard(
            child: Column(
              children: [
                Text(i.text,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: 6)),
                if (s.showPinyin) ...[
                  const SizedBox(height: 6),
                  Text(i.pinyin,
                      style: const TextStyle(
                          fontSize: 15, color: AppColors.inkSoft, letterSpacing: 1)),
                ],
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (positionInQueue(widget.queue, widget.idiomId) != null) ...[
                      SmallTag(
                          '第 ${positionInQueue(widget.queue, widget.idiomId)}/${widget.queue!.length} 条',
                          color: AppColors.cinnabar),
                      const SizedBox(width: 6),
                    ],
                    SmallTag(i.levelName),
                    const SizedBox(width: 6),
                    SmallTag(i.tone, color: _toneColor(i.tone)),
                    const SizedBox(width: 6),
                    SmallTag('掌握度 ${state?.mastery ?? 0}', color: AppColors.teal),
                  ],
                ),
                const SizedBox(height: 14),
                if (state != null) MasteryBar(mastery: state!.mastery),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _RevealBlock(idiom: i, revealed: revealed),
          const SizedBox(height: 12),
          if (revealed < 5)
            OutlinedButton.icon(
              icon: const Icon(Icons.keyboard_arrow_down),
              label: Text(revealed == 1 ? '看看意思' : '继续揭示'),
              onPressed: () => setState(() => revealed = (revealed + 1).clamp(1, 5)),
            ),
          const SizedBox(height: 16),
          if (!graded) _GradeBar(onGrade: _grade),
          if (graded)
            _AfterGrade(
              idiom: i,
              onQuiz: _practice,
              onNext: _nextId == null ? null : _goNext,
              nextLabel: _nextId == null ? null : '下一条',
            ),
        ],
      ),
    );
  }

  /// 队列中的下一条（按今日待学顺序）
  int? get _nextId => nextInQueue(widget.queue, widget.idiomId);

  /// 直接进入下一条学习卡
  void _goNext() {
    final next = _nextId;
    if (next == null) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => IdiomCardPage(idiomId: next, queue: widget.queue),
      ),
    );
  }

  Color _toneColor(String tone) => switch (tone) {
        '褒义' => AppColors.teal,
        '贬义' => AppColors.cinnabar,
        _ => AppColors.inkSoft,
      };

  Future<void> _grade(int quality) async {
    final s = context.read<AppState>();
    final i = idiom!;
    final wasNew = (state?.isNew ?? true);
    final next = await s.repo.grade(i.id, ItemKind.idiom, quality, DateTime.now());
    await s.repo.unlockCollection(i.id, ItemKind.idiom, i.level, next);
    if (wasNew) {
      await s.recordNewLearned(1);
    } else {
      await s.recordReviewed(1);
    }
    if (!mounted) return;
    setState(() {
      state = next;
      graded = true;
      revealed = 5;
    });
    await SpeechService.instance.speak(i.text);
  }

  Future<void> _practice() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => QuizPage(idiomIds: [idiom!.id])),
    );
  }
}
/// 逐层揭示区
class _RevealBlock extends StatelessWidget {
  const _RevealBlock({required this.idiom, required this.revealed});

  final Idiom idiom;
  final int revealed;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    if (revealed >= 2) {
      rows.add(_Row(title: '意思', body: idiom.meaning, speak: true));
    }
    if (revealed >= 3) {
      rows.add(_Row(
        title: '出处',
        body: '${idiom.sourceBook}\n${idiom.sourceQuote}',
        speak: true,
      ));
    }
    if (revealed >= 4) {
      rows.add(_Row(title: '例句', body: '${idiom.example1}\n${idiom.example2}', speak: true));
      rows.add(_Row(
        title: '近反义 · 用法',
        body: '近义：${idiom.synonyms.isEmpty ? '—' : idiom.synonyms}\n'
            '反义：${idiom.antonyms.isEmpty ? '—' : idiom.antonyms}\n'
            '适用：${idiom.scenario}',
      ));
    }
    if (revealed >= 5) {
      rows.add(_Row(title: '记忆故事', body: idiom.story, speak: true, highlight: true));
      if (idiom.tip.isNotEmpty) {
        rows.add(_Row(title: '易错提醒', body: idiom.tip, warn: true));
      }
    }
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 22),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    required this.body,
    this.speak = false,
    this.highlight = false,
    this.warn = false,
  });

  final String title;
  final String body;
  final bool speak;
  final bool highlight;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: warn ? AppColors.cinnabar : AppColors.inkSoft,
                )),
            const Spacer(),
            if (speak)
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.volume_up, size: 18),
                onPressed: () => SpeechService.instance.speak(body),
              ),
          ],
        ),
        Text(
          body,
          style: TextStyle(
            fontSize: 15,
            height: 1.65,
            fontWeight: highlight ? FontWeight.w600 : FontWeight.w400,
            color: warn ? AppColors.cinnabar : AppColors.ink,
          ),
        ),
      ],
    );
  }
}

/// 底部评分条
class _GradeBar extends StatelessWidget {
  const _GradeBar({required this.onGrade});

  final ValueChanged<int> onGrade;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Text('刚才回想得怎么样？',
            style: TextStyle(fontSize: 13, color: AppColors.inkSoft)),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => onGrade(Quality.again),
                child: const Text('再看一遍'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                onPressed: () => onGrade(Quality.hard),
                child: const Text('有点难'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: () => onGrade(Quality.good),
                child: const Text('记住了'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 评分后的操作
class _AfterGrade extends StatelessWidget {
  const _AfterGrade({
    required this.idiom,
    required this.onQuiz,
    this.onNext,
    this.nextLabel,
  });

  final Idiom idiom;
  final VoidCallback onQuiz;

  /// 「下一条」回调，为空表示没有下一条
  final VoidCallback? onNext;
  final String? nextLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SectionCard(
          child: Row(
            children: [
              const Text('👍', style: TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('记下来了！再练一题巩固一下就更稳了。',
                    style: TextStyle(fontSize: 13, height: 1.5)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          icon: const Icon(Icons.bolt),
          label: const Text('立刻练一题'),
          onPressed: onQuiz,
        ),
        if (onNext != null) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.skip_next),
            label: Text(nextLabel ?? '下一条'),
            onPressed: onNext,
          ),
        ],
      ],
    );
  }
}