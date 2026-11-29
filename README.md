# 字有成语 · Ziyou Chengyu

面向小学四年级左右孩子的**完全离线**成语与古诗学习 App（Android 首发）。

每天十分钟：学新 → 复习 → 闯关 → 打卡，把成语和古诗真正记住。

---

## 特点

- **完全离线**：无账号、无服务器、无广告、无内购；应用不申请 `INTERNET` 权限
- **多档案**：家庭内多个孩子各自建档，学习数据按 `profile_id` 完全隔离
- **间隔重复**：SM-2 变体，阶梯 1/2/4/8/15/30/60 天，掌握度量化评估
- **每日自测**：只抽已学内容，80 分及格；不及格进入生疏库，次日加强，连对 2 次才移出
- **近义/反义成对记忆**：库内关系自动双向化，配对游戏把「成对记忆」变成可玩的形式
- **默写判分**：LCS 对齐 + 声调校验 + 同音字提示 + 漏字/多字识别
- **7 种题型**：看义选词、拼音选词、缺字填空、排序成句、默写、古诗挖句、飞花令

## 目录结构

```
app/                Flutter 工程（Android）
├─ lib/core/        纯 Dart 逻辑：间隔重复、判分、出题、组卷、近反义关系
├─ lib/data/        数据模型、SQLite、仓储层、种子内容与导入管道
├─ lib/services/    朗读、离线语音包、本地提醒、备份
├─ lib/state/       全局状态（ChangeNotifier）
├─ lib/ui/          页面层
├─ test/            单元测试 + SQLite 集成测试（70 项）
└─ tool/            内容导入管道与统计工具
docs/               设计需求方案、开发说明、构建出包、线上问题排查手册
dist/               交付说明（安装包不入库）
```

## 开发

```bash
cd app
flutter pub get
flutter analyze     # 静态检查
flutter test        # 70 项测试
```

### 内容扩充

```bash
# 1) 按模板准备管道分隔文本（字段顺序见 tool/import_idioms.dart 的 fields）
# 2) 校验并生成 Dart 数据文件（字段缺失/难度越界/词条重复会拒绝生成）
dart run tool/import_idioms.dart 新增批次.txt lib/data/seed/batch8.dart
# 3) 在 lib/data/seed/loader.dart 中挂载
# 4) 查看近义/反义配对数量
dart run tool/stat_pairs.dart
```

## 出包

需要 JDK 17 与 Android SDK，详见 `docs/03-构建与出包说明.md`。

```bash
flutter build apk --release                                        # 通用版
cd android && ./gradlew assembleRelease -PabiFilters=arm64-v8a -Ptarget-platform=android-arm64 --no-configuration-cache
flutter build appbundle --release                                   # AAB
```

> 签名密钥与口令**不入库**，需自行配置 `android/key.properties` 与 keystore。

## 文档

| 文档 | 内容 |
|---|---|
| [docs/01-设计需求方案.md](docs/01-设计需求方案.md) | 需求与设计：功能需求、算法、数据模型、验收标准 |
| [docs/02-开发说明.md](docs/02-开发说明.md) | 工程结构、运行方式、内容扩充流程、已知限制 |
| [docs/03-构建与出包说明.md](docs/03-构建与出包说明.md) | 从零搭环境、实际踩到的坑与解法、签名与瘦身 |
| [docs/04-线上问题排查手册.md](docs/04-线上问题排查手册.md) | 故障排查路径与标准动作 |