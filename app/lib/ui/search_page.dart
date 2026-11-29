/// 搜索：词条 / 拼音首字母 / 拼音全拼 / 释义关键词。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import 'idiom_card_page.dart';
import 'theme.dart';
import 'widgets.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _controller = TextEditingController();
  List<Idiom> results = [];
  bool searched = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search(String q) async {
    final s = context.read<AppState>();
    final list = await s.repo.search(q);
    if (!mounted) return;
    setState(() {
      results = list;
      searched = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('查成语')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: '成语、拼音（如 xyt）或意思关键词',
                prefixIcon: Icon(Icons.search),
              ),
              onSubmitted: _search,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                TextButton(
                  onPressed: () {
                    _controller.text = 'xyt';
                    _search('xyt');
                  },
                  child: const Text('试试 xyt'),
                ),
                TextButton(
                  onPressed: () {
                    _controller.text = '学习';
                    _search('学习');
                  },
                  child: const Text('学习'),
                ),
                TextButton(
                  onPressed: () {
                    _controller.text = '鸟';
                    _search('鸟');
                  },
                  child: const Text('鸟'),
                ),
              ],
            ),
          ),
          Expanded(
            child: !searched
                ? const EmptyState(
                    icon: '🔎',
                    text: '输入成语、拼音首字母或意思关键词\n都可以找到它',
                  )
                : results.isEmpty
                    ? const EmptyState(icon: '🤔', text: '没有找到，试试别的关键词')
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        children: results
                            .map((i) => Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: SectionCard(
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                          builder: (_) => IdiomCardPage(idiomId: i.id)),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(i.text,
                                                  style: const TextStyle(
                                                      fontSize: 17,
                                                      fontWeight: FontWeight.w800)),
                                              const SizedBox(height: 2),
                                              Text(i.pinyin,
                                                  style: const TextStyle(
                                                      fontSize: 12,
                                                      color: AppColors.inkSoft)),
                                              const SizedBox(height: 4),
                                              Text(i.meaning,
                                                  maxLines: 2,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontSize: 13)),
                                            ],
                                          ),
                                        ),
                                        SmallTag(i.levelName),
                                      ],
                                    ),
                                  ),
                                ))
                            .toList(),
                      ),
          ),
        ],
      ),
    );
  }
}