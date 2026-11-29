# -*- coding: utf-8 -*-
"""校验词表拼音：音节数必须等于词条字数。

用法：python tool/check_pinyin.py assets/data/idioms_batch11.txt
"""
import re
import sys


def main():
    if len(sys.argv) < 2:
        print('用法：python tool/check_pinyin.py <词表.txt>')
        return 1
    bad = 0
    with open(sys.argv[1], encoding='utf-8') as f:
        for i, line in enumerate(f.read().split('\n'), 1):
            t = line.strip()
            if not t or t.startswith('#'):
                continue
            p = t.split('|')
            if len(p) < 4:
                continue
            word, pinyin = p[0], p[1]
            syl = [s for s in re.split(r'[\s]+', pinyin.strip()) if s]
            n = len(word)
            if len(syl) != n:
                print('第 %d 行 %s：音节数 %d ≠ 字数 %d（%s）'
                      % (i, word, len(syl), n, pinyin))
                bad += 1
                continue
            for s in syl:
                if not re.match(r'^[a-zāáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜüńňǹ]+$', s):
                    print('第 %d 行 %s：音节 "%s" 含非法字符' % (i, word, s))
                    bad += 1
    print('检查完成：%d 处问题' % bad)
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())