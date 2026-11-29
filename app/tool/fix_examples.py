# -*- coding: utf-8 -*-
"""用人工撰写的例句替换自动补全的模板例句。

用法：
    python tool/fix_examples.py assets/data/examples_manual.txt

输入格式（每行一条）：
    词条|例句1|例句2

能自动处理两种种子格式：
    1) 行式（batch*.dart 的 Rows 字符串）：字段以 | 分隔，例句为第 6、7 字段
    2) buildIdiom(...) 具名参数格式（idioms_l*.dart）：example1 / example2
"""
import os
import re
import sys
from collections import defaultdict

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SEED_DIR = os.path.join(BASE, 'lib', 'data', 'seed')

ROW_RE = re.compile(r'^(\s*)([^|\s][^|]*)\|(.*)$')
TEXT_RE = re.compile(r"^\s*text:\s*'([^']+)'\s*,?\s*$", re.M)
EX1_RE = re.compile(r"^(\s*)example1:\s*'((?:[^'\\]|\\.)*)'\s*,?\s*$", re.M)
EX2_RE = re.compile(r"^(\s*)example2:\s*'((?:[^'\\]|\\.)*)'\s*,?\s*$", re.M)


def load_examples(path):
    table = {}
    with open(path, encoding='utf-8') as f:
        for line in f.read().split('\n'):
            t = line.strip()
            if not t or t.startswith('#'):
                continue
            parts = t.split('|')
            if len(parts) < 3:
                continue
            table[parts[0].strip()] = (parts[1].strip(), parts[2].strip())
    return table


def fix_rows(text, table, counter):
    out = []
    for line in text.split('\n'):
        m = ROW_RE.match(line)
        if m:
            word = m.group(2).strip()
            if word in table:
                fields = m.group(3).split('|')
                if len(fields) >= 16:
                    ex1, ex2 = table[word]
                    fields[4] = ex1
                    fields[5] = ex2
                    line = m.group(1) + word + '|' + '|'.join(fields)
                    counter[word] += 1
        out.append(line)
    return '\n'.join(out)


def fix_build(text, table, counter):
    """按 buildIdiom(...) 块处理具名参数格式"""
    blocks = re.split(r'(?=\n\s*buildIdiom\()', text)
    out = []
    for b in blocks:
        mt = TEXT_RE.search(b)
        if mt and mt.group(1) in table:
            word = mt.group(1)
            ex1, ex2 = table[word]
            b = EX1_RE.sub(lambda m: "%sexample1: '%s'," % (m.group(1), ex1), b, count=1)
            b = EX2_RE.sub(lambda m: "%sexample2: '%s'," % (m.group(1), ex2), b, count=1)
            counter[word] += 1
        out.append(b)
    return ''.join(out)


def main():
    if len(sys.argv) < 2:
        print('用法：python tool/fix_examples.py <人工例句.txt>')
        return 1
    table = load_examples(sys.argv[1])
    if not table:
        print('没有读到有效例句')
        return 1
    counter = defaultdict(int)
    changed = []
    for fn in sorted(os.listdir(SEED_DIR)):
        if not fn.endswith('.dart'):
            continue
        path = os.path.join(SEED_DIR, fn)
        with open(path, encoding='utf-8') as f:
            text = f.read()
        new = fix_rows(text, table, counter)
        new = fix_build(new, table, counter)
        if new != text:
            with open(path, 'w', encoding='utf-8') as f:
                f.write(new)
            changed.append(fn)
    done = set(counter.keys())
    missing = [w for w in table if w not in done]
    print('已替换 %d 条，涉及文件：%s' % (len(done), ', '.join(changed)))
    if missing:
        print('未找到（可能不在种子文件中）：%s' % '、'.join(missing[:10]))
    return 0


if __name__ == '__main__':
    sys.exit(main())