/// 登录页：本地档案选择（家庭内多个孩子各自记录数据，全程离线无账号体系）。
///
/// 借鉴成熟学习平台的多档案设计：头像 + 昵称 + 年级即可建档，
/// 可选 4 位数字 PIN；切换档案即切换整套学习数据。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import 'theme.dart';
import 'widgets.dart';

const List<String> kAvatars = [
  '🧒', '👦', '👧', '🐯', '🐼', '🦊', '🐨', '🐵',
  '🚀', '⚽', '🎨', '🎹', '🦁', '🐧', '🐳', '🌟',
];

const List<String> kGrades = [
  '一年级', '二年级', '三年级', '四年级', '五年级', '六年级', '初一', '初二',
];

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppState>().loadProfiles();
    });
  }

  Future<void> _login(Profile p) async {
    final s = context.read<AppState>();
    if (p.pin.isEmpty) {
      await s.login(p);
      _go();
      return;
    }
    final code = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${p.name} 的口令'),
        content: TextField(
          controller: code,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 4,
          decoration: const InputDecoration(hintText: '请输入 4 位数字口令'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(code.text.trim() == p.pin),
            child: const Text('进入'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await s.login(p);
      _go();
    }
  }

  void _go() {
    if (!mounted) return;
    // 登录成功后由 AppShell 自动切换到主界面
    context.read<AppState>().notifyListeners();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
          children: [
            const Center(child: Text('📖', style: TextStyle(fontSize: 52))),
            const SizedBox(height: 10),
            const Center(
              child: Text('字有成语',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 6),
            const Center(
              child: Text('每天十分钟，把成语和古诗真正记住',
                  style: TextStyle(fontSize: 13, color: AppColors.inkSoft)),
            ),
            const SizedBox(height: 28),
            const Text('选择学习档案',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            if (s.profiles.isEmpty)
              const SectionCard(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 18),
                  child: Center(
                    child: Text('还没有档案，点击下方按钮创建',
                        style: TextStyle(fontSize: 13, color: AppColors.inkSoft)),
                  ),
                ),
              )
            else
              ...s.profiles.map((p) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SectionCard(
                      onTap: () => _login(p),
                      child: Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.paperDark,
                              borderRadius: BorderRadius.circular(26),
                            ),
                            child: Text(p.avatar, style: const TextStyle(fontSize: 26)),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p.name,
                                    style: const TextStyle(
                                        fontSize: 17, fontWeight: FontWeight.w800)),
                                const SizedBox(height: 2),
                                Text('${p.grade} · 每天 ${p.targetNew} 条'
                                    '${p.pin.isEmpty ? '' : ' · 有口令'}',
                                    style: const TextStyle(
                                        fontSize: 12, color: AppColors.inkSoft)),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                    ),
                  )),
            const SizedBox(height: 12),
            FilledButton.icon(
              icon: const Icon(Icons.person_add),
              label: const Text('新建学习档案'),
              onPressed: _createProfile,
            ),
            const SizedBox(height: 10),
            const Text(
              '所有数据只保存在这台手机上，不联网、不上传；每个档案的学习记录、'
              '打卡记录和错题本互相独立。',
              style: TextStyle(fontSize: 12, color: AppColors.inkSoft, height: 1.6),
            ),
          ],
        ),
      ),
    );
  }
  Future<void> _createProfile() async {
    final nameCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    String avatar = kAvatars.first;
    String grade = '四年级';
    int target = 15;
    bool withPin = false;

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 18,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('新建学习档案',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                const Text('名字', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(hintText: '孩子的名字或昵称'),
                ),
                const SizedBox(height: 14),
                const Text('头像', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: kAvatars
                      .map((a) => GestureDetector(
                            onTap: () => setLocal(() => avatar = a),
                            child: Container(
                              width: 44,
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: a == avatar
                                    ? AppColors.cinnabar.withValues(alpha: 0.12)
                                    : AppColors.paperDark,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: a == avatar ? AppColors.cinnabar : Colors.transparent,
                                  width: 1.6,
                                ),
                              ),
                              child: Text(a, style: const TextStyle(fontSize: 22)),
                            ),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 14),
                const Text('年级', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: kGrades
                      .map((g) => ChoiceChip(
                            label: Text(g),
                            selected: grade == g,
                            onSelected: (_) => setLocal(() => grade = g),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 14),
                const Text('每天新学条数',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [10, 15, 20, 30]
                      .map((n) => ChoiceChip(
                            label: Text('$n 条'),
                            selected: target == n,
                            onSelected: (_) => setLocal(() => target = n),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('设置 4 位数字口令',
                      style: TextStyle(fontSize: 13)),
                  value: withPin,
                  onChanged: (v) => setLocal(() => withPin = v),
                ),
                if (withPin)
                  TextField(
                    controller: pinCtrl,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    decoration: const InputDecoration(hintText: '4 位数字'),
                  ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: const Text('创建'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (created != true) return;
    final name = nameCtrl.text.trim();
    if (name.isEmpty) return;
    if (!mounted) return;
    final s = context.read<AppState>();
    final p = await s.repo.createProfile(
      name: name,
      avatar: avatar,
      grade: grade,
      targetNew: target,
      pin: withPin ? pinCtrl.text.trim() : '',
    );
    await s.loadProfiles();
    await s.login(p);
    _go();
  }
}

/// 登录后的主界面容器（占位，实际由 AppShell 根据登录状态切换）
class AppShellHost extends StatelessWidget {
  const AppShellHost({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}