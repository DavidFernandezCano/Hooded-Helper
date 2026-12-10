#!/usr/bin/env python3
"""generar_manifest.py — genera manifest.txt para el actualizador de Hooded Helper.

Uso:
    python3 tools/generar_manifest.py <carpeta_programa> [--version 2026.12.11-1] [--notas "Actos 5 y 6"]
                                      [--salida ruta/manifest.txt]

Lista TODOS los archivos de consejos/, data/, builds/ y assets/ (si existe) con su tamaño y SHA-256
y escribe <carpeta_programa>/manifest.txt (o --salida). Todo lo demás (lib/, *.ahk, *.exe,
config.ini, mis_notas.txt, estado/, backup/, ...) queda fuera. Aplica las mismas reglas que
lib/Updater.ahk: los archivos que el actualizador rechazaría (extensión no permitida, ocultos,
nombres reservados...) se omiten con un aviso. data/version.txt no entra en el manifest (lo escribe
el actualizador), pero si se pasa --version se actualiza también en la carpeta.

Sin --version: usa la fecha de hoy AAAA.MM.DD-N, con N = siguiente al del manifest.txt existente
si es del mismo día (si no, 1).
"""
import argparse
import datetime
import hashlib
import os
import re
import sys

CARPETAS = ["consejos", "data", "builds", "assets"]
EXT_PERMITIDAS = {"txt", "ini", "md", "csv", "json", "png", "jpg", "jpeg", "gif", "webp", "bmp", "ico",
                  "wav", "mp3", "ogg", "ttf", "otf"}
EXT_EJECUTABLES = set(("ahk,ah2,ahk2,exe,dll,com,bat,cmd,ps1,psm1,psd1,vbs,vbe,js,jse,wsf,wsh,wsc,msi,"
                       "msp,scr,lnk,url,reg,hta,cpl,pif,jar,py,pyw,sys,drv,ocx,inf,chm,msc,application,"
                       "gadget,sct,xll").split(","))
SEGMENTOS_PROHIBIDOS = {"estado", "backup", "lib"}
NOMBRES_PROHIBIDOS = {"config.ini", "mis_notas.txt", "desktop.ini"}
IGNORAR_SILENCIO = {"thumbs.db", ".ds_store", "desktop.ini"}
MAX_TAM = 50 * 1024 * 1024
RE_VERSION = re.compile(r"^[0-9A-Za-z][0-9A-Za-z._-]{0,39}$")
RE_RESERVADO = re.compile(r"^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])(\..*)?$", re.I)
RE_PROHIBIDOS = re.compile(r'[\x00-\x1f\x7f<>:"|?*\\]')


def motivo_rechazo(ruta):
    """Mismas reglas que Updater.RutaValida. Devuelve None si es válida o el motivo."""
    if not ruta or len(ruta) > 200:
        return "vacía o demasiado larga"
    if RE_PROHIBIDOS.search(ruta):
        return "caracteres no permitidos"
    if ruta[0] in "/~":
        return "ruta absoluta"
    segs = ruta.split("/")
    if len(segs) < 2:
        return "fuera de las carpetas permitidas"
    for i, s in enumerate(segs):
        if s == "":
            return "segmento vacío"
        if s in (".", ".."):
            return "contiene . o .."
        if s.startswith("."):
            return "oculto"
        if s.endswith(".") or s.endswith(" ") or s.startswith(" "):
            return "nombre acabado en punto o con espacios"
        if RE_RESERVADO.match(s):
            return "nombre reservado de Windows"
        if 0 < i < len(segs) - 1 and s.lower() in SEGMENTOS_PROHIBIDOS:
            return "carpeta protegida"
    if segs[0].lower() not in CARPETAS:
        return "fuera de las carpetas permitidas"
    nombre = segs[-1].lower()
    if nombre in NOMBRES_PROHIBIDOS:
        return "archivo protegido"
    m = re.search(r"\.([a-z0-9]+)$", nombre)
    if not m:
        return "sin extensión"
    if m.group(1) in EXT_EJECUTABLES:
        return "extensión ejecutable"
    if m.group(1) not in EXT_PERMITIDAS:
        return "tipo de archivo no permitido"
    return None


def sha256(ruta):
    h = hashlib.sha256()
    with open(ruta, "rb") as f:
        for bloque in iter(lambda: f.read(1 << 20), b""):
            h.update(bloque)
    return h.hexdigest()


def version_por_defecto(manifest_previo):
    hoy = datetime.date.today().strftime("%Y.%m.%d")
    n = 1
    try:
        with open(manifest_previo, encoding="utf-8-sig") as f:
            for linea in f:
                m = re.match(r"\s*version\s*=\s*(\d{4}\.\d{2}\.\d{2})-(\d+)\s*$", linea)
                if m and m.group(1) == hoy:
                    n = int(m.group(2)) + 1
                    break
    except OSError:
        pass
    return f"{hoy}-{n}"


def main():
    ap = argparse.ArgumentParser(description="Genera manifest.txt para el actualizador de Hooded Helper.")
    ap.add_argument("carpeta", help="carpeta del programa (la raíz del repositorio de actualizaciones)")
    ap.add_argument("--version", help="versión, p. ej. 2026.12.11-1 (por defecto: fecha de hoy)")
    ap.add_argument("--notas", default="", help="notas de la versión (una línea)")
    ap.add_argument("--salida", help="ruta del manifest (por defecto <carpeta>/manifest2.txt; manifest.txt queda congelado para los .exe v1.0)")
    a = ap.parse_args()

    raiz = os.path.abspath(a.carpeta)
    if not os.path.isdir(raiz):
        sys.exit(f"No existe la carpeta {raiz}")
    salida = os.path.abspath(a.salida) if a.salida else os.path.join(raiz, "manifest2.txt")
    version = a.version or version_por_defecto(salida)
    if not RE_VERSION.match(version):
        sys.exit(f"Versión no válida: {version!r} (usa letras, números, '.', '-' o '_')")
    notas = " / ".join(x.strip() for x in a.notas.splitlines() if x.strip())

    archivos, avisos = [], []
    for carpeta in CARPETAS:
        base = os.path.join(raiz, carpeta)
        if not os.path.isdir(base):
            if carpeta != "assets":
                avisos.append(f"no existe {carpeta}/")
            continue
        for dirpath, dirnames, filenames in os.walk(base):
            dirnames[:] = sorted(d for d in dirnames if not d.startswith(".") and d != "__pycache__")
            for nombre in sorted(filenames):
                full = os.path.join(dirpath, nombre)
                rel = os.path.relpath(full, raiz).replace(os.sep, "/")
                if rel.lower() == "data/version.txt" or nombre.lower() in IGNORAR_SILENCIO:
                    continue
                if os.path.islink(full) or not os.path.isfile(full):
                    avisos.append(f"omitido {rel}: no es un archivo normal")
                    continue
                motivo = motivo_rechazo(rel)
                if motivo:
                    avisos.append(f"omitido {rel}: {motivo}")
                    continue
                tam = os.path.getsize(full)
                if tam > MAX_TAM:
                    avisos.append(f"omitido {rel}: más de 50 MB")
                    continue
                archivos.append((rel, tam, sha256(full)))

    archivos.sort(key=lambda x: x[0].lower())
    lineas = ["# Manifest de Hooded Helper — generado por tools/generar_manifest.py",
              f"version={version}"]
    if notas:
        lineas.append(f"notas={notas}")
    lineas += [f"archivo={r}|{t}|{h}" for r, t, h in archivos]
    with open(salida, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lineas) + "\n")

    if a.version:
        vdir = os.path.join(raiz, "data")
        if os.path.isdir(vdir):
            with open(os.path.join(vdir, "version.txt"), "w", encoding="utf-8", newline="\n") as f:
                f.write(version + "\n")

    for av in avisos:
        print("AVISO:", av, file=sys.stderr)
    print(f"{salida}: versión {version}, {len(archivos)} archivos")


if __name__ == "__main__":
    main()
