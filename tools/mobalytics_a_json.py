#!/usr/bin/env python3
"""Convierte una guía de build de PoE2 de mobalytics.gg en un JSON de build v1 de Hooded Helper.

Uso:  python tools/mobalytics_a_json.py <pagina.html | URL> [--salida builds/X.json] [--idioma es|en]
                                         [--forzar]
      --salida -   escribe el JSON en la salida estándar.
      Sin --salida se guarda en builds/<Nombre_De_La_Guia>.json (no sobrescribe sin --forzar).

Mobalytics suele bloquear las descargas automáticas (Cloudflare). Si pasa, abre la guía en el navegador,
guárdala con Ctrl+S («Página web, solo HTML» o «completa», da igual) y pasa el .html.

Qué lee: el JSON que la página trae en `window.__PRELOADED_STATE__` (documento de la build: variantes con
gemas, soportes, equipo y notables; y los textos de las secciones: dónde cae cada gema, orden de mejora,
regex de tienda, prioridades de stats, TLDR de ascendencia y rotaciones). Lo que no se deduce con seguridad
lleva «[?]». Al terminar pasa el validador (tools/validar_build.py) y enseña el resultado.
Sin dependencias (Python 3.8+).
"""
import json, math, os, re, sys, urllib.error, urllib.request

AQUI = os.path.dirname(os.path.abspath(__file__))
RAIZ = os.path.normpath(os.path.join(AQUI, ".."))
MAX = 110
UA = ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) "
      "Chrome/131.0.0.0 Safari/537.36")

# Nivel de gema -> nivel mínimo de personaje (COMO_CREAR_UNA_BUILD.md, sección 0)
GEMA_PJ = [1, 3, 6, 10, 14, 18, 22, 26, 31, 36, 41, 46, 52, 58, 64, 66, 72, 78, 84, 90]
NV_ESPIRITU = 10          # primer espíritu (King in the Mists, ~nv 10)
NV_ASCENDENCIA = 22       # 1ª ascendencia ~nv 22-25
# Bases que no están en las tablas de COMO_CREAR_UNA_BUILD.md (nivel requerido; dagas, dic-2026)
BASES_EXTRA = {"Crone Knife": 6, "Simple Dagger": 12, "Skinning Knife": 16, "Engraved Knife": 27,
               "Obsidian Dagger": 33, "Kris Knife": 49, "Arcane Dirk": 56, "Cinquedea": 65}

HUECO_SLOT = {"mainHand": "arma", "offHand": "arma2", "helmet": "casco", "body": "pechera",
              "gloves": "guantes", "boots": "botas", "belt": "cinturon", "amulet": "amuleto",
              "leftRing": "anillo", "rightRing": "anillo2"}
ORDEN_HUECO = ["arma", "arma2", "botas", "guantes", "anillo", "anillo2", "amuleto", "casco", "pechera",
               "cinturon"]
CLAVE_HUECO = [(r"dagger|sword|axe|mace|bow|staff|wand|sceptre|spear|claw|flail|crossbow|weapon|talisman",
                ["arma"]),
               (r"shield|buckler|focus|quiver|off.?hand", ["arma2"]),
               (r"boot", ["botas"]), (r"ring", ["anillo", "anillo2"]), (r"glove", ["guantes"]),
               (r"helm", ["casco"]), (r"body|chest", ["pechera"]), (r"amulet", ["amuleto"]),
               (r"belt", ["cinturon"])]
# Texto de prioridades de stats (inglés) -> alias de data/comercio_alias.md
ALIAS_STAT = [(r"%\s*IPD|increased physical", "dano_fisico_pct"),
              (r"flat phys|physical damage", "dano_fisico"),
              (r"flat (?:lightning|fire|cold)|(?:lightning|fire|cold) damage to attacks",
               "dano_elemental_ataques"),
              (r"melee skills", "nivel_melee"), (r"projectile skills", "nivel_proyectiles"),
              (r"spell skills", "nivel_hechizos"), (r"minion skills", "nivel_minions"),
              (r"attack speed", "velocidad_ataque"), (r"cast speed", "velocidad_lanzamiento"),
              (r"movement speed", "ms"), (r"resist", "res_elem"), (r"\blife\b", "vida"),
              (r"armour", "armadura"), (r"evasion", "evasion"), (r"energy shield", "es"),
              (r"spirit", "espiritu"), (r"crit", "crit"), (r"\bmana\b", "mana")]
TRAD_STAT = [(r"%\s*IPD", "% físico"), (r"Flat Phys(ical)?", "físico plano"),
             (r"Flat Lightning", "rayo plano"), (r"Flat Fire/Cold", "fuego/frío plano"),
             (r"Flat Fire", "fuego plano"), (r"Flat Cold", "frío plano"),
             (r"\+#\s*(to\s*)?(Level of all\s*)?Melee Skills", "+nivel melee"),
             (r"\+#\s*(to\s*)?(Level of all\s*)?Projectile Skills", "+nivel proyectiles"),
             (r"\+#\s*(to\s*)?(Level of all\s*)?Spell Skills", "+nivel hechizos"),
             (r"Attack Speed", "vel. ataque"), (r"Cast Speed", "vel. lanzamiento"),
             (r"Movement Speed", "vel. movimiento"), (r"Resist(ance)?s?", "res"), (r"\bLife\b", "vida"),
             (r"Armour", "armadura"), (r"Evasion", "evasión"), (r"Energy Shield", "escudo de energía"),
             (r"Spirit", "espíritu"), (r"Crit(ical)?( Strike)?( Chance)?", "crítico"), (r"\bMana\b", "maná")]

T = {
    "es": {
        "la_da": "La da: {}", "espiritu": "Gema de espíritu: necesita 30 de espíritu (~nv 10); se pone y no se toca",
        "dup": "{s} va en {h} (cada soporte, en una sola habilidad)", "hueco": "hueco extra: {}",
        "orden": "Mejora gemas en este orden: {}.", "limpieza": "Limpieza", "jefes": "Jefes",
        "regex": "Regex de tienda de la guía: {}", "asc": "1ª ascendencia ({asc}): {a}; luego {r} [?]",
        "asc1": "Ascendencia ({asc}): {a} [?]", "unlock": "Nv {n}: la guía comenta {x} como opción [?]",
        "esp_alt": "Espíritu más adelante según la guía: {} [?]", "dos": "Busca dos (una para cada mano)",
        "sin_nivel": "nivel de la base desconocido [?]", "notable": "{}º notable de la guía",
        "keystone": "{}ª keystone de la guía", "set": "en el árbol del set de armas {}",
        "final": "Equipo de la última variante de la guía ({}), no de mapas [?]",
        "soportes": "Hasta {} soportes por habilidad", "y": " y ", "o": " o ", "mas": " y más",
        "resumen": "{cl}: {p} con {o}; convertida de una guía de mobalytics.",
        "resumen1": "{cl}: {p}; convertida de una guía de mobalytics.",
        "sin_consejos": "Revisa la guía original para este tramo [?]",
        "antes": "Usa {a} antes de {b} (lo recomienda la guía).", "acto": "Acto", "actos": "Actos",
        "nv": "Nv {}-{}",
    },
    "en": {
        "la_da": "From: {}", "espiritu": "Spirit gem: needs 30 spirit (~lvl 10); set it and forget it",
        "dup": "{s} goes on {h} (each support on one skill only)", "hueco": "extra socket: {}",
        "orden": "Level gems in this order: {}.", "limpieza": "Clear", "jefes": "Bosses",
        "regex": "Guide's vendor regex: {}", "asc": "1st ascendancy ({asc}): {a}; then {r} [?]",
        "asc1": "Ascendancy ({asc}): {a} [?]", "unlock": "Lvl {n}: the guide mentions {x} as an option [?]",
        "esp_alt": "Later spirit gem per the guide: {} [?]", "dos": "Get two (one per hand)",
        "sin_nivel": "base level unknown [?]", "notable": "Guide's notable #{}",
        "keystone": "Guide's keystone #{}", "set": "on the weapon set {} tree",
        "final": "Gear from the guide's last variant ({}), not endgame [?]",
        "soportes": "Up to {} supports per skill", "y": " and ", "o": " or ", "mas": " and more",
        "resumen": "{cl}: {p} with {o}; converted from a mobalytics guide.",
        "resumen1": "{cl}: {p}; converted from a mobalytics guide.",
        "sin_consejos": "Check the original guide for this stage [?]",
        "antes": "Use {a} before {b} (as the guide suggests).", "acto": "Act", "actos": "Acts",
        "nv": "Lvl {}-{}",
    },
}


def soportes_max(nivel):
    return 2 if nivel < 20 else 3 if nivel < 40 else 4 if nivel < 60 else 5


def aviso(msg):
    print("aviso: " + msg, file=sys.stderr)


def slug(s):
    return re.sub(r"[^a-z0-9]+", "-", (s or "").lower()).strip("-")


def cabe(partes, sufijo="", sep="; ", maximo=MAX):
    """Une partes con sep sin pasar de maximo (descarta las que no caben); sufijo siempre al final."""
    out = ""
    extra = (" " + sufijo) if sufijo else ""
    for p in partes:
        if not p:
            continue
        cand = (out + sep + p) if out else p
        while len(cand) + len(extra) > maximo and " > " in p:
            p = p.rsplit(" > ", 1)[0]
            cand = (out + sep + p) if out else p
        if len(cand) + len(extra) <= maximo:
            out = cand
    if not out and partes:
        p = next((x for x in partes if x), "")
        out = p[:maximo - len(extra) - 1].rstrip() + "…" if len(p) + len(extra) > maximo else p
    return (out + extra).strip()


def lista_natural(nombres, L):
    nombres = [n for n in nombres if n]
    if len(nombres) <= 1:
        return "".join(nombres)
    return ", ".join(nombres[:-1]) + L["y"] + nombres[-1]


# ---------------------------------------------------------------------------------------- entrada
def leer_entrada(arg):
    """Devuelve (texto, url_o_None)."""
    if re.match(r"https?://", arg, re.I):
        req = urllib.request.Request(arg, headers={
            "User-Agent": UA, "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
            "Accept-Language": "en-US,en;q=0.9"})
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                texto = r.read().decode("utf-8", errors="replace")
        except urllib.error.HTTPError as e:
            raise SystemExit(f"No se pudo descargar ({e.code}): mobalytics bloquea a veces las descargas "
                             "automáticas.\nAbre la guía en el navegador, guárdala con Ctrl+S y pásame el .html.")
        except (urllib.error.URLError, OSError) as e:
            raise SystemExit(f"No se pudo descargar la página: {e}")
        if "__PRELOADED_STATE__" not in texto:
            raise SystemExit("La página descargada no trae los datos de la guía (¿comprobación de Cloudflare?).\n"
                             "Abre la guía en el navegador, guárdala con Ctrl+S y pásame el .html.")
        return texto, arg
    try:
        with open(arg, encoding="utf-8", errors="replace") as f:
            return f.read(), None
    except OSError as e:
        raise SystemExit(f"No se puede leer {arg}: {e}")


def extraer_estado(texto):
    t = texto.lstrip("﻿").lstrip()
    if t.startswith("{"):
        return json.loads(t)
    i = texto.find("__PRELOADED_STATE__")
    if i < 0:
        raise SystemExit("No encuentro window.__PRELOADED_STATE__ en el HTML: ¿es una guía de mobalytics.gg "
                         "guardada con Ctrl+S?")
    i = texto.index("=", i) + 1
    try:
        estado, _ = json.JSONDecoder().raw_decode(texto[i:].lstrip())
    except json.JSONDecodeError as e:
        raise SystemExit(f"No se pudo leer el JSON de __PRELOADED_STATE__: {e}")
    return estado


def url_canonica(texto):
    for pat in (r'<link[^>]*rel="canonical"[^>]*href="([^"]+)"', r'<meta[^>]*property="og:url"[^>]*content="([^"]+)"'):
        m = re.search(pat, texto)
        if m:
            return m.group(1)
    return None


def buscar_documento(estado):
    """El contenedor {content, data:{buildVariants...}} (búsqueda por la clave buildVariants)."""
    pila = [estado]
    suelto = None
    while pila:
        o = pila.pop()
        if isinstance(o, dict):
            d = o.get("data")
            if isinstance(d, dict) and "buildVariants" in d:
                return o
            if "buildVariants" in o and suelto is None:
                suelto = o
            pila.extend(o.values())
        elif isinstance(o, list):
            pila.extend(o)
    if suelto is not None:
        return {"content": [], "data": suelto}
    raise SystemExit("No encuentro el documento de la build (clave buildVariants) en los datos de la página.")


# ---------------------------------------------------------------------------------------- texto enriquecido
class Linea:
    def __init__(self, tipo, texto, widgets):
        self.tipo, self.texto, self.widgets = tipo, texto, widgets   # widgets: [(label, grupo)]

    def gemas(self, grupo):
        return [l for l, g in self.widgets if g == grupo]


def lineas(rt):
    """Texto enriquecido (Lexical) de mobalytics -> lista de Linea (encabezados, párrafos, elementos)."""
    if rt is None:
        return []
    if isinstance(rt, str):
        try:
            rt = json.loads(rt)
        except ValueError:
            return [Linea("p", l.strip(), []) for l in rt.splitlines() if l.strip()]
    if isinstance(rt, dict) and "value" in rt and "type" not in rt:
        return lineas(rt["value"])
    if isinstance(rt, dict) and "root" in rt:
        rt = rt["root"]
    out = []

    def inline(n, acc):
        t = n.get("type")
        if t == "text":
            acc[0].append(n.get("text") or "")
        elif t == "static-data-widget":
            lab = n.get("label") or ""
            acc[0].append(lab)
            acc[1].append((lab, n.get("groupId") or ""))
        elif t == "linebreak":
            acc[0].append(" ")
        else:
            for c in n.get("children") or []:
                if isinstance(c, dict):
                    inline(c, acc)

    def bloque(n):
        t = n.get("type")
        if t in ("paragraph", "heading", "listitem", "quote"):
            acc, sub = ([], []), []
            for c in n.get("children") or []:
                if isinstance(c, dict) and c.get("type") == "list":
                    sub.append(c)
                elif isinstance(c, dict):
                    inline(c, acc)
            txt = re.sub(r"\s+", " ", "".join(acc[0])).strip()
            if txt:
                out.append(Linea({"heading": "h", "listitem": "li"}.get(t, "p"), txt, acc[1]))
            for s in sub:
                bloque(s)
        else:
            for c in n.get("children") or []:
                if isinstance(c, dict):
                    bloque(c)
    if isinstance(rt, dict):
        bloque(rt)
    return out


def rich_de_bloque(b):
    d = b.get("data") or {}
    for k, v in d.items():
        if k.startswith(("description", "simplifiedContent")) and v:
            return lineas(v)
    return []


# ---------------------------------------------------------------------------------------- tablas de bases
def cargar_bases():
    niveles = dict(BASES_EXTRA)
    ruta = os.path.join(RAIZ, "builds", "COMO_CREAR_UNA_BUILD.md")
    if not os.path.isfile(ruta):
        return niveles
    with open(ruta, encoding="utf-8-sig") as f:
        for linea in f:
            m = re.match(r"^\|\s*([^|]+?)\s*\|\s*([^|]+)\|\s*$", linea)
            m2 = re.match(r"^- \*\*[^*]+\*\*:\s*(.+)$", linea)
            if m:
                col, entradas = m.group(1), m.group(2)
            elif m2:
                col, entradas = "", m2.group(1)
            else:
                continue
            for e in entradas.split(","):
                mm = re.match(r"^\s*(.+?)\s+(\d+)\s*$", e)
                if not mm:
                    continue
                nombre, nv = mm.group(1), int(mm.group(2))
                if " " not in nombre and re.fullmatch(r"[A-Z][A-Za-z]+", col or ""):
                    nombre = f"{nombre} {col}"
                niveles.setdefault(nombre, nv)
    return niveles


def cargar_soportes():
    """slug -> nombre de data/gemas_soporte.txt (para escribir bien los nombres sacados de gemSlug)."""
    ruta = os.path.join(RAIZ, "data", "gemas_soporte.txt")
    nombres = {}
    if os.path.isfile(ruta):
        with open(ruta, encoding="utf-8-sig") as f:
            for l in f:
                if l.strip() and not l.startswith("#") and "|" in l:
                    n = l.split("|", 1)[0].strip()
                    nombres[slug(n)] = n
    return nombres


ROMANOS = {"i", "ii", "iii", "iv", "v"}
MENORES = {"of", "the", "and", "to", "a", "in", "on"}


def nombre_de_slug(s, conocidos):
    if s in conocidos:
        return conocidos[s]
    partes = s.split("-")
    out = []
    for i, p in enumerate(partes):
        if p in ROMANOS and i > 0:
            out.append(p.upper())
        elif p in MENORES and i > 0:
            out.append(p)
        else:
            out.append(p[:1].upper() + p[1:])
    return " ".join(out)


# ---------------------------------------------------------------------------------------- lectura de la guía
def rango_variante(titulo):
    m = re.search(r"(\d+)\s*(?:-|–|—|to)\s*(\d+)", titulo or "")
    if m:
        return int(m.group(1)), int(m.group(2))
    m = re.search(r"(\d+)\s*\+", titulo or "")
    if m:
        return int(m.group(1)), 100
    m = re.search(r"(?:level|lvl|nivel)\s*(\d+)", titulo or "", re.I)
    if m:
        return int(m.group(1)), None
    return None, None


class Guia:
    """Todo lo que se saca del documento de mobalytics, ya ordenado por variante."""

    def __init__(self, cont, url):
        self.url = url
        d = cont.get("data") or {}
        self.nombre = re.sub(r"\s+", " ", d.get("name") or "Build de mobalytics").strip()
        self.pob = d.get("pobCode")
        self.autor = ((cont.get("author") or {}).get("name") or "").strip()
        tags = (cont.get("tags") or {}).get("data") or []
        self.clase = next((t.get("name") for t in tags if t.get("groupSlug") == "class"), "") or ""
        self.asc = next((t.get("name") for t in tags if t.get("groupSlug") == "ascendancy"), "") or ""
        patch = next((t.get("name") for t in tags if t.get("groupSlug") == "patch"), "") or ""
        m = re.search(r"\[(\d+\.\d+)", self.nombre) or re.search(r"(\d+\.\d+)", patch)
        self.version = m.group(1) if m else ""
        bloques = cont.get("content") or []
        self.por_id = {b.get("id"): b for b in bloques if isinstance(b, dict)}
        valores = ((d.get("buildVariants") or {}).get("values")) or []
        cvar = None
        for b in bloques:
            if "ContentVariants" in (b.get("__typename") or "") or (b.get("data") or {}).get("childrenVariants"):
                cvar = (b.get("data") or {}).get("childrenVariants")
                break
        cvar = cvar or []
        en_variante = set()
        self.variantes = []
        for i, v in enumerate(valores):
            cv = next((c for c in cvar if str(c.get("id")) == str(v.get("id"))), None)
            if cv is None and i < len(cvar):
                cv = cvar[i]
            cv = cv or {}
            hijos = [self.por_id.get(h) for h in cv.get("childrenIds") or []]
            hijos = [h for h in hijos if h]
            en_variante.update(h.get("id") for h in hijos)
            self.variantes.append({"datos": v, "titulo": cv.get("title") or f"Variant {i + 1}",
                                   "desc": lineas(cv.get("description")), "hijos": hijos})
        # bloques globales (fuera de las variantes)
        self.globales = [b for b in bloques if b.get("id") not in en_variante]
        self.asc_lineas = []
        for b in bloques:
            if re.search(r"ascendanc", str((b.get("data") or {}).get("title") or ""), re.I):
                self.asc_lineas = rich_de_bloque(b)
        self._rangos()

    def bloque(self, var, tipo):
        for h in var["hijos"]:
            if tipo in (h.get("__typename") or ""):
                return rich_de_bloque(h)
        return []

    def bloque_global(self, tipo):
        for b in self.globales:
            if tipo in (b.get("__typename") or ""):
                return rich_de_bloque(b)
        return []

    def _rangos(self):
        vs = self.variantes
        for v in vs:
            v["desde"], v["hasta"] = rango_variante(v["titulo"])
        for i, v in enumerate(vs):
            if v["desde"] is None:
                prev = vs[i - 1] if i else None
                v["desde"] = 1 if prev is None else min(100, (prev["hasta"] or prev["desde"] + 9) + 1)
                aviso(f"la variante «{v['titulo']}» no dice niveles: empieza en {v['desde']} [?]")
        vs.sort(key=lambda v: v["desde"])
        if vs:
            vs[0]["desde"] = 1
        for i, v in enumerate(vs):
            sig = vs[i + 1]["desde"] if i + 1 < len(vs) else 101
            v["hasta"] = sig - 1
        vs[:] = [v for v in vs if v["desde"] <= v["hasta"]]


# ---------------------------------------------------------------------------------------- conversión
class Conversor:
    def __init__(self, guia, idioma):
        self.g, self.L, self.idioma = guia, T[idioma], idioma
        self.niveles_base = cargar_bases()
        self.nombres_sop = cargar_soportes()
        self.usado_consejo = set()

    # -------------------------------------------------------------- gemas de cada variante
    def gemas_variante(self, var):
        sg = var["datos"].get("skillGems") or {}
        gemas = []
        prio = sg.get("priorityGems") or []
        nombre_sop = {}
        for p in prio:
            if p.get("gemSlug") and p.get("name"):
                nombre_sop[p["gemSlug"]] = p["name"]
        for g in sg.get("gems") or []:
            a = g.get("activeSkill") or {}
            nom = a.get("name") or nombre_de_slug(a.get("gemSlug") or "", {})
            if not nom:
                continue
            sops = []
            for s in g.get("subSkills") or []:
                if (s.get("gemType") or "SUPPORT") != "SUPPORT":
                    continue
                ns = nombre_sop.get(s.get("gemSlug")) or nombre_de_slug(s.get("gemSlug") or "", self.nombres_sop)
                if ns and ns not in sops:
                    sops.append(ns)
            orden = [p.get("name") for p in prio if p.get("parentActiveSkillGemSlug") == (a.get("gemSlug") or slug(nom))]
            clave = {n: (orden.index(n) if n in orden else 100 + i) for i, n in enumerate(sops)}
            # posición global en la lista de prioridad de la guía (para repartir soportes repetidos)
            glob = {}
            for j, p in enumerate(prio):
                if p.get("parentActiveSkillGemSlug") == (a.get("gemSlug") or slug(nom)):
                    glob.setdefault(p.get("name"), j)
            gemas.append({"nombre": nom, "slug": a.get("gemSlug") or slug(nom),
                          "soportes": sorted(sops, key=lambda n: clave[n]),
                          "prio_global": {n: glob.get(n, 1000) for n in sops}})
        return gemas

    def leer_textos(self):
        """Orden de mejora, nivel/origen de cada gema, origen de soportes, espíritu, etc."""
        g = self.g
        activas = set()
        for v in g.variantes:
            v["gemas"] = self.gemas_variante(v)
            activas.update(x["nombre"] for x in v["gemas"])
        self.activas = activas
        self.origen, self.nivel_gema, self.espiritu = {}, {}, set()
        self.sop_info, self.esp_alt, self.desbloqueos, self.antes = {}, {}, [], []
        orden_global = self.orden_mejora(g.bloque_global("SkillGems"))
        for v in g.variantes:
            ls = g.bloque(v, "SkillGems")
            v["orden"] = self.orden_mejora(ls) or orden_global
            nivel_actual, ultimo_sop = None, None
            nombres_v = {x["nombre"] for x in v["gemas"]}
            for l in ls:
                t = l.texto
                m = re.match(r"^(?:level|lvl)\s*(\d+)\s*(?:skill\s*)?gems?", t, re.I)
                if m:
                    nivel_actual = int(m.group(1))
                    continue
                if re.search(r"support gems?|^tier \d+", t, re.I) and l.tipo != "li":
                    nivel_actual = None
                if re.search(r"spirit gem", t, re.I):
                    nombres = l.gemas("activeSkillGems") or [n for n in activas if n in t]
                    fuera = [n for n in nombres if n not in nombres_v]
                    if fuera:              # alternativas que no están en el montaje de la variante
                        alt = self.esp_alt.setdefault(id(v), [])
                        alt += [n for n in fuera if n not in alt]
                    else:
                        self.espiritu.update(nombres)
                    continue
                mus = re.search(r"(?i:you can also use|use) (.+?) (?i:before) (.+?)(?: (?i:for)\b|[.,]|$)", t)
                if mus:
                    a = next((n for n in activas if n in mus.group(1)), None)
                    b = next((n for n in activas if n in mus.group(2)), None)
                    if a and b:
                        self.antes.append((a, b, id(v)))
                mu = re.search(r"(?i:at level) (\d+),? (?i:we|you) (?i:unlock) (?:the )?([A-Z][\w' ]+?)[.,]", t)
                if mu:
                    self.desbloqueos.append((int(mu.group(1)), mu.group(2).strip()))
                    continue
                if t.startswith("(") and ultimo_sop:
                    extra = re.sub(r"^\(|\)$", "", t).strip()
                    self.sop_info.setdefault(ultimo_sop, ["", ""])[1] = extra
                    continue
                sops = l.gemas("supportSkillGems")
                mf = re.search(r"\bfor\s+(.+)$", t)
                if sops and mf:
                    destino = next((n for n in l.gemas("activeSkillGems") if n in mf.group(1)), None) or \
                        next((n for n in activas if n in mf.group(1)), None)
                    if destino:
                        lugar = t[:t.find(sops[0])].strip(" -:–")
                        lugar = re.sub(r"\s*[-–:]\s*$", "", lugar).strip()
                        for s in sops:
                            ultimo_sop = (s, destino)
                            self.sop_info[(s, destino)] = [lugar, ""]
                    continue
                if nivel_actual and l.tipo == "li" and not re.search(r"\bupgrade\b", t, re.I):
                    nombres = l.gemas("activeSkillGems") + [n for n in activas if n in t and
                                                             n not in l.gemas("activeSkillGems")]
                    for n in nombres:
                        if n in self.nivel_gema:
                            continue
                        idx = min(max(nivel_actual, 1), len(GEMA_PJ)) - 1
                        self.nivel_gema[n] = GEMA_PJ[idx]
                        lugar = t.split(":", 1)[0].strip() if ":" in t else ""
                        if lugar and lugar != n:
                            self.origen[n] = lugar
        for v in g.variantes:          # los heraldos sin «Spirit Gem:» en el texto también son de espíritu
            for x in v["gemas"]:
                if re.match(r"herald of ", x["nombre"], re.I):
                    self.espiritu.add(x["nombre"])

    def orden_mejora(self, ls):
        for l in ls:
            m = re.search(r"upgrading priority:?\s*(.+)$", l.texto, re.I)
            if m:
                nombres = [p.strip(" .") for p in m.group(1).split(">")]
                return [n for n in nombres if n]
        return []

    # -------------------------------------------------------------- tramos
    def cortes(self, v, gemas):
        d, h = v["desde"], v["hasta"]
        cortes = {d}
        for l in v["desc"]:
            if l.tipo != "h" and not re.match(r"^level", l.texto, re.I):
                continue
            m = re.match(r"^(?:level|lvl)\s*(\d+)\s*(?:[-–]\s*(\d+))?\s*[:\-–]", l.texto, re.I)
            if m and d < int(m.group(1)) <= h:
                cortes.add(int(m.group(1)))
        maxsop = max([len(x["soportes"]) for x in gemas] or [0])
        for umbral in (20, 40, 60):
            if d < umbral <= h and maxsop > soportes_max(umbral - 1):
                cortes.add(umbral)
        cs = sorted(cortes)
        return [(a, (cs[i + 1] - 1) if i + 1 < len(cs) else h) for i, a in enumerate(cs)]

    def nivel_desde(self, nombre, inicio_var):
        if nombre in self.nivel_gema:
            n, seguro = self.nivel_gema[nombre], True
        else:
            n, seguro = inicio_var, inicio_var == 1
        if nombre in self.espiritu:
            n = max(n, NV_ESPIRITU)
        return n, seguro

    def construir(self):
        g, L = self.g, self.L
        self.leer_textos()
        tramos, previo = [], []
        primera_vez, sop_vistos, espiritu_mostrado, notas_dup = {}, set(), set(), set()
        anterior_orden = None
        self.tramos_var = []
        for v in g.variantes:
            gemas = v["gemas"] or previo
            if not v["gemas"] and previo:
                aviso(f"la variante «{v['titulo']}» no trae gemas: se repiten las de la anterior")
            previo = gemas
            v["gemas_usadas"] = gemas
            rangos = self.cortes(v, gemas)
            orden = v["orden"]
            principal = next((n for n in orden if any(x["nombre"] == n for x in gemas)), None) or \
                (gemas[0]["nombre"] if gemas else None)
            idx_var = []
            for (d, h) in rangos:
                t = {"desde": d, "hasta": h, "titulo": "", "gemas": [], "bases": [], "pasivas": [],
                     "consejos": []}
                # gemas disponibles en el tramo
                disp = []
                for x in gemas:
                    dn, seguro = self.nivel_desde(x["nombre"], v["desde"] if x in v["gemas"] else 1)
                    if x["nombre"] in primera_vez:
                        dn = primera_vez[x["nombre"]][0]
                        seguro = primera_vez[x["nombre"]][1]
                    if dn > h:
                        continue
                    if x["nombre"] in self.espiritu and x["nombre"] in espiritu_mostrado:
                        continue
                    disp.append((x, dn, seguro))
                pos_orden = {n: i for i, n in enumerate(orden)}

                def clave(e):
                    x = e[0]
                    n = x["nombre"]
                    if n == principal:
                        return (0, 0)
                    if n in pos_orden:
                        return (1, pos_orden[n])
                    if n in self.espiritu:
                        return (4, gemas.index(x))
                    return (2 if x["soportes"] else 3, gemas.index(x))
                disp.sort(key=clave)
                if len(disp) > 6:
                    aviso(f"tramo {d}-{h}: {len(disp)} habilidades; se quedan las 6 primeras por prioridad")
                    disp = disp[:6]
                usados = {}
                nuevas = []
                for x, dn, seguro in disp:
                    n = x["nombre"]
                    cap = soportes_max(max(d, dn))
                    elegidos, notas = [], []
                    for s in x["soportes"]:
                        if s in usados:
                            k = (s, n, usados[s])
                            if k not in notas_dup:
                                notas_dup.add(k)
                                notas.append(L["dup"].format(s=s, h=usados[s]))
                            continue
                        if len(elegidos) < cap:
                            elegidos.append(s)
                            usados[s] = n
                    nueva = n not in primera_vez
                    if nueva:
                        primera_vez[n] = (dn, seguro)
                        nuevas.append(n)
                        if n in self.origen:
                            notas.insert(0, L["la_da"].format(self.origen[n]))
                        if n in self.espiritu:
                            notas.insert(0, L["espiritu"])
                            espiritu_mostrado.add(n)
                    for s in elegidos:
                        if (s, n) in sop_vistos:
                            continue
                        sop_vistos.add((s, n))
                        info = self.sop_info.get((s, n))
                        if info and info[0]:
                            notas.append(f"{s}: {info[0]}")
                            if info[1]:
                                notas.append(L["hueco"].format(self.traducir_lugar(info[1])))
                    gem = {"habilidad": n}
                    if n == principal:
                        gem["principal"] = True
                    gem["desde_nivel"] = dn
                    gem["soportes"] = elegidos
                    gem["nota"] = cabe(notas, "[?]" if (nueva and not seguro) else "")
                    t["gemas"].append(gem)
                if t["gemas"] and not any(x.get("principal") for x in t["gemas"]):
                    t["gemas"][0]["principal"] = True
                # título
                cap_t = soportes_max(d)
                if nuevas:
                    tit = lista_natural(nuevas, L)
                    if len(tit) > 60:
                        tit = lista_natural(nuevas[:2], L) + L["mas"]
                elif tramos and cap_t > soportes_max(tramos[-1]["desde"]) and \
                        any(len(x["soportes"]) >= cap_t for x in t["gemas"]):
                    tit = L["soportes"].format(cap_t)
                else:
                    m = re.search(r"\(([^)]*)\)", v["titulo"])
                    if m and re.search(r"act", m.group(1), re.I):
                        txt = m.group(1)
                        plural = bool(re.search(r"[,/&]|\band\b", txt))
                        tit = re.sub(r"\bacts?\b", L["actos"] if plural else L["acto"], txt, flags=re.I)
                    else:
                        tit = L["nv"].format(d, h)
                t["titulo"] = cabe([tit])
                # consejo: orden de mejora (cuando cambia)
                if orden and (orden != anterior_orden or (d, h) == rangos[0]):
                    anterior_orden = orden
                    self.consejo(t, "HAZ", L["orden"].format(" > ".join(orden)), True, repetible=True)
                tramos.append(t)
                idx_var.append(len(tramos) - 1)
            self.tramos_var.append(idx_var)
        self.tramos = tramos
        self.consejos_texto()
        self.bases()
        self.pasivas()
        self.cerrar_consejos()
        return tramos

    # -------------------------------------------------------------- consejos
    def consejo(self, t, tipo, texto, importante=False, repetible=False):
        texto = texto.strip()
        if not texto or (texto in self.usado_consejo and not repetible):
            return
        if len(texto) > MAX:
            texto = cabe([texto])
        self.usado_consejo.add(texto)
        t["consejos"].append({"tipo": tipo, "texto": texto, "importante": bool(importante)})

    def tramo_de(self, nivel):
        for t in self.tramos:
            if t["desde"] <= nivel <= t["hasta"]:
                return t
        return self.tramos[-1]

    def rotacion(self, l):
        m = re.match(r"^(clear|single target|bossing|bosses)\s*(\([^)]*\))?\s*:\s*(.+)$", l.texto, re.I)
        if not m:
            return None
        if m.group(2) and re.search(r"\bpre\b", m.group(2), re.I):
            return None
        etiqueta = self.L["limpieza"] if m.group(1).lower() == "clear" else self.L["jefes"]
        pasos = []
        for p in re.split(r"\s*->\s*|\s*→\s*", m.group(3)):
            hall = sorted((p.find(n), -len(n), n) for n in self.activas if n in p)
            nombre = hall[0][2] if hall else None
            if nombre is None:
                nombre = re.split(r"[(.]", p)[0].strip()
                if not nombre or len(nombre) > 30:
                    continue
            mx = re.search(r"\(\s*(x\s*\d+(?:\s*-\s*\d+)?)\s*\)", p, re.I)
            pasos.append(nombre + (" " + mx.group(1).replace(" ", "") if mx else ""))
            if p.rstrip().endswith(".") or re.search(r"\.\s+\S", p):
                break
        if len(pasos) < 2:
            return None
        return cabe([f"{etiqueta}: " + " > ".join(pasos) + "."])

    def consejos_texto(self):
        g, L = self.g, self.L
        ultimo_regex = None
        for v, idx in zip(g.variantes, self.tramos_var):
            if not idx:
                continue
            primero = self.tramos[idx[0]]
            # rotaciones (bajo los encabezados «Level a-b» de la descripción de la variante)
            destino = primero
            for l in v["desc"]:
                m = re.match(r"^(?:level|lvl)\s*(\d+)", l.texto, re.I)
                if l.tipo == "h" and m:
                    destino = self.tramo_de(max(int(m.group(1)), v["desde"]))
                    continue
                r = self.rotacion(l)
                if r:
                    self.consejo(destino, "HAZ", r)
            # regex de tienda y prioridades de equipo
            for l in self.g.bloque(v, "Equipment"):
                m = re.match(r"^regex\s*:\s*(.+)$", l.texto, re.I)
                if m and m.group(1).strip() != ultimo_regex:
                    ultimo_regex = m.group(1).strip()
                    self.consejo(primero, "INFO", L["regex"].format(ultimo_regex))
            # gemas de espíritu alternativas
            alt = self.esp_alt.get(id(v))
            if alt:
                self.consejo(self.tramos[idx[-1]], "INFO", L["esp_alt"].format(L["o"].join(alt)))
        for v in g.variantes:
            for l in v["desc"]:
                mus = re.search(r"(?i:you can also use|use) (.+?) (?i:before) (.+?)(?: (?i:for)\b|[.,]|$)", l.texto)
                if mus:
                    a = next((n for n in self.activas if n in mus.group(1)), None)
                    b = next((n for n in self.activas if n in mus.group(2)), None)
                    if a and b:
                        self.antes.append((a, b, id(v)))
        for a, b, vid in self.antes:
            v = next(x for x in g.variantes if id(x) == vid)
            nv = max(v["desde"], self.nivel_desde(a, v["desde"])[0], self.nivel_desde(b, v["desde"])[0])
            self.consejo(self.tramo_de(nv), "HAZ", L["antes"].format(a=a, b=b))
        for nivel, cosa in self.desbloqueos:
            self.consejo(self.tramo_de(nivel), "INFO", L["unlock"].format(n=nivel, x=cosa))
        # ascendencia (TLDR)
        if g.asc_lineas:
            l = next((x for x in g.asc_lineas if re.match(r"^tl;?dr", x.texto, re.I)), g.asc_lineas[0])
            texto = re.sub(r"^tl;?dr\s*:?", "", l.texto, flags=re.I)
            nodos = []
            for m in re.finditer(r"\b[A-Z][a-z']+(?:\s+(?:of\s+|the\s+)?[A-Z][a-z']+)+", texto):
                n = m.group(0)
                if n not in nodos and n not in self.activas and n != g.asc:
                    nodos.append(n)
            if nodos:
                asc = g.asc or g.clase
                if len(nodos) > 1:
                    txt = L["asc"].format(asc=asc, a=nodos[0], r=" > ".join(nodos[1:]))
                    if len(txt) > MAX:
                        txt = L["asc"].format(asc=asc, a=nodos[0], r=" > ".join(nodos[1:3]))
                else:
                    txt = L["asc1"].format(asc=asc, a=nodos[0])
                self.consejo(self.tramo_de(NV_ASCENDENCIA), "HAZ", txt, True)

    def cerrar_consejos(self):
        for t in self.tramos:
            cs = t["consejos"]
            if not cs:
                cs.append({"tipo": "INFO", "texto": self.L["sin_consejos"], "importante": True})
            imp = [c for c in cs if c["importante"]]
            if not imp:
                c = next((c for c in cs if c["tipo"] == "HAZ"), cs[0])
                c["importante"] = True
            elif len(imp) > 2:
                for c in imp[2:]:
                    c["importante"] = False
            cs.sort(key=lambda c: not c["importante"])
            if len(cs) > 4:
                aviso(f"tramo {t['desde']}-{t['hasta']}: {len(cs)} consejos; se quedan 4")
                del cs[4:]

    # -------------------------------------------------------------- equipo
    def prioridades_equipo(self, ls):
        """hueco -> texto de prioridades (inglés) y lista de (base, nivel) de los textos «X @ level N»."""
        prio, armas, ultimo = {}, [], []
        for l in ls:
            m = re.match(r"^([^:]{2,40}):\s*(.+)$", l.texto)
            if not m:
                continue
            clave, valor = m.group(1).strip(), m.group(2).strip()
            if re.match(r"regex$", clave, re.I):
                continue
            if re.match(r"with$", clave, re.I):
                huecos = ultimo
            else:
                huecos = []
                for pat, hs in CLAVE_HUECO:
                    if re.search(pat, clave, re.I):
                        huecos += [h for h in hs if h not in huecos]
                ultimo = huecos
            if not huecos:
                continue
            for mm in re.finditer(r"([A-Z][\w' ]+?)\s*@\s*(?:level|lvl)\s*(\d+)", valor):
                armas.append((mm.group(1).strip(), int(mm.group(2)), huecos[0]))
            if "@" in valor:
                continue
            if re.search(r"\bwith\b", valor, re.I):
                valor = re.split(r"\bwith\b", valor, flags=re.I)[1].strip()
            for h in huecos:
                prio.setdefault(h, valor)
        return prio, armas

    def stats_de(self, texto, explicitos, maximo):
        encontrados = []
        for e in explicitos:
            for pat, alias in ALIAS_STAT:
                if re.search(pat, e, re.I) and alias not in encontrados:
                    encontrados.append(alias)
                    break
        pos = []
        for pat, alias in ALIAS_STAT:
            m = re.search(pat, texto or "", re.I)
            if m:
                pos.append((m.start(), alias))
        for _, alias in sorted(pos):
            if alias not in encontrados:
                encontrados.append(alias)
        return encontrados[:maximo]

    def traducir_lugar(self, texto):
        if self.idioma != "es":
            return texto
        for a, b in ((r"\bLesser Jeweller's Orb\b", "Lesser Jeweller's"), (r"\bfrom\b", "de"),
                     (r"\bin Act (\d+)", r"(acto \1)"), (r"\bLeague Mechanic\b", "(mecánica de liga)")):
            texto = re.sub(a, b, texto)
        return texto

    def traducir_prio(self, texto):
        if self.idioma != "es":
            return re.sub(r"\s+", " ", texto).strip()
        for pat, es in TRAD_STAT:
            texto = re.sub(pat, es, texto, flags=re.I)
        return re.sub(r"\s+", " ", texto).strip()

    def piezas(self, var):
        """hueco -> (base, explícitos, es_unico) del equipo de una variante."""
        eq = var["datos"].get("equipment") or {}
        out, orden = {}, []
        for p in eq.get("priorityList") or []:
            h = HUECO_SLOT.get(p.get("type"))
            if h and h not in orden:
                orden.append(h)
        for slot, hueco in HUECO_SLOT.items():
            it = eq.get(slot)
            if not isinstance(it, dict):
                continue
            ci = it.get("commonItem")
            if ci is None and ("set1" in it or "set2" in it):
                ci = ((it.get("set1") or {}).get("commonItem")) or ((it.get("set2") or {}).get("commonItem"))
            if not ci or not ci.get("name"):
                continue
            base = ci.get("baseName") or ci.get("baseType") or ci["name"]
            expl = [e.get("description") or "" for e in ci.get("explicitDescriptions") or []]
            out[hueco] = (base, expl, bool(ci.get("isUnique")), ci["name"])
        for h in ORDEN_HUECO:
            if h not in orden:
                orden.append(h)
        return out, orden

    def bases(self):
        g, L = self.g, self.L
        anterior = {}
        vistas = set()
        for v, idx in zip(g.variantes, self.tramos_var):
            if not idx:
                continue
            piezas, orden = self.piezas(v)
            prio, armas = self.prioridades_equipo(g.bloque(v, "Equipment"))
            dual = "arma" in piezas and "arma2" in piezas and piezas["arma"][0] == piezas["arma2"][0]
            nivel_texto = {b: n for b, n, _ in armas}
            cand = []
            for b, n, hueco in armas:
                cand.append({"hueco": hueco, "base": b, "expl": [], "unico": False, "guia": n})
            for hueco, (base, expl, unico, nombre) in piezas.items():
                if hueco == "arma2" and dual:
                    continue
                if hueco == "anillo2" and "anillo" in piezas and piezas["anillo"][0] == base:
                    continue
                if anterior.get(hueco) == base:
                    continue
                cand.append({"hueco": hueco, "base": base, "expl": expl, "unico": unico,
                             "nombre": nombre, "guia": nivel_texto.get(base)})
            anterior = {h: p[0] for h, p in piezas.items()}
            colocadas = []
            for c in cand:
                if (c["hueco"], c["base"]) in vistas:
                    continue
                vistas.add((c["hueco"], c["base"]))
                req = self.niveles_base.get(c["base"])
                npj = max([x for x in (req, c["guia"], v["desde"], 1) if x is not None])
                if npj > v["hasta"] and c["guia"] is None:
                    aviso(f"base {c['base']} (nv {req}) no cabe en la variante «{v['titulo']}»")
                    continue
                npj = min(npj, 100)
                nobj = req if req is not None else (c["guia"] if c["guia"] is not None else npj)
                notas = []
                if c["hueco"] == "arma" and dual:
                    notas.append(L["dos"])
                if c.get("unico"):
                    notas.append(f"Unique: {c['nombre']}")
                if prio.get(c["hueco"]):
                    notas.append(self.traducir_prio(prio[c["hueco"]]))
                if req is None and c["guia"] is None:
                    notas.insert(0, L["sin_nivel"])
                rango = (0 if c["hueco"] in ("arma", "arma2") else 1, 0 if c["expl"] else 1,
                         orden.index(c["hueco"]) if c["hueco"] in orden else 99, npj)
                colocadas.append((rango, {
                    "hueco": c["hueco"], "base": c["base"], "nivel_objeto": max(1, min(nobj, 100)),
                    "nivel_personaje": npj,
                    "stats": self.stats_de(prio.get(c["hueco"], ""), c["expl"], 2) or ["vida"],
                    "nota": cabe(notas)}))
            # reparto por tramos (máx. 4 por tramo; lo que no cabe pasa al siguiente de la variante)
            colocadas.sort(key=lambda x: x[0])
            tramos_v = [self.tramos[i] for i in idx]
            for _, b in colocadas:
                t = next((t for t in tramos_v if t["desde"] <= b["nivel_personaje"] <= t["hasta"]), None)
                if t is None:
                    t = self.tramo_de(b["nivel_personaje"])
                    tramos_v_ext = [t]
                else:
                    tramos_v_ext = tramos_v[tramos_v.index(t):]
                puesto = False
                for tt in tramos_v_ext:
                    if len(tt["bases"]) < 4:
                        if b["nivel_personaje"] < tt["desde"]:
                            b["nivel_personaje"] = tt["desde"]
                        tt["bases"].append(b)
                        puesto = True
                        break
                if not puesto:
                    aviso(f"sin sitio para la base {b['base']} ({b['hueco']}): máximo 4 por tramo")
        for t in self.tramos:
            t["bases"].sort(key=lambda b: b["nivel_personaje"])

    def equipo_final(self):
        g, L = self.g, self.L
        var = next((v for v in reversed(g.variantes) if self.piezas(v)[0]), None)
        if var is None:
            return []
        piezas, _ = self.piezas(var)
        prio, _ = self.prioridades_equipo(g.bloque(var, "Equipment"))
        out = []
        for h in ORDEN_HUECO:
            if h not in piezas:
                continue
            base, expl, unico, nombre = piezas[h]
            pr = prio.get(h) or (prio.get("arma") if h == "arma2" else "")
            e = {"hueco": h, "base": base}
            req = self.niveles_base.get(base)
            if req is not None:
                e["nivel_objeto"] = max(1, req)
            e["stats"] = self.stats_de(pr, expl, 4) or ["vida"]
            notas = [f"Unique: {nombre}"] if unico else []
            if not out and var["desde"] < 65:
                notas.append(L["final"].format(re.sub(r"\s*\(.*\)", "", var["titulo"])))
            e["nota"] = cabe(notas)
            out.append(e)
        return out

    # -------------------------------------------------------------- pasivas
    def pasivas(self):
        L = self.L
        dadas = set()
        cuenta = {"NOTABLE": 0, "KEYSTONE": 0}
        for v, idx in zip(self.g.variantes, self.tramos_var):
            pt = v["datos"].get("passiveTree") or {}
            lista = ((pt.get("mainTree") or {}).get("priorityList")) or []
            sets = {}
            for k in (1, 2):
                for s in ((pt.get(f"set{k}Tree") or {}).get("selectedSlugs")) or []:
                    sets[s] = k
            nuevas = []
            for p in lista:
                tipo = (p.get("type") or "").upper()
                if tipo not in ("NOTABLE", "KEYSTONE") or not p.get("name") or p["name"] in dadas:
                    continue
                dadas.add(p["name"])
                cuenta[tipo] += 1
                nota = [(L["notable"] if tipo == "NOTABLE" else L["keystone"]).format(cuenta[tipo])]
                if p.get("slug") in sets:
                    nota.append(L["set"].format(sets[p["slug"]]))
                nuevas.append({"nombre": p["name"], "nota": cabe(nota, sep=", ")})
            if not nuevas or not idx:
                continue
            por_tramo = min(3, max(1, math.ceil(len(nuevas) / len(idx))))
            i = 0
            for k in idx:
                t = self.tramos[k]
                while nuevas[i:] and len(t["pasivas"]) < por_tramo:
                    t["pasivas"].append(nuevas[i])
                    i += 1
            for k in idx:                      # lo que sobre, donde quepa (máx. 3)
                t = self.tramos[k]
                while nuevas[i:] and len(t["pasivas"]) < 3:
                    t["pasivas"].append(nuevas[i])
                    i += 1
            if nuevas[i:]:
                aviso(f"{len(nuevas) - i} notables sin sitio en la variante «{v['titulo']}» (máx. 3 por tramo)")

    # -------------------------------------------------------------- documento
    def documento(self, url):
        g, L = self.g, self.L
        tramos = self.construir()
        final = self.equipo_final()
        nombre = re.sub(r"^\s*\[[^\]]*\]\s*", "", g.nombre).strip() or g.nombre
        principal = next((x["habilidad"] for x in (tramos[-1]["gemas"] if tramos else []) if x.get("principal")), "")
        otras = []
        for t in reversed(tramos):
            for x in t["gemas"]:
                if x["habilidad"] != principal and x["habilidad"] not in otras and \
                        x["habilidad"] not in self.espiritu:
                    otras.append(x["habilidad"])
        cl = " ".join(x for x in (g.clase, g.asc) if x) or "Build"
        if principal and otras:
            resumen = L["resumen"].format(cl=cl, p=principal, o=lista_natural(otras[:2], L))
            if len(resumen) > MAX:
                resumen = L["resumen"].format(cl=cl, p=principal, o=otras[0])
        else:
            resumen = L["resumen1"].format(cl=cl, p=principal or nombre)
        if g.pob:
            aviso("la guía trae un código de Path of Building: úsalo (COMO_CREAR_UNA_BUILD.md, 3a) para afinar "
                  "el equipo final y las pasivas")
        if g.clase and not g.asc:
            aviso("la guía no dice ascendencia: el programa elegirá la build por la clase")
        return {
            "formato": "hooded-helper-build",
            "version": 1,
            "build": {
                "nombre": cabe([nombre]),
                "clase": g.clase,
                "ascendencia": g.asc,
                "version_juego": g.version or "1.0",
                "autor": cabe([f"{g.autor} (mobalytics.gg)" if g.autor else "mobalytics.gg"]),
                "fuente": url or "mobalytics.gg",
                "idioma": self.idioma,
                "resumen": cabe([resumen]),
            },
            "tramos": tramos,
            "equipo_final": final,
        }


# ---------------------------------------------------------------------------------------- principal
def convertir_texto(texto, url=None, idioma="es"):
    """API para pruebas: texto de la página (HTML o JSON) -> documento de build (dict)."""
    estado = extraer_estado(texto)
    cont = buscar_documento(estado)
    url = url or url_canonica(texto)
    guia = Guia(cont, url)
    if not guia.variantes:
        raise SystemExit("La guía no trae variantes de build (buildVariants vacío).")
    return Conversor(guia, idioma).documento(url)


def nombre_archivo(doc):
    url = doc["build"].get("fuente") or ""
    m = re.search(r"/builds/([^/?#]+)", url)
    base = m.group(1) if m else slug(doc["build"]["nombre"])
    partes = [p for p in re.split(r"[^A-Za-z0-9]+", base) if p]
    return "_".join(p[:1].upper() + p[1:] for p in partes) or "Build_Mobalytics"


def main(argv):
    for flujo in (sys.stdout, sys.stderr):
        try:
            flujo.reconfigure(errors="replace")
        except (AttributeError, ValueError):
            pass
    args, salida, idioma, forzar = [], None, "es", False
    i = 0
    while i < len(argv):
        a = argv[i]
        if a in ("-h", "--help"):
            print(__doc__)
            return 0
        if a == "--salida" and i + 1 < len(argv):
            salida = argv[i + 1]; i += 2; continue
        if a == "--idioma" and i + 1 < len(argv):
            idioma = argv[i + 1].lower(); i += 2; continue
        if a == "--forzar":
            forzar = True; i += 1; continue
        args.append(a); i += 1
    if len(args) != 1:
        print(__doc__)
        return 2
    if idioma not in T:
        print(f"Idioma '{idioma}' no soportado (usa es o en)", file=sys.stderr)
        return 2
    texto, url = leer_entrada(args[0])
    doc = convertir_texto(texto, url, idioma)
    js = json.dumps(doc, ensure_ascii=False, indent=2) + "\n"
    if salida == "-":
        sys.stdout.write(js)
        return 0
    if salida is None:
        salida = os.path.join(RAIZ, "builds", nombre_archivo(doc) + ".json")
        if os.path.exists(salida) and not forzar:
            print(f"Ya existe {salida}: usa --salida otro.json o --forzar para sobrescribirlo.", file=sys.stderr)
            return 2
    os.makedirs(os.path.dirname(os.path.abspath(salida)), exist_ok=True)
    with open(salida, "w", encoding="utf-8", newline="\n") as f:
        f.write(js)
    print(f"Guardado: {salida}")
    sys.path.insert(0, AQUI)
    sys.dont_write_bytecode = True
    try:
        import validar_build
    except ImportError:
        return 0
    r = validar_build.validar_texto(js)
    s = r["resumen"] or {}
    print(f"Validación: {'OK' if r['ok'] else 'ERROR'} ({s.get('tramos')} tramos, {s.get('gemas')} gemas, "
          f"{s.get('bases')} bases, {s.get('pasivas')} pasivas, {s.get('consejos')} consejos, "
          f"{s.get('equipo_final')} piezas finales) · {len(r['errores'])} errores · {len(r['avisos'])} avisos")
    for ruta, m in r["errores"]:
        print(f"  ERROR  {ruta}: {m}")
    for ruta, m in r["avisos"]:
        print(f"  aviso  {ruta}: {m}")
    return 0 if r["ok"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
