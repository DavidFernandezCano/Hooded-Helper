"""Genera los fotogramas de las mascotas de Hooded Helper en assets/mascota/<personaje>/ (+ info.ini + icono.png).

Uso:  python3 tools/generar_mascota.py [personaje|todos] [carpeta_base_salida]
  personaje: encapuchado | picaro | todos (por defecto todos)
  carpeta_base_salida por defecto: <programa>/assets/mascota  (cada mascota va en su subcarpeta)

Mascotas (PERSONAJES, abajo): cada una tiene su carpeta de material y sus parámetros.
  encapuchado  material /home/claude/mascota:  encapuchado_220.png (personaje, 220 px de alto, pies abajo),
               recorte_crop.png (recorte grande, para el icono)
  picaro       material /home/claude/mascota2 (lo prepara limpiar.py desde hoja.png): base_220.png (BASE/COMBAT),
               stealth_220.png (STEALTH MODE), victory_pj_220.png + victory_cofre_220.png (VICTORY: personaje y el
               cofre que pisa, mismo lienzo), icono.png (PROFILE ICON, 128 px)

Animaciones (se dibujan a escala 220 px y se reducen a ALTO_PJ = 168 px de personaje, 2x de los 84 px por defecto):
  idle     24 fotogramas, 12 fps, bucle: flotación suave (+-3 px en pantalla a escala 1) + halo tenue + sombra
  aviso    36 fotogramas, 12 fps, bucle: fuego (tools/fuego.py; azul o morado con humo y pulso de ojos) + personaje
  nivel    40 fotogramas, 12 fps, una vez: salto con voltereta + cartel GOD (tools/subida.py, sin sombra en el suelo:
           sobre el panel se veía suelta bajo el personaje en el aire). nivel_frames: carpeta opcional con fotogramas
           ya hechos (subida_NN.png, suelo a 14 px del borde inferior) en vez de generarlos.
  dormido  24 fotogramas,  8 fps, bucle: idle lento al ~45 % + "z" pequeñas que suben
info.ini: [general] nombre, altoPersonaje, animaciones, icono; por animación frames, fps, w, h, pie (px desde abajo
hasta los pies), bucle (1/0), prefijo. icono.png: 128x128 para el selector de ajustes.
Los PNG se optimizan con pngquant si está instalado (si no, PIL optimize).
"""
import glob
import math
import os
import shutil
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
import fuego  # noqa: E402  (tools/fuego.py)
import subida  # noqa: E402  (tools/subida.py)

ALTO_ORIG = 220
ALTO_PJ = 168
S = ALTO_PJ / ALTO_ORIG
ICONO = 128

PERSONAJES = {
    "encapuchado": dict(
        nombre="Encapuchado", material="/home/claude/mascota",
        idle="encapuchado_220.png", aviso="encapuchado_220.png", paleta="azul", ojos=False,
        nivel_frames=None, nivel_pj="encapuchado_220.png", nivel_cofre=None, nivel_h=420, salto=165,
        halo=(60, 140, 255), z=((185, 215, 255), (20, 40, 90)), icono=None, icono_recorte="recorte_crop.png"),
    "picaro": dict(
        nombre="Pícaro", material="/home/claude/mascota2",
        idle="base_220.png", aviso="stealth_220.png", paleta="morado", ojos=True,
        nivel_frames=None, nivel_pj="victory_pj_220.png", nivel_cofre="victory_cofre_220.png", nivel_h=440, salto=160,
        halo=(150, 90, 255), z=((215, 190, 255), (45, 20, 85)), icono="icono.png", icono_recorte=None),
}


def premul_resize(img, size):
    """Reduce con LANCZOS en alfa premultiplicada (sin halos oscuros en los bordes)."""
    return img.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")


def escalar(frames, pie_orig):
    w0, h0 = frames[0].size
    w, h = max(1, round(w0 * S)), max(1, round(h0 * S))
    return [premul_resize(f, (w, h)) for f in frames], w, h, max(0, round(pie_orig * S))


def multiplicar_alfa(img, k):
    a = np.array(img).astype(np.float32)
    a[..., 3] *= k
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")


def sombra(W, suelo, ancho, alfa):
    lay = Image.new("RGBA", (W, suelo + 12), (0, 0, 0, 0))
    ImageDraw.Draw(lay).ellipse([W / 2 - ancho / 2, suelo - 6, W / 2 + ancho / 2, suelo + 5], fill=(0, 0, 0, alfa))
    return lay.filter(ImageFilter.GaussianBlur(3))


def halo_de(pj, color, radio=9):
    """Silueta del color del halo difuminada, con margen para el desenfoque."""
    m = 3 * radio
    a = Image.new("L", (pj.width + 2 * m, pj.height + 2 * m), 0)
    a.paste(pj.split()[3], (m, m))
    a = a.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(radio))
    lay = Image.new("RGBA", a.size, tuple(color) + (0,))
    lay.putalpha(a)
    return lay, m


def flotando(pj, n, W, H, pie, amp, halo_base, halo_var, color, ciclos_halo=1):
    """Personaje flotando (seno, bucle exacto de n fotogramas) con halo pulsante y sombra que se encoge al subir."""
    halo, m = halo_de(pj, color)
    frames = []
    for i in range(n):
        t = i / n
        dy = -amp * (1 - math.cos(2 * math.pi * t))              # 0 (pies en el suelo) .. -2*amp (arriba)
        c = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        suelo = H - pie
        alt = -dy / (2 * amp) if amp else 0                   # 0 abajo .. 1 arriba
        c.alpha_composite(sombra(W, suelo, 74 - 18 * alt, int(95 - 35 * alt)))
        x = (W - pj.width) // 2
        y = int(round(suelo - pj.height + dy))
        k = halo_base + halo_var * math.sin(2 * math.pi * t * ciclos_halo)
        c.alpha_composite(multiplicar_alfa(halo, k), (x - m, y - m))
        c.alpha_composite(pj, (x, y))
        frames.append(c)
    return frames


def ancho_lienzo(pj, minimo):
    return max(minimo, pj.width + 40 + (pj.width % 2))


def gen_idle(pj, p):
    W, H, PIE = ancho_lienzo(pj, 200), 264, 8
    amp = 6 / S  # recorrido de 6 px en pantalla a escala 1 (+-3 px) = 12 px en los assets 2x
    return flotando(pj, 24, W, H, PIE, amp, 0.42, 0.13, p["halo"]), PIE


def gen_dormido(pj, p):
    W, H, PIE = ancho_lienzo(pj, 240), 300, 8
    base = flotando(pj, 24, W, H, PIE, 2.0, 0.30, 0.06, p["halo"])
    try:
        fnt = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 40)
    except OSError:
        fnt = ImageFont.load_default()
    relleno, borde = p["z"]
    out = []
    n = len(base)
    x0, y0 = W // 2 + 30, H - PIE - ALTO_ORIG + 34          # junto a la cabeza, arriba a la derecha
    for i, fr in enumerate(base):
        c = multiplicar_alfa(fr, 0.45)
        for j in range(3):                                   # 3 "z" desfasadas, bucle exacto
            k = ((i / n) + j / 3) % 1.0
            tam = 0.50 + 0.50 * k
            al = math.sin(math.pi * k) ** 0.8 * 0.85
            zx = x0 + 52 * k + 6 * math.sin(2 * math.pi * k)
            zy = y0 - 70 * k
            g = Image.new("RGBA", (60, 60), (0, 0, 0, 0))
            ImageDraw.Draw(g).text((30, 30), "z", font=fnt, anchor="mm", fill=tuple(relleno) + (255,),
                                   stroke_width=2, stroke_fill=tuple(borde) + (255,))
            sz = max(1, int(60 * tam))
            g = multiplicar_alfa(g.resize((sz, sz), Image.LANCZOS), al)
            c.alpha_composite(g, (int(zx - sz / 2), int(zy - sz / 2)))
        out.append(c)
    return out, PIE


def gen_aviso(p):
    _, comp = fuego.generar(os.path.join(p["material"], p["aviso"]), paleta=p["paleta"], ojos=p["ojos"])
    return comp, fuego.PIE


def gen_nivel(p):
    if p["nivel_frames"]:
        rutas = sorted(glob.glob(os.path.join(p["material"], p["nivel_frames"], "subida_*.png")))
        if rutas:
            return [Image.open(r).convert("RGBA") for r in rutas], subida.SUELO_MARGEN
    pj = Image.open(os.path.join(p["material"], p["nivel_pj"])).convert("RGBA")
    cofre = Image.open(os.path.join(p["material"], p["nivel_cofre"])).convert("RGBA") if p["nivel_cofre"] else None
    return subida.generar(pj, cofre, H=p["nivel_h"], salto=p["salto"]), subida.SUELO_MARGEN


def gen_icono(p, destino):
    """icono.png de 128 px: el de la hoja si lo hay; si no, la cabeza del recorte grande sobre fondo oscuro."""
    if p["icono"]:
        ic = Image.open(os.path.join(p["material"], p["icono"])).convert("RGBA")
        if ic.size != (ICONO, ICONO):
            ic = premul_resize(ic, (ICONO, ICONO))
    else:
        src = Image.open(os.path.join(p["material"], p["icono_recorte"])).convert("RGBA")
        lado = src.width                                     # cuadrado de la parte de arriba (capucha y ojos)
        cab = src.crop((0, 0, lado, lado))
        R = 4 * ICONO                                        # se dibuja a 4x y se reduce
        fondo = Image.new("RGBA", (R, R), (0, 0, 0, 0))
        yy, xx = np.mgrid[0:R, 0:R] / R
        d = np.sqrt((xx - 0.5) ** 2 + (yy - 0.42) ** 2)
        k = np.clip(1 - d / 0.75, 0, 1)[..., None]
        col = np.array([14, 18, 34]) * (1 - k) + np.array([40, 70, 130]) * k
        fondo = Image.fromarray(np.dstack([col, np.full((R, R), 255)]).astype(np.uint8), "RGBA")
        cab = premul_resize(cab, (int(R * 0.92), int(R * 0.92)))
        halo, m = halo_de(cab, p["halo"], radio=14)
        x, y = (R - cab.width) // 2, int(R * 0.10)
        fondo.alpha_composite(multiplicar_alfa(halo, 0.55), (x - m, y - m))
        fondo.alpha_composite(cab, (x, y))
        mk = Image.new("L", (R, R), 0)
        ImageDraw.Draw(mk).rounded_rectangle([0, 0, R - 1, R - 1], radius=R // 9, fill=255)
        fondo.putalpha(Image.fromarray((np.array(mk) / 255.0 * np.array(fondo.split()[3])).astype(np.uint8)))
        ic = premul_resize(fondo, (ICONO, ICONO))
    tmp = os.path.join(tempfile.gettempdir(), "icono_mascota_tmp.png")
    ic.save(tmp)
    optimizar([tmp], destino, nombre="icono.png")


def medir_pie(img, umbral=200, cols=None):
    """px desde el borde inferior hasta la fila opaca más baja (>= 2 px con alfa >= umbral) del fotograma."""
    a = np.array(img)[..., 3]
    if cols:
        a = a[:, cols[0]:cols[1]]
    filas = np.where((a >= umbral).sum(1) >= 2)[0]
    return a.shape[0] - 1 - int(filas.max()) if len(filas) else -1


def verificar_pie(nombre, frames, pie, p):
    """Comprueba que 'pie' (info.ini) es la línea de los pies del fotograma 0 (±2 px): así AnchorTo apoya los pies
    de TODAS las animaciones en el mismo píxel. aviso: se mide el personaje sin fuego (el fuego llega al borde);
    nivel: solo a la derecha del centro (el cofre del pícaro baja de la línea de suelo por perspectiva)."""
    f0 = frames[0]
    if nombre == "aviso":
        pj = Image.open(os.path.join(p["material"], p["aviso"])).convert("RGBA")
        vacio = Image.new("RGBA", (fuego.W, fuego.H), (0, 0, 0, 0))
        f0, _, _, _ = escalar(fuego.componer([vacio], pj, p["paleta"]), fuego.PIE)
        f0 = f0[0]
        medido = medir_pie(f0)
    elif nombre == "nivel":
        w = f0.width
        medido = medir_pie(f0, cols=(w // 2 + round(w * 0.06), w // 2 + round(w * 0.16)))
    else:
        medido = medir_pie(f0, 80 if nombre == "dormido" else 200)
    if abs(medido - pie) > 2:
        raise SystemExit(f"{nombre}: pie={pie} en info.ini pero los pies están a {medido} px del borde inferior")
    return medido


def guardar(nombre, frames, carpeta_tmp):
    rutas = []
    for i, f in enumerate(frames):
        r = os.path.join(carpeta_tmp, f"{nombre}_{i:02d}.png")
        f.save(r)
        rutas.append(r)
    return rutas


def optimizar(rutas, destino, nombre=None):
    pq = shutil.which("pngquant")
    for r in rutas:
        d = os.path.join(destino, nombre or os.path.basename(r))
        ok = False
        if pq:
            p = subprocess.run([pq, "--quality=72-95", "--speed", "1", "--strip", "--force", "--output", d, r],
                               capture_output=True)
            ok = p.returncode == 0 and os.path.exists(d)
        if not ok:
            Image.open(r).save(d, optimize=True)
    return pq is not None


def generar_personaje(pid, salida_base):
    p = PERSONAJES[pid]
    salida = os.path.join(salida_base, pid)
    pj = Image.open(os.path.join(p["material"], p["idle"])).convert("RGBA")
    assert abs(pj.height - ALTO_ORIG) <= 1, f"se esperaba un personaje de {ALTO_ORIG} px de alto ({p['idle']})"
    os.makedirs(salida, exist_ok=True)
    for viejo in glob.glob(os.path.join(salida, "*.png")):
        os.remove(viejo)
    anims = [  # nombre, generador, fps, bucle
        ("idle", lambda: gen_idle(pj, p), 12, 1),
        ("aviso", lambda: gen_aviso(p), 12, 1),
        ("nivel", lambda: gen_nivel(p), 12, 0),
        ("dormido", lambda: gen_dormido(pj, p), 8, 1),
    ]
    ini = ["; Fotogramas de la mascota (generado por tools/generar_mascota.py, no editar a mano)",
           "; w, h, pie en px de los PNG; pie = px desde el borde inferior hasta los pies del personaje.",
           "[general]", f"nombre={p['nombre']}", f"altoPersonaje={ALTO_PJ}",
           "animaciones=" + ",".join(a[0] for a in anims), "icono=icono.png", ""]
    total = 0
    print(f"== {pid} -> {salida}")
    with tempfile.TemporaryDirectory() as tmp:
        for nombre, gen, fps, bucle in anims:
            frames, pie0 = gen()
            frames, w, h, pie = escalar(frames, pie0)
            medido = verificar_pie(nombre, frames, pie, p)
            rutas = guardar(nombre, frames, tmp)
            con_pq = optimizar(rutas, salida)
            tam = sum(os.path.getsize(os.path.join(salida, os.path.basename(r))) for r in rutas)
            total += tam
            print(f"{nombre:8s} {len(frames):2d} fotogramas {w}x{h} pie={pie} (medido {medido}) {fps} fps bucle={bucle} "
                  f"{tam / 1024:.0f} KB{' (pngquant)' if con_pq else ''}")
            ini += [f"[{nombre}]", f"frames={len(frames)}", f"fps={fps}", f"w={w}", f"h={h}", f"pie={pie}",
                    f"bucle={bucle}", f"prefijo={nombre}", ""]
    gen_icono(p, salida)
    total += os.path.getsize(os.path.join(salida, "icono.png"))
    # UTF-16 LE con BOM: el nombre lleva tildes ("Pícaro") y IniRead (GetPrivateProfileString) solo entiende
    # ANSI o UTF-16; con UTF-8 leería "PÃ­caro"
    with open(os.path.join(salida, "info.ini"), "w", encoding="utf-16", newline="\r\n") as fh:
        fh.write("\n".join(ini))
    print(f"total {total / 1024 / 1024:.2f} MB")


def main():
    quien = sys.argv[1] if len(sys.argv) > 1 else "todos"
    salida_base = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(AQUI), "assets", "mascota")
    ids = list(PERSONAJES) if quien == "todos" else [quien]
    for pid in ids:
        if pid not in PERSONAJES:
            raise SystemExit(f"mascota desconocida: {pid} (hay: {', '.join(PERSONAJES)})")
        generar_personaje(pid, salida_base)


if __name__ == "__main__":
    main()
