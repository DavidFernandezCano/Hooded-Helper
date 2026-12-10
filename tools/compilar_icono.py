#!/usr/bin/env python3
"""Genera assets/icono.ico (16/24/32/48/64/128/256) con la cabeza del encapuchado.

Uso: python3 tools/compilar_icono.py [origen.png] [salida.ico]
Origen por defecto: /home/claude/mascota/recorte_crop.png (el recorte a resolución completa del que sale
encapuchado_220.png); si no existe, encapuchado_220.png. La cabeza se recorta, se centra sobre un disco
pizarra con borde azul (para que se lea sobre barras de tareas claras y oscuras) y en tamaños pequeños
se refuerzan los ojos.
"""
import sys, os
from PIL import Image, ImageDraw, ImageFilter, ImageEnhance

SIZES = [16, 24, 32, 48, 64, 128, 256]
HERE = os.path.dirname(os.path.abspath(__file__))
DEF_SRC = "/home/claude/mascota/recorte_crop.png"
ALT_SRC = "/home/claude/mascota/encapuchado_220.png"
DEF_OUT = os.path.join(HERE, "..", "assets", "icono.ico")


def head_crop(src):
    im = Image.open(src).convert("RGBA")
    w, h = im.size
    # La capucha ocupa ~el 45 % superior de la figura (recorte_crop: y 8..448 de 988); se toma hasta el 60 %.
    top = int(h * 0.008)
    bot = int(h * 0.60)  # se incluye algo de capa: el círculo la recorta (sin borde plano abajo)
    head = im.crop((0, top, w, bot))
    bb = head.getbbox()
    head = head.crop(bb)
    return head


def render(head, size, sharp):
    S = 1024  # se dibuja grande y se reduce (antialias)
    canvas = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(canvas)
    pad = int(S * 0.02)
    rim = int(S * (0.055 if size <= 24 else 0.04))
    # disco de fondo: pizarra azulada (contrasta con la capucha gris oscura) + borde azul de los ojos
    d.ellipse((pad, pad, S - pad, S - pad), fill=(111, 182, 255, 255))
    d.ellipse((pad + rim, pad + rim, S - pad - rim, S - pad - rim), fill=(58, 74, 99, 255))
    # cabeza: ancho ~92 % del disco, centrada; la parte de abajo se corta con el círculo
    hw = int(S * (0.96 if size <= 24 else 0.90))
    hh = int(head.height * hw / head.width)
    hd = head.resize((hw, hh), Image.LANCZOS)
    if size <= 32:
        hd = ImageEnhance.Contrast(hd).enhance(1.25)
        hd = ImageEnhance.Brightness(hd).enhance(1.15)
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    x = (S - hw) // 2
    y = int(S * 0.10)
    layer.alpha_composite(hd, (x, y))
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).ellipse((pad + rim // 2, pad + rim // 2, S - pad - rim // 2, S - pad - rim // 2), fill=255)
    # la capucha puede sobresalir por arriba del disco (más vistoso), el resto se recorta al círculo
    top_mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(top_mask).rectangle((0, 0, S, int(S * 0.5)), fill=255)
    from PIL import ImageChops
    mask = ImageChops.lighter(mask, top_mask)
    la = layer.split()[3]
    layer.putalpha(ImageChops.multiply(la, mask))
    canvas.alpha_composite(layer)
    out = canvas.resize((size, size), Image.LANCZOS)
    if sharp:
        out = out.filter(ImageFilter.UnsharpMask(radius=0.6, percent=90, threshold=1))
    return out


def boost_eyes(img, head_box_ratio=None):
    """En 16/24 px: los píxeles azulados más brillantes se saturan a cian claro para que los ojos se vean."""
    px = img.load()
    w, h = img.size
    for yy in range(h):
        for xx in range(w):
            r, g, b, a = px[xx, yy]
            if a > 0 and b > 150 and b > r + 50 and g > 90 and yy > h * 0.3 and yy < h * 0.85 \
                    and w * 0.12 < xx < w * 0.88:
                px[xx, yy] = (min(255, r + 70), min(255, g + 60), 255, a)
    return img


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else (DEF_SRC if os.path.exists(DEF_SRC) else ALT_SRC)
    out = sys.argv[2] if len(sys.argv) > 2 else DEF_OUT
    head = head_crop(src)
    imgs = []
    for s in SIZES:
        im = render(head, s, sharp=s <= 48)
        if s <= 24:
            im = boost_eyes(im)
        imgs.append(im)
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    big = imgs[-1]
    big.save(out, format="ICO", sizes=[(s, s) for s in SIZES], append_images=imgs[:-1])
    # vista previa (no se distribuye)
    prev = Image.new("RGBA", (sum(SIZES) + 10 * len(SIZES) + 10, 276), (240, 240, 240, 255))
    prev2 = Image.new("RGBA", prev.size, (32, 32, 32, 255))
    x = 10
    for s, im in zip(SIZES, imgs):
        prev.alpha_composite(im, (x, 10)); prev2.alpha_composite(im, (x, 10)); x += s + 10
    both = Image.new("RGBA", (prev.width, prev.height * 2))
    both.paste(prev, (0, 0)); both.paste(prev2, (0, prev.height))
    both.save("/tmp/icono_preview.png")
    print("icono:", os.path.abspath(out), "tamaños", SIZES, "origen", src)


if __name__ == "__main__":
    main()
