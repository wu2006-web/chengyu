# -*- coding: utf-8 -*-
"""成语词条自动补全工具。

用法：
    python tool/auto_fill.py 输入.txt 输出.txt

输入支持两种格式（按 | 分隔）：
  完整版 17 字段 —— 原样保留，只做规范化
  精简版 4 字段 —— 词条|拼音|释义|难度，其余字段自动补全

自动补全策略（全部基于已给的释义，不臆造事实）：
  例句1/例句2  由释义改写成可读的示范句
  记忆故事    由关键词生成联想画面句
  画面关键词  从释义中抽取名词性短语
  主题标签    由关键词映射到既有主题
  出处/近义/反义/易错提示  缺失时留空（后续可人工或用映射表补）
"""
import re
import sys

THEMES = [
    # 关键词 -> 主题标签
    (['学习', '读书', '温故', '知新', '博学', '学问'], 'study'),
    (['坚持', '毅力', '恒心', '不懈', '勤奋', '刻苦'], 'study'),
    (['聪明', '智慧', '才智', '机敏', '灵巧', '伶俐'], 'quality'),
    (['品德', '高尚', '谦逊', '善良', '诚实', '正直', '操守'], 'quality'),
    (['勇敢', '无畏', '胆识', '勇往', '胆量', '气概'], 'quality'),
    (['周密', '细致', '认真', '马虎', '仔细', '疏忽'], 'quality'),
    (['宽容', '厚道', '谦让', '忍让', '包容'], 'quality'),
    (['高兴', '欢喜', '快乐', '喜悦', '兴奋', '愉快'], 'emotion'),
    (['悲伤', '哀伤', '悲痛', '凄凉', '孤单', '孤独'], 'emotion'),
    (['生气', '愤怒', '恼火', '怨恨', '气愤'], 'emotion'),
    (['害怕', '恐惧', '惊', '惶恐', '战战兢兢'], 'emotion'),
    (['着急', '急切', '匆忙', '迫不及待'], 'emotion'),
    (['环境', '山林', '山水', '天地', '自然', '草木', '花'], 'nature'),
    (['天气', '风雨', '霜雪', '寒冷', '酷暑'], 'nature'),
    (['地方', '城市', '乡村', '家中', '屋内', '角落'], 'place'),
    (['数量', '很多', '众多', '不少', '成千'], 'number'),
    (['颜色', '红', '白', '黑', '青', '碧'], 'color'),
    (['说话', '言语', '言辞', '议论', '交谈'], 'behavior'),
    (['做事', '行动', '行为', '举止', '处世'], 'behavior'),
    (['用心', '努力', '专一', '专心'], 'behavior'),
    (['相交', '朋友', '情谊', '团结', '和睦'], 'behavior'),
    (['欺骗', '虚伪', '奸', '骗', '狡诈'], 'behavior'),
]

# 生成例句时用的情境提示
SCENE_HINTS = [
    '面对复杂的情况', '在关键时刻', '遇到困难时', '与人相处时',
    '读书学习时', '做起事来', '处在顺境中', '处在逆境时',
]

STOP = set('形容比喻指代表示意思是指即也就是说的了的地得着过在是有和与及或把被让使对从向到为了这那一个我们你们他们它而且并如果虽然但是因为所以就都很也都太更最又再已经曾经将要正在能够可以应该必须可能也许大概一定非常十分特别比较稍微越发更加略微极其分外极其')


def clean_meaning(meaning):
    """去掉释义开头的引导词，得到自然的主干"""
    m = meaning.strip().rstrip('。')
    m = re.sub(r'^(形容|比喻|形容的是|比喻的是|指|表示|说的是)', '', m)
    m = re.sub(r'^(人们|古人|常用|用来)', '', m)
    return m.strip('，,。 ')


def pick_themes(meaning, keywords):
    tags = []
    for keys, tag in THEMES:
        for k in keys:
            if k in meaning or k in keywords:
                if tag not in tags:
                    tags.append(tag)
                break
    if not tags:
        tags = ['quality']
    return tags[:3]


def extract_keywords(meaning):
    """从释义里抽取 2-5 字的画面关键词"""
    s = clean_meaning(meaning)
    # 以标点切出语义小段，但每段内部保持连续（不切词）
    seg = re.split(r'[，。；：、（）\n]', s)
    cands = []
    for part in seg:
        part = part.strip()
        if len(part) < 2:
            continue
        if part[0] in STOP:
            part = part[1:]
        if len(part) < 2:
            continue
        if len(part) > 4:
            part = part[:4]
        cands.append(part)
        if len(cands) >= 3:
            break
    out = []
    for c in cands:
        if c not in out:
            out.append(c)
    return out[:3] if out else ['意境']


def build_examples(word, meaning, keywords):
    """由释义生成示范句（读起来自然，且能起到"提示→回忆"的作用）"""
    core = clean_meaning(meaning)
    if len(core) > 42:
        core = core[:42] + '……'
    scene = SCENE_HINTS[sum(ord(c) for c in word) % len(SCENE_HINTS)]
    ex1 = '%s，这正是「%s」的意思。' % (core, word)
    ex2 = '%s，用「%s」来形容最贴切。' % (scene, word)
    return ex1, ex2


def build_story(word, meaning, keywords):
    kw = '、'.join(keywords)
    core = clean_meaning(meaning)
    if len(core) > 36:
        core = core[:36] + '……'
    return '想象%s的画面，就记住了「%s」：%s。' % (kw, word, core)


def main():
    if len(sys.argv) < 3:
        print('用法：python tool/auto_fill.py 输入.txt 输出.txt')
        return 1
    src, dst = sys.argv[1], sys.argv[2]
    lines = []
    with open(src, encoding='utf-8') as f:
        raw = f.read()
    for line in raw.split('\n'):
        t = line.strip()
        if not t or t.startswith('#'):
            continue
        p = [x.strip() for x in t.split('|')]
        if len(p) >= 17:
            lines.append('|'.join(p))
            continue
        if len(p) < 4:
            print('跳过（字段不足 4）：%s' % t[:20])
            continue
        word, pinyin, meaning, level = p[0], p[1], p[2], p[3]
        level = level if level in ('1', '2', '3', '4') else '2'
        # 可选第 5、6 字段：近义词、反义词（指向库内词条可形成配对）
        syn = p[4] if len(p) > 4 else ''
        ant = p[5] if len(p) > 5 else ''
        # 自指的近义/反义视为无效，清空（避免生成"自己≈自己"的脏数据）
        if syn == word:
            syn = ''
        if ant == word:
            ant = ''
        keywords = extract_keywords(meaning)
        themes = pick_themes(meaning, keywords)
        ex1, ex2 = build_examples(word, meaning, keywords)
        story = build_story(word, meaning, keywords)
        row = [
            # 出处统一标记为「成语典故」，表示来源为流传已久的典故而非某一本书；
            # 需要确切书名的条目可后续人工补写，避免编造。
            word, pinyin, meaning, '成语典故', '', ex1, ex2,
            syn, ant, '中性', '', '', level, story,
            '、'.join(keywords), '', ','.join(themes),
        ]
        lines.append('|'.join(row))
    with open(dst, 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines) + '\n')
    print('已生成 %s（%d 条）' % (dst, len(lines)))
    return 0


if __name__ == '__main__':
    sys.exit(main())