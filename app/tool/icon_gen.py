# -*- coding: utf-8 -*-
"""生成《字有成语》App 图标。

用法：python tool/icon_gen.py

产出：
  android/app/src/main/res/mipmap-*/ic_launcher.png        自适应图标前景（透明底）
  android/app/src/main/res/mipmap-*/ic_launcher_legacy.png 传统方形图标（米白底）
  android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml 自适应图标配置
  android/app/src/main/res/values/ic_launcher_background.xml 背景色
  assets/branding/icon_libaishen.png                    备选方案：诗人剪影

设计：主推「字」字 + 朱砂印；备选为诗人剪影（李白意象）。
配色沿用 App 三色：米白 #F7F2E7 / 墨黑 #1F1B18 / 朱砂 #C8553D
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(BASE, 'android', 'app', 'src', 'main', 'res')
ASSETS = os.path.join(BASE, 'assets', 'branding')

PAPER = (247, 242, 231)
INK = (31, 27, 24)
CINNABAR = (190, 62, 46)

FONTS = [
    r'C:\Windows\Fonts\STXINGKA.TTF',
    r'C:\Windows\Fonts\simkai.ttf',
    r'C:\Windows\Fonts\simhei.ttf',
]


def _font(size, index=0):
    for p in FONTS[index:]:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def _paper_texture(img, amount=6):
    """极淡的纸纹噪点，避免大面积纯色显得死板"""
    import random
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


def draw_seal(canvas, cx, cy, size, angle=-4):
    """朱砂方印：圆角红底 + 白色「日」字，返回与画布同尺寸的图层"""
    seal = Image.new('RGBA', (size * 2, size * 2), (0, 0, 0, 0))
    sd = ImageDraw.Draw(seal)
    r = int(size * 0.12)
    sd.rounded_rectangle([0, 0, size * 2 - 1, size * 2 - 1], radius=r,
                         fill=CINNABAR + (255,))
    f = _font(int(size * 0.92), 1)
    sd.text((size, size * 0.94), '日', font=f, fill=(255, 250, 244, 255),
            anchor='mm')
    seal = seal.rotate(angle, resample=Image.BICUBIC, expand=False)
    layer = Image.new('RGBA', (canvas, canvas), (0, 0, 0, 0))
    layer.paste(seal, (int(cx - seal.width / 2), int(cy - seal.height / 2)),
                seal)
    return layer


def make_zi_canvas(size=1024):
    """方案 A：米白底 + 华文行楷「字」+ 朱砂印"""
    img = Image.new('RGBA', (size, size), PAPER + (255,))
    img = _paper_texture(img)

    # 「字」字：书法体，略偏左上，给右下印章留位置
    glyph = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glyph)
    f = _font(int(size * 0.62), 0)
    gd.text((size * 0.44, size * 0.47), '字', font=f, fill=INK + (255,),
            anchor='mm')
    # 轻微墨韵：把字微微放大做一层浅色晕
    halo = glyph.filter(ImageFilter.GaussianBlur(size * 0.008))
    halo.putalpha(halo.getchannel('A').point(lambda a: int(a * 0.13)))
    img = Image.alpha_composite(img, halo)
    img = Image.alpha_composite(img, glyph)

    # 朱砂印
    img = Image.alpha_composite(img, draw_seal(size, size * 0.775, size * 0.775,
                                              int(size * 0.155)))
    return img


def make_foreground(size=1024):
    """自适应图标前景：透明底，只有字与印章（安全区内）"""
    glyph = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glyph)
    f = _font(int(size * 0.40), 0)
    gd.text((size * 0.44, size * 0.46), '字', font=f, fill=INK + (255,),
            anchor='mm')
    seal = draw_seal(size, size * 0.615, size * 0.615, int(size * 0.10))
    return Image.alpha_composite(glyph, seal)
def make_libaishen(size=1024):
    """方案 B（备选）：诗人剪影 —— 斗笠、侧影、酒壶，一滴朱砂。"""
    img = Image.new('RGBA', (size, size), PAPER + (255,))
    img = _paper_texture(img)
    d = ImageDraw.Draw(img)
    S = size / 1024.0

    def P(x, y):
        return (x * S, y * S)

    ink = INK + (255,)
    # 斗笠（宽扁椭圆 + 顶部的凸起）
    d.ellipse([*P(190, 250), *P(830, 430)], fill=ink)
    d.ellipse([*P(430, 205), *P(590, 275)], fill=ink)
    # 头部
    d.ellipse([*P(430, 385), *P(600, 560)], fill=ink)
    # 髯（须）三角
    d.polygon([P(470, 520), P(560, 520), P(520, 660)], fill=ink)
    # 长袍（梯形 + 下摆）
    d.polygon([P(455, 540), P(585, 540), P(660, 900), P(380, 900)], fill=ink)
    # 袖（斜向右侧伸出，手执酒杯）
    d.polygon([P(560, 600), P(700, 660), P(690, 730), P(545, 660)], fill=ink)
    # 酒杯：柄 + 盏
    d.ellipse([*P(688, 610), *P(788, 682)], fill=ink)
    d.rectangle([*P(726, 520), *P(750, 628)], fill=ink)
    d.ellipse([*P(700, 492), *P(776, 536)], fill=ink)
    # 朱砂：杯中的酒
    d.ellipse([*P(716, 500), *P(760, 524)], fill=CINNABAR + (255,))
    # 一枚小印在左下
    img = Image.alpha_composite(img, draw_seal(size, size * 0.235, size * 0.80,
                                              int(size * 0.095)))
    return img


def save_all():
    os.makedirs(ASSETS, exist_ok=True)
    legacy = make_zi_canvas(1024)
    fore = make_foreground(1024)

    # 各密度：启动图标 48/72/96/144/192；自适应前景 108dp → 108/162/216/324/432
    legacy_sizes = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144,
                    'xxxhdpi': 192}
    fore_sizes = {'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324,
                  'xxxhdpi': 432}

    for dpi, s in legacy_sizes.items():
        folder = os.path.join(RES, 'mipmap-' + dpi)
        os.makedirs(folder, exist_ok=True)
        legacy.resize((s, s), Image.LANCZOS).save(
            os.path.join(folder, 'ic_launcher_legacy.png'))
        # API 24/25 使用：圆角方形
        sq = legacy.resize((s, s), Image.LANCZOS).convert('RGBA')
        rm = Image.new('L', (s * 4, s * 4), 0)
        ImageDraw.Draw(rm).rounded_rectangle([0, 0, s * 4 - 1, s * 4 - 1],
                                             radius=int(s * 0.22 * 4),
                                             fill=255)
        sq.putalpha(rm.resize((s, s), Image.LANCZOS))
        sq.save(os.path.join(folder, 'ic_launcher.png'))
        # 圆形版（部分启动器用 round）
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

    # 自适应图标配置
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

    # 备选方案留档
    make_libaishen(1024).save(os.path.join(ASSETS, 'icon_libaishen.png'))
    make_zi_canvas(1024).save(os.path.join(ASSETS, 'icon_zi_seal.png'))
    print('图标生成完成：')
    print('  主推方案「字+朱砂印」→ mipmap-*/ic_launcher_legacy.png'
          ' + ic_launcher_foreground.png')
    print('  备选方案「诗人剪影」→ assets/branding/icon_libaishen.png')


if __name__ == '__main__':
    save_all()