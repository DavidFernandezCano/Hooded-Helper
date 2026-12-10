"""Subida de nivel para Hooded Helper: salto exagerado con voltereta + cartel GOD dorado con rayos y destellos.

Módulo adaptado de /home/claude/mascota/subida.py (mismo dibujo; aquí sin efectos al importar y con parámetros por
mascota). Lo usa tools/generar_mascota.py:
    frames = subida.generar(pj, cofre=None, H=420, salto=165, sombra=False)
pj: personaje RGBA (escala 2x, ~220 px de alto). Los pies = su fila opaca más baja (alfa >= 128); si hay filas
transparentes debajo (lienzo compartido con el cofre), se descuentan para que los pies queden en la línea de suelo.
cofre: opcional, capa RGBA del MISMO tamaño que pj con lo que se queda en el suelo (p. ej. el cofre que pisa el
pícaro en VICTORY): no salta ni gira, se dibuja detrás del personaje (puede bajar de la línea de suelo, perspectiva).
sombra: elipse en el suelo que se encoge al saltar (el original la tenía; la mascota la quita: sobre el panel se veía
"suelta" ~60 px por debajo del personaje en el aire).
Devuelve N fotogramas de W x H con el suelo (los pies en reposo) a SUELO_MARGEN px del borde inferior.
"""
import math

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

N = 40                  # ~3,3 s a 12 fps
W = 300
SUELO_MARGEN = 14
_FUENTES = ["/usr/share/fonts/opentype/noto/NotoSansCJK-Black.ttc",
            "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"]


def _fuente(tam):
    for f in _FUENTES:
        try:
            return ImageFont.truetype(f, tam, index=0)
        except OSError:
            continue
    return ImageFont.load_default()


def ease_out(t): return 1 - (1 - t) ** 3


def pose(i, salto=165):
    """(altura del salto px, escala x, escala y, rotación grados) del fotograma i."""
    t = i / N
    if t < 0.10:                      # agacharse (anticipación)
        k = t / 0.10
        return 0, 1 + 0.18 * k, 1 - 0.24 * k, 0
    if t < 0.42:                      # sale disparado y voltereta
        k = (t - 0.10) / 0.32
        h = salto * math.sin(math.pi * k)
        st = 1 - 0.12 * math.sin(math.pi * min(k * 2, 1))
        rot = -360 * ease_out(min(k / 0.85, 1))
        return h, st, 2 - st, rot
    if t < 0.50:                      # aterriza aplastado
        k = (t - 0.42) / 0.08
        return 0, 1.25 - 0.1 * k, 0.72 + 0.1 * k, 0
    if t < 0.62:                      # rebote
        k = (t - 0.50) / 0.12
        return 38 * math.sin(math.pi * k), 0.95, 1.06, 0
    if t < 0.68:
        k = (t - 0.62) / 0.06
        return 0, 1.1 - 0.1 * k, 0.9 + 0.1 * k, 0
    return 3 * math.sin(2 * math.pi * (t - 0.68) * 3), 1, 1, 0   # flota tranquilo


def god_layer(i, H, fuente):
    """Cartel GOD: entra con golpe (overshoot), brillo que lo cruza, se desvanece al final."""
    t = i / N
    lay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    if t < 0.14:
        return lay
    k = (t - 0.14) / 0.14
    sc = 0.2 + 1.15 * ease_out(min(k, 1)) - 0.15 * max(0, min((k - 1) / 0.6, 1))  # pop con rebote
    fade = 1.0 if t < 0.86 else max(0, 1 - (t - 0.86) / 0.14)
    txt = Image.new("RGBA", (360, 150), (0, 0, 0, 0))
    d = ImageDraw.Draw(txt)
    d.text((180, 72), "GOD", font=fuente, anchor="mm", fill=(255, 255, 255, 255), stroke_width=9,
           stroke_fill=(40, 22, 0, 255))
    a = np.array(txt).astype(float)
    mask_fill = (a[..., 0] > 200) & (a[..., 3] > 200)
    yy = np.linspace(0, 1, a.shape[0])[:, None] * np.ones((1, a.shape[1]))
    gold = np.stack([255 - 10 * yy, 236 - 90 * yy, 120 - 100 * yy], -1)     # amarillo claro -> ámbar
    sweep = ((t - 0.30) / 0.30)                                              # reflejo diagonal
    xx = np.linspace(0, 1, a.shape[1])[None, :] * np.ones((a.shape[0], 1))
    band = np.exp(-(((xx - yy * 0.4) - (sweep * 1.6 - 0.3)) / 0.06) ** 2) if 0 <= sweep <= 1 else 0
    gold = gold + (np.stack([band * 255, band * 255, band * 230], -1) if np.ndim(band) else 0)
    a[mask_fill, :3] = np.clip(gold[mask_fill], 0, 255)
    txt = Image.fromarray(a.astype(np.uint8), "RGBA")
    tw, th = max(1, int(360 * sc)), max(1, int(150 * sc))
    txt = txt.resize((tw, th), Image.LANCZOS)
    glow = txt.split()[3].filter(ImageFilter.GaussianBlur(10))
    gl = Image.new("RGBA", txt.size, (255, 200, 60, 0))
    gl.putalpha(glow.point(lambda v: int(v * 0.8)))
    cx, cy = W // 2, 70
    lay.alpha_composite(gl, (cx - tw // 2, cy - th // 2))
    lay.alpha_composite(txt, (cx - tw // 2, cy - th // 2))
    if fade < 1:
        arr = np.array(lay).astype(float)
        arr[..., 3] *= fade
        lay = Image.fromarray(arr.astype(np.uint8), "RGBA")
    return lay


def burst_layer(i, cx, cy, H, sparks):
    """Rayos dorados giratorios + anillo expansivo + destellos."""
    t = i / N
    lay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    if t < 0.12 or t > 0.95:
        return lay
    k = (t - 0.12) / 0.83
    inten = math.sin(math.pi * min(k * 1.3, 1)) if k < 0.77 else max(0, 1 - (k - 0.77) / 0.23) * 0.6
    d = ImageDraw.Draw(lay)
    R = 40 + 140 * ease_out(min(k * 2, 1))
    for r in range(14):
        ang = 2 * math.pi * r / 14 + k * 1.2
        w = 0.07
        p = [(cx, cy), (cx + R * math.cos(ang - w), cy + R * math.sin(ang - w)),
             (cx + R * math.cos(ang + w), cy + R * math.sin(ang + w))]
        d.polygon(p, fill=(255, 210, 80, int(110 * inten)))
    lay = lay.filter(ImageFilter.GaussianBlur(3))
    d = ImageDraw.Draw(lay)
    rr = 20 + 160 * ease_out(min(k * 1.6, 1))
    d.ellipse([cx - rr, cy - rr * 0.5, cx + rr, cy + rr * 0.5], outline=(255, 230, 140, int(200 * max(0, 1 - k * 1.6))),
              width=4)
    for s in sparks:
        sk = (k * s[3] + s[2]) % 1
        sx = cx + math.cos(s[0]) * s[1] * (0.3 + sk)
        sy = cy + math.sin(s[0]) * s[1] * (0.3 + sk) * 0.8 - 40 * sk
        sz = 3 + 5 * (1 - sk)
        al = int(255 * inten * (1 - sk))
        d.line([(sx - sz, sy), (sx + sz, sy)], fill=(255, 240, 170, al), width=2)
        d.line([(sx, sy - sz), (sx, sy + sz)], fill=(255, 240, 170, al), width=2)
    return lay


def generar(pj, cofre=None, H=420, salto=165, n=N, sombra=False):
    """-> lista de n fotogramas RGBA W x H; suelo a SUELO_MARGEN px del borde inferior."""
    assert n == N, "la coreografía está pensada para 40 fotogramas"
    rng = np.random.default_rng(3)
    sparks = [(rng.uniform(0, 2 * math.pi), rng.uniform(70, 140), rng.random(), rng.uniform(1, 2)) for _ in range(18)]
    fuente = _fuente(74)
    suelo = H - SUELO_MARGEN
    filas = np.where((np.array(pj)[..., 3] >= 128).sum(1) >= 2)[0]
    off = pj.height - (int(filas.max()) + 1) if len(filas) else 0    # px transparentes bajo los pies
    frames = []
    for i in range(n):
        c = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        hgt, sx, sy, rot = pose(i, salto)
        w, h = int(pj.width * sx), int(pj.height * sy)
        p = pj.resize((w, h), Image.LANCZOS)
        if sombra:                                                       # sombra (se encoge al saltar)
            sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            sw = int(90 * (1 - min(hgt, salto) / salto * 0.6))
            ImageDraw.Draw(sh).ellipse([W // 2 - sw // 2, suelo - 8, W // 2 + sw // 2, suelo + 6], fill=(0, 0, 0, 120))
            c.alpha_composite(sh.filter(ImageFilter.GaussianBlur(3)))
        if cofre is not None:                                            # lo que se queda en el suelo
            c.alpha_composite(cofre, (W // 2 - cofre.width // 2, suelo + off - cofre.height))
        cy_body = suelo - hgt + round(off * sy) - h // 2
        c.alpha_composite(burst_layer(i, W // 2, int(cy_body), H, sparks))
        if rot:
            p = p.rotate(rot, resample=Image.BICUBIC, expand=True)
        c.alpha_composite(p, (W // 2 - p.width // 2, int(cy_body - p.height // 2)))
        c.alpha_composite(god_layer(i, H, fuente))
        frames.append(c)
    return frames
