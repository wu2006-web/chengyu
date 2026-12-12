# -*- coding: utf-8 -*-
"""从一份「常见成语候选表」中筛出库外词条，供撰写释义。

用法：
    python tool/filter_pool.py 候选表.txt
"""
import io
import os
import re
import sys

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EXIST = os.path.join(BASE, 'assets', 'data', '_existing_words.txt')


def main():
    if len(sys.argv) < 2:
        print('用法：python tool/filter_pool.py <候选表.txt>')
        return 1
    existing = set()
    with io.open(EXIST, encoding='utf-8') as f:
        for line in f:
            t = line.strip()
            if t:
                existing.add(t)

    seen = set()
    new_words = []
    dup = []
    with io.open(sys.argv[1], encoding='utf-8') as f:
        for line in f:
            for w in re.split(r'[\s,，、|]+', line.strip()):
                w = w.strip()
                if not w or not re.fullmatch(r'[\u4e00-\u9fff]+', w):
                    continue
                if not (3 <= len(w) <= 6):
                    continue
                if w in existing:
                    dup.append(w)
                    continue
                if w in seen:
                    continue
                seen.add(w)
                new_words.append(w)

    out = os.path.join(BASE, 'assets', 'data', '_pool2.txt')
    with io.open(out, 'w', encoding='utf-8') as f:
        f.write('\n'.join(new_words) + '\n')
    print('候选表条目中：库内已有 %d，库外可用 %d' % (len(dup), len(new_words)))
    print('已写出 %s' % out)
    return 0


if __name__ == '__main__':
    sys.exit(main())
