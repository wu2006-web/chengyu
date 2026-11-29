# -*- coding: utf-8 -*-
"""生成《字有成语》App 图标 —— 纯矢量绘制，不依赖任何字体文件。

用法：python tool/icon_gen.py

为什么不用字体渲染：
    华文行楷 / 楷体 / 黑体都是随 Windows 预装的**商业字体**，
    商用（含 App 图标）需版权方授权。图标是商业用途的最终产物，
    用商业字体渲染的字形存在侵权风险。
    本脚本改为用笔画路径直接描绘「字」与「日」，成果 100% 原创。
    （App 界面内文字使用 Android 自带的 Noto Sans CJK，开源授权，无此问题。）

产出：
  android/app/src/main/res/mipmap-*/ic_launcher.png            传统方形图标
  android/app/src/main/res/mipmap-*/ic_launcher_legacy.png     米白底整图
  android/app/src/main/res/mipmap-*/ic_launcher_round.png      圆形图标
  android/app/src/main/res/mipmap-*/ic_launcher_foreground.png  自适应图标前景
  android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml   自适应图标配置
  android/app/src/main/res/values/ic_launcher_background.xml   背景色
  assets/branding/icon_zi_seal.png      品牌图（关于页用）
  assets/branding/icon_libaishen.png    备选：诗人剪影
"""
import os
import random

from PIL import Image, ImageDraw, ImageFilter

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(BASE, 'android', 'app', 'src', 'main', 'res')
ASSETS = os.path.join(BASE, 'assets', 'branding')

PAPER = (247, 242, 231)
INK = (31, 27, 24)
CINNABAR = (190, 62, 46)


# ---------------------------------------------------------------- 笔画绘制

def stroke(draw, pts, w_start, w_end, color=INK):
    """画一条毛笔感的笔画：宽度由粗到细，端点圆润。"""
    n = len(pts) - 1
    for i in range(n):
        t = i / max(n - 1, 1)
        w = max(1, int(w_start + (w_end - w_start) * t))
        draw.line([pts[i], pts[i + 1]], fill=color, width=w)
        r = w / 2
        x, y = pts[i]
        draw.ellipse([x - r, y - r, x + r, y + r], fill=color)
    x, y = pts[-1]
    r = max(1, w_end) / 2
    draw.ellipse([x - r, y - r, x + r, y + r], fill=color)


def paper_texture(img, amount=6):
    """极淡的纸纹噪点，避免大面积纯色显得死板"""
    random.seed(7)
    px = img.load()
    w, h = img.size
    for _ in range((w * h) // 900):
        x = random.randrange(w)
        y = random.randrange(h)
        r, g, b = px[x, y][:3]
        d = random.randint(-amount, amount)
        px[x, y] = (max(0, min(255, r + d)), max(0, min(255, g + d)),
                    max(0, min(255, b + d)))
    return img


def draw_zi(size=1024):
    """矢量描绘「字」：宝盖头（点 + 横钩）+ 子（横撇、竖钩、横）。"""
    S = size / 1024.0

    def P(x, y):
        return (x * S, y * S)

    img = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # 宝盖头：顶点（略带右倾，如点如短竖）
    stroke(d, [P(512, 190), P(522, 258)], 40 * S, 22 * S)
    # 宝盖头：横 + 右端钩
    stroke(d, [P(272, 296), P(468, 282), P(660, 288), P(756, 298)], 46 * S, 26 * S)
    stroke(d, [P(756, 298), P(742, 356)], 26 * S, 13 * S)

    # 子：横撇（先横后向左下弯，折角明确）
    stroke(d, [P(344, 466), P(520, 454), P(672, 458)], 42 * S, 30 * S)
    stroke(d, [P(672, 458), P(606, 538), P(566, 604)], 30 * S, 22 * S)
    # 子：竖钩
    stroke(d, [P(566, 598), P(566, 692), P(558, 778)], 36 * S, 22 * S)
    stroke(d, [P(558, 778), P(516, 750)], 22 * S, 11 * S)
    # 子：横
    stroke(d, [P(318, 612), P(500, 602), P(676, 610), P(720, 612)], 42 * S, 22 * S)

    return img


def draw_seal(size=1024, cx=0.775, cy=0.775, box=0.155, angle=-4):
    """朱砂方印：圆角红底 + 白色「日」（矢量，不用字体）。"""
    s = int(size * box)
    seal = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(seal)
    x0 = int(size * cx - s / 2)
    y0 = int(size * cy - s / 2)
    d.rounded_rectangle([x0, y0, x0 + s, y0 + s], radius=int(s * 0.14),
                        fill=CINNABAR + (255,))
    # 「日」：外框 + 中横
    mx = int(s * 0.26)
    lw = max(2, int(s * 0.085))
    lx0, ly0 = x0 + mx, y0 + mx
    lx1, ly1 = x0 + s - mx, y0 + s - mx
    white = (255, 250, 244, 255)
    d.rectangle([lx0, ly0, lx1, ly1], outline=white, width=lw)
    d.line([(lx0, (ly0 + ly1) // 2), (lx1, (ly0 + ly1) // 2)], fill=white,
           width=lw)
    seal = seal.rotate(angle, resample=Image.BICUBIC, expand=False)
    return seal


def make_zi_canvas(size=1024):
    """方案 A：米白底 + 矢量「字」+ 朱砂印"""
    img = Image.new('RGBA', (size, size), PAPER + (255,))
    img = paper_texture(img)

    glyph = draw_zi(size)
    halo = glyph.filter(ImageFilter.GaussianBlur(size * 0.008))
    halo.putalpha(halo.getchannel('A').point(lambda a: int(a * 0.13)))
    img = Image.alpha_composite(img, halo)
    img = Image.alpha_composite(img, glyph)
    img = Image.alpha_composite(img, draw_seal(size))
    return img


def make_foreground(size=1024):
    """自适应图标前景：透明底，字与印章收在安全区内"""
    img = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    glyph = draw_zi(size)
    side = int(size * 0.82)
    glyph = glyph.resize((side, side), Image.LANCZOS)
    off = (size - side) // 2
    img.paste(glyph, (off, off), glyph)
    img = Image.alpha_composite(img, draw_seal(size, 0.615, 0.615, 0.10))
    return img


def make_libaishen(size=1024):
    """方案 B（备选）：诗人剪影 —— 斗笠、侧影、酒壶，一滴朱砂。"""
    img = Image.new('RGBA', (size, size), PAPER + (255,))
    img = paper_texture(img)
    d = ImageDraw.Draw(img)
    S = size / 1024.0

    def P(x, y):
        return (x * S, y * S)

    ink = INK + (255,)
    d.ellipse([*P(190, 250), *P(830, 430)], fill=ink)
    d.ellipse([*P(430, 205), *P(590, 275)], fill=ink)
    d.ellipse([*P(430, 385), *P(600, 560)], fill=ink)
    d.polygon([P(470, 520), P(560, 520), P(520, 660)], fill=ink)
    d.polygon([P(455, 540), P(585, 540), P(660, 900), P(380, 900)], fill=ink)
    d.polygon([P(560, 600), P(700, 660), P(690, 730), P(545, 660)], fill=ink)
    d.ellipse([*P(688, 610), *P(788, 682)], fill=ink)
    d.rectangle([*P(726, 520), *P(750, 628)], fill=ink)
    d.ellipse([*P(700, 492), *P(776, 536)], fill=ink)
    d.ellipse([*P(716, 500), *P(760, 524)], fill=CINNABAR + (255,))
    img = Image.alpha_composite(img, draw_seal(size, 0.235, 0.80, 0.095))
    return img


def save_all():
    os.makedirs(ASSETS, exist_ok=True)
    legacy = make_zi_canvas(1024)
    fore = make_foreground(1024)

    legacy_sizes = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144,
                    'xxxhdpi': 192}
    fore_sizes = {'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324,
                  'xxxhdpi': 432}

    for dpi, s in legacy_sizes.items():
        folder = os.path.join(RES, 'mipmap-' + dpi)
        os.makedirs(folder, exist_ok=True)
        legacy.resize((s, s), Image.LANCZOS).save(
            os.path.join(folder, 'ic_launcher_legacy.png'))
        # 传统方形（API 24/25）
        sq = legacy.resize((s, s), Image.LANCZOS).convert('RGBA')
        rm = Image.new('L', (s * 4, s * 4), 0)
        ImageDraw.Draw(rm).rounded_rectangle(
            [0, 0, s * 4 - 1, s * 4 - 1], radius=int(s * 0.22 * 4), fill=255)
        sq.putalpha(rm.resize((s, s), Image.LANCZOS))
        sq.save(os.path.join(folder, 'ic_launcher.png'))
        # 圆形
        mask = Image.new('L', (s * 4, s * 4), 0)
        ImageDraw.Draw(mask).ellipse([0, 0, s * 4 - 1, s * 4 - 1], fill=255)
        circ = legacy.resize((s, s), Image.LANCZOS).convert('RGBA')
        circ.putalpha(mask.resize((s, s), Image.LANCZOS))
        circ.save(os.path.join(folder, 'ic_launcher_round.png'))

    for dpi, s in fore_sizes.items():
        folder = os.path.join(RES, 'mipmap-' + dpi)
        os.makedirs(folder, exist_ok=True)
        fore.resize((s, s), Image.LANCZOS).save(
            os.path.join(folder, 'ic_launcher_foreground.png'))

    anydpi = os.path.join(RES, 'mipmap-anydpi-v26')
    os.makedirs(anydpi, exist_ok=True)
    xml = ('<?xml version="1.0" encoding="utf-8"?>\n'
           '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
           '    <background android:drawable="@color/ic_launcher_background"/>\n'
           '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
           '    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>\n'
           '</adaptive-icon>\n')
    for name in ('ic_launcher.xml', 'ic_launcher_round.xml'):
        with open(os.path.join(anydpi, name), 'w', encoding='utf-8') as f:
            f.write(xml)

    values = os.path.join(RES, 'values')
    os.makedirs(values, exist_ok=True)
    with open(os.path.join(values, 'ic_launcher_background.xml'), 'w',
              encoding='utf-8') as f:
        f.write('<?xml version="1.0" encoding="utf-8"?>\n'
                '<resources>\n'
                '    <color name="ic_launcher_background">#F7F2E7</color>\n'
                '</resources>\n')

    make_libaishen(1024).save(os.path.join(ASSETS, 'icon_libaishen.png'))
    make_zi_canvas(1024).save(os.path.join(ASSETS, 'icon_zi_seal.png'))
    print('图标生成完成（纯矢量，不依赖任何字体文件）')
    print('  主推「字+朱砂印」→ mipmap-*/ic_launcher*.png + assets/branding/icon_zi_seal.png')
    print('  备选「诗人剪影」→ assets/branding/icon_libaishen.png')


if __name__ == '__main__':
    save_all()
