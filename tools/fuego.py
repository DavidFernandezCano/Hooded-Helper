"""Fuego procedural, en bucle perfecto, para Hooded Helper (copia adaptada de /home/claude/mascota/fuego.py).

Diferencias con el original: es un módulo (no escribe nada al importarlo) y, además de los fotogramas del fuego
solo, devuelve los fotogramas COMPUESTOS fuego + personaje (los que usa la mascota en el estado "aviso").
Paletas: "azul" (encapuchado, la original) y "morado" (pícaro: llamas violetas con núcleo lila claro y humo morado
oscuro que sube por detrás). Opcional: pulso de brillo en los ojos del personaje (ojos=True).
Lo usa tools/generar_mascota.py. Uso suelto:  python3 fuego.py <personaje_220.png> <carpeta_salida> [azul|morado]
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

N = 36            # fotogramas del bucle (~12 fps -> 3 s)
W, H = 240, 260   # lienzo del efecto (escala 2x: el personaje mide 220 px)
MARGEN_SUP = 10   # el compuesto mide W x (H + MARGEN_SUP)
PIE = 8           # px desde el borde inferior del compuesto hasta los pies del personaje (en reposo)


def _periodic_noise(rng, h, w, cells_y, cells_x, octaves=4):
    """Ruido fractal periódico (se repite en x e y) en [0,1]."""
    out = np.zeros((h, w))
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        cy, cx = cells_y * 2 ** o, cells_x * 2 ** o
        g = rng.random((cy, cx))
        yy = np.linspace(0, cy, h, endpoint=False)
        xx = np.linspace(0, cx, w, endpoint=False)
        Y, X = np.meshgrid(yy, xx, indexing="ij")
        layer = map_coordinates(np.pad(g, 2, mode="wrap"), [Y + 2, X + 2], order=3, mode="wrap")
        out += layer * amp
        tot += amp
        amp *= 0.5
    out /= tot
    return (out - out.min()) / (out.max() - out.min())


# paleta: paradas del degradado por densidad, color del resplandor, de las brasas y del tinte del personaje;
# humo: (color RGB, alfa máximo) de una capa de humo detrás de las llamas, o None
PALETAS = {
    "azul": dict(cols=[[10, 30, 120], [30, 80, 230], [60, 150, 255], [140, 215, 255], [235, 248, 255]],
                 glow=[60, 140, 255], ember=[170, 225, 255], tinte=[70, 150, 255], humo=None),
    "morado": dict(cols=[[45, 8, 85], [105, 30, 200], [160, 70, 255], [212, 150, 255], [248, 232, 255]],
                   glow=[150, 70, 255], ember=[225, 185, 255], tinte=[150, 80, 255], humo=([125, 75, 185], 0.55)),
}


def _humo(rng, n):
    """Humo morado: ruido periódico que sube despacio, más denso arriba de las llamas, bucle exacto de n."""
    T = _periodic_noise(rng, H * 2, W, 3, 5, octaves=5)
    y = np.arange(H)[:, None] / H
    x = np.arange(W)[None, :] / W
    forma = np.clip(1 - np.abs(y - 0.35) / 0.42, 0, 1) ** 1.2 * np.sin(np.pi * np.clip(x, 0, 1)) ** 1.5
    capas = []
    for i in range(n):
        t = i / n
        o = int(round(t * H * 2)) % (H * 2)
        nn = np.roll(T, o, axis=0)[:H]
        sway = (np.sin(2 * np.pi * (t + y * 0.8)) * 6).astype(int)
        nn = np.stack([np.roll(nn[r], sway[r, 0]) for r in range(H)])
        d = np.clip((nn - 0.46) * 3.2, 0, 1) ** 1.3 * forma
        capas.append(gaussian_filter(d, 2.0))
    return capas


def fuego_frames(n=N, seed=7, paleta="azul"):
    """Fotogramas RGBA del fuego solo (W x H), bucle exacto de n fotogramas."""
    pal = PALETAS[paleta]
    rng = np.random.default_rng(seed)
    T1 = _periodic_noise(rng, H * 2, W, 4, 8)
    T2 = _periodic_noise(rng, H * 3, W, 7, 13)

    y = np.arange(H)[:, None] / H
    x = np.arange(W)[None, :] / W
    base = np.clip((y - 0.45) / 0.55, 0, 1) ** 1.6
    alto = np.clip((y - 0.02) / 0.98, 0, 1) ** 1.35
    centro = np.exp(-((x - 0.5) / 0.26) ** 2)
    lados = np.exp(-((x - 0.24) / 0.075) ** 2) + np.exp(-((x - 0.76) / 0.075) ** 2)
    borde = np.sin(np.pi * np.clip(x, 0, 1)) ** 1.2
    forma = (base * 0.85 * centro + alto * 1.25 * lados + np.clip((y - 0.90) / 0.10, 0, 1) * 0.25) * borde

    stops = np.array([0.0, 0.30, 0.58, 0.84, 1.0])
    cols = np.array(pal["cols"], float)

    def colorize(d):
        r = np.interp(d, stops, cols[:, 0]); g = np.interp(d, stops, cols[:, 1]); b = np.interp(d, stops, cols[:, 2])
        return np.stack([r, g, b], -1)

    embers = [(rng.uniform(0.15, 0.85), rng.random(), rng.uniform(0.6, 1.0), rng.choice([1, 2])) for _ in range(16)]
    humo = _humo(np.random.default_rng(seed + 100), n) if pal["humo"] else None
    frames = []
    for i in range(n):
        t = i / n
        o1 = int(round(t * H * 2)) % (H * 2)
        o2 = int(round(t * H * 3 * 2)) % (H * 3)
        n1 = np.roll(T1, o1, axis=0)[:H]
        n2 = np.roll(T2, o2, axis=0)[:H]
        sway = (np.sin(2 * np.pi * (t + y * 1.5)) * 4).astype(int)
        nn = 0.62 * n1 + 0.38 * n2
        nn = np.stack([np.roll(nn[r], sway[r, 0]) for r in range(H)])
        d = forma * (0.25 + 1.45 * nn ** 1.3) - 0.27
        d = np.clip(d * 2.4, 0, 1)
        d = gaussian_filter(d, 0.7)
        rgb = colorize(d)
        alpha = np.clip(d * 1.5, 0, 1) ** 1.25
        glow = gaussian_filter(d, 10) * 1.1
        galpha = np.clip(glow, 0, 0.45)
        grgb = np.array(pal["glow"], float)
        a = alpha + galpha * (1 - alpha)
        rgb = (rgb * alpha[..., None] + grgb * (galpha * (1 - alpha))[..., None]) / np.maximum(a, 1e-6)[..., None]
        emb = np.zeros((H, W))
        for (ex, ph, sz, sp) in embers:
            k = (t * sp + ph) % 1.0
            ey = H * (0.92 - 0.85 * k)
            exx = W * ex + 7 * np.sin(2 * np.pi * (k * 2 + ph))
            yy0, xx0 = int(ey), int(exx)
            if 2 <= yy0 < H - 2 and 2 <= xx0 < W - 2:
                emb[yy0, xx0] += (1 - k) ** 1.3 * sz
        emb = np.clip(gaussian_filter(emb, 1.2) * 20, 0, 1)
        a2 = a + emb * (1 - a)
        rgb = (rgb * a[..., None] + np.array(pal["ember"], float) * (emb * (1 - a))[..., None]) / np.maximum(a2, 1e-6)[..., None]
        a = a2
        if humo is not None:                      # humo por detrás de llamas y brasas
            hc, hmax = pal["humo"]
            ha = np.clip(humo[i] * hmax, 0, hmax)
            a3 = a + ha * (1 - a)
            rgb = (rgb * a[..., None] + np.array(hc, float) * (ha * (1 - a))[..., None]) / np.maximum(a3, 1e-6)[..., None]
            a = a3
        img = np.dstack([np.clip(rgb, 0, 255), np.clip(a * 255, 0, 255)]).astype(np.uint8)
        frames.append(Image.fromarray(img, "RGBA"))
    return frames


def mascara_ojos(pj):
    """Píxeles de ojos brillantes (claros y violáceos/azulados) en la mitad superior del personaje -> array 0..1."""
    a = np.array(pj).astype(float)
    r, g, b, al = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    m = ((b > 200) & (r > 150) & (g < r) & (al > 200)).astype(float)
    m[int(a.shape[0] * 0.5):] = 0
    return gaussian_filter(m, 0.8)


def _brillo_ojos(pj, ojos, k, color):
    """Ojos más brillantes (k 0..1) + resplandor alrededor; devuelve el personaje con el efecto."""
    a = np.array(pj).astype(float)
    m = ojos * k
    a[..., :3] = a[..., :3] + (255 - a[..., :3]) * np.clip(m * 0.8, 0, 1)[..., None]
    out = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")
    gl = np.clip(gaussian_filter(ojos, 4.0) * 5.0 * k, 0, 0.9)
    lay = np.zeros(a.shape)
    lay[..., :3] = color
    lay[..., 3] = gl * 255
    glow = Image.fromarray(lay.astype(np.uint8), "RGBA")
    base = Image.new("RGBA", pj.size, (0, 0, 0, 0))
    base.alpha_composite(out)
    base.alpha_composite(glow)
    return base


def componer(fuego, pj, paleta="azul", ojos=False):
    """Fuego detrás, personaje teñido por abajo (con vaivén ±3 px) y la base del fuego delante.
    ojos=True: pulso de brillo en los ojos (2 latidos por bucle).
    Devuelve fotogramas RGBA de W x (H + MARGEN_SUP); los pies en reposo quedan a PIE px del borde inferior."""
    pal = PALETAS[paleta]
    tr, tg, tb = pal["tinte"]
    mojos = mascara_ojos(pj) if ojos else None
    n = len(fuego)
    out = []
    for i, f in enumerate(fuego):
        c = Image.new("RGBA", (W, H + MARGEN_SUP), (0, 0, 0, 0))
        c.alpha_composite(f, (0, MARGEN_SUP))
        px = (W - pj.width) // 2
        bob = int(round(np.sin(2 * np.pi * i / n) * 3))
        pa = np.array(pj).astype(float)
        hh = pa.shape[0]
        tint = np.clip((np.arange(hh)[:, None] / hh - 0.35) / 0.65, 0, 1) * (0.30 + 0.06 * np.sin(2 * np.pi * i / n * 3))
        pa[..., 0] = pa[..., 0] * (1 - tint) + tr * tint
        pa[..., 1] = pa[..., 1] * (1 - tint) + tg * tint
        pa[..., 2] = pa[..., 2] * (1 - tint) + tb * tint
        pt = Image.fromarray(pa.astype(np.uint8), "RGBA")
        if mojos is not None:
            pt = _brillo_ojos(pt, mojos, 0.35 + 0.65 * (0.5 - 0.5 * np.cos(2 * np.pi * i / n * 2)), pal["ember"])
        c.alpha_composite(pt, (px, H + MARGEN_SUP - pj.height - PIE + bob))
        front = f.crop((0, int(H * 0.88), W, H)).copy()
        fa = np.array(front).astype(float)
        fa[..., 3] *= 0.45
        c.alpha_composite(Image.fromarray(fa.astype(np.uint8), "RGBA"), (0, MARGEN_SUP + int(H * 0.88)))
        out.append(c)
    return out


def generar(ruta_personaje, n=N, paleta="azul", ojos=False):
    """-> (fotogramas del fuego solo, fotogramas compuestos fuego + personaje)."""
    pj = Image.open(ruta_personaje).convert("RGBA")
    fuego = fuego_frames(n, paleta=paleta)
    return fuego, componer(fuego, pj, paleta, ojos)


if __name__ == "__main__":
    if len(sys.argv) < 3:
        print("uso: python3 fuego.py <personaje_220.png> <carpeta_salida> [azul|morado]")
        sys.exit(64)
    os.makedirs(sys.argv[2], exist_ok=True)
    pal = sys.argv[3] if len(sys.argv) > 3 else "azul"
    _, comp = generar(sys.argv[1], paleta=pal, ojos=(pal == "morado"))
    for i, f in enumerate(comp):
        f.save(os.path.join(sys.argv[2], f"aviso_{i:02d}.png"))
    print("ok", len(comp))
