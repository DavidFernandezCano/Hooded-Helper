#!/usr/bin/env python3
"""Convierte el árbol de pasivas de PoE2 (tree.json o tree.lua de Path of Building PoE2)
al formato compacto que usa Hooded Helper para dibujar el minimapa: data/arbol_pasivas.json.

Uso:
  python tools/generar_arbol.py <origen.json|.lua> [--salida data/arbol_pasivas.json]
                                [--juego 0.5.x] [--fuente URL] [--fecha AAAA-MM-DD]

Sin dependencias (solo la biblioteca estándar). Solo LEE el origen como datos: el .lua no se
ejecuta, se analiza con un lector de tablas mínimo.

Formato de salida (contrato con lib/, compacto, UTF-8 sin BOM):
  {"formato":"hooded-helper-arbol","version":1,"juego":"0.5.x","fuente":"<url>","generado":"AAAA-MM-DD",
   "limites":[xmin,ymin,xmax,ymax],
   "nodos":{"<id>":{"n":"Nombre","x":-1234,"y":567,"t":"N","c":["<id>",...]}, ...},
   "inicios":{"Shadow":"<id>","Monk":"<id>",...}}
  t: s pequeño · N notable · K keystone · J hueco de joya · I inicio de clase · A atributo
Se excluyen maestrías (isOnlyImage), nodos de ascendencia, opciones de elección múltiple y
nodos sin grupo/posición. Las conexiones van en ambos sentidos y solo entre nodos incluidos.
Las posiciones se calculan como Path of Building (PassiveTree.lua, ProcessNode):
  x = grupo.x + sin(ángulo) * radio_órbita ;  y = grupo.y - cos(ángulo) * radio_órbita
con ángulo = constants.orbitAnglesByOrbit[órbita][índice] (o, si falta, CalcOrbitAngles de PoB).
"""
import argparse
import datetime
import json
import math
import os
import sys
from collections import Counter, deque

DEFAULT_FUENTE = ("https://raw.githubusercontent.com/PathOfBuildingCommunity/"
                  "PathOfBuilding-PoE2/dev/src/TreeData/0_5/tree.json")


# ----------------------------------------------------------------------------- lector Lua
class LuaError(Exception):
    pass


def leer_lua(texto):
    """Analiza 'return { ... }' (formato de PoB) a dict/list/str/num/bool/None. No ejecuta nada."""
    i = 0
    n = len(texto)

    def espacios():
        nonlocal i
        while i < n:
            c = texto[i]
            if c in " \t\r\n":
                i += 1
            elif texto.startswith("--", i):
                if texto.startswith("--[[", i):
                    fin = texto.find("]]", i)
                    i = n if fin < 0 else fin + 2
                else:
                    fin = texto.find("\n", i)
                    i = n if fin < 0 else fin + 1
            else:
                break

    def cadena():
        nonlocal i
        q = texto[i]
        i += 1
        partes = []
        while i < n:
            c = texto[i]
            if c == q:
                i += 1
                return "".join(partes)
            if c == "\\":
                i += 1
                e = texto[i]
                mapa = {"n": "\n", "t": "\t", "r": "\r", "\\": "\\", '"': '"', "'": "'", "\n": "\n"}
                if e in mapa:
                    partes.append(mapa[e])
                    i += 1
                elif e.isdigit():
                    j = i
                    while j < n and j < i + 3 and texto[j].isdigit():
                        j += 1
                    partes.append(chr(int(texto[i:j])))
                    i = j
                else:
                    partes.append(e)
                    i += 1
            else:
                partes.append(c)
                i += 1
        raise LuaError("cadena sin cerrar")

    def numero():
        nonlocal i
        j = i
        if texto[j] in "+-":
            j += 1
        while j < n and (texto[j].isalnum() or texto[j] in ".+-"):
            if texto[j] in "+-" and texto[j - 1] not in "eE":
                break
            j += 1
        s = texto[i:j]
        i = j
        try:
            if s.lower().startswith(("0x", "-0x")):
                return int(s, 16)
            v = float(s)
            return int(v) if v.is_integer() and "." not in s and "e" not in s.lower() else v
        except ValueError:
            raise LuaError("número no válido: %r" % s)

    def nombre():
        nonlocal i
        j = i
        while j < n and (texto[j].isalnum() or texto[j] == "_"):
            j += 1
        s = texto[i:j]
        i = j
        return s

    def valor():
        nonlocal i
        espacios()
        c = texto[i]
        if c == "{":
            return tabla()
        if c in "\"'":
            return cadena()
        if c.isdigit() or c in "-+." :
            return numero()
        s = nombre()
        if s == "true":
            return True
        if s == "false":
            return False
        if s == "nil":
            return None
        raise LuaError("valor inesperado %r en posición %d" % (s or c, i))

    def tabla():
        nonlocal i
        i += 1  # {
        dic = {}
        lista = []
        while True:
            espacios()
            if texto[i] == "}":
                i += 1
                break
            if texto[i] == "[":
                i += 1
                k = valor()
                espacios()
                if texto[i] != "]":
                    raise LuaError("falta ] en %d" % i)
                i += 1
                espacios()
                if texto[i] != "=":
                    raise LuaError("falta = en %d" % i)
                i += 1
                dic[k] = valor()
            elif texto[i].isalpha() or texto[i] == "_":
                j = i
                k = nombre()
                espacios()
                if i < n and texto[i] == "=" and not texto.startswith("==", i):
                    i += 1
                    dic[k] = valor()
                else:
                    i = j
                    lista.append(valor())
            else:
                lista.append(valor())
            espacios()
            if texto[i] in ",;":
                i += 1
        if lista and not dic:
            return lista
        for idx, v in enumerate(lista, 1):
            dic[idx] = v
        # tabla con claves 1..n → lista
        if dic and all(isinstance(k, int) for k in dic):
            ks = sorted(dic)
            if ks == list(range(1, len(ks) + 1)):
                return [dic[k] for k in ks]
        return dic

    espacios()
    if texto.startswith("return", i):
        i += 6
    return valor()


# ----------------------------------------------------------------------------- utilidades
def angulos_pob(nodos_en_orbita):
    """Copia de PassiveTreeClass:CalcOrbitAngles (PoB PoE2)."""
    if nodos_en_orbita == 16:
        grados = [0, 30, 45, 60, 90, 120, 135, 150, 180, 210, 225, 240, 270, 300, 315, 330]
    elif nodos_en_orbita == 40:
        grados = [0, 10, 20, 30, 40, 45, 50, 60, 70, 80, 90, 100, 110, 120, 130, 135, 140, 150,
                  160, 170, 180, 190, 200, 210, 220, 225, 230, 240, 250, 260, 270, 280, 290, 300,
                  310, 315, 320, 330, 340, 350]
    else:
        grados = [360 * k / nodos_en_orbita for k in range(nodos_en_orbita + 1)]
    return [math.radians(g) for g in grados]


def como_lista_1(x):
    """Lista Lua (índices desde 1) a dict {1: ..}. Acepta list (JSON: pos 0 = índice 1) o dict."""
    if x is None:
        return {}
    if isinstance(x, list):
        return {k + 1: v for k, v in enumerate(x) if v is not None}
    return {int(k): v for k, v in x.items() if v is not None}


def como_lista(x):
    if x is None:
        return []
    if isinstance(x, dict):
        return [x[k] for k in sorted(x, key=lambda z: int(z))]
    return list(x)


def cargar(ruta):
    with open(ruta, "r", encoding="utf-8-sig") as f:
        texto = f.read()
    if ruta.lower().endswith(".lua"):
        return leer_lua(texto)
    return json.loads(texto)


# ----------------------------------------------------------------------------- conversión
def convertir(arbol, avisos):
    const = arbol.get("constants") or {}
    radios = como_lista(const.get("orbitRadii"))
    por_orbita = como_lista(const.get("skillsPerOrbit"))
    angulos = [como_lista(a) for a in como_lista(const.get("orbitAnglesByOrbit"))]
    if not angulos:
        avisos.append("El origen no trae orbitAnglesByOrbit: uso CalcOrbitAngles de PoB.")
        angulos = [angulos_pob(k) for k in por_orbita]
    grupos = como_lista_1(arbol.get("groups"))
    nodos_or = arbol.get("nodes") or {}
    if isinstance(nodos_or, list):
        nodos_or = {str(v.get("skill")): v for v in nodos_or if isinstance(v, dict)}

    incluidos = {}
    excl = Counter()
    for k, v in nodos_or.items():
        if not isinstance(v, dict):
            continue
        nid = str(v.get("skill", k))
        if v.get("ascendancyName") or v.get("isAscendancyStart"):
            excl["ascendencia"] += 1
            continue
        if v.get("isOnlyImage") or v.get("isMastery"):
            excl["maestría"] += 1
            continue
        if v.get("isMultipleChoiceOption"):
            excl["opción múltiple"] += 1
            continue
        g = grupos.get(v.get("group")) if v.get("group") is not None else None
        o, oi = v.get("orbit"), v.get("orbitIndex")
        if g is None or o is None or oi is None or o >= len(radios):
            excl["sin posición"] += 1
            continue
        try:
            ang = angulos[o][oi]
        except IndexError:
            ang = 2 * math.pi * oi / max(1, por_orbita[o])
            avisos.append("Nodo %s: índice de órbita %s/%s fuera de tabla" % (nid, o, oi))
        r = radios[o]
        x = g["x"] + math.sin(ang) * r
        y = g["y"] - math.cos(ang) * r
        if v.get("classesStart"):
            t = "I"
        elif v.get("isKeystone"):
            t = "K"
        elif v.get("isJewelSocket"):
            t = "J"
        elif v.get("isNotable"):
            t = "N"
        elif v.get("isAttribute"):
            t = "A"
        else:
            t = "s"
        nombre = v.get("name") or v.get("dn") or ""
        incluidos[nid] = {"n": nombre, "x": int(round(x)), "y": int(round(y)), "t": t,
                          "_c": set(), "_cls": como_lista(v.get("classesStart")),
                          "_raw": v}

    # conexiones en ambos sentidos, solo entre incluidos
    for nid, d in incluidos.items():
        v = d["_raw"]
        vecinos = []
        for c in como_lista(v.get("connections")):
            vecinos.append(str(c.get("id") if isinstance(c, dict) else c))
        vecinos += [str(c) for c in como_lista(v.get("out"))]
        vecinos += [str(c) for c in como_lista(v.get("in"))]
        for w in vecinos:
            if w != nid and w in incluidos:
                d["_c"].add(w)
                incluidos[w]["_c"].add(nid)

    # inicios por clase
    inicios = {}
    for nid, d in incluidos.items():
        for cl in d["_cls"]:
            inicios.setdefault(str(cl), nid)

    # nodos aislados (sin ninguna conexión) que no son inicio: fuera (p. ej. huecos «Sinister»)
    aislados = [nid for nid, d in incluidos.items() if not d["_c"] and d["t"] != "I"]
    for nid in aislados:
        avisos.append("Excluido nodo aislado %s «%s»" % (nid, incluidos[nid]["n"]))
        del incluidos[nid]
    excl["aislado"] += len(aislados)

    # conexidad desde los inicios
    vistos = set()
    cola = deque(set(inicios.values()))
    vistos.update(cola)
    while cola:
        a = cola.popleft()
        for b in incluidos[a]["_c"]:
            if b not in vistos:
                vistos.add(b)
                cola.append(b)
    no_alcanzables = [nid for nid in incluidos if nid not in vistos]

    nodos = {}
    for nid in sorted(incluidos, key=int):
        d = incluidos[nid]
        nodos[nid] = {"n": d["n"], "x": d["x"], "y": d["y"], "t": d["t"],
                      "c": sorted(d["_c"], key=int)}
    if nodos:
        xs = [d["x"] for d in nodos.values()]
        ys = [d["y"] for d in nodos.values()]
        limites = [min(xs), min(ys), max(xs), max(ys)]
    else:
        limites = [0, 0, 0, 0]
    return nodos, inicios, limites, excl, no_alcanzables


def main(argv=None):
    ap = argparse.ArgumentParser(description="Genera data/arbol_pasivas.json desde tree.json/tree.lua de PoB PoE2")
    ap.add_argument("origen")
    ap.add_argument("--salida", default=os.path.join("data", "arbol_pasivas.json"))
    ap.add_argument("--juego", default="0.5.x")
    ap.add_argument("--fuente", default=DEFAULT_FUENTE)
    ap.add_argument("--fecha", default=datetime.date.today().isoformat())
    a = ap.parse_args(argv)

    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    avisos = []
    arbol = cargar(a.origen)
    nodos, inicios, limites, excl, no_alc = convertir(arbol, avisos)

    salida = {"formato": "hooded-helper-arbol", "version": 1, "juego": a.juego,
              "fuente": a.fuente, "generado": a.fecha, "limites": limites,
              "nodos": nodos, "inicios": inicios}
    datos = json.dumps(salida, ensure_ascii=False, separators=(",", ":"))
    os.makedirs(os.path.dirname(os.path.abspath(a.salida)), exist_ok=True)
    with open(a.salida, "w", encoding="utf-8", newline="") as f:
        f.write(datos)

    tipos = Counter(d["t"] for d in nodos.values())
    aristas = sum(len(d["c"]) for d in nodos.values()) // 2
    nombres = {"s": "pequeños", "N": "notables", "K": "keystones", "J": "huecos de joya",
               "I": "inicios de clase", "A": "atributos"}
    print("Árbol generado: %s (%d bytes)" % (a.salida, len(datos.encode("utf-8"))))
    print("Nodos: %d  ·  conexiones: %d" % (len(nodos), aristas))
    for t in "sANKJI":
        print("  %-17s %5d" % (nombres[t], tipos.get(t, 0)))
    print("Excluidos: " + ", ".join("%s %d" % (k, v) for k, v in sorted(excl.items())))
    print("Límites: %s" % limites)
    print("Inicios: " + ", ".join("%s=%s" % (k, v) for k, v in sorted(inicios.items())))
    for cl in ("Shadow", "Duelist"):
        if cl not in inicios:
            avisos.append("No hay inicio para la clase %s en este árbol" % cl)
    if no_alc:
        avisos.append("%d nodos no alcanzables desde los inicios (ej.: %s)" % (
            len(no_alc), ", ".join("%s «%s»" % (x, nodos[x]["n"]) for x in no_alc[:8])))
    dup = [n for n, c in Counter(d["n"] for d in nodos.values() if d["t"] == "N").items() if c > 1]
    if dup:
        avisos.append("%d nombres de notable repetidos (el lector coge el primero): %s" % (
            len(dup), ", ".join(sorted(dup)[:10])))
    if avisos:
        print("Avisos (%d):" % len(avisos))
        for x in avisos[:40]:
            print("  - " + x)
        if len(avisos) > 40:
            print("  ... y %d más" % (len(avisos) - 40))
    return 0


if __name__ == "__main__":
    sys.exit(main())
