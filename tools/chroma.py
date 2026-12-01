"""Détourage d'une image Gemini sur fond vert (#00FF00).

    python3 tools/chroma.py entree.jpg sortie.webp [--crop x0,y0,x1,y1] [--height 420] [--flip]

Alpha = vert dominant (vert - max(rouge, bleu)) avec un bord doux, puis le
vert qui déborde sur les contours est retiré (despill). L'image est
recadrée au contenu visible puis mise à la hauteur demandée.
"""
import argparse

import numpy as np
from PIL import Image


def cutout(im: Image.Image) -> Image.Image:
    a = np.asarray(im.convert('RGB')).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    spill = g - np.maximum(r, b)
    # 30 et moins : opaque ; 90 et plus : transparent
    alpha = 1 - np.clip((spill - 30) / 60, 0, 1)
    g2 = np.where(spill > 0, np.maximum(r, b) + np.clip(spill, 0, 12), g)
    out = np.dstack([r, g2, b, alpha * 255]).clip(0, 255).astype(np.uint8)
    return Image.fromarray(out, 'RGBA')


def main():
    p = argparse.ArgumentParser()
    p.add_argument('src')
    p.add_argument('dst')
    p.add_argument('--crop')
    p.add_argument('--height', type=int, default=420)
    p.add_argument('--flip', action='store_true')
    a = p.parse_args()
    im = Image.open(a.src)
    if a.crop:
        im = im.crop(tuple(int(v) for v in a.crop.split(',')))
    im = cutout(im)
    box = im.getchannel('A').point(lambda v: 255 if v > 24 else 0).getbbox()
    if box:
        im = im.crop(box)
    if a.flip:
        im = im.transpose(Image.FLIP_LEFT_RIGHT)
    w = round(im.width * a.height / im.height)
    im.resize((w, a.height), Image.LANCZOS).save(a.dst, quality=88)


if __name__ == '__main__':
    main()
