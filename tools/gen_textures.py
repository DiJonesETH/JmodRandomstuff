#!/usr/bin/env python3
"""Paints every CAGM texture and writes VTF + VMT files (numpy + Pillow >= 11).

usage: python3 tools/gen_textures.py [--png DIR]    --png also dumps PNGs for the offline preview
"""
import io, os, struct, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "materials", "models", "jmod_cagm")
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
MONO = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"
rng = np.random.default_rng(7)


# ---------------------------------------------------------------- VTF
def dxt1(img):
    buf = io.BytesIO()
    img.convert("RGB").save(buf, "DDS", pixel_format="DXT1")
    return buf.getvalue()[128:]


def write_vtf(path, img):
    """VTF 7.2, DXT1, full mip chain, 16x16 DXT1 thumbnail"""
    w, h = img.size
    mips, m = [], img.convert("RGB")
    while True:
        # DXT works on 4x4 blocks: pad tiny mips
        p = m if min(m.size) >= 4 else m.resize((max(4, m.size[0]), max(4, m.size[1])), Image.NEAREST)
        mips.append(dxt1(p))
        if m.size == (1, 1):
            break
        m = m.resize((max(1, m.size[0] // 2), max(1, m.size[1] // 2)), Image.BOX)
    refl = (np.asarray(img.convert("RGB")).reshape(-1, 3).mean(0) / 255) ** 2.2
    flags = 0x10  # anisotropic
    head = struct.pack("<4s2II2HI2H4x3f4xfIBIBBH", b"VTF\0", 7, 2, 80, w, h, flags, 1, 0,
                       *[float(x) for x in refl], 1.0, 13, len(mips), 13, 16, 16, 1)
    head += b"\0" * (80 - len(head))
    with open(path, "wb") as f:
        f.write(head)
        f.write(dxt1(img.convert("RGB").resize((16, 16), Image.BOX)))
        for d in reversed(mips):
            f.write(d)


# ---------------------------------------------------------------- noise helpers (all tileable)
def noise(n, cells):
    g = rng.random((cells, cells))
    g = np.pad(g, ((0, 1), (0, 1)), mode="wrap")
    t = np.arange(n) * cells / n
    i, f = t.astype(int), t % 1
    f = f * f * (3 - 2 * f)
    a = g[i][:, i] * (1 - f)[None] + g[i][:, i + 1] * f[None]
    b = g[i + 1][:, i] * (1 - f)[None] + g[i + 1][:, i + 1] * f[None]
    return a * (1 - f)[:, None] + b * f[:, None]


def fbm(n, cells=4, octaves=6):
    out, amp, tot = 0, 1, 0
    for o in range(octaves):
        if cells * 2 ** o > n:
            break
        out = out + noise(n, cells * 2 ** o) * amp
        tot += amp
        amp *= .55
    return out / tot


def finish(rgb):
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8))


def scratches(n, count, length=60):
    im = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(im)
    for _ in range(count):
        x, y = rng.random(2) * n
        a, l = rng.random() * np.pi * 2, rng.random() * length + 5
        dx, dy = np.cos(a) * l, np.sin(a) * l
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                d.line((x + ox, y + oy, x + dx + ox, y + dy + oy), fill=int(60 + rng.random() * 160))
    return np.asarray(im, float) / 255


def paint(color, metal=(120, 120, 118), wear=.5, seams=True, n=512):
    base = np.array(color, float)
    img = np.ones((n, n, 3)) * base
    img *= (.88 + .24 * fbm(n, 3))[..., None]          # uneven fading
    img *= (.97 + .06 * rng.random((n, n)))[..., None]  # orange peel
    dirt = np.clip((fbm(n, 5) - .52) * 5, 0, 1)
    img = img * (1 - .35 * dirt[..., None]) + np.array([42, 36, 28.]) * .35 * dirt[..., None]
    if seams:
        for p in (n // 2,):
            img[p - 1:p + 1] *= .55
            img[p + 1:p + 2] *= 1.18
            img[:, p - 1:p + 1] *= .55
            img[:, p + 1:p + 2] *= 1.18
        yy, xx = np.mgrid[0:n, 0:n]
        for k in range(8):
            for cx, cy in ((k * n / 8 + n / 16, n / 2 - 14), (n / 2 - 14, k * n / 8 + n / 16)):
                r = np.hypot(xx - cx, yy - cy)
                img[r < 5] *= .72
                img[r < 3.4] *= 1.45
    chip = np.clip((fbm(n, 9, 5) - (.80 - .13 * wear)) * 30, 0, 1) + scratches(n, int(70 * wear)) * .5
    chip = np.clip(chip, 0, 1)[..., None]
    return finish(img * (1 - chip) + np.array(metal, float) * chip)


def brushed(color, contrast, n=512):
    line = rng.random((n, 1)) * .6 + rng.random((n, n)) * .4
    k = np.array([.1, .2, .4, .2, .1])
    line = sum(np.roll(line, i - 2, 1) * k[i] for i in range(5))
    img = np.ones((n, n, 3)) * np.array(color, float)
    img *= (1 - contrast / 2 + contrast * line)[..., None]
    img *= (.85 + .3 * fbm(n, 3))[..., None]
    img += scratches(n, 90)[..., None] * 38
    return finish(img)


def rubber(n=256):
    img = np.ones((n, n, 3)) * np.array([30, 30, 32.])
    img *= (.8 + .4 * fbm(n, 6))[..., None]
    img[::16] *= .6
    img[1::16] *= 1.3
    return finish(img + rng.random((n, n, 1)) * 6)


def lens(inner, outer, n=256):
    """planar projected on small spheres, so keep it close to uniform with soft coating bands"""
    f = fbm(n, 2, 3)[..., None]
    img = np.array(inner, float) * (1 - f) + np.array(outer, float) * f
    return finish(img)


# ---------------------------------------------------------------- decals
def fit(draw, box, text, color, font=FONT, spacing=0):
    x, y, w, h = box
    size = int(h)
    while size > 6:
        f = ImageFont.truetype(font, size)
        b = draw.textbbox((0, 0), text, font=f)
        if b[2] - b[0] <= w and b[3] - b[1] <= h:
            break
        size -= 1
    draw.text((x + (w - (b[2] - b[0])) / 2 - b[0], y + (h - (b[3] - b[1])) / 2 - b[1]), text, font=f, fill=color)


def decals(n=2048):
    im = Image.new("RGB", (n, n), (60, 60, 60))
    d = ImageDraw.Draw(im)
    R = lambda x, y, w, h: tuple(int(v * n) for v in (x, y, w, h))
    olive, gray, white, dark = (74, 80, 52), (104, 108, 110), (196, 197, 192), (38, 40, 42)
    yellow, red, black = (222, 178, 32), (176, 38, 30), (22, 22, 22)

    def rect(r, col):
        d.rectangle((r[0], r[1], r[0] + r[2] - 1, r[1] + r[3] - 1), fill=col)

    def stripes(r, a, b, step):
        t = Image.new("RGB", (r[2], r[3]), a)
        td = ImageDraw.Draw(t)
        for x in range(-r[3], r[2] + r[3], step * 2):
            td.polygon([(x, r[3]), (x + step, r[3]), (x + step + r[3], 0), (x + r[3], 0)], fill=b)
        im.paste(t, (r[0], r[1]))

    def label(r, bg, fg, big, small, accent):
        x, y, w, h = r
        rect(r, bg)
        d.rectangle((x + 14, y + 14, x + w - 15, y + h - 15), outline=fg, width=6)
        d.rectangle((x + 34, y + 34, x + 120, y + h - 35), fill=accent)
        fit(d, (x + 44, y + 70, 66, h - 140), big[0], bg)
        fit(d, (x + 150, y + 38, w - 200, h * .5), big[1], fg)
        fit(d, (x + 150, y + h * .64, w - 200, h * .18), small, fg, MONO)

    label(R(0, 0, .5, .125), olive, (222, 214, 170), ("G", "CAGM-G  GNSS"), "CORRECTION AND GLIDING MODULE  P/N JI-7701", yellow)
    label(R(.5, 0, .5, .125), gray, (24, 26, 28), ("T", "CAGM-T  TV/IR"), "SEEKER COOLANT N2   DO NOT TOUCH OPTICS", (200, 90, 30))
    label(R(0, .125, .5, .125), white, (28, 30, 34), ("S", "CAGM-S  SARH"), "SEMI-ACTIVE RADAR HOMING   NO STEP", red)
    label(R(.5, .125, .5, .125), white, red, ("!", "HIGH-ENERGY MOTOR"), "EXPLOSIVE 1.3   KEEP CLEAR OF NOZZLE", yellow)
    stripes(R(0, .25, .5, .0625), yellow, black, 64)
    stripes(R(0, .3125, .5, .0625), yellow, yellow, 64)
    label2 = [(R(.5, .25, .25, .125), gray, black, "RWR", "360 deg  2-18 GHz"), (R(.75, .25, .25, .125), olive, (222, 214, 170), "CHAFF/FLARE", "DISPENSER  18 TUBES")]
    for r, bg, fg, a, b in label2:
        rect(r, bg)
        d.rectangle((r[0] + 12, r[1] + 12, r[0] + r[2] - 13, r[1] + r[3] - 13), outline=fg, width=5)
        fit(d, (r[0] + 34, r[1] + 40, r[2] - 68, r[3] * .45), a, fg)
        fit(d, (r[0] + 34, r[1] + r[3] * .66, r[2] - 68, r[3] * .16), b, fg, MONO)
    # vent
    r = R(0, .375, .25, .125)
    rect(r, dark)
    for i in range(8):
        y = r[1] + 20 + i * 28
        d.rounded_rectangle((r[0] + 24, y, r[0] + r[2] - 24, y + 16), 8, fill=(9, 9, 10))
        d.line((r[0] + 30, y + 17, r[0] + r[2] - 30, y + 17), fill=(92, 94, 96), width=2)
    # connectors
    r = R(.25, .375, .25, .125)
    rect(r, dark)
    d.rectangle((r[0] + 6, r[1] + 6, r[0] + r[2] - 7, r[1] + r[3] - 7), outline=(80, 82, 84), width=4)
    for i, col in enumerate(((150, 150, 146), (150, 150, 146), (166, 130, 50))):
        cx, cy, q = r[0] + 95 + i * 160, r[1] + 105, 62
        d.ellipse((cx - q, cy - q, cx + q, cy + q), fill=col)
        d.ellipse((cx - q + 14, cy - q + 14, cx + q - 14, cy + q - 14), fill=(16, 16, 18))
        for a in range(8):
            px, py = cx + 28 * np.cos(a * np.pi / 4), cy + 28 * np.sin(a * np.pi / 4)
            d.ellipse((px - 5, py - 5, px + 5, py + 5), fill=(196, 160, 70))
        fit(d, (cx - 60, r[1] + 190, 120, 34), ("PWR", "DATA", "ARM")[i], (210, 210, 200))
    # keyboard
    r = R(.5, .375, .5, .25)
    rect(r, (32, 33, 35))
    rows = ["1234567890-=", "QWERTYUIOP[]", "ASDFGHJKL;'<", "ZXCVBNM,./^>"]
    kw, kh = 66, 78
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            x, y = r[0] + 26 + i * (kw + 4), r[1] + 26 + j * (kh + 6)
            d.rounded_rectangle((x, y, x + kw - 4, y + kh - 6), 9, fill=(64, 66, 68))
            d.rounded_rectangle((x + 4, y + 2, x + kw - 8, y + kh - 16), 8, fill=(84, 86, 88))
            fit(d, (x + 16, y + 14, 30, 34), ch, (222, 224, 220))
    y = r[1] + 26 + 4 * (kh + 6)
    d.rounded_rectangle((r[0] + 170, y, r[0] + 600, y + 72), 9, fill=(84, 86, 88))
    for i, col in enumerate(((176, 38, 30), (222, 178, 32), (60, 140, 60))):
        d.rounded_rectangle((r[0] + 876, r[1] + 30 + i * 96, r[0] + 1000, r[1] + 110 + i * 96), 12, fill=col)
        fit(d, (r[0] + 890, r[1] + 48 + i * 96, 96, 44), ("ABORT", "ARM", "SEND")[i], (240, 240, 235))
    d.ellipse((r[0] + 884, r[1] + 340, r[0] + 992, r[1] + 448), fill=(150, 36, 30), outline=(20, 20, 20), width=8)
    # spare tube array
    r = R(0, .5, .5, .25)
    rect(r, dark)
    for i in range(6):
        for j in range(3):
            cx, cy = r[0] + 90 + i * 168, r[1] + 90 + j * 166
            d.ellipse((cx - 66, cy - 66, cx + 66, cy + 66), fill=(150, 152, 150))
            d.ellipse((cx - 54, cy - 54, cx + 54, cy + 54), fill=red if i < 3 else (176, 178, 180))
    # console plates
    for r, bg, fg, a, b in ((R(.5, .625, .5, .125), olive, (222, 214, 170), "GNSS MISSION TERMINAL", "JACKARUNDA INDUSTRIES   TARGETING / UPLOAD"),
                            (R(.5, .75, .5, .125), gray, black, "SARH FIRE CONTROL RADAR", "WARNING: RF RADIATION   KEEP CLEAR OF ANTENNA")):
        rect(r, bg)
        fit(d, (r[0] + 40, r[1] + 40, r[2] - 80, r[3] * .42), a, fg)
        fit(d, (r[0] + 40, r[1] + r[3] * .64, r[2] - 80, r[3] * .16), b, fg, MONO)
    # screen bezel with a dark tube
    r = R(0, .75, .5, .25)
    rect(r, (46, 47, 49))
    d.rounded_rectangle((r[0] + 34, r[1] + 24, r[0] + r[2] - 35, r[1] + r[3] - 25), 22, fill=(8, 14, 11), outline=(20, 20, 21), width=8)
    for cx in (16, r[2] - 17):
        for cy in (16, r[3] - 17):
            d.ellipse((r[0] + cx - 9, r[1] + cy - 9, r[0] + cx + 9, r[1] + cy + 9), fill=(150, 150, 146))
    # forward arrow
    r = R(.5, .875, .25, .125)
    rect(r, dark)
    d.polygon([(r[0] + 40, r[1] + 128), (r[0] + 170, r[1] + 40), (r[0] + 170, r[1] + 96), (r[0] + 470, r[1] + 96),
               (r[0] + 470, r[1] + 160), (r[0] + 170, r[1] + 160), (r[0] + 170, r[1] + 216)], fill=yellow)
    fit(d, (r[0] + 180, r[1] + 104, 280, 48), "FORWARD", black)
    r = R(.75, .875, .25, .125)
    rect(r, (170, 172, 168))
    for i, t in enumerate(("MFR  JACKARUNDA IND.", "LOT  8841-C", "INSP  2/27", "MASS  24 KG")):
        fit(d, (r[0] + 24, r[1] + 20 + i * 56, r[2] - 48, 40), t, black, MONO)
    # grime
    a = np.asarray(im, float)
    a *= (.86 + .22 * fbm(n, 6))[..., None]
    ch = np.clip((fbm(n, 24, 5) - .74) * 22, 0, 1)[..., None] * .6
    return finish(a * (1 - ch) + np.array([112, 112, 108.]) * ch).resize((1024, 1024), Image.LANCZOS)




def decals2(n=2048):
    im = Image.new("RGB", (n, n), (60, 60, 60))
    d = ImageDraw.Draw(im)
    R = lambda x, y, w, h: tuple(int(v * n) for v in (x, y, w, h))
    olive, gray, white, tan = (74, 80, 52), (104, 108, 110), (196, 197, 192), (150, 132, 94)
    yellow, red, black, cream = (222, 178, 32), (176, 38, 30), (22, 22, 22), (222, 214, 170)

    def plate(r, bg, fg, big, small, frame=True):
        x, y, w, h = r
        d.rectangle((x, y, x + w - 1, y + h - 1), fill=bg)
        if frame:
            d.rectangle((x + 12, y + 12, x + w - 13, y + h - 13), outline=fg, width=5)
        fit(d, (x + 40, y + h * .16, w - 80, h * .46), big, fg)
        fit(d, (x + 40, y + h * .68, w - 80, h * .16), small, fg, MONO)

    plate(R(0, 0, .5, .125), tan, black, "CAGM-L  LASER", "SEMI-ACTIVE LASER HOMING   1064 nm")
    plate(R(.5, 0, .5, .125), tan, black, "IR SEARCH AND TRACK", "PASSIVE SENSOR   DO NOT TOUCH OPTICS", False)
    plate(R(0, .125, .5, .125), gray, black, "TV/IR WEAPON CONTROL", "LIVE VIDEO LINK   OPERATOR IN THE LOOP", False)
    plate(R(.5, .125, .25, .125), olive, cream, "IRCM", "EYE HAZARD")
    plate(R(.75, .125, .25, .125), olive, cream, "IR SMOKE", "3 x MULTISPECTRAL")
    for r, t, col in ((R(0, .25, .5, .0625), "JMOD HE-S  SARH", (62, 78, 30)), (R(.5, .25, .5, .0625), "JMOD HE-A  ARH", (150, 60, 24)),
                      (R(0, .3125, .5, .0625), "JMOD HE-T  IR", red)):
        d.rectangle((r[0], r[1], r[0] + r[2] - 1, r[1] + r[3] - 1), fill=white)
        d.rectangle((r[0], r[1], r[0] + 60, r[1] + r[3] - 1), fill=col)
        fit(d, (r[0] + 90, r[1] + 14, r[2] - 110, r[3] - 28), t, col)
    r = R(.5, .3125, .5, .0625)
    d.rectangle((r[0], r[1], r[0] + r[2] - 1, r[1] + r[3] - 1), fill=yellow)
    fit(d, (r[0] + 30, r[1] + 16, r[2] - 60, r[3] - 32), "DANGER  INVISIBLE LASER", black)
    for r, t, bg, fg in ((R(0, .375, .5, .0625), "RAMJET  EZ FUEL ONLY", yellow, black), (R(.5, .375, .5, .0625), "500 cc  4-STROKE", cream, red),
                         (R(0, .4375, .5, .0625), "TURBOJET  KEEP CLEAR", white, red), (R(.5, .4375, .5, .0625), "ROCKET LAUNCHER  4x HE", olive, cream)):
        d.rectangle((r[0], r[1], r[0] + r[2] - 1, r[1] + r[3] - 1), fill=bg)
        fit(d, (r[0] + 30, r[1] + 16, r[2] - 60, r[3] - 32), t, fg)
    r = R(0, .5, .5, .0625)
    d.rectangle((r[0], r[1], r[0] + r[2] - 1, r[1] + r[3] - 1), fill=olive)
    fit(d, (r[0] + 30, r[1] + 16, r[2] - 60, r[3] - 32), "EZ MANPAD  HE-T IR", cream)
    plate(R(.5, .5, .5, .125), tan, black, "PHASED ARRAY RADAR", "AREA SURVEILLANCE   HIGH POWER RF   KEEP OUT", False)
    a = np.asarray(im, float) * (.88 + .2 * fbm(n, 6))[..., None]
    ch = np.clip((fbm(n, 24, 5) - .74) * 22, 0, 1)[..., None] * .5
    return finish(a * (1 - ch) + np.array([112, 112, 108.]) * ch).resize((1024, 1024), Image.LANCZOS)


def leather(color, n=256):
    img = np.ones((n, n, 3)) * np.array(color, float)
    grain = fbm(n, 32, 3)
    img *= (.72 + .5 * grain)[..., None]
    img *= (.85 + .3 * fbm(n, 4))[..., None]
    yy, xx = np.mgrid[0:n, 0:n]
    img[(yy % 64 < 2) & (xx % 8 < 5)] *= 1.9  # stitches
    return finish(img)


def cloth(colors, n=256):
    pick = fbm(n, 4, 4)
    img = np.ones((n, n, 3)) * np.array(colors[0], float)
    img[pick > .47] = colors[1]
    img[fbm(n, 5, 4) > .56] = colors[2]
    yy, xx = np.mgrid[0:n, 0:n]
    img *= (.86 + .1 * (xx % 4 < 2) + .1 * (yy % 4 < 2))[..., None]  # weave
    return finish(img * (.85 + .3 * fbm(n, 3))[..., None])


TEX = {
    # name: (image factory, envmap tint, contrast)
    "paint_olive": (lambda: paint((80, 87, 55), wear=.6), .035),
    "paint_gray": (lambda: paint((112, 117, 120), wear=.5), .05),
    "paint_white": (lambda: paint((198, 199, 194), (118, 118, 116), .5), .05),
    "paint_red": (lambda: paint((158, 40, 30), wear=.6, seams=False), .05),
    "metal_dark": (lambda: brushed((58, 60, 63), .35), .09),
    "metal_bare": (lambda: brushed((150, 152, 153), .3), .28),
    "scorched": (lambda: brushed((40, 32, 27), .5, 256), .02),
    "rubber": (rubber, .01),
    "radome": (lambda: paint((206, 196, 168), (150, 140, 116), .15, False, 256), .03),
    "glass": (lambda: lens((14, 22, 46), (62, 34, 92)), .75),
    "glass_ir": (lambda: lens((70, 44, 14), (120, 66, 20)), .7),
    "decals": (decals, .03),
    # added later, kept last so that the noise of the older textures does not change
    "decals2": (decals2, .03),
    "paint_tan": (lambda: paint((156, 138, 100), wear=.55), .035),
    "rust": (lambda: paint((132, 66, 30), wear=.3, seams=False, n=256), .02),
    "ceramic": (lambda: paint((96, 100, 104), (130, 130, 130), .2, False, 256), .06),
    "glass_red": (lambda: lens((58, 8, 14), (110, 22, 26)), .7),
    "glove": (lambda: leather((52, 50, 46)), .012),
    "cloth": (lambda: cloth([(86, 90, 62), (66, 70, 46), (104, 98, 74)]), .004),
}

VMT = '''"VertexLitGeneric"
{{
	"$basetexture"	"models/jmod_cagm/{n}"
	"$surfaceprop"	"metal"
	"$model"	"1"
	"$nocull"	"1"
	"$envmap"	"env_cubemap"
	"$envmaptint"	"[ {t} {t} {t} ]"
	"$envmapcontrast"	"{c}"
}}
'''

if __name__ == "__main__":
    png = sys.argv[sys.argv.index("--png") + 1] if "--png" in sys.argv else None
    os.makedirs(OUT, exist_ok=True)
    for name, (make, tint) in TEX.items():
        img = make()
        write_vtf(os.path.join(OUT, name + ".vtf"), img)
        with open(os.path.join(OUT, name + ".vmt"), "w") as f:
            f.write(VMT.format(n=name, t=tint, c=.3 if tint > .2 else .8))
        if png:
            os.makedirs(png, exist_ok=True)
            img.save(os.path.join(png, name + ".png"))
        print(name, img.size)
