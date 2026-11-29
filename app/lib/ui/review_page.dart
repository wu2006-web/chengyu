/// 复习流：到期内容以卡片流呈现，先回忆再揭晓。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/srs.dart';
import '../data/models.dart';
import '../services/services.dart';
import '../state/app_state.dart';
import 'theme.dart';
import 'widgets.dart';

class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key});

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  final List<_Item> _queue = [];
  int _index = 0;
  bool _revealed = false;
  int _done = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = context.read<AppState>();
    final now = DateTime.now();
    final idioms = await s.repo.dueIdioms(now, 40);
    final poems = await s.repo.duePoems(now, 10);
    _queue
      ..clear()
      ..addAll(idioms.map((i) => _Item.idiom(i)))
      ..addAll(poems.map((p) => _Item.poem(p)));
    if (!mounted) return;
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('今日复习'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: _queue.isEmpty ? 0 : _index / _queue.length,
            minHeight: 4,
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _queue.isEmpty
              ? EmptyState(
                  icon: '🎉',
                  text: '今天没有到期的复习内容。\n新学几条吧！',
                  action: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('返回'),
                  ),
                )
              : _index >= _queue.length
                  ? _doneView(s)
                  : _cardView(s),
    );
  }

  Widget _doneView(AppState s) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🎊', style: TextStyle(fontSize: 48)),
            const SizedBox(height: 10),
            Text('复习完成 $_done 条',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                final checked = await s.tryCheckIn();
                if (!mounted) return;
                if (checked) {
                  await showDialog(
                    context: context,
                    builder: (_) => _CheckInDialog(streak: s.streak.current),
                  );
                }
                if (!mounted) return;
                Navigator.of(context).pop();
              },
              child: const Text('完成'),
            ),
          ],
        ),
      ),
    );
  }
  Widget _cardView(AppState s) {
    final item = _queue[_index];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          child: Column(
            children: [
              Row(
                children: [
                  SmallTag(item.isPoem ? '古诗' : '成语',
                      color: item.isPoem ? AppColors.teal : AppColors.cinnabar),
                  const Spacer(),
                  Text('${_index + 1}/${_queue.length}',
                      style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                ],
              ),
              const SizedBox(height: 14),
              if (item.isPoem) _poemFront(item.poem!) else _idiomFront(item.idiom!, s),
              const SizedBox(height: 16),
              if (!_revealed)
                FilledButton(
                  onPressed: () => setState(() => _revealed = true),
                  child: const Text('显示答案'),
                )
              else ...[
                const Divider(),
                _backContent(item),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _grade(item, Quality.again),
                        child: const Text('忘了'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _grade(item, Quality.hard),
                        child: const Text('有点难'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => _grade(item, Quality.good),
                        child: const Text('记住了'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _idiomFront(Idiom i, AppState s) {
    return Column(
      children: [
        Text(i.text,
            style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: 4)),
        if (s.showPinyin) ...[
          const SizedBox(height: 4),
          Text(i.pinyin, style: const TextStyle(fontSize: 14, color: AppColors.inkSoft)),
        ],
      ],
    );
  }

  Widget _poemFront(Poem p) {
    return Column(
      children: [
        Text('《${p.title}》',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        Text('〔${p.dynasty}〕${p.author}',
            style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
        const SizedBox(height: 10),
        Text(p.lines.isEmpty ? '' : p.lines.first,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, height: 1.8)),
      ],
    );
  }

  Widget _backContent(_Item item) {
    if (item.isPoem) {
      final p = item.poem!;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final l in p.lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(l, style: const TextStyle(fontSize: 16, height: 1.7)),
            ),
          const SizedBox(height: 8),
          Text(p.translation,
              style: const TextStyle(fontSize: 13, color: AppColors.inkSoft, height: 1.6)),
        ],
      );
    }
    final i = item.idiom!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(i.meaning, style: const TextStyle(fontSize: 15, height: 1.6)),
        const SizedBox(height: 8),
        Text(i.example1,
            style: const TextStyle(fontSize: 13, color: AppColors.inkSoft, height: 1.6)),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.volume_up, size: 18),
          label: const Text('读一遍'),
          onPressed: () => SpeechService.instance.speak('${i.text}。${i.meaning}'),
        ),
      ],
    );
  }

  Future<void> _grade(_Item item, int quality) async {
    final s = context.read<AppState>();
    if (item.isPoem) {
      final p = item.poem!;
      await s.reviewOne(p.id, ItemKind.poem, quality);
      final st = await s.repo.stateOf(p.id, ItemKind.poem);
      await s.repo.unlockCollection(p.id, ItemKind.poem, p.level, st);
    } else {
      final i = item.idiom!;
      await s.reviewOne(i.id, ItemKind.idiom, quality);
      final st = await s.repo.stateOf(i.id, ItemKind.idiom);
      await s.repo.unlockCollection(i.id, ItemKind.idiom, i.level, st);
    }
    await s.recordReviewed(1);
    if (!mounted) return;
    setState(() {
      _index++;
      _revealed = false;
      _done++;
    });
  }
}

/// 待复习条目
class _Item {
  _Item.idiom(this.idiom) : poem = null;
  _Item.poem(this.poem) : idiom = null;

  final Idiom? idiom;
  final Poem? poem;

  bool get isPoem => poem != null;
}

/// 打卡成功弹窗
class _CheckInDialog extends StatelessWidget {
  const _CheckInDialog({required this.streak});
  final int streak;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('🎉 今日打卡成功'),
      content: Text('已经连续 $streak 天啦！\n明天继续，连胜有护盾保护。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('好的'),
        ),
      ],
    );
  }
}