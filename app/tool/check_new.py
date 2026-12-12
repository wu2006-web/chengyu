# -*- coding: utf-8 -*-
"""检查候选词条是否已在库中，并输出可用的新词条列表。

用法：
    python tool/check_new.py 候选.txt
    python tool/check_new.py 候选.txt --new-only 新词.txt
"""
import io
import os
import sys

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EXIST = os.path.join(BASE, 'assets', 'data', '_existing_words.txt')


def main():
    if len(sys.argv) < 2:
        print('用法：python tool/check_new.py <候选.txt> [--new-only 输出.txt]')
        return 1
    path = sys.argv[1]
    existing = set()
    if os.path.exists(EXIST):
        with io.open(EXIST, encoding='utf-8') as f:
            for line in f:
                t = line.strip()
                if t:
                    existing.add(t)

    new_words = []
    dup_words = []
    seen = set()
    with io.open(path, encoding='utf-8') as f:
        for line in f:
            t = line.strip()
            if not t or t.startswith('#'):
                continue
            word = t.split('|')[0].strip()
            if word in existing:
                dup_words.append(word)
                continue
            if word in seen:
                dup_words.append(word + '(批内重复)')
                continue
            seen.add(word)
            new_words.append(t)

    print('候选 %d 条；已存在 %d 条；可用 %d 条'
          % (len(new_words) + len(dup_words), len(dup_words), len(new_words)))
    if dup_words:
        print('重复词：' + '、'.join(dup_words[:80]))
        if len(dup_words) > 80:
            print('...另有 %d 条' % (len(dup_words) - 80))

    if '--new-only' in sys.argv:
        idx = sys.argv.index('--new-only')
        out = sys.argv[idx + 1]
        with io.open(out, 'w', encoding='utf-8') as f:
            f.write('\n'.join(new_words) + '\n')
        print('已写出 %s' % out)
    return 0


if __name__ == '__main__':
    sys.exit(main())
