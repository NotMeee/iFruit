#!/usr/bin/env python3
"""Draw iFruit's original home artwork. Requires Python 3.9+, numpy and Pillow.

Run `python3 iFruit/Tools/art.py` from the repository root. All input is
procedural. The script does not read the project, photos, or reference shots.
"""

from functools import lru_cache
from math import cos, pi, sin
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


DEST = Path(__file__).resolve().parents[1] / 'Artwork'
WIDTH, HEIGHT = 1170, 2532
ASPECT = HEIGHT / WIDTH
AA = Image.Resampling.LANCZOS


@lru_cache(maxsize=None)
def rgb(code):
    return np.array(bytes_to_rgb(code), np.float32)


def bytes_to_rgb(code):
    return tuple(bytes.fromhex(code))


def saturate(v):
    return np.clip(v, 0, 1)


def smooth(v):
    v = saturate(v)
    return v * v * (3 - 2 * v)


def blend(a, b, t):
    if isinstance(a, str):
        a = rgb(a)
    if isinstance(b, str):
        b = rgb(b)
    return a + (b - a) * np.expand_dims(t, -1)


def falloff(d, spread):
    return np.exp(-((d / spread) ** 2))


def spot(x, y, cx, cy, sx, sy):
    return np.exp(-(((x - cx) / sx) ** 2 + ((y - cy) / sy) ** 2))


def gradient(v, stops):
    """Piecewise RGB ramp with continuous tangent at each intermediate knot."""
    dist, colors = zip(*stops)
    grid = np.array(dist, dtype=np.float32)
    lut = np.array([rgb(c) for c in colors], np.float32)
    i = np.searchsorted(grid[1:-1], v)
    k = saturate((v - grid[i]) / (grid[i + 1] - grid[i]))
    return blend(lut[i], lut[i + 1], .65 * k + .35 * smooth(k))


def image(colors, seed=0, grain=0):
    if grain:
        rng = np.random.default_rng(seed)
        colors = colors + grain * rng.standard_normal(colors.shape[:2] + (1,), dtype=np.float32)
    return Image.fromarray(np.clip(colors + .5, 0, 255).astype('uint8'))


def coords(width, height):
    return ((np.arange(width, dtype='f')[None, :] + .5) / width,
            (np.arange(height, dtype='f')[:, None] + .5) / height)


def glass(x, y, version):
    """Tidal glass. Distances are measured in screen widths, y in heights."""
    if version == 1:
        x, y = 1.06 - x, y - .105
    elif version == 2:
        x, y = x - .215, y + .155

    # Sky under the glass. The two variables keep the colour fields oblique.
    sea = blend('433075', '006c8d', smooth(.84*x + 1.08*y - .1))
    sea = blend(sea, '0cbda8', .94 * spot(x, y, 1.14, .33, .45, .235))
    sea = blend(sea, '223884', .94 * spot(x, y, .415, .47, .44, .30))
    sea = blend(sea, '402981', .48 * spot(x, y, .31, .15, .44, .18))
    sea = blend(sea, '003b58', .68 * spot(x, y, .65, .63, .69, .18))

    # A pair of translucent arcs. The outer surface carries a thin contrasting
    # rim, while reflected light spreads much further along the inside.
    a = np.hypot(x - 1.585, (y + .523) * ASPECT) - 2.055
    b = np.hypot(x - 1.625, (y + .509) * ASPECT) - 1.70
    pane = blend('7952c6', '4373cc', smooth(.84*x - .16*y))
    pane = blend(pane, 'aca1ff', .87 * spot(x, y, .84, .27, .40, .115))
    pane = blend(pane, '6ce7fe', spot(x, y, 1.12, .34, .26, .158))
    pane = blend(pane, 'b787f5', .51 * spot(x, y, .05, .265, .4, .26))
    pane = blend(pane, '3922ae', .42 * falloff(a + .18, .17))
    pane = blend(pane, '85bffe', .21 * falloff(a, .047))
    sea = blend(sea, pane, smooth(.5 - a / .012) * (.68 + .32 * smooth(x)))
    sea = blend(sea, 'dfb2ff', .36 * falloff(a - .002, .004) * falloff(x - .41, .28))
    sea = blend(sea, '2d358e', .40 * falloff(b - .04, .115))
    pane = blend('956aec', '388bdc', smooth(x*.82 + y*.6))
    pane = blend(pane, '56e0e2', .90 * spot(x, y, 1.07, .23, .38, .25))
    pane = blend(pane, 'bcaaff', .49 * spot(x, y, .41, .048, .405, .215))
    pane = blend(pane, '38f3f1', .63 * falloff(b, .10) * smooth((x-.52)*2))
    pane = blend(pane, 'e2d6ff', .45 * falloff(b, .027))
    sea = blend(sea, pane, smooth(.5 - b / .0018))
    sea = blend(sea, 'effcff', (.45 + .43 * smooth(x)) * falloff(b, .0026))
    sea = blend(sea, 'ba85ff', .29 * falloff(b-.012, .0045) * falloff(x - .59, .28))

    # Frosted shelf. Its bevel and narrow second reflection run below the disc.
    d = (y - .791) * ASPECT + x * .572 - .06 * (x - .65)**2
    shelf = blend('049c96', '27358c', smooth(x*.76+y*.29-.08))
    shelf = blend(shelf, '07cbb1', .85 * spot(x, y, -.06, 1.03, .59, .23))
    shelf = blend(shelf, '5d86ee', .83 * spot(x, y, 1.13, .94, .52, .34))
    shelf = blend(shelf, '05769c', .93 * falloff(d - .31, .235))
    shelf = blend(shelf, '073f7a', .67 * falloff(d - .193, .085))
    rim = blend('47fff1', 'b6bbff', smooth(x))
    shelf = blend(shelf, rim, .71 * falloff(d - .039, .09))
    shelf = blend(shelf, 'd6eaff', .37 * falloff(d-.018, .019))
    shelf = blend(shelf, '2245c2', .28 * falloff(d - .055, .015))
    sea = blend(sea, shelf, smooth(.5 + d / .0023))
    sea = blend(sea, 'e0f9ff', .85 * falloff(d, .0029))
    sea = blend(sea, 'b3fcfe', .34 * falloff(d - .084, .0043) * smooth(x))

    # Off-canvas optic. A varying thickness on the rim makes the glint taper
    # into a fine hairline above the base of the screen.
    dc = np.hypot(x + .264, (y - .607)*1.965) - .769
    sea = blend(sea, '012e52', .50 * falloff(dc-.011, .089) * smooth(1.4*y))
    disc = blend('7756b6', '006891', smooth((y-.18)*2.13 + .23*x))
    disc = blend(disc, '2199bf', .53 * spot(x, y, .015, .496, .455, .215))
    disc = blend(disc, '154e95', .48 * spot(x, y, .475, .52, .38, .182))
    disc = blend(disc, '05c0a8', .94 * spot(x, y, .028, .894, .495, .361))
    disc = blend(disc, '32ffbc', .70 * spot(x, y, -.076, .791, .187, .225))
    disc = blend(disc, '54caff', .34 * spot(x, y, -.044, .315, .285, .18))
    disc = blend(disc, 'bda0ff', .65 * spot(x, y, .02, .227, .325, .184))
    disc = blend(disc, '006979', .41 * falloff(dc + .13, .12) * smooth((y-.48)*3.4))
    disc = blend(disc, '0df6c8', .31 * falloff(dc, .075) * smooth((y-.54)*2.2))
    sea = blend(sea, disc, smooth(.5 - dc / .0025))
    angle = np.arctan2((y - .607)*1.965, x + .264)
    thickness = .0019 + .010 * falloff(angle + .445, .39) + .016 * falloff(angle - 1.25, .356)
    stripe = gradient(angle, [(-1.32, 'd3bcff'), (-.75, '698bf6'), (-.08, '9ef6ff'),
                              (.53, '45ebcd'), (.88, '7d91ff'), (1.20, 'f6d4ff'), (1.39, '9affe7')])
    sea = blend(sea, stripe, .29 * falloff(dc, .036))
    sea = blend(sea, stripe, .76 * falloff(dc+thickness*.62, thickness*1.35))
    sea = blend(sea, 'ecfaff', (.33 + .55 * falloff(angle-1.023, .25)) * falloff(dc, .0018))
    sea = blend(sea, '6ffaf3', .46*falloff(dc + thickness*1.9, .0018) * falloff(angle+.27, .58))

    if version == 1:
        return blend(sea, sea[..., [2, 1, 0]], .22) * np.array([.68, 1.09, .83], 'f')
    if version == 2:
        return sea * np.array([.85, .86, 1.17], 'f')
    return sea


def prism(x, y, version):
    """Rainbow rings cut from glossy laminated strips on a navy field."""
    p = x - .5
    q = (y - .5) * ASPECT
    base = blend('050925', '22245d', spot(x, y, .22, .4, .92, .52))
    base = blend(base, '084783', .64 * spot(x, y, .79, .77, .53, .29))

    def enamel(background, d, phase, width, gap):
        # The highlight crosses both edges of each strip and rotates at a
        # different rate along each circle, like light on a twisted ribbon.
        count = 7
        layer = d / width
        step = np.floor(layer)
        t = layer - step
        edge = np.minimum(t, 1 - t)
        color = gradient(step + .25*np.cos(phase + .44*step) + .19*t, [
            (-.45, 'd42199'), (.12, 'ff274c'), (1.12, 'ff7314'), (2.12, 'ffcf17'),
            (3.13, '26e879'), (4.1, '10ddeb'), (5.18, '206bff'), (6.14, '8046ff'), (6.85, 'e343ef')])
        strength = .61 + .39 * (.5 + .5*np.cos(2*phase + .49*step - .8))
        strength *= .82 + .18*np.sin(pi * t) + .135*falloff(t-.093, .08)
        strength *= .69 + .31*smooth((edge - gap + .065)*7)
        slab = color * strength[..., None]
        slab = blend(slab, 'ffffec', (.135+.235*falloff(np.sin(phase-.6), .34))*falloff(t-gap-.026, .024))
        slab = blend(slab, 'ffecfa', .21*falloff(t+gap-.972,.017))
        active = smooth((layer+.5)*2)*smooth((count+.5-layer)*2)
        coverage = smooth((edge-gap)*WIDTH*width+.5) * ((layer >= 0) & (layer < count))
        halo = falloff((layer-3.5).clip(-20,20), 4.2)
        background = blend(background, color, .074*halo*active + .10*falloff(np.maximum(abs(layer-3.5)-3.5,0),1.24))
        return blend(background, slab, coverage)

    if version == 0:
        p, q = p + .035, q - .082
        r = np.hypot(p, q)
        theta = np.arctan2(q, p)
        base = blend(base, '4b2594', .72*falloff(r-.74, .15))
        base = blend(base, 'f92b65', .13*falloff(r-.24, .055))
        return enamel(base, r-.198, theta, .074, .071)
    if version == 1:
        v = q*.69 + p*.724
        u = p*.69 - q*.724
        dist = v - .18*np.sin(u*3.8) + .43
        return enamel(base, dist, u*2.4, .123, .007)
    # Two opposing arches share a common tangent band in a diagonal fold.
    u, v = .846*p - .533*q, .533*p + .846*q
    r1 = np.hypot(u + .38, np.maximum(v, 0))
    base = enamel(base, r1-.125, np.arctan2(np.maximum(v, 0), u+.38)+np.minimum(v, 0)*1.8, .069, .022)
    r2 = np.hypot(u - .38, np.minimum(v, 0))
    base *= (1 - .59*falloff(r2-.59, .046))[..., None]
    return enamel(base, .608-r2, np.arctan2(np.minimum(v, 0), u-.38)+np.maximum(v, 0)*2, .069, .022)


def bokeh(version):
    """Defocused light fields with aperture clipping and coloured halation."""
    rng = np.random.default_rng(6608 + version)
    x, y = coords(WIDTH, HEIGHT)
    output = blend('010209', '0c1023', spot(x, y, .41, .62, .5, .36))
    pal = [
        ['4fff63', '04e9ad', 'dbf612', '00d47b', 'ff9722', '0bc7ff', 'acfa4b', '0e60f6'],
        ['ff2b47', 'ff7232', 'ffb91d', 'ff3e75', 'ff113d', '0254fc', '6e19fd', 'ffc959'],
        ['464aff', '0c8cff', '13dada', 'c528ff', '4cede8', '0957ff', 'f72e83', 'f59332'],
    ][version]

    def glow(cx, cy, radius, softness, brightness, color):
        rx, ry = radius, radius/ASPECT
        reach = 1.44 + softness * 2.1
        left = max(0, int((cx - reach * rx)*WIDTH))
        right = min(WIDTH, int((cx + reach * rx)*WIDTH) + 1)
        top = max(0, int((cy - reach * ry)*HEIGHT))
        bottom = min(HEIGHT, int((cy + reach * ry)*HEIGHT) + 1)
        if right <= left or bottom <= top:
            return
        u, v = (x[:, left:right]-cx)/rx, (y[top:bottom]-cy)/ry
        # Off-axis lights acquire a cat-eye shape from the lens barrel.
        px, py = .21*(cx-.5), .31*(cy-.5)
        d = np.maximum(np.hypot(u+px, v+py), np.hypot(u-px, v-py))
        fringe = falloff(d-.945, softness*.71)
        bloom = falloff(d, .70 + softness) + .16*falloff(d, 1.29)
        pupil = smooth((1-d)/softness + .5) * (.74 + .16*d + .074*u - .056*v)
        exposure = .75*pupil + .32*bloom + .12*fringe
        exposure *= smooth((reach-d)*3.3)*brightness
        output[top:bottom, left:right] += rgb(color)*exposure[..., None]

    # Place a few in-focus light clusters against a diffuse background. Keep
    # the arrangement different for each colourway and leave black breathing room.
    anchors = [
        [(.01,.19), (.79,.31), (.26,.59), (.08,.72), (.83,.89)],
        [(.30,.94), (.93,.74), (.58,.68), (.12,.51), (.95,.18)],
        [(.12,.06), (.33,.34), (.9,.53), (.77,.76), (.15,.86)],
    ][version]
    for i, (xx, yy) in enumerate(anchors):
        glow(xx, yy, .28, .84, .16, pal[i])
        for _ in range(18):
            cx, cy = rng.normal(xx, .165), rng.normal(yy, .092)
            size = rng.uniform(.012,.116)
            glow(cx, cy, size, rng.uniform(.16,1.02), rng.uniform(.065,.43), pal[rng.integers(8)])
        for n in range(4):
            cx, cy = rng.normal(xx, .15), rng.normal(yy, .061)
            glow(cx, cy, rng.uniform(.038,.143), rng.uniform(.09,.48), rng.uniform(.38,.92), pal[(i+n) % 8])
    for i, (xx, yy) in enumerate(anchors):
        glow(xx, yy, rng.uniform(.09,.166), rng.uniform(.08,.22), 1.24, pal[(i*2) % 8])

    # Smooth shoulder avoids flat hard-clipped highlights in overlapping discs.
    return 255 * np.tanh(output / 250)


def dew(version):
    """Spherical-cap droplets on a coloured surface, with a broad key light."""
    x, y = coords(WIDTH, HEIGHT)
    z = [y + .27*(x-.5) + .054*np.sin(7*y + x),
         1.04 - .85*y - .38*x + .21*np.sin(3.23*x),
         .36 + .77*np.hypot(x-.24, (y-.63)*1.32) - .31*x][version]
    ramps = [
        ['23198c','4125cc','077eda','02c986','a6e639','ffba21','fc4c4c','b90079'],
        ['360192','7529ec','f51d98','ff4c45','ffad16','48d45d','0ea7cf','143198'],
        ['ff5442','ffad31','1bc793','059beb','295dec','7327de','ff3eaf','fd5318'],
    ]
    values = gradient(z, list(zip(np.linspace(-.08, 1.1, 8), ramps[version])))
    values *= (1 - .32*((x-.54)**2 + (y-.6)**2))[..., None]
    untouched = values.copy()
    rng = np.random.default_rng(913 + version)

    def drop(cx, cy, radius):
        left = max(0, int(cx - 1.9*radius))
        right = min(WIDTH, int(cx + 1.9*radius + 1))
        top = max(0, int(cy - 1.9*radius))
        bottom = min(HEIGHT, int(cy + 1.9*radius + 1))
        ax = (np.arange(left, right, dtype='f') - cx) / radius
        ay = (np.arange(top, bottom, dtype='f')[:,None] - cy) / radius
        ax = ax * rng.uniform(.92,1.07) + ay*rng.uniform(-.08,.08)
        ax = ax + np.sin(ax*3 + ay*2.4) * rng.uniform(.0, .048)
        ay = ay + np.cos(ax*1.1 - ay*3.6) * rng.uniform(.0, .031)
        d = np.hypot(ax, ay)
        u = .84*ax - .54*ay
        v = .54*ax + .84*ay
        width = max(1/radius, .017)
        area = np.s_[top:bottom, left:right]
        shadow = falloff(np.hypot(ax-.10, ay-.155)-.88, .255)
        base = values[area]*(1 - .45*shadow - .14*falloff(d - 1, .061))[..., None]

        # Reverse the background rays gradually towards the edge of the drop.
        height = np.sqrt(saturate(1-d*d))
        bend = radius * (1.58 - 1.47*height)
        sx = np.clip(cx-ax*bend, 0, WIDTH-1).astype(np.int32)
        sy = np.clip(cy-ay*bend, 0, HEIGHT-1).astype(np.int32)
        cap = untouched[sy,sx] * (.92 + .115*v - .34*falloff(d-.91,.103))[...,None]
        cap *= (1 - .34*spot(u,v,0,-.63,.73,.41))[...,None]
        caustic = .58*spot(u,v,.05,.67,.46,.216) + .24*spot(u,v,.02,.81,.61,.085)
        cap = blend(cap, 'ffffef', caustic)
        cap = blend(cap, 'dbffff', .69*falloff(d-.962, .031)*saturate(-v+.03))
        cap = blend(cap, 'eeffff', .21*falloff(d-.735,.138)*saturate(-v))
        glint = spot(u,v,.08,-.55,.27,.128)
        cap = blend(cap, 'ffffff', .64*glint)
        mirror = spot(u,v,.083,-.561,.199,.081) + .96*spot(u,v,-.218,-.555,.064,.041)
        cap = blend(cap, 'ffffff', smooth(2.15*mirror))
        cap = blend(cap, 'e8f9ff', .57*spot(u,v,.41,-.37,.081,.075))
        values[area] = blend(base, cap, smooth(.5+(1-d)/width))

    # Each group gets its own density distribution and a few larger beads.
    beads = []
    for count, lo, hi in [(8, 52, 106), (29, 21, 49), (88, 7, 22), (192, 2.6, 7.5)]:
        for _ in range(count):
            for attempt in range(24):
                cx, cy = rng.uniform(0, WIDTH), rng.uniform(.028*HEIGHT, HEIGHT)
                r = rng.uniform(lo, hi) * [1, .82, 1.17][version]
                if cy < .115*HEIGHT and r > 22:
                    continue
                if all((cx-p)**2+(cy-q)**2 > (1.25*(r+s))**2 for p,q,s in beads):
                    beads.append((cx,cy,r))
                    drop(cx, cy, r)
                    break
    return values


def wallpaper(index):
    x, y = coords(WIDTH, HEIGHT)
    # Render expensive fields in strips to bound peak memory on small Macs.
    if index < 6:
        pixels = np.empty((HEIGHT, WIDTH, 3), dtype='f')
        for row in range(0, HEIGHT, 256):
            tile = y[row:row+256]
            pixels[row:row+256] = (glass if index < 3 else prism)(x, tile, index % 3)
    elif index < 9:
        pixels = bokeh(index-6)
    else:
        pixels = dew(index-9)
    pixels *= (1 - .32 * (1 - smooth((y-.025) / .143)))[..., None]
    return image(pixels, 1701 + index, 1.24)


def around(cx, cy, r, theta):
    return cx + r*cos(theta), cy + r*sin(theta)


def bezier(start, *commands):
    """Path shorthand: a point for a line, three point pairs for a cubic."""
    path = [start]
    for command in commands:
        if len(command) == 2:
            path.append(command)
        else:
            a, b = path[-1]
            c, d, e, f, g, h = command
            for n in range(1, 65):
                t = n / 64
                p = 1 - t
                path.append((p**3*a+3*p*p*t*c+3*p*t*t*e+t**3*g,
                             p**3*b+3*p*p*t*d+3*p*t*t*f+t**3*h))
    return path


def rotate(points, angle, cx=256, cy=256):
    c, s = cos(angle), sin(angle)
    return [(cx+c*(x-cx)-s*(y-cy), cy+s*(x-cx)+c*(y-cy)) for x, y in points]


class Mask:
    """Subpixel vector mask. Icon design units always run from 0 to 512."""
    scale = 6

    def __init__(self):
        self.mask = Image.new('L', (512*self.scale,)*2)
        self.draw = ImageDraw.Draw(self.mask)

    def point(self, pair):
        return tuple(round(v*self.scale) for v in pair)

    def disc(self, x, y, radius, ink=255):
        self.draw.ellipse(self.point((x-radius, y-radius)) + self.point((x+radius, y+radius)), fill=ink)

    def box(self, x1, y1, x2, y2, r, ink=255):
        self.draw.rounded_rectangle(self.point((x1,y1)) + self.point((x2,y2)), round(r*self.scale), fill=ink)

    def polygon(self, points, ink=255):
        self.draw.polygon([self.point(p) for p in points], fill=ink)

    def stroke(self, points, width, ink=255):
        self.draw.line([self.point(p) for p in points], fill=ink, width=round(width*self.scale), joint='curve')
        self.disc(*points[0], width/2, ink)
        self.disc(*points[-1], width/2, ink)

    def composite(self, background, paint='ffffff', shadow=None, angle=0):
        mask = self.mask
        if angle:
            mask = mask.rotate(angle, Image.Resampling.BICUBIC)
        mask = mask.resize(background.size, AA)
        if shadow:
            color, dy, blur, opacity = shadow
            shade = mask.filter(ImageFilter.GaussianBlur(background.width/512*blur))
            shade = shade.point(lambda v: v*opacity)
            offset = round(dy*background.width/512)
            background.paste(bytes_to_rgb(color), (0, offset, background.width, background.height+offset), shade)
        if isinstance(paint, str):
            paint = bytes_to_rgb(paint)
        background.paste(paint, (0,0,*background.size), mask)


def ground(start, end, highlight=None):
    x, y = coords(512,512)
    layer = blend(start,end,saturate(.83*y + .24*x - .04))
    if highlight:
        layer = blend(layer, highlight, .59*spot(x,y,.68,.19,.48,.56))
    return image(layer)


SHADE = ('00072e',6,9,.17)
WHITE = ('ffffff', 'edf7ff')


def phone():
    background = ground('55e756','019541','19cf5a')
    receiver = Mask()
    receiver.polygon(bezier((118,133), (135,117),(156,96,175,96,189,116),
                             (226,175),(234,189,232,199,219,210), (198,229),
                             (189,236,190,245,199,257),(213,276,236,299,255,313),
                             (267,322,276,323,283,314),(302,293),
                             (313,280,323,278,337,286),(396,323),
                             (416,337,416,356,395,377),(379,394),
                             (349,425,269,395,188,314),(107,233,87,164,118,133)))
    receiver.stroke([(140,102), (213,215)], 10, 0)
    receiver.stroke([(297,299), (410,372)], 10, 0)
    receiver.composite(background, ground(*WHITE), SHADE, angle=-4)
    return background


def camera():
    background = ground('343c53','080a11','1b1c2b')
    body = Mask()
    body.box(89,167,423,385,34)
    body.polygon(bezier((151,168), (174,168,172,118,206,118), (304,118),
                         (338,118,336,168,359,168), (359,189),(151,189)))
    body.box(119,133,162,149,8)
    body.disc(256,270,83,0)
    body.disc(256,270,59)
    body.disc(379,206,13,0)
    body.composite(background, ground(*WHITE), SHADE)
    return background


def fitness():
    x, y = coords(512,512)
    base = blend('090622','1b1982', smooth(.89*x+.12*y))
    base = blend(base, '3b27ea', .59*spot(x,y,.89,.64,.45,.81))
    background = image(base)
    for i, (end, a, b) in enumerate([(324,'7220a9','ff4388'), (441,'3138ce','32f9f7'), (362,'34209c','c358ff')]):
        cy = 154 + 102*i
        rod = Mask()
        rod.box(68,cy-36,end,cy+36,36)
        paint = blend(a,b,smooth((512*x+.12*(y*512-cy)-64)/(end-97)))
        paint = blend(paint,'ffffff',.14*falloff(y*512-cy+20,11))
        paint = blend(paint, 'ffffff', .21*spot(x,y,(end-36)/512,cy/512,.043,.043))
        rod.composite(background, image(paint), (b,1,18,.37))
    return background


def gallery():
    background = ground('ffffff','ebeffa')
    palettes = [('26eca8','00ae6f'), ('46cbff','1256ec'), ('ff9143','f84f1c'),
                ('ff5a76','e1155d'), ('ffe346','ffab0a'), ('bb66ff','7732e5')]
    x, y = coords(512,512)
    # One blade spans the outer arc and ends at the aperture's hexagonal rim.
    # The neighbour's leading edge continues the previous blade's inner edge.
    for i,(a,b) in enumerate(palettes):
        theta = i*pi/3 - .16
        blade = Mask()
        pts = bezier((254,196), (416,196), (423,196,426,193,422,186),
                     (401,137,362,102,315,86), (310,84,306,86,303,91),
                     (246,184), (242,191,245,196,254,196))
        blade.polygon(rotate(pts,theta))
        ramp = ((x-.5)*cos(theta)+(y-.5)*sin(theta)) * 2.85 + .04
        blade.composite(background, image(blend(a,b,saturate(ramp))))
    return background


def news():
    background = ground('ff4359','c80025','ef1639')
    paper = Mask()
    paper.box(112,163,231,382,30)
    paper.box(142,193,229,352,7,0)
    paper.box(171,111,405,382,24)
    paper.box(201,141,375,352,6,0)
    paper.box(226,165,350,189,5)
    paper.box(226,211,280,280,5)
    for y in (211,236,261):
        paper.box(297,y,350,y+18,5)
    paper.box(226,302,350,324,5)
    paper.composite(background, ground(*WHITE), SHADE, angle=9)
    return background


def weather():
    x,y = coords(512,512)
    background = image(blend('055ce5','17c4fc',smooth(.2*x+.85*y)))
    rays = Mask()
    for i in range(12):
        theta = i*pi/6
        rays.stroke([around(179,195,r,theta) for r in (87,105)], 14)
    rays.disc(179,195,68)
    paint = blend('fff675','ff9915',saturate(y*2.55 + .32*x - .55))
    rays.composite(background, image(paint), ('ffe880',0,18,.45))
    cloud = Mask()
    cloud.disc(170,320,65)
    cloud.disc(266,278,107)
    cloud.disc(354,310,75)
    cloud.box(170,296,354,385,0)
    paint = blend('ffffff','d1edff',smooth((y+.09*x-.45)*3.14))
    cloud.composite(background, image(paint), ('074390',8,12,.22))
    return background


def settings():
    background = ground('838b9d','373b4a','656b7b')
    gear = Mask()
    gear.disc(256,256,136)
    tooth = bezier((210,134),(218,130,220,125,222,116), (228,89),
                   (229,82,232,80,239,80), (273,80), (280,80,283,82,284,89),
                   (290,116),(292,125,294,130,302,134))
    for i in range(8):
        gear.polygon(rotate(tooth, i*pi/4))
    gear.disc(256,256,77,0)
    gear.composite(background, ground(*WHITE), ('080e2e',7,8,.27))
    return background


def estate():
    background = ground('161250','21122d','4d247a')
    building = Mask()
    building.stroke(bezier((98,369),(98,240),(98,217,102,206,122,190),
                            (239,99),(250,90,262,90,273,99), (390,190),
                            (410,206,414,217,414,240), (414,369)), 28)
    building.stroke([(161,369), (161,246), (256,171), (351,246), (351,369)], 28)
    building.stroke(bezier((221,369), (221,294), (221,246,291,246,291,294), (291,369)), 28)
    building.stroke([(98,369),(161,369)], 28)
    building.stroke([(291,369),(351,369)], 28)
    building.composite(background, ground('ffb985','ff378a','ff669a'), ('ff2d9b',0,15,.33))
    return background


def fruit():
    """Seven citrus segments, a rind, and a pair of fresh leaves."""
    x,y = coords(1024,1024)
    base = blend('04cca3','1545ea',smooth(.23*x+.86*y))
    base = blend(base,'21f288',.79*spot(x,y,.06,-.1,.61,.47))
    base = blend(base,'17abff',.94*spot(x,y,.99,.075,.53,.66))
    base = blend(base,'8826f6',.94*spot(x,y,1.08,.98,.69,.57))
    base = blend(base,'4611ce',.71*spot(x,y,-.06,1.07,.54,.35))
    d = np.hypot(x+.15, y+.25)-1.01
    base = blend(base,'45ffe5',.32*falloff(d, .26)*smooth(.5-d/.007))
    base = blend(base,'f8ffff',.13*falloff(d,.004))
    d = np.hypot(x-1.07,y-1.23)-.727
    base = blend(base,'e859ff',.41*falloff(d,.24)*smooth(.5-d/.006))
    base = blend(base,'e4b3ff',.16*falloff(d,.004))
    base = blend(base,'022095',.33*spot(x,y,.42,.55,.31,.30))
    background = image(base)

    citrus = Mask()
    cx, cy = 251, 291
    citrus.disc(cx,cy,154)
    citrus.disc(cx,cy,133,0)
    # A softened point and a rounded outer corner on each section of pulp.
    lobes = bezier((244,265), (212,193), (208,184,211,179,219,177),
                   (238,171,264,171,283,177), (291,179,294,184,290,193),
                   (258,265), (255,272,247,272,244,265))
    for i in range(7):
        citrus.polygon(rotate(lobes, i*2*pi/7-.12, cx, cy))
    leaves = [bezier((257,115), (283,58,336,47,394,64), (400,66,401,69,397,74),
                     (361,125,315,137,262,123), (257,122,255,119,257,115)),
              bezier((224,117), (194,132,146,112,132,78), (131,74,132,72,137,71),
                     (179,63,211,77,228,110), (230,113,228,116,224,117))]
    for leaf in leaves:
        citrus.polygon(leaf)
    enamel = image(blend('ffffff','e9f7ff',smooth(1.5*y+.27*x-.76)))
    citrus.composite(background,enamel,('002382',5,12,.32))
    return background


def icons():
    for draw_icon in (phone, camera, fitness, gallery, news, weather, settings, estate, fruit):
        output = DEST / ('FruitIcon.png' if draw_icon is fruit else draw_icon.__name__ + '.png')
        draw_icon().save(output)
        print(output.name, flush=True)


def main():
    DEST.mkdir(parents=True, exist_ok=True)
    icons()
    for index in range(12):
        output = DEST / f'wall{index:02d}.jpg'
        wallpaper(index).save(output, quality=96, optimize=True, subsampling=0)
        print(output.name, flush=True)


if __name__ == '__main__':
    main()
