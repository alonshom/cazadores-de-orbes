"""
voxlib: genera modelos de "bloques biselados con textura pixelada" y los guarda en .glb.

Cada modelo se arma con piezas (Part). Cada pieza es una malla aparte con su
punto de giro (pivot) para poder animarla desde el juego (patas, cabeza, alas...).
Todas las piezas comparten UNA textura (atlas) para subir un solo archivo de imagen.

Convención: Y arriba, el frente del modelo mira hacia -Z (como en Roblox). Unidades = studs.
"""
import json
import math
import random
import struct

import numpy as np
from PIL import Image

PX = 16  # pixeles de textura por stud


def clamp8(v):
    return max(0, min(255, int(round(v))))


def shade(col, f):
    """f>0 aclara hacia blanco, f<0 oscurece hacia negro."""
    r, g, b = col
    if f >= 0:
        return (clamp8(r + (255 - r) * f), clamp8(g + (255 - g) * f), clamp8(b + (255 - b) * f))
    return (clamp8(r * (1 + f)), clamp8(g * (1 + f)), clamp8(b * (1 + f)))


def hexc(h):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


# ---------------------------------------------------------------- pintura de caras
class FaceCanvas:
    """Imagen pequeña de una cara de un bloque. (0,0) = arriba-izquierda mirando la cara desde fuera."""

    def __init__(self, w, h, base, rng, noise=0.05, border=-0.12):
        self.w, self.h = w, h
        self.img = Image.new("RGB", (w, h), base)
        p = self.img.load()
        for y in range(h):
            for x in range(w):
                n = rng.uniform(-noise, noise)
                p[x, y] = shade(base, n)
        if border and w > 2 and h > 2:
            for x in range(w):
                p[x, 0] = shade(p[x, 0], border)
                p[x, h - 1] = shade(p[x, h - 1], border)
            for y in range(h):
                p[0, y] = shade(p[0, y], border)
                p[w - 1, y] = shade(p[w - 1, y], border)
        self.p = p

    def px(self, x, y, col):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.p[int(x), int(y)] = col

    def rect(self, x, y, w, h, col):
        for yy in range(int(y), int(y + h)):
            for xx in range(int(x), int(x + w)):
                self.px(xx, yy, col)

    def get(self, x, y):
        return self.p[int(x), int(y)]


FACES = {
    # nombre: (normal, eje u, eje v)  u = derecha, v = abajo vistos desde fuera
    "px": ((1, 0, 0), (0, 0, 1), (0, -1, 0)),
    "nx": ((-1, 0, 0), (0, 0, -1), (0, -1, 0)),
    "py": ((0, 1, 0), (1, 0, 0), (0, 0, 1)),
    "ny": ((0, -1, 0), (1, 0, 0), (0, 0, -1)),
    "pz": ((0, 0, 1), (-1, 0, 0), (0, -1, 0)),   # atrás
    "nz": ((0, 0, -1), (1, 0, 0), (0, -1, 0)),   # frente
}


class Box:
    def __init__(self, size, center, color, bevel=0.06, paint=None, noise=0.05, border=-0.12, rot=None, light=True):
        self.size = np.array(size, float)
        self.center = np.array(center, float)
        self.color = color
        self.bevel = min(bevel, float(min(size)) * 0.3)
        self.paint = paint or {}  # nombre cara -> fn(canvas) ; "*" para todas
        self.noise = noise
        self.border = border
        self.rot = rot  # (eje 'x'|'y'|'z', grados) alrededor del centro
        self.light = light  # sombreado por cara (arriba claro, abajo oscuro)


class Part:
    def __init__(self, name, pivot, parent=None):
        self.name = name
        self.pivot = np.array(pivot, float)
        self.parent = parent
        self.boxes = []

    def box(self, *a, **k):
        b = Box(*a, **k)
        self.boxes.append(b)
        return b


class Model:
    def __init__(self, name, seed=1):
        self.name = name
        self.parts = []
        self.rng = random.Random(seed)

    def part(self, name, pivot, parent=None):
        p = Part(name, pivot, parent)
        self.parts.append(p)
        return p

    # ------------------------------------------------------------ construcción
    def build(self, path_glb, path_png=None, upscale=4, atlas_size=None):
        faces = []  # (part, box, facename, canvas)
        for part in self.parts:
            for b in part.boxes:
                for fn, (n, u, v) in FACES.items():
                    au = int(np.argmax(np.abs(u)))
                    av = int(np.argmax(np.abs(v)))
                    w = max(2, int(round(b.size[au] * PX)))
                    h = max(2, int(round(b.size[av] * PX)))
                    base = b.color
                    if b.light:
                        base = shade(base, {"py": 0.10, "ny": -0.22, "px": -0.06, "nx": -0.06, "pz": -0.12, "nz": 0.0}[fn])
                    c = FaceCanvas(w, h, base, self.rng, b.noise, b.border)
                    fnp = b.paint.get(fn) or b.paint.get("*")
                    if fnp:
                        fnp(c)
                    if "*" in b.paint and fn in b.paint:
                        b.paint["*"](c)
                    faces.append([part, b, fn, c])
        # empaquetado simple por estantes (con 1 px de margen repetido)
        faces_sorted = sorted(range(len(faces)), key=lambda i: -faces[i][3].h)
        size = atlas_size or 128
        while True:
            x = y = shelf = 0
            pos = {}
            ok = True
            for i in faces_sorted:
                c = faces[i][3]
                W, H = c.w + 2, c.h + 2
                if x + W > size:
                    x, y, shelf = 0, y + shelf, 0
                if y + H > size:
                    ok = False
                    break
                pos[i] = (x + 1, y + 1)
                x += W
                shelf = max(shelf, H)
            if ok:
                break
            size *= 2
        atlas = Image.new("RGB", (size, size), (255, 0, 255))
        for i, (px_, py_) in pos.items():
            c = faces[i][3]
            img = c.img
            # margen: repetir bordes para que el filtrado no mezcle colores
            pad = img.resize((c.w + 2, c.h + 2), Image.NEAREST)
            pad.paste(img, (1, 1))
            pad.paste(img.crop((0, 0, c.w, 1)), (1, 0))
            pad.paste(img.crop((0, c.h - 1, c.w, c.h)), (1, c.h + 1))
            pad.paste(pad.crop((1, 0, 2, c.h + 2)), (0, 0))
            pad.paste(pad.crop((c.w, 0, c.w + 1, c.h + 2)), (c.w + 1, 0))
            atlas.paste(pad, (px_ - 1, py_ - 1))
            faces[i].append((px_, py_))
        big = atlas.resize((size * upscale, size * upscale), Image.NEAREST)
        self.atlas = big
        self.atlas_px = size

        # mallas por pieza
        meshes = {}
        for f in faces:
            part, b, fn, c, (ox, oy) = f
            meshes.setdefault(part.name, []).append((b, fn, c, ox, oy))
        out = []
        for part in self.parts:
            V, N, UV, I = [], [], [], []
            boxes = {}
            for b, fn, c, ox, oy in meshes.get(part.name, []):
                boxes.setdefault(id(b), (b, {}))[1][fn] = (c, ox, oy)
            for b, fmap in boxes.values():
                self._bevel_box(b, fmap, part.pivot, V, N, UV, I, size)
            out.append((part, np.array(V, np.float32), np.array(N, np.float32), np.array(UV, np.float32), np.array(I, np.uint32)))
        self._write_glb(path_glb, out, big)
        if path_png:
            big.save(path_png)
        return out

    def _bevel_box(self, b, fmap, pivot, V, N, UV, I, A):
        hs = b.size / 2
        bv = b.bevel
        R = np.eye(3)
        if b.rot:
            ax, deg = b.rot
            t = math.radians(deg)
            cs, sn = math.cos(t), math.sin(t)
            if ax == "x":
                R = np.array([[1, 0, 0], [0, cs, -sn], [0, sn, cs]])
            elif ax == "y":
                R = np.array([[cs, 0, sn], [0, 1, 0], [-sn, 0, cs]])
            else:
                R = np.array([[cs, -sn, 0], [sn, cs, 0], [0, 0, 1]])
        off = b.center - pivot

        def tr(p):
            return R @ p + off

        def wind(pts, n, base):
            cr = np.cross(pts[1] - pts[0], pts[2] - pts[0])
            if np.dot(cr, n) > 0:
                return [base, base + 1, base + 2, base, base + 2, base + 3]
            return [base, base + 2, base + 1, base, base + 3, base + 2]

        def uvof(fn, s, t):
            c, ox, oy = fmap[fn]
            return ((ox + s * c.w) / A, (oy + t * c.h) / A)

        # cara interior (inset) de cada lado: 4 esquinas en orden (s,t) = (0,0),(1,0),(1,1),(0,1)
        corners = {}
        for fn, (n, u, v) in FACES.items():
            n, u, v = np.array(n, float), np.array(u, float), np.array(v, float)
            au, av = int(np.argmax(np.abs(u))), int(np.argmax(np.abs(v)))
            an = int(np.argmax(np.abs(n)))
            cen = n * hs[an]
            eu = u * (hs[au] - bv)
            ev = v * (hs[av] - bv)
            pts = [cen - eu - ev, cen + eu - ev, cen + eu + ev, cen - eu + ev]
            st = [(0, 0), (1, 0), (1, 1), (0, 1)]
            if bv > 0:
                fs = bv / (2 * hs[au])
                ft = bv / (2 * hs[av])
                st = [(fs, ft), (1 - fs, ft), (1 - fs, 1 - ft), (fs, 1 - ft)]
            corners[fn] = (pts, st, R @ n)
            base = len(V)
            for p, (s, t) in zip(pts, st):
                V.append(tr(p))
                N.append(R @ n)
                UV.append(uvof(fn, s, t))
            I += wind(pts, n, base)
        if bv <= 0:
            return
        # tiras de bisel: entre caras vecinas, unir los vértices más cercanos
        names = list(FACES)
        done = set()
        for a in names:
            for c2 in names:
                if a == c2 or (c2, a) in done:
                    continue
                na, nb = np.array(FACES[a][0]), np.array(FACES[c2][0])
                if abs(np.dot(na, nb)) > 0.5:
                    continue
                done.add((a, c2))
                pa, sa, _ = corners[a]
                pb, sb, _ = corners[c2]
                # vértices de A en el borde hacia B: los dos con mayor proyección sobre nb
                ia = sorted(range(4), key=lambda k: -np.dot(pa[k], nb))[:2]
                ib = sorted(range(4), key=lambda k: -np.dot(pb[k], na))[:2]
                # emparejar por cercanía
                if np.linalg.norm(pa[ia[0]] - pb[ib[0]]) > np.linalg.norm(pa[ia[0]] - pb[ib[1]]):
                    ib = [ib[1], ib[0]]
                nrm = (na + nb) / np.linalg.norm(na + nb)
                quad = [pa[ia[0]], pa[ia[1]], pb[ib[1]], pb[ib[0]]]
                uvq = [uvof(a, *sa[ia[0]]), uvof(a, *sa[ia[1]]), uvof(a, *sa[ia[1]]), uvof(a, *sa[ia[0]])]
                base = len(V)
                for p, uv in zip(quad, uvq):
                    V.append(tr(p))
                    N.append(R @ nrm)
                    UV.append(uv)
                # orientar hacia afuera
                q = [tr(p) for p in quad]
                cr = np.cross(q[1] - q[0], q[2] - q[0])
                if np.dot(cr, R @ nrm) > 0:
                    I += [base, base + 1, base + 2, base, base + 2, base + 3]
                else:
                    I += [base, base + 2, base + 1, base, base + 3, base + 2]
        # triángulos de esquina
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    sgn = np.array([sx, sy, sz], float)
                    tri, uvs = [], []
                    for fn, ax in (("px" if sx > 0 else "nx", 0), ("py" if sy > 0 else "ny", 1), ("pz" if sz > 0 else "nz", 2)):
                        pts, st, _ = corners[fn]
                        k = max(range(4), key=lambda k: np.dot(pts[k], sgn))
                        tri.append(pts[k])
                        uvs.append(uvof(fn, *st[k]))
                    nrm = sgn / np.linalg.norm(sgn)
                    base = len(V)
                    uvc = uvs[0]
                    for p in tri:
                        V.append(tr(p))
                        N.append(R @ nrm)
                        UV.append(uvc)
                    q = [tr(p) for p in tri]
                    cr = np.cross(q[1] - q[0], q[2] - q[0])
                    if np.dot(cr, R @ nrm) > 0:
                        I += [base, base + 1, base + 2]
                    else:
                        I += [base, base + 2, base + 1]

    # ------------------------------------------------------------ glb
    def _write_glb(self, path, meshes, img):
        import io
        bio = io.BytesIO()
        img.save(bio, "PNG")
        png = bio.getvalue()
        bin_ = bytearray()
        views, accs, gmeshes, nodes = [], [], [], []

        def add_view(data, target=None):
            while len(bin_) % 4:
                bin_.append(0)
            off = len(bin_)
            bin_.extend(data)
            v = {"buffer": 0, "byteOffset": off, "byteLength": len(data)}
            if target:
                v["target"] = target
            views.append(v)
            return len(views) - 1

        name_idx = {p.name: i for i, p in enumerate(self.parts)}
        for part, Vv, Nn, UVv, Ii in meshes:
            if len(Vv) == 0:
                gmeshes.append(None)
                continue
            vp = add_view(Vv.tobytes(), 34962)
            accs.append({"bufferView": vp, "componentType": 5126, "count": len(Vv), "type": "VEC3",
                         "min": Vv.min(0).tolist(), "max": Vv.max(0).tolist()})
            ap = len(accs) - 1
            vn = add_view(Nn.tobytes(), 34962)
            accs.append({"bufferView": vn, "componentType": 5126, "count": len(Nn), "type": "VEC3"})
            an = len(accs) - 1
            vt = add_view(UVv.tobytes(), 34962)
            accs.append({"bufferView": vt, "componentType": 5126, "count": len(UVv), "type": "VEC2"})
            at = len(accs) - 1
            vi = add_view(Ii.tobytes(), 34963)
            accs.append({"bufferView": vi, "componentType": 5125, "count": len(Ii), "type": "SCALAR"})
            ai = len(accs) - 1
            gmeshes.append({"name": part.name, "primitives": [{"attributes": {"POSITION": ap, "NORMAL": an, "TEXCOORD_0": at},
                                                               "indices": ai, "material": 0}]})
        img_view = add_view(png)
        mesh_list = []
        mesh_index = {}
        for i, m in enumerate(gmeshes):
            if m:
                mesh_index[i] = len(mesh_list)
                mesh_list.append(m)
        children = {i: [] for i in range(len(self.parts))}
        roots = []
        for i, p in enumerate(self.parts):
            par = p.parent
            local = p.pivot - (self.parts[name_idx[par]].pivot if par else 0)
            n = {"name": p.name, "translation": [float(x) for x in local]}
            if i in mesh_index:
                n["mesh"] = mesh_index[i]
            nodes.append(n)
            if par:
                children[name_idx[par]].append(i)
            else:
                roots.append(i)
        for i, ch in children.items():
            if ch:
                nodes[i]["children"] = ch
        gltf = {
            "asset": {"version": "2.0", "generator": "voxlib cazadores-de-orbes"},
            "scene": 0, "scenes": [{"name": self.name, "nodes": roots}],
            "nodes": nodes, "meshes": mesh_list, "accessors": accs, "bufferViews": views,
            "buffers": [{"byteLength": 0}],
            "materials": [{"name": self.name + "_mat", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0},
                                                                                 "metallicFactor": 0.0, "roughnessFactor": 0.85}}],
            "textures": [{"source": 0, "sampler": 0}],
            "samplers": [{"magFilter": 9728, "minFilter": 9728}],
            "images": [{"bufferView": img_view, "mimeType": "image/png"}],
        }
        while len(bin_) % 4:
            bin_.append(0)
        gltf["buffers"][0]["byteLength"] = len(bin_)
        js = json.dumps(gltf, separators=(",", ":")).encode()
        while len(js) % 4:
            js += b" "
        total = 12 + 8 + len(js) + 8 + len(bin_)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, total))
            f.write(struct.pack("<II", len(js), 0x4E4F534A))
            f.write(js)
            f.write(struct.pack("<II", len(bin_), 0x004E4942))
            f.write(bin_)

    def rig_info(self):
        """Datos para el juego: pivote de cada pieza (relativo al modelo) y su padre."""
        return {p.name: {"pivot": [round(float(x), 4) for x in p.pivot], "parent": p.parent} for p in self.parts}


# ---------------------------------------------------------------- voxeles (huevos)
class VoxelModel:
    """Malla de cubitos (solo caras visibles), cada cubito con su color. Una sola pieza."""

    def __init__(self, name):
        self.name = name
        self.vox = {}  # (i,j,k) -> color

    def build(self, path_glb, vs, origin, path_png=None, light=True):
        cols = sorted(set(self.vox.values()))
        # paleta: cada color en una celda de 4x4 px, con variantes de luz por cara
        variants = {"py": 0.10, "ny": -0.25, "px": -0.07, "nx": -0.07, "pz": -0.14, "nz": 0.0} if light else {k: 0 for k in FACES}
        cells = {}
        keys = [(c, fn) for c in cols for fn in FACES]
        n = math.ceil(math.sqrt(len(keys)))
        A = 4 * n
        A2 = 1
        while A2 < A:
            A2 *= 2
        img = Image.new("RGB", (A2, A2), (255, 0, 255))
        for idx, (c, fn) in enumerate(keys):
            x, y = (idx % n) * 4, (idx // n) * 4
            img.paste(Image.new("RGB", (4, 4), shade(c, variants[fn])), (x, y))
            cells[(c, fn)] = ((x + 2) / A2, (y + 2) / A2)
        big = img.resize((A2 * 8, A2 * 8), Image.NEAREST)
        V, N, UV, I = [], [], [], []
        for (i, j, k), c in self.vox.items():
            for fn, (nn, u, v) in FACES.items():
                nb = (i + nn[0], j + nn[1], k + nn[2])
                if nb in self.vox:
                    continue
                nn_, u_, v_ = np.array(nn, float), np.array(u, float), np.array(v, float)
                cen = (np.array([i, j, k], float) + 0.5) * vs + np.array(origin, float) + nn_ * vs / 2
                eu, ev = u_ * vs / 2, v_ * vs / 2
                base = len(V)
                q = (cen - eu - ev, cen + eu - ev, cen + eu + ev, cen - eu + ev)
                for p in q:
                    V.append(p)
                    N.append(nn_)
                    UV.append(cells[(c, fn)])
                if np.dot(np.cross(q[1] - q[0], q[2] - q[0]), nn_) > 0:
                    I += [base, base + 1, base + 2, base, base + 2, base + 3]
                else:
                    I += [base, base + 2, base + 1, base, base + 3, base + 2]
        m = Model(self.name)
        p = m.part(self.name, (0, 0, 0))
        m.parts = [p]
        out = [(p, np.array(V, np.float32), np.array(N, np.float32), np.array(UV, np.float32), np.array(I, np.uint32))]
        m._write_glb(path_glb, out, big)
        if path_png:
            big.save(path_png)
        return len(I) // 3
