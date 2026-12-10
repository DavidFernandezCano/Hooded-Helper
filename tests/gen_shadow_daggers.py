#!/usr/bin/env python3
"""Genera builds/Shadow_Daggers_League_Starter.json (UTF-8 sin BOM, 2 espacios)."""
import json, sys

def g(hab, desde, sop=(), nota="", principal=False):
    d = {"habilidad": hab}
    if principal:
        d["principal"] = True
    d["desde_nivel"] = desde
    d["soportes"] = list(sop)
    d["nota"] = nota
    return d

def b(hueco, base, ilvl, npj, stats, nota=""):
    return {"hueco": hueco, "base": base, "nivel_objeto": ilvl, "nivel_personaje": npj,
            "stats": list(stats), "nota": nota}

def c(tipo, texto, imp=False):
    return {"tipo": tipo, "texto": texto, "importante": imp}

ARMA = ["dano_fisico"]
ARMA_FIN = ["dano_fisico", "dano_elemental_ataques", "nivel_melee"]
BOTAS = ["ms", "res_elem", "vida"]
DEF = ["vida", "res_elem"]

# Gemas según la guía de GuyThatDies en mobalytics (actualizada el 10-dic-2026, variantes
# «Level 1-13», «Level 14-51» y «Level 52+»). Dónde cae cada gema y soporte: notas de la guía.
VS = lambda sop, nota="": g("Viper Strike", 1, sop, nota, principal=True)
EK = lambda sop, nota="": g("Ethereal Knives", 1, sop, nota)
SHROUD = lambda sop, nota="": g("Shroud", 1, sop, nota)
BON = lambda sop, nota="": g("Blade of Night", 5, sop, nota)
PV = lambda nota="": g("Pestilent Volley", 6, [], nota)
HOT = lambda sop, nota="": g("Herald of Thunder", 10, sop, nota)
WOTD = lambda sop, nota="": g("Whispers of the Damned", 16, sop, nota)

# Soportes por fase (los «I/II» son el nivel del soporte)
VS1 = ["Escalating Poison"]
VS2 = ["Escalating Poison", "Concentrated Area"]
VS3 = ["Escalating Poison", "Concentrated Area", "Deadly Poison I"]
EK1 = ["Brutality I"]
EK2 = ["Brutality I", "Retreat I"]
EK3 = ["Brutality II", "Retreat I"]
EK4 = ["Brutality II", "Retreat I", "Deliberation"]
BON1 = ["Lightning Attunement", "Innervate"]
BON2 = ["Lightning Attunement", "Innervate", "Magnified Area I"]
HOT1 = ["Elemental Armament I"]   # la guía añade Concentrated Area, pero ya va en Viper Strike
SH1 = ["Conceal"]
SH2 = ["Conceal", "Second Wind I"]

# Notables de la guía, en su orden de prioridad (iguales en las tres variantes)
FLW = {"nombre": "Flow Like Water", "nota": "1º notable de la guía"}
EOS = {"nombre": "Essence of the Storm", "nota": "2º notable: daño de rayo"}
CA = {"nombre": "Concussive Attack", "nota": "3º notable: daño de ataque"}
MS = {"nombre": "Mystic Stance", "nota": "4º notable, en el árbol del set de armas 1"}

doc = {
    "formato": "hooded-helper-build",
    "version": 1,
    "build": {
        "nombre": "Shadow Daggers League Starter",
        "clase": "Shadow",
        "ascendencia": "Assassin",
        "version_juego": "1.0",
        "autor": "GuyThatDies (mobalytics.gg)",
        "fuente": "https://mobalytics.gg/poe-2/builds/shadow-daggers-league-starter",
        "idioma": "es",
        "resumen": "Shadow de dagas: Blade of Night limpia desde sigilo; en jefes, impala con Ethereal Knives y envenena.",
    },
    "tramos": [
        {
            "desde": 1, "hasta": 5,
            "titulo": "Viper Strike y Ethereal Knives",
            "gemas": [
                VS(VS1, "Te la da Renly. Escalating Poison: Mud Burrow, The Devourer"),
                EK(EK1, "Clearfell. Brutality I: The Grelwood, Areagne"),
                SHROUD([], "Sigilo y dash: no lo uses encima de los enemigos o pierdes el sigilo"),
                BON([], "La suelta The Rust King: tu habilidad de limpieza"),
            ],
            "bases": [
                b("cinturon", "Rawhide Belt", 1, 2, DEF, "La base de cinturón que pide la guía"),
                b("guantes", "Gauze Wraps", 1, 3, ["dano_fisico", "vida"], "Daño físico plano a ataques ante todo"),
                b("anillo", "Iron Ring", 1, 4, ["dano_fisico", "vida"], "Físico plano > rayo plano > fuego/frío > res/vida"),
                b("botas", "Frayed Shoes", 5, 5, ["ms", "vida"], "Velocidad de movimiento > todo"),
            ],
            "pasivas": [FLW],
            "consejos": [
                c("HAZ", "Mejora gemas en este orden: Viper Strike > Blade of Night > Ethereal Knives.", True),
                c("COMPRA", "Guantes e Iron Ring con físico plano a ataques desde nv 3: a una mano casi doblan el daño."),
                c("INFO", "Regex de tienda de la guía: \"!(uiv)\" \"dagger|mov|[egdl] da.* to a\""),
            ],
        },
        {
            "desde": 6, "hasta": 9,
            "titulo": "Blade of Night desde el sigilo",
            "gemas": [
                VS(VS1, "Sube primero esta gema"),
                BON(BON1, "Lightning Attunement: Tomb of the Consort; Innervate: Mausoleum of the Praetor"),
                EK(EK1),
                SHROUD([]),
                PV("The Grim Tangle (mecánica de liga): para rematar en jefes"),
            ],
            "bases": [
                b("arma", "Crone Knife", 6, 6, ARMA, "Busca dos: una para cada mano"),
            ],
            "pasivas": [EOS],
            "consejos": [
                c("HAZ", "Limpieza: Shroud > Blade of Night > Shroud > Blade of Night. Usa Blade of Night desde sigilo.", True),
                c("COMPRA", "Dagas: % físico o físico plano > rayo plano > +nivel melee > fuego/frío plano."),
                c("VIGILA", "No vayas más de 3 niveles por debajo de la zona (4 desde nv 16): la XP se desploma."),
            ],
        },
        {
            "desde": 10, "hasta": 13,
            "titulo": "Herald of Thunder: espíritu",
            "gemas": [
                VS(VS2, "Concentrated Area: Hunting Grounds, Dryad Ritual"),
                BON(BON1),
                EK(EK2, "Retreat I: Ogham Village, The Executioner"),
                SHROUD(SH1, "Conceal: The Manor Ramparts, Gallows"),
                PV(),
                HOT(HOT1, "Aura de espíritu (se pone y no se toca): con ella Blade of Night mata de un golpe"),
            ],
            "bases": [
                b("casco", "Face Mask", 10, 10, DEF, "Vida y resistencias; cualquier defensa vale"),
                b("pechera", "Waxed Jacket", 11, 11, DEF, "Vida y resistencias; cualquier defensa vale"),
                b("arma", "Simple Dagger", 12, 12, ARMA, "Cambia las dos dagas"),
            ],
            "pasivas": [CA],
            "consejos": [
                c("HAZ", "30 de espíritu: mata al King in the Mists (Freythorn) y activa Herald of Thunder.", True),
                c("HAZ", "Jefes: Blade of Night > Shroud > Ethereal Knives x2-3 > Viper Strike x2-3 > Pestilent Volley.", True),
                c("HAZ", "Ogham Farmlands, Crop Circle: gemas de nivel 4 para Viper Strike, Blade of Night y EK."),
            ],
        },
        {
            "desde": 14, "hasta": 21,
            "titulo": "Acto 2: craftea la daga",
            "gemas": [
                VS(VS2, ""),
                BON(BON1),
                EK(EK2),
                SHROUD(SH2, "Second Wind I: Vastiri Outskirts, Raided Camp"),
                PV(),
                WOTD([], "Gema de nivel 5 que da Leitis; úsala antes de Viper Strike"),
            ],
            "bases": [
                b("arma", "Skinning Knife", 16, 16, ARMA, "La daga que pide la guía a nv 16; busca dos"),
                b("botas", "Threaded Shoes", 16, 17, BOTAS, ""),
                b("guantes", "Linen Wraps", 16, 19, ["dano_fisico", "nivel_melee", "velocidad_ataque", "vida"], ""),
            ],
            "pasivas": [MS],
            "consejos": [
                c("HAZ", "Daga: mejor base mágica > Regal > Exalted a prefijos > Artificer's > Storm Rune > calidad.", True),
                c("HAZ", "Zarka: mejora la gema de menos nivel siguiendo el orden VS > Blade of Night > EK."),
                c("COMPRA", "Guantes: físico plano > +nivel melee > rayo plano > fuego/frío > vel. ataque > res/vida."),
            ],
        },
        {
            "desde": 22, "hasta": 30,
            "titulo": "Prospero's Blade y Deadly Poison",
            "gemas": [
                VS(VS3, "Deadly Poison I: Mastodon Badlands; 3er hueco con Lesser Jeweller's de Buried Shrines"),
                BON(BON1),
                EK(EK3, "Brutality II: Mastodon Badlands, Effigy"),
                SHROUD(SH2),
                PV(),
                WOTD(["Magnified Area I"], "Magnified Area I: al completar The Buried Shrines"),
            ],
            "bases": [
                b("arma", "Engraved Knife", 27, 27, ARMA, "Físico > rayo plano > +nivel melee"),
            ],
            "pasivas": [FLW, EOS, CA, MS],
            "consejos": [
                c("HAZ", "1ª ascendencia: Balbala (acto 2) suelta su Barya; supera el Trial of the Sekhemas.", True),
                c("INFO", "Nv 22: Poison Trap rompe armadura, pero pide una trampa en el set de armas 2."),
                c("INFO", "Ascendencia Assassin: 1º Prospero's Blade (da Prospero's Coins)."),
                c("INFO", "Brutality I no reduce el daño de caos en la 1.0 (FAQ de la guía)."),
            ],
        },
        {
            "desde": 31, "hasta": 45,
            "titulo": "Acto 3: Deliberation y espíritu",
            "gemas": [
                VS(VS3, ""),
                BON(BON1),
                EK(EK4, "Deliberation: The Venom Crypts; 3er hueco con el Lesser Jeweller's de Sandswept Marsh"),
                SHROUD(SH2),
                PV(),
                WOTD(["Magnified Area I"]),
            ],
            "bases": [
                b("arma", "Obsidian Dagger", 33, 33, ARMA, "La daga que pide la guía a nv 33; busca dos"),
                b("pechera", "Anchorite Garb", 33, 34, DEF, ""),
                b("botas", "Hunting Shoes", 33, 35, BOTAS, ""),
                b("amuleto", "Stellar Amulet", 24, 38, ["nivel_melee", "vida", "res_elem"], "+nivel melee > vida > res"),
            ],
            "pasivas": [FLW, EOS, CA, MS],
            "consejos": [
                c("HAZ", "Azak Bog: Grim Bargain si Blade of Night aún mata de un golpe; si no, Herald of Plague.", True),
                c("INFO", "Nv 31: Electrocution Trap con Innervate da un 25 % del daño como rayo; la guía lo probará."),
                c("COMPRA", "Amuleto: +nivel a melee antes que vida y resistencias."),
                c("INFO", "Ascendencia: Reaper's Touch (+daño a únicos) tras Prospero's Blade."),
            ],
        },
        {
            "desde": 46, "hasta": 65,
            "titulo": "Acto 4: 3er soporte de Blade of Night",
            "gemas": [
                VS(VS3, ""),
                BON(BON2, "Magnified Area I: Titan Grotto; 3er hueco con el Lesser Jeweller's de Isle of Kin"),
                EK(EK4),
                SHROUD(SH2),
                PV(),
                WOTD([], "Su Magnified Area I pasa a Blade of Night: cada soporte, en una sola habilidad"),
            ],
            "bases": [
                b("botas", "Steelpoint Shoes", 45, 46, BOTAS, ""),
                b("arma", "Kris Knife", 49, 49, ARMA, "La guía dice «arma nueva a nv 46, por decidir»"),
                b("guantes", "Cambric Wraps", 51, 52, ["dano_fisico", "nivel_melee", "velocidad_ataque", "vida"], ""),
                b("arma", "Arcane Dirk", 56, 56, ARMA, "Busca dos"),
            ],
            "pasivas": [FLW, EOS, CA, MS],
            "consejos": [
                c("HAZ", "Isle of Kin: Lesser Jeweller's Orb para el 3er soporte de Blade of Night.", True),
                c("COMPRA", "Anillos: físico plano > rayo plano > fuego/frío plano > resistencias y vida."),
                c("VIGILA", "Botas: no cambies si pierdes velocidad de movimiento, aunque ganes vida o res."),
                c("INFO", "Ascendencia con la Barya de nv 60: Soul Collector (rachas de muertes)."),
            ],
        },
        {
            "desde": 66, "hasta": 100,
            "titulo": "Mapas: Cinquedea y Elusive Shade",
            "gemas": [
                VS(VS3, ""),
                BON(BON2),
                EK(EK4),
                SHROUD(SH2),
                PV(),
                WOTD([]),
            ],
            "bases": [
                b("arma", "Cinquedea", 65, 66, ["dano_fisico"], "Mejor base de daga física; busca dos"),
                b("pechera", "Hawker's Jacket", 62, 66, DEF, ""),
                b("botas", "Bladed Shoes", 65, 67, BOTAS, ""),
                b("casco", "Brigand Mask", 65, 68, DEF, ""),
            ],
            "pasivas": [FLW, EOS, CA, MS],
            "consejos": [
                c("COMPRA", "Dagas de mapas: % físico + físico plano, rayo plano y +nivel a melee."),
                c("COMPRA", "Casco y pechera: vida y resistencias; cualquier tipo de defensa vale."),
                c("INFO", "La guía es de leveling y teórica (previa a la 1.0): el autor la irá actualizando."),
                c("INFO", "4ª ascendencia probable: Elusive Shade (sigilo y esquiva) [?]"),
            ],
        },
    ],
    "equipo_final": [
        b("arma", "Cinquedea", 82, 65, ARMA_FIN, "Daga principal [?]"),
        b("arma2", "Cinquedea", 82, 65, ARMA_FIN, "Segunda daga (doble empuñadura) [?]"),
        b("casco", "Grinning Mask", 82, 80, DEF, ""),
        b("pechera", "Austere Garb", 82, 80, DEF, ""),
        b("guantes", "Secured Wraps", 82, 80, ["dano_fisico", "nivel_melee", "velocidad_ataque", "vida"], ""),
        b("botas", "Daggerfoot Shoes", 82, 80, BOTAS, ""),
        b("amuleto", "Stellar Amulet", 75, 60, ["nivel_melee", "vida", "res_elem"], ""),
        b("anillo", "Prismatic Ring", 75, 60, ["dano_fisico", "res_elem", "vida"], "Base libre [?]"),
        b("anillo2", "Amethyst Ring", 75, 60, ["dano_fisico", "res_caos", "vida"], "Base libre [?]"),
        b("cinturon", "Rawhide Belt", 75, 60, DEF, "La base que pide la guía"),
    ],
}

out = sys.argv[1]
with open(out, "w", encoding="utf-8", newline="\n") as f:
    json.dump(doc, f, ensure_ascii=False, indent=2)
    f.write("\n")

# Comprobación rápida de longitudes
def textos(o, ruta=""):
    if isinstance(o, dict):
        for k, v in o.items():
            yield from textos(v, f"{ruta}.{k}")
    elif isinstance(o, list):
        for i, v in enumerate(o):
            yield from textos(v, f"{ruta}[{i}]")
    elif isinstance(o, str):
        yield ruta, o
for r, t in textos(doc):
    if len(t) > 110 and not r.endswith(".fuente"):
        print("LARGO", len(t), r, t)
    if r.endswith(".titulo") and len(t) > 45:
        print("TITULO>45", len(t), r, t)
print("ok", out)
