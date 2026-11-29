/// 我的：学习数据、收藏、错题本、设置入口。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import 'collection_page.dart';
import 'about_page.dart';
import 'profile_switch_page.dart';
import 'idiom_card_page.dart';
import 'parent_page.dart';
import 'settings_page.dart';
import 'theme.dart';
import 'widgets.dart';

class MyPage extends StatefulWidget {
  const MyPage({super.key});

  @override
  State<MyPage> createState() => _MyPageState();
}

class _MyPageState extends State<MyPage> {
  Map<String, Object?> stats = {};
  List<Idiom> favorites = [];
  List<Idiom> wrongs = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = context.read<AppState>();
    final st = await s.repo.stats(DateTime.now());
    final fav = await s.repo.favoriteIdioms();
    final wrong = await s.repo.wrongIdioms(limit: 30);
    if (!mounted) return;
    setState(() {
      stats = st;
      favorites = fav;
      wrongs = wrong;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('学习概览',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          StatTile(
                              label: '连续打卡',
                              value: '${s.streak.current} 天',
                              hint: '最长 ${s.streak.longest} 天'),
                          StatTile(
                              label: '学会成语',
                              value: '${stats['learnedIdiom'] ?? 0}',
                              hint: '共 ${stats['totalIdiom'] ?? 0} 条'),
                          StatTile(
                              label: '已掌握',
                              value: '${stats['masteredIdiom'] ?? 0}',
                              hint: '掌握度≥80'),
                          StatTile(
                              label: '本月学习',
                              value: '${stats['minutes'] ?? 0}',
                              hint: '分钟'),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SectionCard(
                  child: Column(
                    children: [
                      _entry(Icons.face_retouching_natural, '当前档案',
                          s.profile == null
                              ? ''
                              : '  · ',
                          () => _switchProfile(s)),
                      const Divider(height: 18),
                      _entry(Icons.info_outline, '关于', '版本、作者与隐私说明', () {
                        Navigator.of(context)
                            .push(MaterialPageRoute(builder: (_) => const AboutPage()));
                      }),
                      const Divider(height: 18),
                      _entry(Icons.favorite_border, '我的收藏',
                          '${favorites.length} 条', () => _showList('收藏', favorites)),
                      const Divider(height: 18),
                      _entry(Icons.error_outline, '错题本',
                          '${wrongs.length} 条', () => _showList('错题', wrongs)),
                      const Divider(height: 18),
                      _entry(Icons.grid_view, '诗词图鉴', '', () {
                        Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => const PoemCollectionPage()));
                      }),
                      const Divider(height: 18),

                      _entry(Icons.settings_outlined, '设置', '', () {
                        Navigator.of(context)
                            .push(MaterialPageRoute(builder: (_) => const SettingsPage()));
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: TextButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ParentPage()),
                    ),
                    icon: const Icon(Icons.family_restroom, size: 16, color: AppColors.inkSoft),
                    label: const Text('家长入口',
                        style: TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                  ),
                ),
                const SizedBox(height: 12),
                const SectionCard(
                  child: Row(
                    children: [
                      Icon(Icons.offline_bolt, color: AppColors.teal),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text('完全离线运行：没有广告、没有账号、不上传任何数据',
                            style: TextStyle(fontSize: 12, color: AppColors.inkSoft, height: 1.5)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  /// 切换档案
  void _switchProfile(AppState s) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ProfileSwitchPage()),
    );
  }

  Widget _entry(IconData icon, String title, String sub, VoidCallback onTap) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      subtitle: sub.isEmpty ? null : Text(sub, style: const TextStyle(fontSize: 12)),
      trailing: const Icon(Icons.chevron_right, size: 20),
      onTap: onTap,
    );
  }

  void _showList(String title, List<Idiom> list) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (ctx, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.all(16),
          children: [
            Text(title,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('这里还是空的', textAlign: TextAlign.center),
              ),
            ...list.map((i) => ListTile(
                  dense: true,
                  title: Text(i.text,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  subtitle: Text(i.meaning,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12)),
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => IdiomCardPage(idiomId: i.id)));
                  },
                )),
          ],
        ),
      ),
    );
  }
}