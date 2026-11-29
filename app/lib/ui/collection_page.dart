/// 图鉴页：主题收集 + 成就墙。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import 'idiom_card_page.dart';
import 'poem_page.dart';
import 'theme.dart';
import 'widgets.dart';

class CollectionPage extends StatefulWidget {
  const CollectionPage({super.key});

  @override
  State<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends State<CollectionPage> {
  String themeId = 'study';
  List<Idiom> items = [];
  List<Poem> poems = [];
  Map<String, int> progress = {};
  Map<String, Map<String, Object?>> ach = {};
  bool loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = context.read<AppState>();
    final all = await s.repo.allIdioms();
    final p = await s.repo.allPoems();
    final prog = await s.repo.themeProgress();
    final a = await s.repo.achievementStates();
    if (!mounted) return;
    setState(() {
      items = all.where((e) => e.themeIds.contains(themeId)).toList();
      poems = p;
      progress = prog;
      ach = a;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = kThemes.firstWhere((t) => t.id == themeId);
    return Scaffold(
      appBar: AppBar(title: const Text('成语图鉴')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('收集进度',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                      ...kThemes.map((t) {
                        final n = progress[t.id] ?? 0;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            onTap: () {
                              setState(() => themeId = t.id);
                              _load();
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Row(
                              children: [
                                Text(t.icon, style: const TextStyle(fontSize: 16)),
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 52,
                                  child: Text(t.name,
                                      style: const TextStyle(
                                          fontSize: 13, fontWeight: FontWeight.w600)),
                                ),
                                Expanded(
                                  child: MasteryBar(
                                      mastery: (n * 100 / 40).clamp(0, 100).round()),
                                ),
                                const SizedBox(width: 8),
                                Text('$n',
                                    style: const TextStyle(
                                        fontSize: 12, fontWeight: FontWeight.w700)),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${theme.icon} ${theme.name}类成语',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: items
                            .map((i) => _IdiomChip(idiom: i, lit: (progress[themeId] ?? 0) > 0))
                            .toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('成就墙',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                      ...kAchievements.map((a) {
                        final st = ach[a.code];
                        final done = st != null && st['unlocked_at'] != null;
                        final prog = (st?['progress'] as int?) ?? 0;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              Text(done ? '🏅' : '🔒', style: const TextStyle(fontSize: 18)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(a.name,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: done ? AppColors.teal : AppColors.inkSoft,
                                        )),
                                    Text('${a.description}（$prog/${a.target}）',
                                        style: const TextStyle(
                                            fontSize: 11, color: AppColors.inkSoft)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
class _IdiomChip extends StatelessWidget {
  const _IdiomChip({required this.idiom, required this.lit});
  final Idiom idiom;
  final bool lit;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => IdiomCardPage(idiomId: idiom.id)),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: lit ? Colors.white : AppColors.paperDark,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.line),
        ),
        child: Text(idiom.text,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: lit ? AppColors.ink : AppColors.inkSoft,
            )),
      ),
    );
  }
}

/// 诗词图鉴（独立入口）
class PoemCollectionPage extends StatelessWidget {
  const PoemCollectionPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('诗词图鉴')),
      body: FutureBuilder(
        future: context.read<AppState>().repo.allPoems(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final poems = snap.data as List;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: poems
                .map((p) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SectionCard(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => PoemPage(poemId: p.id)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('《${p.title}》',
                                      style: const TextStyle(
                                          fontSize: 15, fontWeight: FontWeight.w800)),
                                  Text('〔${p.dynasty}〕${p.author}',
                                      style: const TextStyle(
                                          fontSize: 12, color: AppColors.inkSoft)),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                      ),
                    ))
                .toList(),
          );
        },
      ),
    );
  }
}