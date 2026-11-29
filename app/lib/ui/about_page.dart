/// 关于页：应用信息、版本、构建时间、作者、隐私说明与致谢。
library;

import 'package:flutter/material.dart';

import '../core/app_info.dart';
import '../data/seed/loader.dart';
import 'theme.dart';
import 'widgets.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final idiomCount = loadSeedIdioms().length;
    final poemCount = loadSeedPoems().length;
    return Scaffold(
      appBar: AppBar(title: const Text('关于')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 顶部：图标 + 名称 + 版本
          SectionCard(
            child: Column(
              children: [
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [
                      BoxShadow(
                          color: Color(0x22000000),
                          blurRadius: 12,
                          offset: Offset(0, 4)),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.asset('assets/branding/icon_zi_seal.png',
                        width: 84, height: 84, fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(height: 12),
                Text(AppInfo.name,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(AppInfo.englishName,
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.inkSoft)),
                const SizedBox(height: 8),
                SmallTag(AppInfo.fullVersion, color: AppColors.teal),
                const SizedBox(height: 8),
                Text(AppInfo.subtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: AppColors.inkSoft)),
              ],
            ),
          ),
          const SizedBox(height: 12),

          _section('版本信息', [
            _row('当前版本', AppInfo.fullVersion),
            _row('构建时间', AppInfo.buildTimeText),
            _row('作者', AppInfo.author),
            _row('版权', AppInfo.copyright),
            if (AppInfo.contact.isNotEmpty) _row('联系', AppInfo.contact),
          ]),

          const SizedBox(height: 12),
          _section('这个应用能做什么', [
            Text(AppInfo.description.trim(),
                style: const TextStyle(
                    fontSize: 13, height: 1.85, color: AppColors.inkSoft)),
          ]),

          const SizedBox(height: 12),
          _section('内容说明', [
            _row('成语', '$idiomCount 条（含近义反义、记忆故事、出处）'),
            _row('古诗', '$poemCount 首（含注释、译文、赏析、意象）'),
            const SizedBox(height: 6),
            const Text(
              '释义参考通行辞书编纂，出处均引自古籍原文；'
              '记忆故事、画面关键词为本应用原创编写，用于帮助联想记忆。',
              style: TextStyle(fontSize: 12, height: 1.7, color: AppColors.inkSoft),
            ),
          ]),

          const SizedBox(height: 12),
          _section('隐私', [
            Text(AppInfo.privacy.trim(),
                style: const TextStyle(
                    fontSize: 13, height: 1.85, color: AppColors.inkSoft)),
          ]),

          const SizedBox(height: 12),
          _section('技术致谢', [
            for (final c in AppInfo.credits)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 120,
                      child: Text(c['name']!,
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                    Expanded(
                      child: Text(c['desc']!,
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.inkSoft)),
                    ),
                  ],
                ),
              ),
          ]),

          const SizedBox(height: 12),
          _section('许可', [
            Text(AppInfo.license,
                style: const TextStyle(
                    fontSize: 13, height: 1.8, color: AppColors.inkSoft)),
          ]),

          const SizedBox(height: 20),
          const Center(
            child: Text('愿你日日有得，日拱一卒',
                style: TextStyle(fontSize: 12, color: AppColors.inkSoft)),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _section(String title, List<Widget> children) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 76,
            child: Text(label,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(fontSize: 13, color: AppColors.inkSoft)),
          ),
        ],
      ),
    );
  }
}