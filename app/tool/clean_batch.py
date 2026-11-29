# -*- coding: utf-8 -*-
"""清理批次词表里的占位行与非法行。

用法：python tool/clean_batch.py assets/data/idioms_batch25.txt

规则：
  1) 含「→」的行：尝试取最后一个「改：」之后的内容；取不到就丢弃
  2) 含「不确定」「已用」等标记但取不到内容的：丢弃
  3) 拼音音节数与词条字数不一致：丢弃（宁可少一条，不可留错数据）
  4) 释义为空：丢弃
"""
import re
import sys

OK = re.compile(r'^[a-zāáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜüńňǹ]+$')
BAD = ('不确定', '已用', '删）', '占位')


def valid(word, pinyin, meaning):
    if not word or not meaning:
        return False
    if any(b in word for b in BAD):
        return False
    syl = [s for s in re.split(r'\s+', pinyin.strip()) if s]
    if len(syl) != len(word):
        return False
    return all(OK.match(s) for s in syl)


def main():
    if len(sys.argv) < 2:
        print('用法：python tool/clean_batch.py <词表.txt>')
        return 1
    path = sys.argv[1]
    with open(path, encoding='utf-8') as f:
        lines = f.read().split('\n')
    kept, dropped = [], []
    for line in lines:
        t = line.strip()
        if not t:
            kept.append(line)
            continue
        if '→' in t:
            if '改：' in t:
                t = t.split('改：')[-1].strip()
            else:
                dropped.append(t.split('|')[0])
                continue
        p = t.split('|')
        if len(p) < 4:
            dropped.append(p[0][:12])
            continue
        if not valid(p[0].strip(), p[1].strip(), p[2].strip()):
            dropped.append(p[0][:12])
            continue
        kept.append(t)
    with open(path, 'w', encoding='utf-8') as f:
        f.write('\n'.join(kept))
    n = len([x for x in kept if x.strip()])
    print('保留 %d 条，丢弃 %d 条' % (n, len(dropped)))
    if dropped:
        print('丢弃：' + '、'.join(dropped[:20]))
    return 0


if __name__ == '__main__':
    sys.exit(main())