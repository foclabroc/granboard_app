"""Icônes 01 / Cricket en écriture stylisée (v0.6.39), fioritures v0.6.42 :
cible en filigrane, cadre fin à coins ornés, filets à losange autour du
texte, étincelles ; fléchette en travers (01) ou marques / X Ⓧ (Cricket)."""
import math
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops

FONT = '/home/claude/granboard_app/assets/fonts/BarlowCondensed-ExtraBold.ttf'
S = 512  # dessin, réduit ensuite
OUT = 256

ICONS = {
  # clé: (lignes, couleur)
  'x01_301': (['301'], (0x2A, 0x93, 0xCC)),
  'x01_501': (['501'], (0xC7, 0x9A, 0x1A)),
  'x01_701': (['701'], (0x8A, 0x9C, 0xBC)),
  'x01_901': (['901'], (0xC8, 0x7A, 0x3A)),
  'x01_freeze': (['FREEZE'], (0x4A, 0x9C, 0xD6)),
  'cr_standard': (['CRICKET'], (0x9A, 0xA8, 0xC0)),
  'cr_cutThroat': (['CUT', 'THROAT'], (0x9A, 0x58, 0xE0)),
  'cr_hidden': (['CRICKET', 'CACHÉ'], (0x3A, 0x6C, 0xE4)),
  'cr_hiddenCutThroat': (['CUT', 'THROAT', 'CACHÉ'], (0xD0, 0x4C, 0xA8)),
  'cr_wildcard': (['WILD', 'CARD'], (0x9A, 0x58, 0xE0)),
  'cr_noScore': (['NO', 'SCORE'], (0xE0, 0x40, 0x44)),
  'cr_tripleOnly': (['TRIPLE', 'ONLY'], (0x1F, 0xBD, 0xB4)),
  'cr_mickeyMouse': (['MICKEY', 'MOUSE'], (0xD0, 0x4C, 0xA8)),
  'cr_shanghai': (['CRICKET', 'SHANGHAI'], (0xE8, 0x7A, 0x2A)),
}

def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))

def background(col):
    im = Image.new('RGB', (S, S), (6, 8, 14))
    d = ImageDraw.Draw(im)
    for r in range(int(S * .75), 0, -4):
        t = 1 - r / (S * .75)
        d.ellipse([S/2-r, S*.46-r, S/2+r, S*.46+r],
                  fill=mix((8, 10, 18), mix((14, 20, 36), col, .22), t ** 1.4))
    # diagonale discrète
    hl = Image.new('L', (S, S), 0)
    ImageDraw.Draw(hl).polygon([(0, S*.62), (S, S*.18), (S, S*.30), (0, S*.74)], fill=18)
    im = Image.composite(Image.new('RGB', (S, S), mix(col, (255, 255, 255), .3)), im, hl)
    return im


def board_watermark(col):
    """Cible en filigrane derrière le texte (segments, anneaux)."""
    lay = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    cx, cy, R = S / 2, S * .46, S * .47
    c1 = mix(col, (255, 255, 255), .35)
    for i in range(20):
        if i % 2:
            continue
        a0 = math.radians(-99 + i * 18)
        a1 = a0 + math.radians(18)
        pts = [(cx, cy)] + [(cx + R * math.cos(a0 + (a1 - a0) * k / 8),
                             cy + R * math.sin(a0 + (a1 - a0) * k / 8)) for k in range(9)]
        d.polygon(pts, fill=c1 + (16,))
    for rr, w, a in ((1, 3, 60), (.86, 2, 46), (.63, 2, 40), (.49, 2, 40), (.12, 2, 50)):
        d.ellipse([cx - R * rr, cy - R * rr, cx + R * rr, cy + R * rr],
                  outline=c1 + (a,), width=w)
    return lay.filter(ImageFilter.GaussianBlur(1.2))

def frame(col):
    """Cadre fin intérieur, coins ornés de petits losanges."""
    lay = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    c = mix(col, (255, 255, 255), .55) + (110,)
    m = 22
    d.rounded_rectangle([m, m, S - m, S - m], radius=34, outline=c, width=3)
    for x, y in ((m + 10, m + 10), (S - m - 10, m + 10), (m + 10, S - m - 10), (S - m - 10, S - m - 10)):
        k = 9
        d.polygon([(x, y - k), (x + k, y), (x, y + k), (x - k, y)], fill=c)
    return lay

def flourish(m, col):
    """Filets effilés + losange au milieu, au-dessus et au-dessous du texte."""
    box = m.getbbox() or (0, 0, S, S)
    lay = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    c = mix(col, (255, 255, 255), .7)
    half = min(S * .36, (box[2] - box[0]) * .55)
    for y in (box[1] - 26, box[3] + 26):
        if y < 46 or y > S - 46:
            continue
        cx = S / 2
        for side in (-1, 1):
            for k in range(40):
                t = k / 40
                x0 = cx + side * (18 + half * t)
                x1 = cx + side * (18 + half * (t + 1 / 40))
                w = max(1, int(5 * (1 - t)))
                d.line([(x0, y), (x1, y)], fill=c + (int(230 * (1 - t) + 20),), width=w)
            d.ellipse([cx + side * (half + 26) - 4, y - 4, cx + side * (half + 26) + 4, y + 4], fill=c + (150,))
        k = 11
        d.polygon([(cx, y - k), (cx + k, y), (cx, y + k), (cx - k, y)], fill=c + (255,))
        d.polygon([(cx, y - 5), (cx + 5, y), (cx, y + 5), (cx - 5, y)], fill=col + (255,))
    return lay

def sparkle(lay, x, y, r, a=255):
    d = ImageDraw.Draw(lay)
    w = r * .22
    d.polygon([(x, y - r), (x + w, y - w), (x + r, y), (x + w, y + w), (x, y + r),
               (x - w, y + w), (x - r, y), (x - w, y - w)], fill=(255, 255, 255, a))

def sparkles(m):
    box = m.getbbox() or (0, 0, S, S)
    lay = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    sparkle(lay, box[2] - 14, box[1] + 10, 30)
    sparkle(lay, box[0] + 30, box[3] - 8, 18, 200)
    sparkle(lay, box[2] - 60, box[3] + 4, 12, 170)
    glow = lay.filter(ImageFilter.GaussianBlur(6))
    return Image.alpha_composite(glow, lay)

def dart(col):
    """Fléchette en travers, derrière le texte (01)."""
    lay = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    c = mix(col, (255, 255, 255), .45)
    # fût le long de la diagonale bas gauche → haut droit
    ang = math.radians(-32)
    ux, uy = math.cos(ang), math.sin(ang)
    px, py = -uy, ux
    cx, cy = S * .5, S * .5
    def at(t, o=0):
        return (cx + ux * t + px * o, cy + uy * t + py * o)
    d.polygon([at(150, 0), at(118, -9), at(-40, -9), at(-40, 9), at(118, 9)], fill=c + (115,))
    d.polygon([at(-40, -6), at(-150, -6), at(-150, 6), at(-40, 6)], fill=c + (95,))
    for s_ in (-1, 1):
        d.polygon([at(-110, 0), at(-215, s_ * 44), at(-232, s_ * 40), at(-150, 0)], fill=c + (100,))
    d.polygon([at(150, 0), at(200, 0), at(150, 3)], fill=c + (90,))
    return lay.filter(ImageFilter.GaussianBlur(.8))

def marks(col):
    """Marques du Cricket « / X Ⓧ » en bas."""
    lay = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    c = mix(col, (255, 255, 255), .6) + (200,)
    y, k, w = S - 58, 15, 6
    xs = (S / 2 - 64, S / 2, S / 2 + 64)
    x = xs[0]
    d.line([(x - k, y + k), (x + k, y - k)], fill=c, width=w)
    x = xs[1]
    d.line([(x - k, y + k), (x + k, y - k)], fill=c, width=w)
    d.line([(x - k, y - k), (x + k, y + k)], fill=c, width=w)
    x = xs[2]
    d.line([(x - k, y + k), (x + k, y - k)], fill=c, width=w)
    d.line([(x - k, y - k), (x + k, y + k)], fill=c, width=w)
    d.ellipse([x - k - 8, y - k - 8, x + k + 8, y + k + 8], outline=c, width=w - 1)
    return lay

def fit_font(lines, maxw, maxh):
    size = 400
    while size > 20:
        f = ImageFont.truetype(FONT, size)
        hs = [f.getbbox(l) for l in lines]
        w = max(b[2] - b[0] for b in hs)
        h = sum(b[3] - b[1] for b in hs) + (len(lines) - 1) * size * .12
        if w <= maxw and h <= maxh:
            return f
        size -= 4
    return ImageFont.truetype(FONT, 20)

def text_mask(lines, f, skew=.16):
    m = Image.new('L', (S, S), 0)
    d = ImageDraw.Draw(m)
    hs = [f.getbbox(l) for l in lines]
    gap = f.size * .12
    total = sum(b[3] - b[1] for b in hs) + gap * (len(lines) - 1)
    y = (S - total) / 2
    for l, b in zip(lines, hs):
        w = b[2] - b[0]
        d.text(((S - w) / 2 - b[0], y - b[1]), l, font=f, fill=255)
        y += (b[3] - b[1]) + gap
    # italique : cisaillement
    return m.transform((S, S), Image.AFFINE, (1, skew, -skew * S / 2, 0, 1, 0),
                       resample=Image.BICUBIC)

def render(key, lines, col):
    bg = background(col).convert('RGBA')
    bg = Image.alpha_composite(bg, board_watermark(col))
    bg = Image.alpha_composite(bg, dart(col) if key.startswith('x01') else marks(col))
    bg = Image.alpha_composite(bg, frame(col))
    long_ = max(len(l) for l in lines)
    cricket = key.startswith('cr_')
    f = fit_font(lines, S * (.80 if long_ > 3 else .74),
                 S * (.58 if len(lines) > 2 else .52 if len(lines) > 1 else .44))
    m = text_mask(lines, f)
    if cricket:  # remonté un peu : les marques sont en bas
        m = ImageChops.offset(m, 0, -16)
    bg = Image.alpha_composite(bg, flourish(m, col))
    # lueur de la couleur du jeu
    glow = Image.new('RGBA', (S, S), col + (0,))
    glow.putalpha(m.filter(ImageFilter.GaussianBlur(22)).point(lambda v: int(v * .9)))
    bg = Image.alpha_composite(bg, glow)
    # ombre portée
    sh = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    sh.putalpha(ImageChops.offset(m, 6, 9).filter(ImageFilter.GaussianBlur(4)).point(lambda v: int(v * .85)))
    bg = Image.alpha_composite(bg, sh)
    # contour sombre puis clair (biseau)
    edge = m.filter(ImageFilter.MaxFilter(9))
    out = Image.new('RGBA', (S, S), mix(col, (0, 0, 0), .65) + (0,))
    out.putalpha(edge)
    bg = Image.alpha_composite(bg, out)
    rim = Image.new('RGBA', (S, S), mix(col, (255, 255, 255), .75) + (0,))
    rim.putalpha(m.filter(ImageFilter.MaxFilter(5)))
    bg = Image.alpha_composite(bg, rim)
    # remplissage métallique en dégradé vertical
    grad = Image.new('RGBA', (S, S))
    gd = ImageDraw.Draw(grad)
    top, mid, bot = mix(col, (255, 255, 255), .78), mix(col, (255, 255, 255), .2), mix(col, (0, 0, 0), .35)
    for y in range(S):
        t = y / S
        c = mix(top, mid, t / .5) if t < .5 else mix(mid, bot, (t - .5) / .5)
        gd.line([(0, y), (S, y)], fill=c + (255,))
    grad.putalpha(m)
    bg = Image.alpha_composite(bg, grad)
    # reflet : bande claire sur le haut des lettres
    shine = Image.new('L', (S, S), 0)
    ImageDraw.Draw(shine).rectangle([0, 0, S, S * .47], fill=70)
    shine = ImageChops.multiply(shine, m.filter(ImageFilter.MinFilter(7)))
    bg = Image.alpha_composite(bg, Image.merge('RGBA', (*[Image.new('L', (S, S), 255)] * 3, shine)))
    bg = Image.alpha_composite(bg, sparkles(m))
    return bg.convert('RGB').resize((OUT, OUT), Image.LANCZOS)

if __name__ == '__main__':
    out = sys.argv[1]
    for k, (lines, col) in ICONS.items():
        render(k, lines, col).save(f'{out}/{k}.jpg', quality=90)
