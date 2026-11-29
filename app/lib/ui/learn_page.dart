/// 学习页：今日新学（成语 / 古诗）。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import 'idiom_card_page.dart';
import 'poem_page.dart';
import 'theme.dart';
import 'widgets.dart';

class LearnPage extends StatefulWidget {
  const LearnPage({super.key});

  @override
  State<LearnPage> createState() => _LearnPageState();
}

class _LearnPageState extends State<LearnPage> with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 2, vsync: this);
  List<Idiom> idioms = [];
  List<Poem> poems = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = context.read<AppState>();
    final target = s.dailyNewTarget;
    final list = await s.repo.newIdioms(target + 6);
    final p = await s.repo.newPoems(4);
    if (!mounted) return;
    setState(() {
      idioms = list;
      poems = p;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('今日学习'),
        bottom: TabBar(
          controller: _tab,
          tabs: const [Tab(text: '成语'), Tab(text: '古诗')],
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tab,
              children: [
                _IdiomList(idioms: idioms, onChanged: _load),
                _PoemList(poems: poems, onChanged: _load),
              ],
            ),
    );
  }
}

class _IdiomList extends StatelessWidget {
  const _IdiomList({required this.idioms, required this.onChanged});

  final List<Idiom> idioms;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (idioms.isEmpty) {
      return const EmptyState(
        icon: '🎉',
        text: '今天的新成语都学完啦！\n去复习到期内容，或者来一局练习。',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          child: Row(
            children: [
              ProgressRing(
                value: (s.task.newDone / (s.task.targetNew == 0 ? 1 : s.task.targetNew))
                    .clamp(0, 1),
                size: 54,
                color: AppColors.cinnabar,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('今天已学 ${s.task.newDone}/${s.task.targetNew} 条',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 4),
                    const Text('点开一条，先读卡片，再答一题才算学会',
                        style: TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ...idioms.map((i) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _IdiomTile(
                idiom: i,
                onChanged: onChanged,
                queue: idioms.map((e) => e.id).toList(),
              ),
            )),
      ],
    );
  }
}

class _IdiomTile extends StatelessWidget {
  const _IdiomTile({
    required this.idiom,
    required this.onChanged,
    this.queue,
  });

  final Idiom idiom;
  final Future<void> Function() onChanged;

  /// 今日待学队列，用于卡片页的「下一条」
  final List<int>? queue;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      onTap: () async {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => IdiomCardPage(idiomId: idiom.id, queue: queue),
          ),
        );
        await onChanged();
      },
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(idiom.text,
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                    const SizedBox(width: 8),
                    SmallTag(idiom.levelName),
                  ],
                ),
                const SizedBox(height: 4),
                Text(idiom.meaning,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: AppColors.inkSoft)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}

class _PoemList extends StatelessWidget {
  const _PoemList({required this.poems, required this.onChanged});

  final List<Poem> poems;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    if (poems.isEmpty) {
      return const EmptyState(icon: '📜', text: '古诗都已安排在复习里啦，\n去复习页看看吧。');
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: poems
          .map((p) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SectionCard(
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PoemPage(
                          poemId: p.id,
                          queue: poems.map((e) => e.id).toList(),
                        ),
                      ),
                    );
                    await onChanged();
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.title,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text('〔${p.dynasty}〕${p.author}',
                          style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                      const SizedBox(height: 6),
                      Text(p.lines.isEmpty ? '' : p.lines.first,
                          style: const TextStyle(fontSize: 14)),
                    ],
                  ),
                ),
              ))
          .toList(),
    );
  }
}