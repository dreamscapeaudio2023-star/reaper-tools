"""Dreamscape REAPER Toolbox toolbar icons.

REAPER toolbar icon format: PNG strip with 3 states side by side
(normal, mouse-over, pressed / toggled on), each state square.
  toolbar_icons/      30x30 per state  ->  90x30
  toolbar_icons/150/  45x45 per state  -> 135x45
  toolbar_icons/200/  60x60 per state  -> 180x60
"""
import math, os
from PIL import Image, ImageDraw

SS = 8  # supersampling
OUT = os.path.join(os.path.dirname(__file__), 'toolbar_icons')

SPAT = (47, 183, 232)       # SPAT tools accent (cyan)
RAND = (67, 212, 173)       # Randomize accent (green, from its UI)

STATES = {
    'normal': dict(fg=(205, 205, 205, 255), acc_a=200, bg=None),
    'hover':  dict(fg=(255, 255, 255, 255), acc_a=255, bg=(255, 255, 255, 28)),
    'on':     dict(fg=(255, 255, 255, 255), acc_a=255, bg='accent'),
}


class Pen:
    def __init__(self, draw, size):
        self.d, self.s = draw, size

    def p(self, x, y):  # 0..30 design grid -> pixels
        return (x / 30 * self.s, y / 30 * self.s)

    def w(self, v):
        return max(1, round(v / 30 * self.s))

    def line(self, pts, col, width):
        pts = [self.p(*q) for q in pts]
        self.d.line(pts, fill=col, width=self.w(width), joint='curve')
        r = self.w(width) / 2
        for x, y in (pts[0], pts[-1]):
            self.d.ellipse((x - r, y - r, x + r, y + r), fill=col)

    def rect(self, x0, y0, x1, y1, col, width=None, radius=2, fill=None):
        self.d.rounded_rectangle((*self.p(x0, y0), *self.p(x1, y1)), radius=self.w(radius),
                                 outline=col if width else None, width=self.w(width) if width else 0, fill=fill)

    def dot(self, x, y, r, col):
        cx, cy = self.p(x, y); rr = r / 30 * self.s
        self.d.ellipse((cx - rr, cy - rr, cx + rr, cy + rr), fill=col)


# ---------------------------------------------------------------- glyphs
def g_randomize(pen, fg, acc):
    # baseline + a stepped random envelope with a dice-like dot
    pen.line([(4, 25), (26, 25)], fg[:3] + (110,), 1.2)
    steps = [(4, 18), (9, 18), (9, 9), (14, 9), (14, 21), (19, 21), (19, 12), (26, 12)]
    pen.line(steps, acc, 2.4)
    for x, y in [(9, 9), (14, 21), (19, 12)]:
        pen.dot(x, y, 1.9, fg)
    # small "?" sparkle top right -> randomness
    pen.dot(24, 5.5, 1.5, fg)
    pen.dot(27.5, 7.5, 1.0, fg)


def g_overview(pen, fg, acc):
    # table: header bar + three rows, each with a source dot and a value bar
    pen.rect(3, 4, 27, 26, fg, width=1.6, radius=3)
    pen.line([(3.8, 9.5), (26.2, 9.5)], fg, 1.4)
    for i, y in enumerate((14, 18.5, 23)):
        pen.dot(7.5, y, 1.8, acc)
        length = (19, 23, 16)[i]
        pen.line([(11, y), (length, y)], fg, 1.6)
    # check mark on the last column -> status
    pen.line([(20.5, 18.5), (22, 20), (24.5, 16.5)], acc, 1.6)


def g_lanes(pen, fg, acc):
    # three stacked automation lanes with different curves
    for i, y0 in enumerate((3.5, 11.5, 19.5)):
        pen.rect(3, y0, 27, y0 + 7, fg[:3] + (150,), width=1.1, radius=1.5)
    # lane 1: smooth wave
    pts = [(4.5 + t * 21, 7 - 2.2 * math.sin(t * math.pi * 2)) for t in [i / 24 for i in range(25)]]
    pen.line(pts, acc, 1.6)
    # lane 2: ramp
    pen.line([(4.5, 17), (11, 17), (20, 13), (25.5, 13)], acc, 1.6)
    # lane 3: steps
    pen.line([(4.5, 23), (10, 23), (10, 25), (16, 25), (16, 22), (25.5, 22)], acc, 1.6)


def g_names(pen, fg, acc):
    # name tag: tag outline + text lines
    pts = [(4, 8), (19, 8), (26, 15), (19, 22), (4, 22), (4, 8)]
    pen.line(pts, fg, 1.7)
    pen.dot(20.5, 15, 1.5, acc)
    pen.line([(7.5, 12.5), (15, 12.5)], acc, 1.8)
    pen.line([(7.5, 17.5), (13, 17.5)], fg, 1.5)


ICONS = {
    'dreamscape_randomize': (g_randomize, RAND),
    'dreamscape_spat_overview': (g_overview, SPAT),
    'dreamscape_spat_lanes': (g_lanes, SPAT),
    'dreamscape_spat_names': (g_names, SPAT),
}


def render(glyph, accent, size, state):
    st = STATES[state]
    big = size * SS
    img = Image.new('RGBA', (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    pen = Pen(d, big)
    if st['bg'] == 'accent':
        pen.rect(1, 1, 29, 29, None, fill=accent + (90,), radius=4)
        pen.rect(1, 1, 29, 29, accent + (255,), width=1.2, radius=4)
    elif st['bg']:
        pen.rect(1, 1, 29, 29, None, fill=st['bg'], radius=4)
    acc = accent + (st['acc_a'],)
    glyph(pen, st['fg'], acc)
    return img.resize((size, size), Image.LANCZOS)


def strip(glyph, accent, size):
    out = Image.new('RGBA', (size * 3, size), (0, 0, 0, 0))
    for i, state in enumerate(('normal', 'hover', 'on')):
        out.paste(render(glyph, accent, size, state), (i * size, 0))
    return out


if __name__ == '__main__':
    for sub, size in (('', 30), ('150', 45), ('200', 60)):
        folder = os.path.join(OUT, sub)
        os.makedirs(folder, exist_ok=True)
        for name, (glyph, accent) in ICONS.items():
            strip(glyph, accent, size).save(os.path.join(folder, name + '.png'))
    # preview sheet on REAPER-like dark and light toolbar backgrounds
    names = list(ICONS)
    sheet = Image.new('RGBA', (180 * 2 + 40, (60 + 20) * len(names) + 20), (0, 0, 0, 0))
    for bgi, bg in enumerate(((51, 51, 51), (200, 200, 200))):
        for i, n in enumerate(names):
            x, y = 20 + bgi * 200, 20 + i * 80
            Image.Image.paste(sheet, Image.new('RGBA', (180, 60), bg + (255,)), (x, y))
            ic = Image.open(os.path.join(OUT, '200', n + '.png'))
            sheet.alpha_composite(ic, (x, y))
    sheet.save(os.path.join(os.path.dirname(__file__), 'preview.png'))
    print('ok')
