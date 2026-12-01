"""Icônes 01 / Cricket en écriture stylisée (v0.6.39)."""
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
    long_ = max(len(l) for l in lines)
    f = fit_font(lines, S * (.86 if long_ > 3 else .78), S * (.70 if len(lines) > 2 else .62 if len(lines) > 1 else .50))
    m = text_mask(lines, f)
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
    return bg.convert('RGB').resize((OUT, OUT), Image.LANCZOS)

if __name__ == '__main__':
    out = sys.argv[1]
    for k, (lines, col) in ICONS.items():
        render(k, lines, col).save(f'{out}/{k}.jpg', quality=90)
