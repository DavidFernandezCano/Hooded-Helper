"""Lectura/escritura de lang/es.ini y lang/en.ini (formato de lib/I18n.ahk).

Formato: UTF-8 con BOM, una entrada por línea `clave=texto`; `\\n` = salto de línea, `\\\\` = barra
invertida (cualquier otra `\\x` se deja tal cual); líneas `; comentario` y `[sección]` se ignoran
al leer. `set_keys` actualiza las claves existentes en su sitio y añade las nuevas al final de su
sección `[seccion]` (la crea si no existe). Es idempotente.
"""
import os, re

HEADER = {
    "es": "; Hooded Helper · textos de la interfaz en español (UTF-8). clave=texto · \\n = salto de línea\n",
    "en": "; Hooded Helper · user interface texts in English (UTF-8). key=text · \\n = line break\n",
}

def escape(texto):
    """Texto real -> valor del .ini."""
    out = []
    i = 0
    while i < len(texto):
        c = texto[i]
        if c == "\n":
            out.append("\\n")
        elif c == "\\" and i + 1 < len(texto) and texto[i + 1] in "n\\":
            out.append("\\\\")
        elif c == "\\" and i + 1 == len(texto):
            out.append("\\")
        else:
            out.append(c)
        i += 1
    return "".join(out)

def unescape(valor):
    out, i = [], 0
    while i < len(valor):
        c = valor[i]
        if c == "\\" and i + 1 < len(valor):
            d = valor[i + 1]
            if d == "n":
                out.append("\n"); i += 2; continue
            if d == "\\":
                out.append("\\"); i += 2; continue
        out.append(c); i += 1
    return "".join(out)

def read(path):
    """dict clave -> texto real (desescapado)."""
    d = {}
    if not os.path.exists(path):
        return d
    for linea in open(path, encoding="utf-8-sig").read().split("\n"):
        l = linea.rstrip("\r").lstrip(" \t")
        if not l or l[0] in ";#[":
            continue
        p = l.find("=")
        if p < 1:
            continue
        k = l[:p].strip()
        if k:
            d[k] = unescape(l[p + 1:])
    return d

def set_keys(path, lang, seccion, pares):
    """pares: lista de (clave, texto real). Crea/actualiza el archivo."""
    lineas = open(path, encoding="utf-8-sig").read().split("\n") if os.path.exists(path) else [HEADER[lang].rstrip("\n")]
    while lineas and lineas[-1] == "":
        lineas.pop()
    idx = {}
    for n, l in enumerate(lineas):
        s = l.lstrip()
        if s and s[0] not in ";#[" and "=" in s:
            idx[s[:s.find("=")].strip()] = n
    nuevas = []
    for k, v in pares:
        linea = f"{k}={escape(v)}"
        if k in idx:
            lineas[idx[k]] = linea
        else:
            nuevas.append(linea)
    if nuevas:
        cab = f"[{seccion}]"
        if cab in lineas:
            # final de la sección = antes de la siguiente [cabecera] (o del archivo)
            n = lineas.index(cab) + 1
            while n < len(lineas) and not lineas[n].startswith("["):
                n += 1
            while n > 0 and lineas[n - 1] == "":
                n -= 1
            lineas[n:n] = nuevas
        else:
            lineas += ["", cab] + nuevas
    open(path, "w", encoding="utf-8-sig", newline="\n").write("\n".join(lineas) + "\n")
