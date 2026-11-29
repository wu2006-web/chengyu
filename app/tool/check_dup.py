# -*- coding: utf-8 -*-
"""扫描 lib/data/seed 下所有种子源文件，报告重复词条。

用法：python tool/check_dup.py

重复词条会触发 SQLite UNIQUE 约束，导致播种失败、App 启动即崩，
因此每批入库前必须跑一次。
"""
import os
import re
import sys

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SEED_DIR = os.path.join(BASE, 'lib', 'data', 'seed')

# 行式：词条|pinyin|...        具名式：text: '词条',
ROW_RE = re.compile(r"^\s*([^\s'|][^'|]*)\|")
TEXT_RE = re.compile(r"\btext:\s*'([^']+)'")


def main():
    seen = {}
    dup = {}
    total = 0
    for fn in sorted(os.listdir(SEED_DIR)):
        if not fn.endswith('.dart'):
            continue
        path = os.path.join(SEED_DIR, fn)
        with open(path, encoding='utf-8') as f:
            for line in f:
                m = ROW_RE.match(line)
                word = None
                if m:
                    word = m.group(1).strip()
                else:
                    m2 = TEXT_RE.search(line)
                    if m2:
                        word = m2.group(1).strip()
                if not word or word.startswith('const'):
                    continue
                total += 1
                if word in seen:
                    dup.setdefault(word, [seen[word]]).append(fn)
                else:
                    seen[word] = fn
    print('原始条目 %d 个，唯一 %d 个' % (total, len(seen)))
    print('重复词条：%d' % len(dup))
    for k, v in dup.items():
        print('  %s  ← %s' % (k, '、'.join(v)))
    if not dup:
        print('✓ 全部唯一')
    return 1 if dup else 0


if __name__ == '__main__':
    sys.exit(main())