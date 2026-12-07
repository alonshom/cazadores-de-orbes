"""
Compone el ÍCONO y las MINIATURAS del juego a partir de CAPTURAS REALES de Studio.

Uso (en la carpeta del proyecto):
    python tools/marketing/componer.py

Lee las capturas de  marketing/capturas/  y deja las imágenes listas en  marketing/listas/:
    icono.png               512 x 512   (Creator Hub > Ícono)
    miniatura_1..5.png     1920 x 1080  (Creator Hub > Miniaturas)

Capturas que espera (PNG o JPG, cuanto más grandes mejor, sin la interfaz del juego):
    icono        jugador con sus mascotas más llamativas (aureolas, alas de luz) y orbes alrededor
    islas        vista aérea de varias islas flotantes con cascadas, puentes y el cielo
    mascotas     primer plano de mascotas Legendaria / Mítica / Secreta juntas
    huevo        el momento de abrir un huevo (aquí SÍ se ve la tarjeta de la mascota)
    arena        jugadores peleando en la arena
    orbes        jugador recogiendo muchos orbes en una isla
Si falta alguna, esa imagen se salta.

Solo usa Pillow (pip install pillow). No cambia la captura: solo recorta,
da un poco más de color/contraste y agrega textos con borde, viñeta y brillo.
"""

import os
import sys
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
IN_DIR = os.path.join(ROOT, "marketing", "capturas")
OUT_DIR = os.path.join(ROOT, "marketing", "listas")

FONTS = [
    "C:/Windows/Fonts/ariblk.ttf",  # Arial Black
    "C:/Windows/Fonts/impact.ttf",
    "C:/Windows/Fonts/arialbd.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
]

YELLOW = [(255, 250, 170), (255, 205, 40), (255, 140, 0)]
PINK = [(255, 235, 250), (255, 120, 210), (200, 60, 255)]
CYAN = [(235, 255, 255), (90, 220, 255), (40, 110, 255)]
GREEN = [(240, 255, 200), (120, 240, 90), (20, 170, 80)]
RED = [(255, 240, 200), (255, 130, 60), (230, 30, 60)]

SPECS = [
    # archivo, título, subtítulo, colores
    ("islas", "¡ISLAS FLOTANTES!", "8 mundos mágicos por descubrir", CYAN),
    ("mascotas", "¡MASCOTAS LEGENDARIAS!", "Aureolas, alas de luz y ¡SECRETAS arcoíris!", PINK),
    ("huevo", "¡ABRE HUEVOS!", "¿Te saldrá la SECRETA?", YELLOW),
    ("arena", "¡PELEA EN LA ARENA!", "1 vs 1 y 2 vs 2 por orbes", RED),
    ("orbes", "¡ATRAPA ORBES!", "Vende, mejora y hazte el más rico", GREEN),
]
TITLE = "CAZADORES DE ORBES"


def font(size):
    for f in FONTS:
        if os.path.exists(f):
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


def find(name):
    for ext in (".png", ".jpg", ".jpeg", ".webp"):
        p = os.path.join(IN_DIR, name + ext)
        if os.path.exists(p):
            return p
    return None


def cover(img, w, h, focus=(0.5, 0.5)):
    """Recorta y escala para llenar w x h sin deformar."""
    sw, sh = img.size
    k = max(w / sw, h / sh)
    img = img.resize((max(w, round(sw * k)), max(h, round(sh * k))), Image.LANCZOS)
    sw, sh = img.size
    x = int((sw - w) * focus[0])
    y = int((sh - h) * focus[1])
    return img.crop((x, y, x + w, y + h))


def punch(img):
    img = ImageEnhance.Color(img).enhance(1.18)
    img = ImageEnhance.Contrast(img).enhance(1.08)
    return ImageEnhance.Sharpness(img).enhance(1.3)


def vignette(img, strength=0.55):
    w, h = img.size
    mask = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(mask)
    d.ellipse((-w * 0.25, -h * 0.25, w * 1.25, h * 1.25), fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(min(w, h) * 0.18))
    dark = Image.new("RGB", (w, h), (10, 5, 30))
    return Image.composite(img, Image.blend(img, dark, strength), mask)


def band(img, top=True, height=0.32, alpha=170):
    """Degradado oscuro arriba o abajo para que el texto se lea."""
    w, h = img.size
    grad = Image.new("L", (1, 256))
    for y in range(256):
        grad.putpixel((0, y), int(alpha * (1 - y / 255) ** 1.6))
    grad = grad.resize((w, int(h * height)))
    if not top:
        grad = grad.transpose(Image.FLIP_TOP_BOTTOM)
    layer = Image.new("RGB", grad.size, (15, 5, 35))
    base = img.copy()
    base.paste(layer, (0, 0 if top else h - grad.size[1]), grad)
    return base


def gradient_text(text, size, colors, stroke, rotate=0):
    """Texto con relleno degradado, borde grueso oscuro, sombra y brillo."""
    f = font(size)
    pad = stroke * 3 + size // 4
    dummy = ImageDraw.Draw(Image.new("L", (1, 1)))
    l, t, r, b = dummy.textbbox((0, 0), text, font=f, stroke_width=stroke)
    w, h = r - l + pad * 2, b - t + pad * 2
    org = (pad - l, pad - t)

    # sombra
    shadow = Image.new("L", (w, h), 0)
    ImageDraw.Draw(shadow).text((org[0] + stroke * 0.6, org[1] + stroke * 1.1), text, font=f, fill=255, stroke_width=stroke)
    shadow = shadow.filter(ImageFilter.GaussianBlur(stroke * 0.5))
    # borde
    outline = Image.new("L", (w, h), 0)
    ImageDraw.Draw(outline).text(org, text, font=f, fill=255, stroke_width=stroke)
    # relleno
    fill = Image.new("L", (w, h), 0)
    ImageDraw.Draw(fill).text(org, text, font=f, fill=255)
    # degradado vertical de colores
    grad = Image.new("RGB", (1, h))
    n = len(colors) - 1
    for y in range(h):
        u = min(1, max(0, (y - org[1] - size * 0.05) / (size * 1.0)))
        i = min(n - 1, int(u * n))
        k = u * n - i
        c0, c1 = colors[i], colors[i + 1]
        grad.putpixel((0, y), tuple(int(c0[j] + (c1[j] - c0[j]) * k) for j in range(3)))
    grad = grad.resize((w, h))

    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    out.paste((0, 0, 0, 150), (0, 0), shadow)
    out.paste((25, 10, 45, 255), (0, 0), outline)
    out.paste(grad, (0, 0), fill)
    # brillo blanco en la parte de arriba de las letras
    shine = Image.new("L", (w, h), 0)
    ImageDraw.Draw(shine).rectangle((0, 0, w, org[1] + size * 0.38), fill=70)
    shine = Image.composite(shine, Image.new("L", (w, h), 0), fill)
    out.paste((255, 255, 255, 255), (0, 0), shine)
    if rotate:
        out = out.rotate(rotate, resample=Image.BICUBIC, expand=True)
    return out


def glow_behind(base, layer, pos, color, radius):
    a = layer.split()[3].filter(ImageFilter.GaussianBlur(radius))
    a = a.point(lambda v: min(255, int(v * 1.6)))
    g = Image.new("RGBA", layer.size, color + (0,))
    g.putalpha(a)
    base.alpha_composite(g, pos)


def place(base, layer, cx, cy, glow=None):
    x, y = int(cx - layer.size[0] / 2), int(cy - layer.size[1] / 2)
    if glow:
        glow_behind(base, layer, (x, y), glow, 18)
    base.alpha_composite(layer, (x, y))


def fit(layer, max_w):
    if layer.size[0] <= max_w:
        return layer
    k = max_w / layer.size[0]
    return layer.resize((int(layer.size[0] * k), int(layer.size[1] * k)), Image.LANCZOS)


def thumbnail(src, title, sub, colors, out):
    W, H = 1920, 1080
    img = punch(cover(Image.open(src).convert("RGB"), W, H))
    img = vignette(img, 0.45)
    img = band(img, top=True, height=0.36, alpha=175)
    img = band(img, top=False, height=0.22, alpha=150)
    base = img.convert("RGBA")
    t = fit(gradient_text(title, 150, colors, 16, rotate=2), W - 120)
    place(base, t, W / 2, 150, glow=colors[1])
    s = fit(gradient_text(sub, 66, [(255, 255, 255), (255, 255, 255), (235, 235, 255)], 9), W - 200)
    place(base, s, W / 2, 150 + t.size[1] / 2 + 50)
    logo = gradient_text(TITLE, 54, YELLOW, 8)
    place(base, logo, W - logo.size[0] / 2 - 30, H - logo.size[1] / 2 - 18)
    base.convert("RGB").save(out, optimize=True)


def icon(src, out):
    S = 512
    img = punch(cover(Image.open(src).convert("RGB"), S, S, (0.5, 0.45)))
    img = vignette(img, 0.5)
    img = band(img, top=False, height=0.38, alpha=190)
    base = img.convert("RGBA")
    l1 = fit(gradient_text("CAZADORES", 74, YELLOW, 9, rotate=3), S - 30)
    l2 = fit(gradient_text("DE ORBES", 74, CYAN, 9, rotate=3), S - 60)
    place(base, l1, S / 2, S - 118, glow=(255, 190, 40))
    place(base, l2, S / 2, S - 52, glow=(60, 180, 255))
    base.convert("RGB").save(out, optimize=True)


def main():
    if not os.path.isdir(IN_DIR):
        os.makedirs(IN_DIR)
        print("Pon las capturas en", IN_DIR)
        return 1
    os.makedirs(OUT_DIR, exist_ok=True)
    made = []
    src = find("icono")
    if src:
        icon(src, os.path.join(OUT_DIR, "icono.png"))
        made.append("icono.png")
    n = 0
    for name, title, sub, colors in SPECS:
        src = find(name)
        if not src:
            print("(falta la captura '%s': se salta)" % name)
            continue
        n += 1
        fname = "miniatura_%d_%s.png" % (n, name)
        thumbnail(src, title, sub, colors, os.path.join(OUT_DIR, fname))
        made.append(fname)
    print("Listas en", OUT_DIR, ":", ", ".join(made) if made else "(ninguna)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
