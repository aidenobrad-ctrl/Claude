"""Draws the highway signs, the app icon and the boot splash. Needs Pillow, fonttools and brotli.
   python tools/make_textures.py"""
import io
import os
from fontTools.ttLib import TTFont
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')


def font(name, size):
    f = TTFont(os.path.join(ROOT, 'assets/fonts', name + '.woff2'))
    f.flavor = None
    b = io.BytesIO()
    f.save(b)
    b.seek(0)
    return ImageFont.truetype(b, size)


SEMI, BOLD, HEAVY = 'barlow-condensed-latin-600-normal', 'barlow-condensed-latin-700-italic', 'barlow-condensed-latin-800-italic'
BLUE, DARK, CYAN = (43, 141, 251), (9, 11, 16), (40, 224, 255)


def signs():
    W, H = 2048, 1024
    im = Image.new('RGB', (W, H), (8, 10, 14))
    d = ImageDraw.Draw(im)

    def panel(x0, y0, x1, y1, lines, arrows, tab=None):
        d.rounded_rectangle((x0 + 8, y0 + 8, x1 - 8, y1 - 8), 34, fill=(10, 52, 128), outline=(226, 234, 246), width=9)
        y = y0 + 38
        if tab:
            f = font(SEMI, 72)
            w = d.textlength(tab, font=f)
            d.rounded_rectangle((x1 - w - 90, y0 + 34, x1 - 36, y0 + 124), 16, fill=(226, 234, 246))
            d.text((x1 - w - 63, y0 + 34), tab, font=f, fill=(10, 40, 100))
        for text, size in lines:
            d.text((x0 + 58, y), text, font=font(SEMI, size), fill=(238, 243, 250))
            y += int(size * 1.08)
        for ax in arrows:
            cx, cy = x0 + ax, y1 - 78
            d.rectangle((cx - 9, cy - 44, cx + 9, cy + 12), fill=(238, 243, 250))
            d.polygon([(cx - 34, cy + 4), (cx + 34, cy + 4), (cx, cy + 46)], fill=(238, 243, 250))

    s = int(W * 0.43)
    panel(0, 0, s, 512, [('Harbor District', 112), ('Pier 9  /  Old Port', 84)], [230, 650], '24')
    panel(s, 0, W, 512, [('Midnight Loop', 128), ('Downtown  /  Skyline Bridge', 88)], [230, 580, 930], None)
    panel(0, 512, s, 1024, [('Airport', 120), ('Terminals 1 - 4', 84)], [230, 650], '31')
    panel(s, 512, W, 1024, [('Eastside Expwy', 128), ('Neon Quarter  /  Stadium', 88)], [230, 580, 930], None)
    im.resize((1024, 512), Image.LANCZOS).save(os.path.join(ROOT, 'assets/tex/signs.png'))


def mark(size, pad=0.0, bg=True):
    """The app mark: a car's twin light trails split by a slash."""
    k = 4
    n = size * k
    im = Image.new('RGBA', (n, n), DARK + (255,) if bg else (0, 0, 0, 0))
    glow = Image.new('RGBA', (n, n), (0, 0, 0, 0))
    a, g = ImageDraw.Draw(im), ImageDraw.Draw(glow)

    def P(x, y):
        s = 1 - 2 * pad
        return ((pad + x * s) * n, (pad + y * s) * n)

    if bg:
        for i in range(n):
            t = i / n
            a.line([(0, i), (n, i)], fill=(int(7 + 6 * t), int(9 + 12 * t), int(14 + 26 * t), 255))
    left = [P(0.10, 0.90), P(0.30, 0.90), P(0.475, 0.30), P(0.415, 0.30)]
    right = [P(0.70, 0.90), P(0.90, 0.90), P(0.585, 0.30), P(0.525, 0.30)]
    slash = [P(0.60, 0.08), P(0.70, 0.08), P(0.44, 0.92), P(0.34, 0.92)]
    for poly, c in ((left, BLUE), (right, BLUE), (slash, CYAN)):
        g.polygon(poly, fill=c + (255,))
    im.alpha_composite(glow.filter(ImageFilter.GaussianBlur(n * 0.045)))
    for poly, c in ((left, BLUE), (right, BLUE)):
        a.polygon(poly, fill=c + (255,))
    a.polygon([(x + n * 0.0, y) for x, y in slash], fill=(DARK if bg else (0, 0, 0)) + (255 if bg else 0,))
    inner = [P(0.625, 0.08), P(0.675, 0.08), P(0.415, 0.92), P(0.365, 0.92)]
    a.polygon(inner, fill=CYAN + (255,))
    return im.resize((size, size), Image.LANCZOS)


def icons():
    m = mark(512, 0.10)
    m.save(os.path.join(ROOT, 'icon.png'))
    m.resize((192, 192), Image.LANCZOS).save(os.path.join(ROOT, 'assets/icon_192.png'))
    mark(432, 0.24, bg=False).save(os.path.join(ROOT, 'assets/icon_fg_432.png'))
    bg = Image.new('RGB', (432, 432))
    d = ImageDraw.Draw(bg)
    for i in range(432):
        t = i / 432
        d.line([(0, i), (432, i)], fill=(int(7 + 6 * t), int(9 + 12 * t), int(14 + 26 * t)))
    bg.save(os.path.join(ROOT, 'assets/icon_bg_432.png'))


def splash():
    im = Image.new('RGB', (1280, 720), (5, 6, 8))
    m = mark(200, 0.04)
    d = ImageDraw.Draw(im)
    f = font(HEAVY, 120)
    a, b = 'SPLIT', 'SECOND'
    wa, wb = d.textlength(a, font=f), d.textlength(b, font=f)
    x = (1280 - (wa + wb + 26)) / 2
    d.text((x, 300), a, font=f, fill=(238, 243, 250))
    d.text((x + wa + 26, 300), b, font=f, fill=BLUE)
    d.rectangle((x + 6, 446, x + wa + wb + 20, 450), fill=CYAN)
    im.save(os.path.join(ROOT, 'splash.png'))


signs()
icons()
splash()
