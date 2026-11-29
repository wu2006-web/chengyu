/// 档案管理页：切换档案、删除档案、新建档案。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import 'login_page.dart';
import 'theme.dart';
import 'widgets.dart';

class ProfileSwitchPage extends StatelessWidget {
  const ProfileSwitchPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('切换档案')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SectionCard(
            child: Row(
              children: [
                Icon(Icons.info_outline, color: AppColors.teal),
                SizedBox(width: 10),
                Expanded(
                  child: Text('每个档案的学习记录、打卡、错题本和自测成绩互相独立。',
                      style: TextStyle(fontSize: 12, color: AppColors.inkSoft, height: 1.5)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ...s.profiles.map((p) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SectionCard(
                  child: Row(
                    children: [
                      Text(p.avatar, style: const TextStyle(fontSize: 28)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.name,
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w800)),
                            Text('${p.grade} · 每天 ${p.targetNew} 条'
                                '${p.pin.isEmpty ? '' : ' · 有口令'}',
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.inkSoft)),
                          ],
                        ),
                      ),
                      if (s.profile?.id == p.id)
                        const SmallTag('当前', color: AppColors.teal)
                      else
                        TextButton(
                          onPressed: () async {
                            await s.login(p);
                            if (context.mounted) Navigator.of(context).pop();
                          },
                          child: const Text('切换'),
                        ),
                      if (s.profiles.length > 1)
                        IconButton(
                          icon: const Icon(Icons.delete_outline,
                              size: 20, color: AppColors.cinnabar),
                          onPressed: () => _delete(context, s, p),
                        ),
                    ],
                  ),
                ),
              )),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.person_add),
            label: const Text('新建档案'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const NewProfilePage()),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(BuildContext context, AppState s, Profile p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('删除「${p.name}」的档案？'),
        content: const Text('该档案的学习记录、打卡、错题本和自测成绩都会被删除，无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await s.repo.deleteProfile(p.id);
    await s.loadProfiles();
    if (s.profiles.isNotEmpty) await s.login(s.profiles.first);
  }
}

/// 新建档案页（复用登录页的创建逻辑）
class NewProfilePage extends StatelessWidget {
  const NewProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const LoginPage();
  }
}