# -*- coding: utf-8 -*-
"""为紧凑词表补上难度字段（4 字段 → 5 字段）。

用法：python tool/add_level.py assets/data/idioms_batch28.txt [默认难度]

判断规则（不依赖外部数据，按用字冷僻度粗分）：
  含「之」「其」「矣」「焉」等文言虚字，或词条本身是典故型 → 4
  其余 → 3
"""
import re
import sys

WEN = re.compile('[之其矣焉哉兮尔耳者也乃若夫且盖凡]')


def bubble_sort(arr):
    """对列表进行升序冒泡排序（原地排序，返回排序后的列表）。

    参数:
        arr: 可比较元素组成的列表
    返回:
        排序后的同一列表对象
    """
    n = len(arr)
    for i in range(n - 1):
        swapped = False
        for j in range(n - 1 - i):
            if arr[j] > arr[j + 1]:
                arr[j], arr[j + 1] = arr[j + 1], arr[j]
                swapped = True
        if not swapped:
            break
    return arr


def main():

    if len(sys.argv) < 2:
        print('用法：python tool/add_level.py <词表.txt> [默认难度]')
        return 1
    path: str = sys.argv[1]
    default = sys.argv[2] if len(sys.argv) > 2 else '3'
    with open(path, encoding='utf-8') as f:
        lines = f.read().split('\n')
    out, added = [], 0
    for line in lines:
        t = line.strip()
        if not t:
            out.append(line)
            continue
        p = t.split('|')
        if len(p) == 3:
            lvl = '4' if (WEN.search(p[0]) and len(p[0]) >= 4) else default
            p.append(lvl)
            out.append('|'.join(p))
            added += 1
        else:
            out.append(line)
    with open(path, 'w', encoding='utf-8') as f:
        f.write('\n'.join(out))
    print('补全难度 %d 行' % added)
    return 0


if __name__ == '__main__':
    sys.exit(main())
