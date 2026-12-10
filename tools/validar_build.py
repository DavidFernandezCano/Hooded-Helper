#!/usr/bin/env python3
"""Valida un archivo de build de Hooded Helper (formato JSON v1, "hooded-helper-build").

Uso:  python3 validar_build.py builds/Mi_Build.json [otra.json ...]
      python3 validar_build.py - < build.json          (lee de la entrada estándar)
      python3 validar_build.py --alias data/comercio_alias.md build.json
      python3 validar_build.py --estricto build.json   (los avisos también cuentan como error)

Sin dependencias (Python 3.8+). Errores con su ruta JSON, p. ej.  tramos[2].gemas[0].habilidad: falta
Sale con código 0 si no hay errores (los avisos no bloquean), 1 si hay errores, 2 si no se pudo leer.
Los alias de stats se leen de data/comercio_alias.md y de la sección [stats] de data/comercio.txt
(junto a esta herramienta: ../data/); si no están, usa la lista de respaldo de abajo.
"""
import json, os, re, sys

FORMATO = "hooded-helper-build"
MAX_TEXTO = 110
CLASES = {"Warrior", "Mercenary", "Ranger", "Huntress", "Monk", "Witch", "Sorceress", "Druid",
          "Duelist", "Shadow", "Marauder", "Templar"}
ASCENDENCIAS = {
    "Warrior": {"Titan", "Warbringer", "Smith of Kitava"},
    "Mercenary": {"Tactician", "Witchhunter", "Gemling Legionnaire"},
    "Ranger": {"Deadeye", "Pathfinder"},
    "Huntress": {"Amazon", "Ritualist", "Spirit Walker"},
    "Monk": {"Invoker", "Acolyte of Chayula", "Martial Artist"},
    "Witch": {"Infernalist", "Blood Mage", "Lich", "Abyssal Lich"},
    "Sorceress": {"Stormweaver", "Chronomancer", "Disciple of Varashta"},
    "Druid": {"Oracle", "Shaman"},
    "Duelist": {"Knight", "Master-at-Arms"},
    "Shadow": {"Assassin", "Infiltrator"},
}
HUECOS = {"arma", "arma2", "casco", "pechera", "guantes", "botas", "cinturon", "amuleto", "anillo",
          "anillo2", "frasco", "charm", "joya"}
TIPOS = {"HAZ", "COMPRA", "VIGILA", "INFO"}
# Respaldo si no se encuentra data/comercio_alias.md ni data/comercio.txt
ALIAS_RESPALDO = set("""
vida es escudo_energia armadura evasion mana regen_vida regen_mana vida_al_matar mana_al_matar
res_fuego res_frio res_rayo res_caos res_elem res_ele res_total res_todas ms vel
fuerza destreza inteligencia atributos espiritu espiritu_base
dano_fisico dano_fisico_pct velocidad_ataque vel_ataque dano_elemental_ataques precision crit dano_critico
dano_hechizos velocidad_lanzamiento dano_elemental dano_fuego dano_frio dano_rayo dano_caos dano_minions
nivel_hechizos nivel_fuego nivel_frio nivel_rayo nivel_caos nivel_fisico nivel_minions nivel_minion
nivel_proyectiles nivel_proyectil nivel_cuerpo_a_cuerpo nivel_melee
rareza huecos_runa pdps edps dps aps crit_base armadura_total evasion_total es_total bloqueo calidad ilvl lvl
""".split())
CAMPOS = {
    "": {"formato", "version", "build", "tramos", "equipo_final"},
    "build": {"nombre", "clase", "ascendencia", "version_juego", "autor", "fuente", "idioma", "resumen"},
    "tramo": {"desde", "hasta", "titulo", "gemas", "bases", "pasivas", "consejos"},
    "gema": {"habilidad", "principal", "desde_nivel", "soportes", "nota"},
    "base": {"hueco", "base", "nivel_objeto", "nivel_personaje", "stats", "nota"},
    "pasiva": {"nombre", "nota"},
    "consejo": {"tipo", "texto", "importante"},
}
# Soportes realistas por nivel de personaje (2 huecos de base; Lesser/Greater/Perfect Jeweller's Orb)
def soportes_max(nivel):
    return 2 if nivel < 20 else 3 if nivel < 40 else 4 if nivel < 60 else 5


def cargar_alias(rutas_extra=()):
    """Alias válidos: comercio_alias.md + [stats] de comercio.txt (si existen), o el respaldo."""
    base = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data")
    alias, fuentes = set(), []
    for ruta in list(rutas_extra) + [os.path.join(base, "comercio_alias.md")]:
        if os.path.isfile(ruta):
            with open(ruta, encoding="utf-8-sig") as f:
                for linea in f:
                    m = re.match(r"^\s*\|\s*`([a-z][a-z0-9_]*)`\s*\|", linea)   # filas de tabla | `alias` |
                    if m:
                        alias.add(m.group(1))
            fuentes.append(ruta)
    txt = os.path.join(base, "comercio.txt")
    if os.path.isfile(txt):
        seccion = ""
        with open(txt, encoding="utf-8-sig") as f:
            for linea in f:
                s = linea.strip()
                if s.startswith("["):
                    seccion = s.lower()
                elif seccion == "[stats]" and "=" in s and not s.startswith(("#", ";")):
                    alias.add(s.split("=", 1)[0].split("@", 1)[0].strip())
        fuentes.append(txt)
    alias = {a.lower() for a in alias}
    return (alias, fuentes) if alias else (set(ALIAS_RESPALDO), ["lista de respaldo"])


class Validador:
    def __init__(self, alias):
        self.alias = alias
        self.errores, self.avisos = [], []

    def err(self, ruta, msg):
        self.errores.append((ruta or "(raíz)", msg))

    def aviso(self, ruta, msg):
        self.avisos.append((ruta or "(raíz)", msg))

    # ---------------------------------------------------------------- tipos básicos
    @staticmethod
    def es_entero(v):
        return isinstance(v, int) and not isinstance(v, bool)

    def campos_desconocidos(self, obj, tipo, ruta):
        for k in obj:
            if k not in CAMPOS[tipo]:
                self.aviso(f"{ruta}.{k}" if ruta else k, "campo desconocido (se ignora)")

    def texto(self, obj, clave, ruta, obligatorio=False, maximo=MAX_TEXTO):
        r = f"{ruta}.{clave}" if ruta else clave
        if clave not in obj or obj[clave] is None:
            if obligatorio:
                self.err(r, "falta")
            return None
        v = obj[clave]
        if not isinstance(v, str):
            self.err(r, f"debe ser texto (es {type(v).__name__})")
            return None
        if obligatorio and not v.strip():
            self.err(r, "está vacío")
        if maximo and len(v) > maximo:
            self.err(r, f"{len(v)} caracteres (máximo {maximo})")
        if "\n" in v:
            self.err(r, "no puede tener saltos de línea")
        if re.search(r"online|in person|en persona", v, re.I):
            self.aviso(r, "el comercio va siempre con Instant Buyout, nunca 'online / in person'")
        if re.search(r"\b[GP]\d+_\w+", v):
            self.aviso(r, "parece un ID de zona: la guía de actos/zonas la hace Exile-UI, no la build")
        return v

    def entero(self, obj, clave, ruta, obligatorio=False, minimo=1, maximo=100):
        r = f"{ruta}.{clave}"
        if clave not in obj or obj[clave] is None:
            if obligatorio:
                self.err(r, "falta")
            return None
        v = obj[clave]
        if not self.es_entero(v):
            self.err(r, f"debe ser un número entero (es {json.dumps(v, ensure_ascii=False)})")
            return None
        if not minimo <= v <= maximo:
            self.err(r, f"{v} fuera de rango ({minimo}-{maximo})")
            return None
        return v

    def booleano(self, obj, clave, ruta):
        if clave in obj and obj[clave] is not None and not isinstance(obj[clave], bool):
            self.err(f"{ruta}.{clave}", "debe ser true o false (sin comillas)")

    def lista(self, obj, clave, ruta, obligatorio=False):
        r = f"{ruta}.{clave}" if ruta else clave
        if clave not in obj or obj[clave] is None:
            if obligatorio:
                self.err(r, "falta")
            return []
        if not isinstance(obj[clave], list):
            self.err(r, "debe ser una lista [ ... ]")
            return []
        return obj[clave]

    def objeto(self, v, ruta):
        if not isinstance(v, dict):
            self.err(ruta, "debe ser un objeto { ... }")
            return False
        return True

    # ---------------------------------------------------------------- piezas
    def stats(self, obj, ruta):
        lista = self.lista(obj, "stats", ruta)
        for i, s in enumerate(lista):
            r = f"{ruta}.stats[{i}]"
            if not isinstance(s, str) or not s.strip():
                self.err(r, "debe ser un alias de stat (texto)")
                continue
            alias, _, minimo = s.strip().partition(":")      # "vida" o "vida:60"
            if alias.lower() not in self.alias:
                self.aviso(r, f"alias desconocido '{alias}' (no rompe nada; solo no se usa en la búsqueda)")
            if minimo and not re.fullmatch(r"\d+(\.\d+)?", minimo.strip()):
                self.aviso(r, f"mínimo '{minimo}' no es un número (formato \"alias:N\")")
        if len(lista) > 4:
            self.aviso(f"{ruta}.stats", f"{len(lista)} stats: pon 1-4 (más filtros = menos resultados en el trade)")

    def base(self, b, ruta, tramo=None):
        if not self.objeto(b, ruta):
            return 0
        self.campos_desconocidos(b, "base", ruta)
        hueco = b.get("hueco")
        if hueco is None:
            self.err(f"{ruta}.hueco", "falta")
        elif hueco not in HUECOS:
            self.err(f"{ruta}.hueco", f"'{hueco}' no válido; usa uno de: {', '.join(sorted(HUECOS))}")
        self.texto(b, "base", ruta, obligatorio=True)
        self.entero(b, "nivel_objeto", ruta)
        npj = self.entero(b, "nivel_personaje", ruta)
        if tramo and npj is None and "nivel_personaje" not in b:
            self.aviso(f"{ruta}.nivel_personaje", "falta: el programa usará el inicio del tramo")
        if tramo and npj is not None:
            d, h = tramo
            if d is not None and h is not None and not d <= npj <= h:
                self.aviso(f"{ruta}.nivel_personaje", f"{npj} fuera del tramo {d}-{h}")
        self.stats(b, ruta)
        self.texto(b, "nota", ruta)
        return 1

    def gema(self, g, ruta, desde, hasta, usados):
        if not self.objeto(g, ruta):
            return False
        self.campos_desconocidos(g, "gema", ruta)
        nombre = self.texto(g, "habilidad", ruta, obligatorio=True)
        self.booleano(g, "principal", ruta)
        dn = self.entero(g, "desde_nivel", ruta)
        if dn is not None and hasta is not None and dn > hasta:
            self.err(f"{ruta}.desde_nivel", f"{dn} es mayor que el final del tramo ({hasta}): nunca se vería")
        sop = self.lista(g, "soportes", ruta)
        vistos = set()
        for j, s in enumerate(sop):
            r = f"{ruta}.soportes[{j}]"
            if not isinstance(s, str) or not s.strip():
                self.err(r, "debe ser el nombre de una gema de soporte (texto)")
                continue
            if s in vistos:
                self.err(r, f"'{s}' repetido en la misma habilidad")
            vistos.add(s)
            if s in usados and usados[s] != nombre:
                self.aviso(r, f"'{s}' también está en '{usados[s]}': en PoE2 cada soporte va en una sola habilidad a la vez")
            usados.setdefault(s, nombre)
        if len(sop) > 5:
            self.err(f"{ruta}.soportes", f"{len(sop)} soportes (una gema tiene como mucho 5 huecos)")
        else:
            ref = max(desde or 1, dn or 1)
            if len(sop) > soportes_max(ref):
                self.aviso(f"{ruta}.soportes", f"{len(sop)} soportes a nivel {ref} es poco realista "
                           f"(orientativo: 2 hasta ~20, 3 hasta ~40, 4 hasta ~60, 5 en mapas)")
        self.texto(g, "nota", ruta)
        return g.get("principal") is True

    def tramo(self, t, ruta):
        if not self.objeto(t, ruta):
            return None, None, (0, 0, 0, 0)
        self.campos_desconocidos(t, "tramo", ruta)
        d = self.entero(t, "desde", ruta, obligatorio=True)
        h = self.entero(t, "hasta", ruta, obligatorio=True)
        if d is not None and h is not None and d > h:
            self.err(f"{ruta}.hasta", f"'hasta' ({h}) es menor que 'desde' ({d})")
            h = None
        self.texto(t, "titulo", ruta, obligatorio=True)
        gemas = self.lista(t, "gemas", ruta)
        usados, principales = {}, 0
        for j, g in enumerate(gemas):
            principales += self.gema(g, f"{ruta}.gemas[{j}]", d, h, usados)
        if gemas and principales == 0:
            self.aviso(f"{ruta}.gemas", "ninguna habilidad tiene \"principal\": true")
        if principales > 1:
            self.aviso(f"{ruta}.gemas", f"{principales} habilidades marcadas como principal (lo normal es 1)")
        if len(gemas) > 6:
            self.aviso(f"{ruta}.gemas", f"{len(gemas)} habilidades: el panel solo enseña 4")
        if not gemas:
            self.aviso(f"{ruta}.gemas", "tramo sin gemas")
        bases = self.lista(t, "bases", ruta)
        nb = sum(self.base(b, f"{ruta}.bases[{j}]", (d, h)) for j, b in enumerate(bases))
        pas = self.lista(t, "pasivas", ruta)
        for j, p in enumerate(pas):
            r = f"{ruta}.pasivas[{j}]"
            if self.objeto(p, r):
                self.campos_desconocidos(p, "pasiva", r)
                self.texto(p, "nombre", r, obligatorio=True)
                self.texto(p, "nota", r)
        con = self.lista(t, "consejos", ruta)
        for j, c in enumerate(con):
            r = f"{ruta}.consejos[{j}]"
            if not self.objeto(c, r):
                continue
            self.campos_desconocidos(c, "consejo", r)
            tipo = c.get("tipo")
            if tipo is None:
                self.err(f"{r}.tipo", "falta")
            elif tipo not in TIPOS:
                self.err(f"{r}.tipo", f"'{tipo}' no válido; usa HAZ, COMPRA, VIGILA o INFO (en mayúsculas)")
            self.texto(c, "texto", r, obligatorio=True)
            self.booleano(c, "importante", r)
        return d, h, (len(gemas), nb, len(pas), len(con))

    # ---------------------------------------------------------------- documento
    def validar(self, doc):
        if not isinstance(doc, dict):
            self.err("", "el JSON debe ser un objeto { ... }")
            return None
        self.campos_desconocidos(doc, "", "")
        if doc.get("formato") != FORMATO:
            self.err("formato", f"debe ser \"{FORMATO}\"" + ("" if "formato" in doc else " (falta)"))
        if not (self.es_entero(doc.get("version")) and doc.get("version") == 1):
            self.err("version", "debe ser 1 (número, sin comillas)" + ("" if "version" in doc else " (falta)"))
        info = {}
        b = doc.get("build")
        if b is None:
            self.err("build", "falta")
        elif self.objeto(b, "build"):
            info = b
            self.campos_desconocidos(b, "build", "build")
            self.texto(b, "nombre", "build", obligatorio=True)
            clase = self.texto(b, "clase", "build", obligatorio=True)
            asc = self.texto(b, "ascendencia", "build")
            todas = {a: c for c, s in ASCENDENCIAS.items() for a in s}
            if clase and clase not in CLASES:
                if clase in todas:
                    self.err("build.clase", f"'{clase}' es una ascendencia: aquí va la clase base ({todas[clase]}) "
                             "y la ascendencia en build.ascendencia")
                else:
                    self.aviso("build.clase", f"clase desconocida '{clase}' (esperado: {', '.join(sorted(CLASES))})")
            if asc:
                if asc not in todas:
                    self.aviso("build.ascendencia", f"ascendencia desconocida '{asc}'")
                elif clase in CLASES and todas[asc] != clase:
                    self.err("build.ascendencia", f"'{asc}' es de {todas[asc]}, no de {clase}")
            vj = self.texto(b, "version_juego", "build")
            if vj is None:
                self.aviso("build.version_juego", "falta (p. ej. \"0.5\" o \"1.0\")")
            self.texto(b, "autor", "build")
            self.texto(b, "fuente", "build", maximo=0)
            idioma = self.texto(b, "idioma", "build")
            if idioma is None:
                self.aviso("build.idioma", "falta (\"es\" o \"en\"); se supone \"es\"")
            elif idioma not in ("es", "en"):
                self.aviso("build.idioma", f"'{idioma}' no es \"es\" ni \"en\"")
            self.texto(b, "resumen", "build")
        tramos = self.lista(doc, "tramos", "", obligatorio=True)
        if "tramos" in doc and isinstance(doc["tramos"], list) and not tramos:
            self.err("tramos", "está vacía: hace falta al menos un tramo (1..100)")
        tot = [0, 0, 0, 0]
        prev = None  # (indice, desde, hasta)
        for i, t in enumerate(tramos):
            r = f"tramos[{i}]"
            d, h, cuentas = self.tramo(t, r)
            tot = [a + c for a, c in zip(tot, cuentas)]
            if d is None or h is None:
                prev = None
                continue
            if prev is None and i == 0 and d != 1:
                self.err(f"{r}.desde", f"el primer tramo debe empezar en 1 (empieza en {d})")
            if prev is not None:
                pi, pd, ph = prev
                if d < pd:
                    self.err(f"{r}.desde", f"tramos desordenados: empieza en {d}, antes que tramos[{pi}] "
                             f"({pd}-{ph}); ordénalos de menor a mayor nivel")
                elif d <= ph:
                    self.err(f"{r}.desde", f"se solapa con tramos[{pi}] (que llega hasta {ph}); "
                             f"debería empezar en {ph + 1}")
                elif d > ph + 1:
                    self.err(f"{r}.desde", f"hueco: ningún tramo cubre los niveles {ph + 1}-{d - 1}")
            prev = (i, d, h)
        if tramos and prev is not None and prev[2] != 100:
            self.err(f"tramos[{prev[0]}].hasta", f"el último tramo debe terminar en 100 (termina en {prev[2]})")
        eq = self.lista(doc, "equipo_final", "")
        neq = sum(self.base(e, f"equipo_final[{j}]") for j, e in enumerate(eq))
        if not eq:
            self.aviso("equipo_final", "vacío o ausente: pon el equipo final del PoB")
        return {"nombre": info.get("nombre", "") if isinstance(info, dict) else "",
                "clase": info.get("clase", "") if isinstance(info, dict) else "",
                "ascendencia": info.get("ascendencia", "") if isinstance(info, dict) else "",
                "tramos": len(tramos), "gemas": tot[0], "bases": tot[1], "pasivas": tot[2],
                "consejos": tot[3], "equipo_final": neq}


def _sin_duplicados(pares):
    d = {}
    for k, v in pares:
        if k in d:
            _sin_duplicados.repetidas.append(k)
        d[k] = v
    return d
_sin_duplicados.repetidas = []


def _no_constantes(nombre):
    raise ValueError(f"{nombre} no es JSON válido")


def parsear(texto):
    """Devuelve (doc, avisos). Tolera BOM y texto/``` alrededor del objeto (con aviso)."""
    avisos = []
    texto = texto.lstrip("﻿")
    _sin_duplicados.repetidas = []
    def carga(t):
        return json.loads(t, object_pairs_hook=_sin_duplicados, parse_constant=_no_constantes)
    try:
        doc = carga(texto)
    except json.JSONDecodeError as e:
        a, b = texto.find("{"), texto.rfind("}")
        if a > 0 or (b != -1 and texto[b + 1:].strip()):
            try:
                doc = carga(texto[a:b + 1])
                avisos.append(("(raíz)", "había texto o ``` fuera del JSON; se ha ignorado"))
            except json.JSONDecodeError:
                raise e
        else:
            raise
    for k in _sin_duplicados.repetidas:
        avisos.append((k, "clave repetida en un mismo objeto (vale la última)"))
    return doc, avisos


def validar_texto(texto, alias=None):
    """API para otros scripts: devuelve dict(ok, errores[(ruta,msg)], avisos[(ruta,msg)], resumen)."""
    v = Validador(alias if alias is not None else cargar_alias()[0])
    try:
        doc, av = parsear(texto)
    except (json.JSONDecodeError, ValueError) as e:
        if isinstance(e, json.JSONDecodeError):
            v.err("(json)", f"{e.msg} (línea {e.lineno}, col {e.colno})")
        else:
            v.err("(json)", str(e))
        return {"ok": False, "errores": v.errores, "avisos": [], "resumen": None}
    v.avisos.extend(av)
    res = v.validar(doc)
    return {"ok": not v.errores, "errores": v.errores, "avisos": v.avisos, "resumen": res}


def main(argv):
    estricto = "--estricto" in argv
    args, alias_extra, i = [], [], 0
    argv = [a for a in argv if a != "--estricto"]
    while i < len(argv):
        if argv[i] == "--alias" and i + 1 < len(argv):
            alias_extra.append(argv[i + 1]); i += 2; continue
        if argv[i] in ("-h", "--help"):
            print(__doc__); return 0
        args.append(argv[i]); i += 1
    if not args:
        print(__doc__); return 2
    alias, _ = cargar_alias(alias_extra)
    peor = 0
    for ruta in args:
        try:
            texto = sys.stdin.read() if ruta == "-" else open(ruta, encoding="utf-8").read()
        except (OSError, UnicodeDecodeError) as e:
            print(f"{ruta}: no se puede leer ({e})"); peor = max(peor, 2); continue
        r = validar_texto(texto, alias)
        malo = bool(r["errores"]) or (estricto and bool(r["avisos"]))
        s = r["resumen"]
        if s:
            cab = (f"{s['tramos']} tramos, {s['gemas']} gemas, {s['bases']} bases, {s['pasivas']} pasivas, "
                   f"{s['consejos']} consejos, {s['equipo_final']} piezas finales")
        else:
            cab = "no es JSON válido"
        estado = "ERROR" if malo else "OK"
        print(f"{ruta}: {estado} ({cab}) · {len(r['errores'])} errores · {len(r['avisos'])} avisos")
        for rr, m in r["errores"]:
            print(f"  ERROR  {rr}: {m}")
        for rr, m in r["avisos"]:
            print(f"  aviso  {rr}: {m}")
        if malo:
            peor = max(peor, 1)
    return peor


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
