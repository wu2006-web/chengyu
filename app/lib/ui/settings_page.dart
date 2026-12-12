/// 设置：字号、配色、拼音、提醒、语音包、备份。
library;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/backup.dart';
import '../services/notify.dart';
import '../services/services.dart';
import '../state/app_state.dart';
import '../ui/theme.dart';
import 'widgets.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Set<String> packs = {};
  int packSize = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final p = await SpeechService.instance.scanPacks();
    final size = await SpeechService.instance.packSize();
    if (!mounted) return;
    setState(() {
      packs = p;
      packSize = size;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('显示',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('显示拼音', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('关掉后适合自测', style: TextStyle(fontSize: 12)),
                  value: s.showPinyin,
                  onChanged: (v) => s.setShowPinyin(v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('夜间模式', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('护眼低亮度', style: TextStyle(fontSize: 12)),
                  value: s.themeMode == ThemeMode.dark,
                  onChanged: (v) =>
                      s.setThemeMode(v ? ThemeMode.dark : ThemeMode.light),
                ),
                const Divider(height: 18),
                const Text('字号',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: FontScale.values
                      .map((f) => ChoiceChip(
                            label: Text(f.label),
                            selected: s.fontScale == f,
                            onSelected: (_) => s.setFontScale(f),
                          ))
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
                const Text('提醒',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('每日学习提醒', style: TextStyle(fontSize: 14)),
                  subtitle: Text(
                      '每天 ${ReminderService.instance.hour}:'
                      '${ReminderService.instance.minute} 提醒一次（本地通知）',
                      style: const TextStyle(fontSize: 12)),
                  value: s.reminderOn,
                  onChanged: (v) => s.setReminder(v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('离线语音包',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(
                  packs.isEmpty
                      ? '未安装：当前使用系统朗读。语音包文件可从电脑拷贝到手机后导入。'
                      : '已安装：${packs.join("、")}'
                          '（${(packSize / 1024 / 1024).toStringAsFixed(1)} MB）',
                  style: const TextStyle(
                      fontSize: 13, height: 1.6, color: AppColors.inkSoft),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.folder_zip),
                      label: const Text('导入 zip 语音包'),
                      onPressed: _importZipPack,
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.audio_file),
                      label: const Text('导入单条 mp3'),
                      onPressed: _importSingleVoice,
                    ),
                  ],
                ),
                if (packs.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  for (final p in packs)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.folder_outlined, size: 20),
                      title: Text(p, style: const TextStyle(fontSize: 13)),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20,
                            color: AppColors.cinnabar),
                        onPressed: () async {
                          await SpeechService.instance.deletePack(p);
                          _load();
                        },
                      ),
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          _backupCard(),
          const SizedBox(height: 12),
          const SectionCard(
            child: Row(
              children: [
                Icon(Icons.wifi_off, color: AppColors.teal),
                SizedBox(width: 10),
                Expanded(
                  child: Text('离线自检：全部功能在飞行模式下可用，App 不申请网络权限。',
                      style:
                          TextStyle(fontSize: 12, color: AppColors.inkSoft, height: 1.5)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('关于', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                SizedBox(height: 6),
                Text('字有成语 v0.1.0 · 四年级成语与古诗离线学习\n'
                    '内容按课标分层编排，配合间隔重复算法复习。',
                    style:
                        TextStyle(fontSize: 13, height: 1.7, color: AppColors.inkSoft)),
              ],
            ),
          ),
        ],
      ),
    );
  }
  /// 导入 zip 语音包
  Future<void> _importZipPack() async {
    try {
      final res = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip'],
      );
      if (res == null || res.files.isEmpty) return;
      final f = res.files.first;
      final path = f.path;
      if (path == null) return;
      final name = f.name.replaceAll('.zip', '');
      await SpeechService.instance.importPackZip(path, name);
      await SpeechService.instance.scanPacks();
      if (mounted) setState(() {});
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导入失败：$e')));
    }
  }

  /// 导入单条 mp3（文件名即词条）
  Future<void> _importSingleVoice() async {
    try {
      final res = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mp3'],
      );
      if (res == null || res.files.isEmpty) return;
      final f = res.files.first;
      final path = f.path;
      if (path == null) return;
      final name = f.name.replaceAll('.mp3', '');
      await SpeechService.instance.importPack(path, name);
      await SpeechService.instance.scanPacks();
      if (mounted) setState(() {});
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导入失败：$e')));
    }
  }

  Widget _backupCard() {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('数据备份',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text('备份包含学习记录、打卡连续天数与设置。\n'
              '卸载重装前先导出到「文件」或网盘，重装后再导入即可继续。',
              style:
                  TextStyle(fontSize: 13, height: 1.6, color: AppColors.inkSoft)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.save_alt),
                label: const Text('导出备份'),
                onPressed: () => _exportBackup(),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.ios_share),
                label: const Text('导出并分享'),
                onPressed: () => _exportAndShare(),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.restore),
                label: const Text('从备份恢复'),
                onPressed: () => _restoreBackup(),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text('备份文件请存到「文件」或网盘等 App 外部的位置，'
              '这样卸载重装后备份文件才会保留下来。',
              style:
                  TextStyle(fontSize: 12, height: 1.5, color: AppColors.inkSoft)),
        ],
      ),
    );
  }

  /// 导出学习数据到用户指定的位置（应用私有目录之外，重装后仍在）
  Future<void> _exportBackup() async {
    final state = context.read<AppState>();
    try {
      final json = await LearningBackup.instance.exportJson(state.repo.appDb.db);
      final path = await BackupService.instance.exportToUserLocation(json);
      if (path == null || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('备份已保存，可在重装后用「从备份恢复」导入')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导出失败：$e')));
    }
  }

  /// 导出并通过系统分享发送（可发到微信收藏、网盘、邮件）
  Future<void> _exportAndShare() async {
    final state = context.read<AppState>();
    try {
      final json = await LearningBackup.instance.exportJson(state.repo.appDb.db);
      await BackupService.instance.shareJson(json);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导出失败：$e')));
    }
  }

  /// 从备份文件恢复学习数据
  Future<void> _restoreBackup() async {
    final state = context.read<AppState>();
    try {
      final path = await BackupService.instance.pickBackupFile();
      if (path == null || !mounted) return;

      // 恢复会覆盖当前学习数据，先让家长确认
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('确认恢复'),
          content: const Text('恢复会用备份里的学习数据替换当前的学习记录、'
              '打卡和错题本，且无法撤销。\n\n确定继续吗？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确定恢复'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;

      final report = await LearningBackup.instance
          .restoreFromFile(state.repo.appDb.db, path);
      if (!mounted) return;

      // 恢复会重建档案，profile_id 可能变化，必须完整重载
      await state.reloadAll();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('恢复完成：$report')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('恢复失败：$e')));
    }
  }
}