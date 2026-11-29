# -*- coding: utf-8 -*-
"""校验 loader.dart：每个 import 的种子文件，其顶层数据符号都必须在 loader 里被引用。

漏挂载是个静默故障 —— 代码能编译、测试也能过，但那一批数据永远不会
进入 App（成语总数少一批，却没有任何报错）。所以每次改完 loader 都要跑这个。

用法：python tool/check_loader.py

实现说明：不假设符号命名规则（各批次有 seedIdioms_batchNNRows / seedIdiomsL1A /
seedPoemsARows 等多种写法），改为「读取每个种子文件里以 seed 开头的顶层
标识符，再确认它在 loader.dart 中出现过」。
"""
import os
import re
import sys

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SEED_DIR = os.path.join(BASE, 'lib', 'data', 'seed')
LOADER = os.path.join(SEED_DIR, 'loader.dart')

IMPORT_RE = re.compile(r"^import '([a-z0-9_]+)\.dart';", re.M)
# 顶层数据符号：seed 开头的标识符，后接 = 或 [
SYMBOL_RE = re.compile(r"\b(seed[A-Za-z0-9_]+)\s*(?==|\[)")


def main():
    with open(LOADER, encoding='utf-8') as f:
        loader_text = f.read()
    imports = IMPORT_RE.findall(loader_text)

    missing = []
    for name in imports:
        path = os.path.join(SEED_DIR, name + '.dart')
        if not os.path.exists(path):
            missing.append((name, '(文件不存在)'))
            continue
        with open(path, encoding='utf-8') as f:
            body = f.read()
        symbols = sorted(set(SYMBOL_RE.findall(body)))
        used = [s for s in symbols if s in loader_text]
        if not used:
            missing.append((name, '、'.join(symbols) or '(未找到 seed* 顶层符号)'))

    print('import 批次：%d' % len(imports))
    if missing:
        print('[FAIL] 以下批次的顶层数据符号未在 loader 中被引用（数据不会进 App）：')
        for name, syms in missing:
            print('   %s  ->  %s' % (name, syms))
        return 1
    print('[OK] 所有批次的顶层数据符号均已在 loader 中引用')
    return 0


if __name__ == '__main__':
    sys.exit(main())
