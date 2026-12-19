---
description: 成语与古诗内容库的扩充规则——必须走导入管道、唯一约束会导致启动崩溃、字段口径与查重要求。新增或修改 app/lib/data/seed/ 下的内容时参考
alwaysApply: false
enabled: true
---

# 内容库扩充

> 完整操作手册见 `docs/05-内容批量扩充指南.md`。本文是给 AI 的硬约束摘要。

---

## 1. 铁律

1. **不手改 `app/lib/data/seed/*.dart`。** 内容只能由 `tool/` 管道生成。
2. **词条重复 = App 启动即崩。** `idiom.text` 与 `poem.title` 在 SQLite 里是
   `TEXT NOT NULL UNIQUE`（`app/lib/data/db.dart`），批量导入时任何一条重复，
   `_seedContent` 的 batch insert 就会失败，启动流程直接挂掉。
3. **导入管道会拒绝坏数据。** 字段缺失、难度越界、词条重复，管道一律拒绝生成并报行号——
   这是特性，不是障碍。**不要为了绕过校验去改管道**。

---

## 2. 流水线

| 工具 | 作用 |
|---|---|
| `tool/auto_fill.py` | 手写「词条\|拼音\|释义\|难度\|近义\|反义」六项，自动补全其余字段（例句、记忆故事、画面关键词、主题标签、出处…），全部从释义推导 |
| `tool/import_idioms.dart` | 生成种子 Dart 文件：严格校验字段完整性、难度 1~4、拼音音节数与字数一致、词条不重复 |
| `tool/import_poems.dart` | 古诗同样有校验管道 |
| `tool/drop_dup.py` | 扫描既有种子库，自动剔除本批次中重复的词条 |
| `tool/check_dup.dart` | 全库跨批次查重 |
| `tool/stat_pairs.dart` | 统计近义/反义配对数量 |
| `tool/check_pinyin.py` | 拼音一致性检查 |

标准流程：

```bash
cd app
dart run tool/stats.dart                    # 先看当前存量
# 1) 准备管道分隔文本（字段顺序见 tool/import_idioms.dart 的 fields）
# 2) 校验并生成 Dart 数据文件
dart run tool/import_idioms.dart 新增批次.txt lib/data/seed/batch53.dart
# 3) 在 lib/data/seed/loader.dart 里挂载新文件
# 4) 跨批次查重
dart run tool/check_dup.dart
```

---

## 3. 字段口径

### 成语（17 个字段，`|` 分隔）

```
词条|拼音|释义|出处原文|出处书名|例句1|例句2|近义|反义|色彩|场景|易错提示|难度|记忆故事|画面关键词|人物|主题
```

| 字段 | 约束 |
|---|---|
| 难度 | 整数 1~4 |
| 拼音 | 音节数必须等于字数（带声调，空格分隔） |
| 释义 | ≤ 40 字 |
| 例句 / 记忆故事 / 出处 / 画面关键词 | 均不得为空 |
| 主题标签 | 必须是已定义主题（见 `models.dart` 的 `kThemes`） |
| 近义 / 反义 | 关系双向化后会**对称裁剪**：只裁自动回填的，作者手写声明一律保留；两端同时移除，不破坏「A 里有 B ⇒ B 里有 A」的不变量 |

### 古诗（12 个字段，`|` 分隔）

```
标题|作者|朝代|难度|诗句(¦分隔)|节奏|注释|译文|赏析|意象(,分隔)|情感(,分隔)|名句(|分隔)
```

- 难度：整数 1~4
- 标题不得重复
- 译文、注释、赏析不得为空

---

## 4. 改完必须自检

```bash
cd app
flutter test test/seed_test.dart     # 字段完整、无重复、拼音一致、难度合法、主题已定义
flutter test                          # 全量
```

`seed_test.dart` 会校验：条数达标、词条不重复、必填字段非空、拼音音节数与字数一致、
难度在 1~4、校验器零错误、难度分层覆盖 L1~L4、主题标签均已定义。

---

## 5. 数量口径

- 统计口径以 `dart run tool/stats.dart` 为准（去重后，与真实建库一致）；
- **不要在文档里凭记忆写条数**——本项目 README / docs / dist 里的存量数字都曾漂移过；
- 加了内容要同步：`docs/02-开发说明.md` 的存量表、`dist/README-交付说明.md` 的内容规模表；
- 改了 `loader.dart` 记得重新跑 `tool/check_dup.dart` 确认零重复。

---

## 6. 质量红线

以下内容**不得入库**（会被 `tool/import_idioms.dart` 拒绝，或属于不合格条目）：

- 口语词、歇后语、整句（如「挂羊头卖狗肉」「不战而屈人之兵」）
- 罔议词、脏话、歧视性表达
- 释义与词条不符、拼音错误、字数与音节数不匹配
- 主题标签拼写错误（标签必须精确匹配 `kThemes`）
