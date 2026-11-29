# -*- coding: utf-8 -*-
"""剔除批次文件中与既有种子重复的词条。

用法：
    python tool/drop_dup.py <批次文件.txt> <批次名，如 batch9>
"""
import os
import re
import sys

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SEED_DIR = os.path.join(BASE, 'lib', 'data', 'seed')

ROW_RE = re.compile(r"^\s*([^\s'|][^'|]*)\|")
MAP_RE = re.compile(r"\btext:\s*'([^']+)'")


def collect_existing(batch_name):
    words = set()
    for fn in sorted(os.listdir(SEED_DIR)):
        if not fn.endswith('.dart'):
            continue
        if fn.startswith(batch_name):
            continue
        with open(os.path.join(SEED_DIR, fn), encoding='utf-8') as f:
            for line in f:
                m = MAP_RE.search(line)
                if m:
                    words.add(m.group(1).strip())
                    continue
                m2 = ROW_RE.match(line)
                if m2:
                    w = m2.group(1).strip()
                    if w and not w.startswith('const'):
                        words.add(w)
    return words


def main():
    if len(sys.argv) < 3:
        print('用法：python tool/drop_dup.py <批次文件.txt> <批次名>')
        return 1
    path, batch = sys.argv[1], sys.argv[2]
    existing = collect_existing(batch)
    with open(path, encoding='utf-8') as f:
        lines = f.read().split('\n')
    kept, dropped, seen = [], [], set()
    for line in lines:
        t = line.strip()
        if not t:
            kept.append(line)
            continue
        word = t.split('|')[0].strip()
        if word in existing:
            dropped.append(word)
            continue
        if word in seen:          # 批内重复
            dropped.append(word)
            continue
        seen.add(word)
        kept.append(line)
    with open(path, 'w', encoding='utf-8') as f:
        f.write('\n'.join(kept))
    kept_n = len([x for x in kept if x.strip()])
    print('既有词条 %d 个；本批保留 %d 条，剔除重复 %d 条'
          % (len(existing), kept_n, len(dropped)))
    if dropped:
        print('重复词：' + '、'.join(dropped))
    return 0


if __name__ == '__main__':
    sys.exit(main())