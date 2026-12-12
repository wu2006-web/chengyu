/// 古诗详情：正文、注释、译文、赏析、意象。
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

class PoemPage extends StatefulWidget {
  const PoemPage({super.key, required this.poemId, this.queue});

  final int poemId;

  /// 今日待学队列（按学习顺序），用于「下一条」直通
  final List<int>? queue;

  @override
  State<PoemPage> createState() => _PoemPageState();
}

class _PoemPageState extends State<PoemPage> {
  Poem? poem;
  ReviewState? state;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = context.read<AppState>();
    final p = await s.repo.findPoem(widget.poemId);
    final st = await s.repo.stateOf(widget.poemId, ItemKind.poem);
    if (!mounted) return;
    setState(() {
      poem = p;
      state = st;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = poem;
    if (p == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(p.title),
        actions: [
          if (_nextId != null)
            IconButton(
              icon: const Icon(Icons.skip_next),
              tooltip: '下一条',
              onPressed: _goNext,
            ),
          IconButton(
            icon: const Icon(Icons.volume_up),
            onPressed: () => SpeechService.instance.speak(p.lines.join('，')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SectionCard(
            child: Column(
              children: [
                Text('《${p.title}》',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('〔${p.dynasty}〕${p.author}',
                    style: const TextStyle(fontSize: 13, color: AppColors.inkSoft)),
                const SizedBox(height: 14),
                for (final l in p.lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(l,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 17, height: 1.9, letterSpacing: 1)),
                  ),
                if (p.rhythm.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text('诵读节奏：${p.rhythm}',
                      style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (positionInQueue(widget.queue, widget.poemId) != null)
                      SmallTag(
                          '第 ${positionInQueue(widget.queue, widget.poemId)}/${widget.queue!.length} 首',
                          color: AppColors.cinnabar),
                    SmallTag(p.levelName),
                    ...p.imagery.map((e) => SmallTag(e, color: AppColors.teal)),
                    ...p.emotions.map((e) => SmallTag(e, color: AppColors.amber)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (p.notes.isNotEmpty)
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('注释', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text(p.notes,
                      style: const TextStyle(fontSize: 14, height: 1.7)),
                ],
              ),
            ),
          if (p.translation.isNotEmpty)
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('译文', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text(p.translation,
                      style: const TextStyle(fontSize: 14, height: 1.8)),
                ],
              ),
            ),
          if (p.appreciation.isNotEmpty)
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('赏析', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text(p.appreciation,
                      style: const TextStyle(fontSize: 14, height: 1.8)),
                ],
              ),
            ),
          if (state != null) ...[
            const SizedBox(height: 12),
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('掌握度 ${state!.mastery}',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  MasteryBar(mastery: state!.mastery),
                  const SizedBox(height: 10),
                  Text('下次复习：${_nextText(state!)}',
                      style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (state != null && state!.isNew)
            FilledButton.icon(
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('我学完了这首诗'),
              onPressed: _finish,
            ),
          if (state != null && !state!.isNew)
            OutlinedButton.icon(
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('再学一遍'),
              onPressed: _finish,
            ),
          const SizedBox(height: 10),
          FilledButton.icon(
            icon: const Icon(Icons.bolt),
            label: const Text('练一练这首诗'),
            onPressed: () {
              Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => QuizPage(poemIds: [p.id]),
              ));
            },
          ),
          if (_nextId != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.skip_next),
              label: const Text('下一条'),
              onPressed: _goNext,
            ),
          ],
        ],
      ),
    );
  }

  /// 队列中的下一条（按今日待学顺序）
  int? get _nextId => nextInQueue(widget.queue, widget.poemId);

  /// 学完这首诗：写入学习记录、计入今日进度
  Future<void> _finish() async {
    final s = context.read<AppState>();
    final p = poem;
    if (p == null) return;
    await s.learnPoem(p, quality: Quality.good);
    final st = await s.repo.stateOf(p.id, ItemKind.poem);
    if (!mounted) return;
    setState(() {
      state = st;
    });
    // 学完自动进入下一首，保持连贯的学习流
    final next = _nextId;
    if (!mounted) return;
    if (next != null) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => PoemPage(poemId: next, queue: widget.queue),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('这首诗学完啦，已计入今日进度')),
    );
  }

  /// 直接进入下一首
  void _goNext() {
    final next = _nextId;
    if (next == null) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => PoemPage(poemId: next, queue: widget.queue),
      ),
    );
  }

  String _nextText(ReviewState st) {
    if (st.isNew) return '今天先学一遍';
    final d = st.dueAt.difference(DateTime.now()).inDays;
    if (d <= 0) return '今天';
    return '$d 天后';
  }
}