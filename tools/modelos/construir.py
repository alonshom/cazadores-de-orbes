"""
Construye los modelos del piloto: Dragoncito y Huevo Pradera.
Uso:  python3 construir.py <carpeta_salida>
"""
import json
import math
import random
import sys
import os

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from voxlib import Model, VoxelModel, shade, hexc  # noqa: E402

OUT = sys.argv[1] if len(sys.argv) > 1 else "salida"
os.makedirs(OUT, exist_ok=True)


# ===================================================================== DRAGONCITO
def dragoncito():
    rng = random.Random(7)
    GREEN = hexc("4cc25a")
    DARK = shade(GREEN, -0.28)
    LIGHT = shade(GREEN, 0.22)
    BELLY = hexc("ffe27a")
    HORN = hexc("fff2d6")
    SPIKE = hexc("ffb43b")
    WING = hexc("9fe7a0")
    EYE = (24, 26, 34)

    def scales(c):
        # escamas: pixeles oscuros sueltos en patrón de ladrillo
        for y in range(1, c.h - 1, 3):
            for x in range(1 + (y // 3) % 2 * 2, c.w - 1, 4):
                if rng.random() < 0.75:
                    c.px(x, y, shade(c.get(x, y), -0.16))
                    c.px(x + 1, y, shade(c.get(x + 1, y), -0.08))

    def belly_stripes(c):
        for y in range(0, c.h):
            if y % 3 == 2:
                for x in range(c.w):
                    c.px(x, y, shade(c.get(x, y), -0.15))

    def belly_under(c):
        # franja amarilla en el centro de la panza (cara de abajo)
        m = c.w // 4
        for y in range(c.h):
            for x in range(m, c.w - m):
                col = shade(BELLY, -0.12 if y % 3 == 2 else 0)
                c.px(x, y, shade(col, -0.18))

    def claws(c):
        # garras color hueso en el borde delantero (cara de arriba del pie: v=0 es el frente? en py, v va hacia +z => fila 0 = frente)
        for x in range(1, c.w - 1, 2):
            c.px(x, 0, HORN)

    def claws_front(c):
        for x in range(0, c.w, 2):
            c.px(x, c.h - 1, HORN)
            c.px(x, c.h - 2, HORN)

    def nostrils(c):
        cx = c.w // 2
        c.px(cx - 3, 2, shade(GREEN, -0.55))
        c.px(cx + 2, 2, shade(GREEN, -0.55))
        # boca sonriente
        y = c.h - 3
        for x in range(2, c.w - 2):
            c.px(x, y, shade(LIGHT, -0.45))
        c.px(1, y - 1, shade(LIGHT, -0.45))
        c.px(c.w - 2, y - 1, shade(LIGHT, -0.45))

    def eye(c):
        c.rect(0, 0, c.w, c.h, EYE)
        c.px(c.w - 2, 1, (255, 255, 255))
        c.px(c.w - 3, 1, (255, 255, 255))
        c.px(c.w - 2, 2, (255, 255, 255))
        c.px(1, c.h - 2, (90, 110, 160))

    def blush(c):
        c.rect(0, 0, c.w, c.h, (255, 150, 170))

    def veins(c):
        for x in range(0, c.w, 5):
            for y in range(c.h):
                c.px(x, y, shade(WING, -0.25))

    m = Model("Dragoncito", seed=3)
    # --- cuerpo (raíz)
    body = m.part("Cuerpo", (0, 1.0, 0))
    body.box((1.0, 0.85, 1.45), (0, 1.05, 0.05), GREEN, paint={"py": scales, "px": scales, "nx": scales, "ny": belly_under})
    body.box((0.78, 0.62, 0.22), (0, 0.98, -0.72), BELLY, paint={"*": belly_stripes}, bevel=0.05)
    # púas de la espalda
    for i, z in enumerate((-0.35, 0.05, 0.45)):
        s = 0.26 - i * 0.03
        body.box((0.12, s, s), (0, 1.5, z), SPIKE, rot=("x", 45), bevel=0.03, border=-0.2)

    # --- cuello y cabeza
    neck = m.part("Cuello", (0, 1.3, -0.55), "Cuerpo")
    neck.box((0.58, 0.62, 0.55), (0, 1.52, -0.8), GREEN, rot=("x", -18), paint={"py": scales, "px": scales, "nx": scales})
    neck.box((0.12, 0.2, 0.2), (0, 1.86, -0.72), SPIKE, rot=("x", 45), bevel=0.03)

    head = m.part("Cabeza", (0, 1.78, -0.95), "Cuello")
    head.box((0.98, 0.82, 0.88), (0, 2.1, -1.1), GREEN, paint={"py": scales, "px": scales, "nx": scales, "pz": scales})
    head.box((0.68, 0.42, 0.52), (0, 1.9, -1.72), LIGHT, paint={"nz": nostrils}, bevel=0.07)
    # ojos (bloquecitos con brillo)
    for sx in (-1, 1):
        head.box((0.2, 0.24, 0.06), (sx * 0.27, 2.27, -1.56), EYE, paint={"nz": eye}, bevel=0.02, border=0, light=False, noise=0)
        head.box((0.16, 0.08, 0.05), (sx * 0.33, 2.07, -1.555), (255, 150, 170), paint={"nz": blush}, bevel=0.0, border=0, light=False, noise=0)
        # cuernos
        head.box((0.16, 0.34, 0.16), (sx * 0.3, 2.62, -0.92), HORN, rot=("x", 28), bevel=0.04)
        head.box((0.11, 0.2, 0.11), (sx * 0.3, 2.82, -0.8), shade(HORN, -0.08), rot=("x", 40), bevel=0.03)
        # orejitas aleta
        head.box((0.08, 0.26, 0.3), (sx * 0.52, 2.3, -0.95), SPIKE, rot=("z", -sx * 25), bevel=0.03)
    head.box((0.1, 0.2, 0.2), (0, 2.55, -0.72), SPIKE, rot=("x", 45), bevel=0.03)

    # --- patas (2 segmentos + pie)
    for nm, sx, z, thick in (("PataDI", -1, -0.42, 0.3), ("PataDD", 1, -0.42, 0.3), ("PataTI", -1, 0.5, 0.36), ("PataTD", 1, 0.5, 0.36)):
        up = m.part(nm, (sx * 0.38, 0.92, z), "Cuerpo")
        up.box((thick, 0.48, thick + 0.08), (sx * 0.4, 0.72, z), GREEN if thick < 0.33 else shade(GREEN, -0.05), paint={"px": scales, "nx": scales})
        low = m.part(nm + "2", (sx * 0.4, 0.5, z), nm)
        low.box((thick - 0.06, 0.4, thick - 0.04), (sx * 0.4, 0.3, z + 0.02), shade(GREEN, -0.1))
        low.box((thick + 0.02, 0.13, thick + 0.16), (sx * 0.4, 0.065, z - 0.06), DARK, paint={"py": claws, "nz": claws_front}, bevel=0.03)

    # --- cola (cadena de 3)
    t1 = m.part("Cola1", (0, 1.05, 0.72), "Cuerpo")
    t1.box((0.5, 0.46, 0.62), (0, 1.06, 0.98), GREEN, rot=("x", 10), paint={"py": scales, "px": scales, "nx": scales})
    t1.box((0.11, 0.2, 0.2), (0, 1.3, 0.98), SPIKE, rot=("x", 45), bevel=0.03)
    t2 = m.part("Cola2", (0, 0.98, 1.27), "Cola1")
    t2.box((0.36, 0.34, 0.58), (0, 1.06, 1.53), shade(GREEN, -0.04), rot=("x", 16), paint={"py": scales})
    t3 = m.part("Cola3", (0, 0.95, 1.8), "Cola2")
    t3.box((0.24, 0.24, 0.5), (0, 1.17, 2.02), shade(GREEN, -0.08), rot=("x", 24))
    t3.box((0.1, 0.38, 0.38), (0, 1.32, 2.35), SPIKE, rot=("x", 45), bevel=0.04)

    # --- alas (hueso + membrana escalonada), abiertas hacia arriba y atrás
    for nm, sx in (("AlaI", -1), ("AlaD", 1)):
        w = m.part(nm, (sx * 0.45, 1.4, -0.2), "Cuerpo")
        w.box((0.95, 0.15, 0.15), (sx * 0.85, 1.72, -0.2), GREEN, rot=("z", sx * 32), bevel=0.04)
        w.box((0.14, 0.14, 0.7), (sx * 1.24, 1.97, 0.07), GREEN, rot=("x", -15), bevel=0.04)
        w.box((0.14, 0.2, 0.14), (sx * 1.27, 2.06, -0.3), HORN, bevel=0.03)
        w.box((0.9, 0.06, 0.62), (sx * 0.86, 1.62, 0.17), WING, rot=("z", sx * 32), paint={"py": veins, "ny": veins}, bevel=0.02)
        w.box((0.6, 0.06, 0.42), (sx * 1.0, 1.72, 0.62), shade(WING, 0.12), rot=("z", sx * 32), paint={"py": veins, "ny": veins}, bevel=0.02)
        w.box((0.32, 0.06, 0.26), (sx * 1.13, 1.82, 0.93), shade(WING, 0.22), rot=("z", sx * 32), bevel=0.02)

    m.build(os.path.join(OUT, "Dragoncito.glb"), os.path.join(OUT, "Dragoncito_textura.png"))
    return m


# ===================================================================== HUEVO PRADERA
def huevo_pradera():
    rng = random.Random(11)
    BASE = (150, 230, 120)
    LIGHT = shade(BASE, 0.5)
    DARK = shade(BASE, -0.25)
    WHITE = (250, 252, 245)
    CROWN = (255, 240, 160)
    vs = 0.3125
    nx, ny, nz = 16, 23, 16
    rx, ry, rz = 2.5, 3.5, 2.5
    v = VoxelModel("HuevoPradera")
    # manchas: centros aleatorios en la superficie
    spots = []
    for n in range(10):
        a = n / 10 * math.tau + rng.uniform(-0.3, 0.3)
        y = rng.uniform(-0.55, 0.8)
        r = math.sqrt(1 - y * y)
        spots.append((math.cos(a) * r * rx, y * ry, math.sin(a) * r * rz, rng.uniform(0.45, 0.7)))
    for i in range(nx):
        for j in range(ny):
            for k in range(nz):
                x = (i + 0.5) * vs - rx
                y = (j + 0.5) * vs - ry
                z = (k + 0.5) * vs - rz
                # huevo: un poco más ancho abajo
                sq = 1 + 0.12 * (-y / ry)
                if (x / (rx * sq)) ** 2 + (y / ry) ** 2 + (z / (rz * sq)) ** 2 > 1.0:
                    continue
                c = BASE
                if rng.random() < 0.18:
                    c = shade(BASE, rng.choice((-0.035, 0.035)))
                for sx_, sy_, sz_, rr in spots:
                    if (x - sx_) ** 2 + (y - sy_) ** 2 + (z - sz_) ** 2 < rr * rr:
                        c = LIGHT
                # franja en zigzag en la cintura
                ang = math.atan2(z, x)
                fr = ((ang + math.pi) / (math.tau / 12)) % 1.0
                zig = 0.35 * (1 - 2 * abs(fr * 2 - 1))  # triángulo
                if abs(y - zig) < 0.24:
                    c = WHITE
                elif abs(y - zig) < 0.5:
                    c = DARK
                v.vox[(i, j, k)] = c
    tris = v.build(os.path.join(OUT, "HuevoPradera.glb"), vs, (-rx, -ry, -rz), os.path.join(OUT, "HuevoPradera_textura.png"))
    return tris


if __name__ == "__main__":
    d = dragoncito()
    rig = d.rig_info()
    tris = huevo_pradera()
    with open(os.path.join(OUT, "Dragoncito_rig.json"), "w") as f:
        json.dump(rig, f, indent=1)
    print("dragon atlas", d.atlas_px, "huevo tris", tris)
