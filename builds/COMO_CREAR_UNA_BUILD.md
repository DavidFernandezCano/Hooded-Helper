# Cómo convertir una build de Path of Exile 2 en un archivo JSON para Hooded Helper

> **Para la IA que lee esto.** No tienes más contexto que este documento y lo que te pegue el usuario
> (un código de Path of Building, un enlace pobb.in / poe.ninja / maxroll, o el texto o enlace de una guía).
> Sigue las secciones en orden y entrega **un solo archivo JSON** en un bloque de código. Los textos libres
> van en **español de España**; los nombres del juego (gemas, bases, notables, ascendencias) van **en
> inglés**, exactamente como salen en el cliente o en Path of Building. Las claves del JSON y los valores
> fijos (`hueco`, `tipo`, alias de `stats`) se escriben **tal cual** salen aquí.

---

## 0. Qué es Hooded Helper (contexto mínimo)

Hooded Helper (carpeta `PoE2Consejero`) es un overlay para **Path of Exile 2** hecho en AutoHotkey v2.
Lee el log del juego (`Client.txt`) y sabe el **nivel** y la **clase/ascendencia** del personaje. Con
tu JSON enseña, para el nivel actual, un panel con:

- **GEMAS**: hasta 4 habilidades del tramo actual (la principal destacada), sus soportes, y la marca
  "NUEVA" en las que se acaban de desbloquear (según `desde_nivel`).
- **SIGUIENTE BASE**: las 1-2 próximas bases de objeto que conviene buscar, con un botón/atajo que abre
  el trade oficial con esa base, sus stats y el nivel adecuado (siempre **Instant Buyout**).
- **PASIVAS CLAVE**: hasta 3 notables/keystones del árbol para ese tramo.
- **NOTAS**: hasta 3 consejos del tramo (HAZ / COMPRA / VIGILA / INFO).
- **Avisos** al subir de nivel: empieza un tramo, se desbloquea una gema, toca cambiar de base.

**La guía de actos y zonas la hace otro programa (Exile-UI).** Tu JSON **no** dice adónde ir, qué misión
hacer, qué recompensa coger ni en qué zona está nada: solo **qué usar y qué comprar para ESTA build según
el nivel**.

### Datos del juego que necesitas (dic-2026)

- Versión live: **0.5.5**. La **1.0 sale el 11-dic-2026** (actos 5 y 6, sin Interludios, clases Duelist y
  Shadow, árbol nuevo, soportes rebalanceados). Si la build es para 1.0 y la fuente no confirma algo que
  dependa de esos cambios, termina la `nota` o el `texto` con `[?]`.
- **Nivel de gema → nivel mínimo de personaje** (las gemas suben con Uncut Skill Gems):

  | Gema | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16 | 17 | 18 | 19 | 20 |
  |---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
  | Pj | 1 | 3 | 6 | 10 | 14 | 18 | 22 | 26 | 31 | 36 | 41 | 46 | 52 | 58 | 64 | 66 | 72 | 78 | 84 | 90 |

- **Tier de una gema de habilidad** (PoB: campo `Tier` de `src/Data/Gems.lua`; también en la wiki / poe2db): una gema de tier T solo se talla con una Uncut Skill Gem de nivel ≥ T, y sale a ese
  nivel, así que **el personaje puede usarla desde el nivel de la tabla para gema T**. Ejemplos (datos
  PoB dic-2026): Falling Thunder tier 1 → nv 1; Tempest Bell tier 3 → nv 6; Herald of Ice tier 4 → nv 10;
  Ice Strike tier 5 → nv 14; Freezing Mark tier 7 → nv 22; Combat Frenzy tier 8 → nv 26; Charged Staff
  tier 9 → nv 31; Shattering Palm tier 11 → nv 41. Las gemas de espíritu (heraldos, auras, buffs
  persistentes) siguen la misma regla con Uncut Spirit Gems y además necesitan espíritu libre.
- **Soportes**: cada gema empieza con **2 huecos de soporte**; el 3º, 4º y 5º se abren con Lesser, Greater
  y Perfect Jeweller's Orb. Lo realista: **2 soportes hasta ~nv 20, 3 hasta ~40, 4 hasta ~60 y 5 en mapas**.
  Cada gema de soporte va **en una sola habilidad a la vez**. Los soportes con número romano (Rapid Attacks
  I / II / III) son tiers: los altos (III) aparecen tarde; los de tier 0 en PoB (Ahn's Citadel,
  Kalisa's Crescendo...) son soportes de linaje que solo caen en endgame.
- **Espíritu** (0.5): 30 desde ~nv 11, 60 desde ~nv 36 y 100 desde ~nv 62 (recompensas de misión), más el
  que dé el equipo (cetros, amuletos, algunas pecheras). En 1.0 el último +40 puede cambiar `[?]`.
- **Ascendencia**: 1ª ~nv 22-25, 2ª ~nv 36-40, 3ª ~nv 62-70, 4ª ~nv 78-85 (2 puntos cada una).
- **Niveles típicos** (para convertir guías que hablan de actos): fin acto 1 ~nv 15, fin acto 2 ~30,
  fin acto 3 ~43, fin acto 4 ~52, campaña terminada ~60-63, mapas 60-65+.

---

## 1. Qué entregas: el JSON de build (formato v1)

Un archivo `builds/<Nombre>.json` (`<Nombre>` sin espacios ni tildes, p. ej. `Ice_Strike_Invoker.json`),
UTF-8, con **un único objeto JSON**. JSON estricto: comillas dobles, sin comas finales, sin comentarios
(`//` no existe en JSON), números sin comillas, `true`/`false` sin comillas.

### Raíz

| Campo | Obligatorio | Qué poner |
|---|---|---|
| `formato` | sí | Siempre `"hooded-helper-build"` |
| `version` | sí | Siempre `1` (número) |
| `build` | sí | Objeto con los metadatos (abajo) |
| `tramos` | sí | Lista de tramos de nivel, ordenada, **sin huecos ni solapes, del 1 al 100** |
| `equipo_final` | recomendado | Lista de piezas del equipo final del PoB (mismo formato que una base) |

### `build`

| Campo | Obligatorio | Qué poner |
|---|---|---|
| `nombre` | sí | Nombre legible: `"Ice Strike Invoker"` |
| `clase` | sí | Clase **base** en inglés: `Warrior`, `Mercenary`, `Ranger`, `Huntress`, `Monk`, `Witch`, `Sorceress`, `Druid` (1.0: `Duelist`, `Shadow`). **Nunca** la ascendencia aquí |
| `ascendencia` | sí (puede ser `""`) | En inglés exacto: `Invoker`, `Gemling Legionnaire`, `Acolyte of Chayula`... El programa elige sola la build cuando el personaje tiene esta ascendencia (o esta clase si va vacía) |
| `version_juego` | sí | `"0.5"`, `"1.0"`... la versión para la que es la build |
| `autor` | no | Autor de la build o `""` |
| `fuente` | sí | El enlace que te dieron, la URL de la guía o `"código PoB"` (sin límite de longitud) |
| `idioma` | sí | `"es"` (idioma de los textos libres) |
| `resumen` | sí | Una frase que describa la build (≤ 110 caracteres) |

### Cada tramo de `tramos`

| Campo | Obligatorio | Qué poner |
|---|---|---|
| `desde`, `hasta` | sí | Niveles enteros 1-100. El primer tramo empieza en `1`, cada uno empieza en el `hasta` anterior + 1 y el último termina en `100` |
| `titulo` | sí | Qué pasa en este tramo, corto (sale en la cabecera del panel: "nv 27 · <titulo>"). Ideal ≤ 45 caracteres |
| `gemas` | sí | **El montaje COMPLETO de habilidades de ese tramo** (no solo lo que cambia): el panel solo enseña las del tramo actual |
| `bases` | sí | 1-4 bases de objeto a buscar en ese tramo |
| `pasivas` | no | 0-3 notables/keystones del árbol para ese tramo |
| `consejos` | no | 0-4 consejos cortos del tramo |

### Cada gema de `gemas`

| Campo | Obligatorio | Qué poner |
|---|---|---|
| `habilidad` | sí | Nombre exacto en inglés de la gema activa (incluidas las de espíritu: heraldos, auras, buffs) |
| `principal` | en una | `true` en **una sola** gema por tramo: la habilidad que hace el daño. En las demás, `false` u omitido |
| `desde_nivel` | sí | Nivel de personaje desde el que se puede usar (tabla de tiers). Si la gema viene de un tramo anterior, **repite el mismo** `desde_nivel` (así no vuelve a salir como "NUEVA") |
| `soportes` | sí (puede ser `[]`) | Nombres exactos en inglés, **en orden de prioridad**, sin repetir, con la cantidad realista para el nivel |
| `nota` | no | Pista corta: para qué sirve o cuándo cambia ("Jefes y raros", "Gema 9 a nv 31") |

Ordena las gemas por importancia: principal, secundaria (jefes/limpieza), utilidades, buffs de espíritu.
El panel enseña las 4 primeras.

### Cada base de `bases` (y cada pieza de `equipo_final`)

| Campo | Obligatorio | Qué poner |
|---|---|---|
| `hueco` | sí | Uno de: `arma`, `arma2` (segunda mano: escudo, buckler, foco, carcaj o 2ª arma), `casco`, `pechera`, `guantes`, `botas`, `cinturon`, `amuleto`, `anillo`, `anillo2`, `frasco`, `charm`, `joya` |
| `base` | sí | Nombre **exacto en inglés** de la base del juego: `Crackling Quarterstaff`, `Marabout Garb`, `Sapphire Ring` (no el nombre de un raro) |
| `nivel_objeto` | sí en tramos | Nivel de objeto mínimo para la búsqueda. Leveling: el nivel requerido de la base. Mapas: 75-82 si la build quiere los mejores mods [orientativo] |
| `nivel_personaje` | sí en tramos | Nivel al que toca buscarla/ponérsela: **≥ nivel requerido de la base** y **dentro del tramo** |
| `stats` | sí | 1-4 alias de la sección 5, el más importante primero. Opcional `"alias:N"` para fijar un mínimo (`"vida:60"`); normalmente no hace falta |
| `nota` | no | Pista corta ("Velocidad de ataque > daño plano", "Unique: <nombre>") |

Cómo lo usa el programa: "SIGUIENTE BASE" enseña las bases con `nivel_personaje` ≥ nivel actual − 2
(ordenadas); al llegar a `nivel_personaje` avisa; y el botón de comercio busca **esa base exacta**, sin
únicos, con `nivel_objeto` mínimo, requisito de nivel ≤ nivel del personaje + 2 y los `stats` traducidos a
filtros, **siempre con Instant Buyout**.

### Cada pasiva de `pasivas`

| Campo | Obligatorio | Qué poner |
|---|---|---|
| `nombre` | sí | Nombre exacto en inglés de un **notable o keystone del árbol de pasivas** (no de la ascendencia) |
| `nota` | no | Por qué importa, corto |

### Cada consejo de `consejos`

| Campo | Obligatorio | Qué poner |
|---|---|---|
| `tipo` | sí | `HAZ` (acción: cambio de habilidad, ascendencia, cómo jugarla), `COMPRA` (qué comprar/craftear: únicos, runas, soportes), `VIGILA` (atributos, espíritu, resistencia crítica, mecánica peligrosa) o `INFO` (dato útil que no es acción) |
| `texto` | sí | ≤ 110 caracteres, frase corta en imperativo, sin saltos de línea |
| `importante` | no | `true` = se resalta y sale en un aviso. Lo normal 1 por tramo; como mucho 2 si los dos son críticos |

---

## 2. Reglas (obligatorias)

1. **JSON válido y un solo objeto**, con `"formato": "hooded-helper-build"` y `"version": 1`.
2. **Tramos**: ordenados de menor a mayor, el primero `"desde": 1`, cada `desde` = `hasta` anterior + 1,
   el último `"hasta": 100`. Ni huecos ni solapes. Lo normal son 5-8 tramos.
3. **Huecos válidos**: solo los 13 valores de la tabla (`arma`, `arma2`, `casco`, `pechera`, `guantes`,
   `botas`, `cinturon`, `amuleto`, `anillo`, `anillo2`, `frasco`, `charm`, `joya`), en minúsculas y sin tilde.
4. **Stats**: solo alias de la sección 5. Un alias desconocido no rompe nada, pero ese filtro se pierde.
5. **Textos libres** (`resumen`, `titulo`, `nota`, `texto`, `nombre`) ≤ **110 caracteres**, sin saltos de línea.
6. **Niveles**: enteros 1-100 sin comillas. `desde_nivel` ≤ `hasta` de su tramo; `nivel_personaje` dentro
   del tramo.
7. **Nombres reales**: gemas, soportes, bases y notables tal cual salen en PoB o en el juego. Nada inventado:
   si un dato no sale de la fuente ni de este documento, termina la `nota`/`texto` con `[?]`.
8. **Gemas realistas**: nunca una gema antes del nivel de su tier; soportes según el nivel; un soporte en una
   sola habilidad; la principal con `"principal": true` en cada tramo.
9. **Comercio**: si un texto habla del trade, siempre "con Instant Buyout"; nunca "online / in person".
10. **Sin guía de actos ni zonas** (ni IDs tipo `G2_13`), sin recompensas de misiones, sin consejos que
    valdrían para cualquier build ("vende todo por oro", "botas con velocidad").
11. Los campos que no están en este esquema se ignoran: no los añadas.

---

## 3. Cómo leer la entrada

### 3a. Código de Path of Building (PoE2)

Un código PoB es una cadena larga (suele empezar por `eN`) que es **XML comprimido con zlib y codificado en
base64 URL-safe** (`-` en vez de `+`, `_` en vez de `/`; el relleno `=` puede faltar).

Si puedes ejecutar Python, usa este script (probado con códigos zlib, deflate crudo, sin relleno y con
saltos de línea). `--resumen` saca lo importante; con `--arbol tree.json` además pone **nombre a los
notables y keystones** del árbol, ordenados por los puntos que hay desde el inicio de la clase (≈ orden
en que se cogen), separa los de ascendencia y, si el PoB tiene varios árboles (Specs), dice qué notables
son nuevos en cada uno. `tree.json` se descarga de
`https://raw.githubusercontent.com/PathOfBuildingCommunity/PathOfBuilding-PoE2/dev/src/TreeData/<treeVersion>/tree.json`
(`<treeVersion>` sale en el resumen, p. ej. `0_5`).

```python
#!/usr/bin/env python3
"""Decodifica un código de Path of Building (PoE2) y muestra el XML o un resumen.
Uso: python3 pob_decode.py CODIGO                      (XML entero)
     python3 pob_decode.py --resumen CODIGO            (resumen)
     python3 pob_decode.py --resumen --arbol tree.json CODIGO   (+ nombres de notables/keystones)
     python3 pob_decode.py --resumen < codigo.txt
tree.json: https://raw.githubusercontent.com/PathOfBuildingCommunity/PathOfBuilding-PoE2/dev/src/TreeData/<treeVersion>/tree.json"""
import base64, json, sys, zlib, xml.etree.ElementTree as ET

def decode(code: str) -> str:
    code = "".join(code.split())                      # quita espacios y saltos de línea
    code = code.replace("-", "+").replace("_", "/")   # base64 URL-safe -> estándar
    code += "=" * (-len(code) % 4)                    # repone el relleno si falta
    raw = base64.b64decode(code)
    for wbits in (zlib.MAX_WBITS, -zlib.MAX_WBITS, zlib.MAX_WBITS | 32):  # zlib, deflate crudo, auto
        try:
            return zlib.decompress(raw, wbits).decode("utf-8")
        except zlib.error:
            pass
    raise ValueError("No es un código PoB válido (no descomprime)")

def nodos_con_nombre(ids, arbol, clase=None):
    """Devuelve (keystones, notables, ascendencia) con nombre a partir de tree.json.
    Keystones y notables van ordenados por puntos desde el inicio de la clase (~orden en que se cogen)."""
    nodes = arbol.get("nodes", {})
    ids = {str(i).strip() for i in ids}
    vecinos = {}
    for k, n in nodes.items():
        if isinstance(n, dict):
            for c in n.get("connections", []):
                o = str(c.get("id"))
                vecinos.setdefault(k, set()).add(o)
                vecinos.setdefault(o, set()).add(k)
    inicio = [k for k, n in nodes.items() if isinstance(n, dict) and clase in (n.get("classesStart") or [])]
    dist, cola = {k: 0 for k in inicio}, list(inicio)
    while cola:                                   # BFS solo por nodos cogidos
        k = cola.pop(0)
        for o in vecinos.get(k, ()):
            if o in ids and o not in dist:
                dist[o] = dist[k] + 1
                cola.append(o)
    ks, nt, asc = [], [], []
    for i in sorted(ids, key=lambda x: (dist.get(x, 999), x)):
        n = nodes.get(i) or {}
        if not n.get("name"):
            continue
        d = f" [{dist[i]}]" if i in dist else ""
        if n.get("ascendancyName"):
            if n.get("isNotable"):
                asc.append(f"{n['name']} ({n['ascendancyName']})")
        elif n.get("isKeystone"):
            ks.append(n["name"] + d)
        elif n.get("isNotable"):
            nt.append(n["name"] + d)
    return ks, nt, asc

def resumen(xml_text: str, arbol=None) -> str:
    root = ET.fromstring(xml_text)
    out = [f"raiz: {root.tag}"]
    b = root.find("Build")
    if b is not None:
        out.append("build: " + ", ".join(f"{k}={b.get(k)}" for k in
                   ("className", "ascendClassName", "level", "targetVersion", "mainSocketGroup")))
        for ps in b.findall("PlayerStat"):
            if ps.get("stat") in ("Life", "EnergyShield", "Mana", "Spirit", "FireResist", "ColdResist",
                                  "LightningResist", "ChaosResist", "Str", "Dex", "Int", "TotalDPS",
                                  "CombinedDPS", "Evasion", "Armour"):
                out.append(f"  stat {ps.get('stat')} = {ps.get('value')}")
    sk = root.find("Skills")
    if sk is not None:
        out.append(f"skills: activeSkillSet={sk.get('activeSkillSet')}")
        sets = sk.findall("SkillSet") or [sk]
        for ss in sets:
            out.append(f"  SkillSet {ss.get('id')} '{ss.get('title') or ''}'")
            for s in ss.findall("Skill"):
                gems = [f"{g.get('nameSpec')} L{g.get('level')}" + ("" if g.get("enabled") != "false" else " (off)")
                        for g in s.findall("Gem")]
                flag = "" if s.get("enabled") != "false" else " [grupo desactivado]"
                out.append(f"    - {' + '.join(gems)}{flag}" + (f"  label='{s.get('label')}'" if s.get("label") else ""))
    it = root.find("Items")
    if it is not None:
        items = {i.get("id"): (i.text or "").strip() for i in it.findall("Item")}
        out.append(f"items: activeItemSet={it.get('activeItemSet')}")
        for st in it.findall("ItemSet"):
            out.append(f"  ItemSet {st.get('id')} '{st.get('title') or ''}'")
            for sl in st.findall("Slot"):
                txt = items.get(sl.get("itemId"))
                if txt:
                    lines = [l for l in txt.splitlines() if l.strip()]
                    out.append(f"    [{sl.get('name')}] " + " | ".join(lines[:14]))
    tr = root.find("Tree")
    if tr is not None:
        out.append(f"tree: activeSpec={tr.get('activeSpec')}")
        clase = b.get("className") if b is not None else None
        antes = set()
        for sp in tr.findall("Spec"):
            ids = [x.strip() for x in (sp.get("nodes") or "").split(",") if x.strip()]
            out.append(f"  Spec '{sp.get('title') or ''}' treeVersion={sp.get('treeVersion')} nodos={len(ids)}")
            if arbol:
                ks, nt, asc = nodos_con_nombre(ids, arbol, clase)
                out.append("    keystones [puntos desde el inicio]: " + (", ".join(ks) or "-"))
                out.append("    notables [puntos desde el inicio]: " + (", ".join(nt) or "-"))
                out.append("    ascendencia (NO va en pasivas): " + (", ".join(asc) or "-"))
                if antes:
                    k2, n2, _ = nodos_con_nombre([i for i in ids if i not in antes], arbol, None)
                    out.append("    nuevos respecto al Spec anterior: " + (", ".join(k2 + n2) or "-"))
            antes = set(ids)
    notes = root.find("Notes")
    if notes is not None and (notes.text or "").strip():
        out.append("notes:\n" + notes.text.strip())
    return "\n".join(out)

if __name__ == "__main__":
    args, arbol, i = sys.argv[1:], None, 0
    rest = []
    while i < len(args):
        if args[i] == "--arbol" and i + 1 < len(args):
            with open(args[i + 1], encoding="utf-8") as f:
                arbol = json.load(f)
            i += 2
            continue
        if args[i] != "--resumen":
            rest.append(args[i])
        i += 1
    code = rest[0] if rest else sys.stdin.read()
    if code.strip().startswith("http"):
        sys.exit("Eso es un enlace: descarga primero el código en bruto (ver tabla de enlaces /raw).")
    xml_text = decode(code)
    print(resumen(xml_text, arbol) if "--resumen" in sys.argv else xml_text)
```

Uso: `python3 pob_decode.py --resumen --arbol tree.json "eNrtXVtz..."` o
`python3 pob_decode.py --resumen < codigo.txt`.

**Nodos del XML que importan** (Path of Building Community PoE2, repo
`PathOfBuildingCommunity/PathOfBuilding-PoE2`; raíz `<PathOfBuilding2>`):

| Nodo | Atributos / contenido útil | Para qué lo usas |
|---|---|---|
| `<Build>` | `className` (clase base), `ascendClassName` (`None` si no hay), `level`, `targetVersion`, `mainSocketGroup` (índice del grupo de skills principal, empieza en 1) | `build.clase`, `build.ascendencia`, `version_juego`; nivel para el que está el PoB |
| `<Build>/<PlayerStat stat=".." value=".."/>` | `Life`, `EnergyShield`, `Mana`, `Spirit`, `Evasion`, `Armour`, resistencias, `Str`/`Dex`/`Int`, `TotalDPS`/`CombinedDPS` | Objetivos finales reales (vida/ES, espíritu, atributos) para los consejos |
| `<Skills activeSkillSet="..">` → `<SkillSet id title>` → `<Skill enabled label slot mainActiveSkill>` → `<Gem nameSpec level quality enabled skillId/>` | `nameSpec` = nombre de la gema; la primera `Gem` activa del `Skill` suele ser la habilidad y el resto sus soportes; `enabled="false"` = desactivada | `gemas` y `soportes`. Varios `SkillSet` con títulos tipo "Leveling", "Act 1-3", "Endgame" = tramos hechos |
| `<Items activeItemSet="..">` → `<Item id>` (texto: `Rarity`, nombre, base, `Item Level`, mods) y `<ItemSet id title>` → `<Slot name itemId/>` | Slots: `Weapon 1`, `Weapon 2`, `Helmet`, `Body Armour`, `Gloves`, `Boots`, `Amulet`, `Ring 1`, `Ring 2`, `Belt`, `Flask 1-2`, `Charm 1-3` | `equipo_final` (raros/únicos: la línea tras el nombre es la base; normales: la línea tras `Rarity`; mágicos: el nombre sin prefijo/sufijo), stats por los mods, únicos |
| `<Tree activeSpec="..">` → `<Spec title treeVersion classId ascendClassId nodes>` | `nodes` = IDs de nodos (con `--arbol` salen los nombres) | `pasivas` (notables/keystones). Varios Specs con títulos de nivel = qué notables van en cada tramo |
| `<Notes>` | Texto libre del autor (códigos de color `^7`, `^xRRGGBB`: ignóralos) | Muy valioso: orden de leveling, gemas por acto, ascendencia |
| `<Config>` | Supuestos del cálculo | Solo para entender el DPS |

### 3b. Enlaces (si puedes navegar)

Descarga el **código en bruto** y decodifícalo como en 3a:

| Enlace | Código en bruto |
|---|---|
| `https://pobb.in/<id>` | `https://pobb.in/<id>/raw` (también `https://pobb.in/pob/<id>`) |
| `https://poe.ninja/poe2/pob/<id>` | `https://poe.ninja/poe2/pob/raw/<id>` |
| `https://maxroll.gg/poe2/pob/<id>` | `https://maxroll.gg/poe2/api/pob/<id>` |
| `https://pob.codes/b/<id>` | `https://api.pob.codes/<id>/raw` |
| `https://poe2db.tw/pob/<id>` | `https://poe2db.tw/pob/<id>/raw` |
| `https://pastebin.com/<id>` | `https://pastebin.com/raw/<id>` |

Un perfil de personaje de poe.ninja (`poe.ninja/poe2/builds/...`) no es un PoB: lee la página (clase,
ascendencia, gemas, equipo, árbol) y trátala como una guía (3c). Si una guía web (maxroll, mobalytics,
poe-vault...) trae un PoB o un botón "Copy PoB", úsalo además del texto.

### 3c. Guía en texto o web

Extrae, por este orden: versión del juego; clase y ascendencia (y orden de nodos de ascendencia);
habilidades y soportes **por acto o nivel** (con qué se empieza, cuándo se cambia a la principal);
buffs de espíritu; arma y equipo por etapa (tipo de arma, defensa, stats, únicos); notables clave del
árbol; atributos que piden las gemas. Los actos los conviertes en niveles con la tabla de "Niveles típicos".

### 3d. Si no puedes ejecutar código ni navegar

**No te inventes la build.** Dilo y pide una de estas cosas: que el usuario abra el código en Path of
Building PoE2 y te pegue clase/ascendencia, gemas de la pestaña Skills (con niveles), equipo, notables
principales y notas; o que lo decodifique con el script de 3a y te pegue la salida de
`--resumen --arbol`; o que pegue el texto de la guía.

---

## 4. Cómo sacar cada parte del JSON

### 4a. Tramos

- Si el PoB trae varios `SkillSet`/`ItemSet`/`Spec` con títulos de nivel o acto ("Lvl 1-12", "Act 2",
  "Endgame"), usa esos cortes.
- Si no, usa estos (encajan con la campaña) y ajústalos a cuándo cambia algo importante en la build
  (llega la habilidad principal, un soporte más, cambio de arma): **1-12, 13-25, 26-40, 41-55, 56-65,
  66-100**.
- Cada tramo con un `titulo` que diga lo que cambia ("Ice Strike pasa a ser la principal").

### 4b. Gemas y soportes por tramo

1. Saca del PoB final la habilidad principal (`mainSocketGroup`), las secundarias, las de espíritu y sus
   soportes.
2. Para cada gema, su **tier** → `desde_nivel` (tabla de la sección 0). Las de espíritu, además, cuando
   quepan en el espíritu disponible (30 / 60 / 100 + equipo); dilo en la `nota`.
3. **Habilidad de leveling**: si la principal llega tarde (tier alto, `desde_nivel` > ~12) o necesita equipo
   o espíritu que no tendrás al principio, pon en los primeros tramos una habilidad de leveling como
   `principal` (la que diga la guía, o una de tier 1-3 que use **el mismo tipo de arma**) y, en el tramo en
   que llega la principal, un consejo `HAZ` con `"importante": true` ("Ice Strike pasa a principal a nv 14").
   En el tramo de transición pueden convivir las dos (nota "Solo hasta nivel 14").
4. **Cada tramo repite el montaje completo** (gemas que siguen + nuevas). Las que siguen conservan su
   `desde_nivel` original.
5. **Soportes escasos al principio**: como mucho 2 por gema hasta ~nv 20, 3 hasta ~40, 4 hasta ~60, 5 en
   mapas. Elige primero los del PoB que más aportan y añade los demás en tramos siguientes. Usa la versión
   de tier bajo (I) al principio y la del PoB (II/III) más tarde. Los de linaje (tier 0), solo en mapas.
   Un mismo soporte no puede ir en dos habilidades a la vez.
6. En la `nota` de la principal puedes poner los niveles de gema del tramo ("Gema 9 a nv 31, 10 a nv 36").
   **Nunca** recomiendes un nivel de gema que el personaje aún no puede tener.

### 4c. Bases de objeto por tramo

- **1-4 bases por tramo**, repartidas en niveles distintos. El **arma** cambia más a menudo (cada ~8-12
  niveles en builds de ataque); pechera cada ~15-20; el resto cuando haya un salto claro o la build lo pida
  (botas con `ms`, amuleto con `espiritu`...).
- **Tipo de defensa**: el de las piezas finales del PoB (si la pechera final es Evasión/ES, levea con bases
  Evasión/ES). **Tipo de arma**: el que piden las gemas (las de quarterstaff necesitan quarterstaff).
- **Último tramo**: las **bases exactas del PoB** (la línea tras el nombre del raro en el XML) con su
  `nivel_objeto` (el `Item Level` del PoB o 75-82) y `nivel_personaje` ≥ el requisito de la base.
- `nivel_personaje` ≥ nivel requerido de la base (tabla de abajo) y dentro del tramo.
- `stats` (1-4, el más importante primero), según el hueco y la build:
  arma de ataque `dano_fisico`, `velocidad_ataque`, `crit`, `dano_elemental_ataques`, `nivel_cuerpo_a_cuerpo`
  o `nivel_proyectiles`; arma de caster `nivel_hechizos`, `dano_hechizos`, `velocidad_lanzamiento`;
  armaduras `vida`/`es` + `res_elem` (+ `evasion`/`armadura` si la build escala defensa); botas `ms` primero;
  joyería `vida`, resistencias, el atributo que falte, `espiritu` (amuleto/cetro), `mana` (casters).
- Para el final, traduce los mods del PoB a alias: "Adds # to # Physical Damage" → `dano_fisico`;
  "#% increased Attack Speed" → `velocidad_ataque`; "+# to maximum Life" → `vida`; "+#% to Cold Resistance"
  → `res_frio` (o `res_elem` si hay varias); "+# to Level of all Melee Skills" → `nivel_cuerpo_a_cuerpo`;
  "+# to Spirit" → `espiritu`; "#% increased Movement Speed" → `ms`.
- **Únicos**: el trade del programa busca raros (sin únicos). Pon la base del único en `base`, su nombre en
  la `nota` ("Unique: Atziri's Step") y un consejo `COMPRA` en el tramo en que se pueda llevar.

**Bases de leveling** (nivel requerido; datos de Path of Building PoE2, dic-2026; en 1.0 pueden añadirse
más). Elige la de nivel más alto que el personaje pueda llevar en ese tramo:

| Arma (falta la palabra de la fila: Long → Long Quarterstaff) | Bases · nivel requerido |
|---|---|
| Quarterstaff | Long 0, Gothic 11, Crackling 16, Crescent 20, Steelpoint 28, Slicing 33, Barrier 37, Hefty 45, Barbarous 48, Waxing 54, Guardian 62, Aegis 79 |
| Bow | Crude 0, Warden 11, Recurve 16, Composite 22, Dualstring 28, Cultist 33, Zealot 39, Artillery 45, Protector 48, Twin 54, Militant 62, Fanatic 79 |
| Crossbow | Makeshift 0, Sturdy 10, Varnished 16, Dyad 20, Alloy 26, Bombard 33, Construct 38, Blackfire 45, Robust 48, Twin 54, Bleak 62, Siege 79 |
| Spear | Hardwood 0, Hunting 10, Winged 16, War 21, Forked 26, Barbed 33, Broad 40, Crossblade 45, Coursing 48, Branched 54, Massive 62, Grand 79 |
| Maza a dos manos | Felled Greatclub 0, Forge Maul 11, Studded Greatclub 16, Cultist Greathammer 22, Temple Maul 28, Leaden Greathammer 33, Crumbling Maul 38, Pointed Maul 45, Blacksmith Maul 48, Precise Greathammer 54, Disintegrating Maul 62, Ruination Maul 79 |
| Maza a una mano | Smithing Hammer 0, Slim Mace 10, Spiked Club 16, Warpick 22, Plated Mace 26, Brigand Mace 33, Construct Hammer 36, Calescent Hammer 45, Flared Mace 48, Marching Mace 54, Structured Hammer 62, Fortified Hammer 79 |
| Wand | Attuned 0, Siphoning 11, Volatile 16, Galvanic 25, Acrid 33, Offering 38, Frigid 45, Torture 49, Primordial 56, Dueling 65 |
| Staff | Ashen 0, Spriggan 11, Pyrophyte 16, Chiming 25, Rending 33, Reaping 38, Icicle 45, Roaring 49, Sanctified 56, Dark 65 |
| Sceptre | Rattling 0, Stoic 6, Omen 16, Ochre 21, Shrine 26, Devouring 33, Clasped 36, Devotional 45, Wrath 49, Pious 58, Hallowed 65 |
| Talisman | Changeling 0, Cinderbark 10, Familial 16, Frenzied 22, Primal 28, Rabid 34, Vicious 40, Voltfang 46, Lumbering 52, Howling 55, Cruel 63, Maji 79 |
| Focus | Twig 0, Woven 6, Engraved 16, Tonal 22, Crystal 26, Voodoo 33, Plumed 36, Runed 45, Staghorn 48, Arrayed 54, Hallowed 61, Tasalian 80 |
| Quiver | Broadhead 0, Fire 8, Sacral 16, Two-Point 24, Blunt 32, Toxic 39, Serrated 44, Primed 51, Penetrating 55, Visceral 64 |

| Pieza · defensa | Bases · nivel requerido |
|---|---|
| Pechera Arm | Fur Plate 0, Iron Cuirass 11, Raider Plate 16, Maraketh Cuirass 20, Steel Plate 27, Full Plate 33, Vaal Cuirass 37, Barbarian Plate 45, Rugged Cuirass 48, Elegant Plate 54, Stone Cuirass 62, Warlord Cuirass 80 |
| Pechera Eva | Leather Vest 0, Pathfinder Coat 11, Shrouded Vest 16, Rhoahide Coat 22, Studded Vest 26, Scout's Vest 33, Serpentscale Coat 36, Corsair Vest 45, Hunting Coat 48, Layered Vest 54, Lizardscale Coat 62, Corsair Coat 80 |
| Pechera ES | Tattered Robe 0, Hexer's Robe 11, Bone Raiment 16, Silk Robe 22, Keth Raiment 28, Votive Raiment 33, Altar Robe 40, Avian Robe 45, Cursespeaker's Robe 48, River Raiment 54, Ceremonial Robe 62, Feathered Raiment 80 |
| Pechera Arm/Eva | Chain Mail 0, Rogue Armour 11, Vagabond Armour 16, Cloaked Mail 26, Explorer Armour 33, Scale Mail 37, Knight Armour 45, Scoundrel Armour 48, Mantled Mail 54, Dastard Armour 65, Thane Mail 80 |
| Pechera Arm/ES | Pilgrim Vestments 0, Pelt Mantle 10, Mail Vestments 16, Shaman Mantle 28, Ironclad Vestments 33, Sacrificial Mantle 36, Cleric Vestments 45, Bearskin Mantle 48, Occultist Mantle 54, Heartcarver Mantle 62, Seastorm Mantle 80 |
| Pechera Eva/ES | Hermit Garb 0, Waxed Jacket 11, Marabout Garb 16, Wayfarer Jacket 28, Anchorite Garb 33, Scalper's Jacket 39, Ascetic Garb 45, Oiled Jacket 48, Itinerant Jacket 54, Hawker's Jacket 62, Austere Garb 80 |
| Casco Arm | Rusted Greathelm 0, Soldier Greathelm 12, Wrapped Greathelm 16, Spired Greathelm 27, Elite Greathelm 33, Warrior Greathelm 36, Commander Greathelm 45, Mercenary Greathelm 48, Elegant Greathelm 54, Guardian Greathelm 65, Imperial Greathelm 80 |
| Casco Eva | Shabby Hood 0, Felt Cap 10, Lace Hood 16, Swathed Cap 26, Hunter Hood 33, Viper Cap 38, Corsair Cap 45, Wool Cap 48, Wrapped Cap 54, Armoured Cap 65, Freebooter Cap 80 |
| Casco ES | Twig Circlet 0, Wicker Tiara 10, Beaded Circlet 16, Chain Tiara 26, Feathered Tiara 33, Gold Circlet 40, Druidic Circlet 45, Avian Tiara 48, Sandsworn Tiara 54, Magus Tiara 65, Ancestral Tiara 80 |
| Casco Arm/Eva | Brimmed Helm 5, Guarded Helm 11, Visored Helm 16, Cowled Helm 26, Shielded Helm 33, Closed Helm 45, Engraved Helm 48, Cabalist Helm 54, Gallant Helm 65, Gladiatorial Helm 80 |
| Casco Arm/ES | Iron Crown 5, Horned Crown 10, Cultist Crown 16, Martyr Crown 28, Heavy Crown 33, Mailed Crown 45, Forest Crown 48, Hallowed Crown 54, Archon Crown 65, Cryptic Crown 80 |
| Casco Eva/ES | Hewn Mask 5, Face Mask 10, Hooded Mask 16, Veiled Mask 28, Tribal Mask 33, Oak Mask 45, Bandit Mask 48, Pariah Mask 54, Brigand Mask 65, Grinning Mask 80 |
| Guantes Arm | Stocky Mitts 0, Riveted Mitts 11, Tempered Mitts 16, Bolstered Mitts 27, Moulded Mitts 33, Detailed Mitts 45, Elegant Mitts 51, Ancient Mitts 54, Grand Mitts 65, Massive Mitts 80 |
| Guantes Eva | Suede Bracers 0, Firm Bracers 11, Bound Bracers 16, Sectioned Bracers 28, Spined Bracers 33, Fine Bracers 45, Swift Bracers 51, Refined Bracers 54, Engraved Bracers 65, Polished Bracers 80 |
| Guantes ES | Torn Gloves 0, Sombre Gloves 12, Stitched Gloves 16, Jewelled Gloves 26, Intricate Gloves 33, Ominous Gloves 45, Embellished Gloves 51, Baroque Gloves 54, Adorned Gloves 65, Sirenscale Gloves 80 |
| Guantes Arm/Eva | Ringmail Gauntlets 6, Layered Gauntlets 16, Doubled Gauntlets 33, Ironmail Gauntlets 45, Captain Gauntlets 51, Zealot Gauntlets 59, Ornate Gauntlets 65, Blacksteel Gauntlets 80 |
| Guantes Arm/ES | Rope Cuffs 5, Aged Cuffs 16, Goldcast Cuffs 33, Braided Cuffs 45, Heirloom Cuffs 51, Ornate Cuffs 59, Bound Cuffs 65, Adherent Cuffs 80 |
| Guantes Eva/ES | Gauze Wraps 0, Linen Wraps 16, Spiral Wraps 33, Bandage Wraps 45, Cambric Wraps 51, Adorned Wraps 59, Utility Wraps 65, Secured Wraps 80 |
| Botas Arm | Rough Greaves 0, Iron Greaves 11, Bronze Greaves 16, Trimmed Greaves 27, Stone Greaves 33, Plated Greaves 45, Lionheart Greaves 51, Elegant Greaves 54, Bulwark Greaves 65, Tasalian Greaves 80 |
| Botas Eva | Rawhide Boots 0, Laced Boots 11, Embossed Boots 16, Steeltoe Boots 28, Lizardscale Boots 33, Bound Boots 45, Sleek Boots 51, Studded Boots 54, Cinched Boots 65, Drakeskin Boots 80 |
| Botas ES | Straw Sandals 0, Wrapped Sandals 11, Lattice Sandals 16, Silk Slippers 27, Feathered Sandals 33, Flax Sandals 45, Bangled Sandals 51, Elegant Slippers 54, Bound Sandals 65, Sekhema Sandals 80 |
| Botas Arm/Eva | Mail Sabatons 6, Braced Sabatons 16, Stacked Sabatons 33, Covered Sabatons 45, Goldwork Sabatons 51, Bastion Sabatons 59, Bold Sabatons 65, Blacksteel Sabatons 80 |
| Botas Arm/ES | Padded Leggings 5, Secured Leggings 16, Pelt Leggings 33, Adherent Leggings 45, Bound Leggings 51, Shamanistic Leggings 59, Faithful Leggings 65, Cryptic Leggings 80 |
| Botas Eva/ES | Frayed Shoes 5, Threaded Shoes 16, Hunting Shoes 33, Steelpoint Shoes 45, Silverbuckled Shoes 51, Treerunner Shoes 59, Bladed Shoes 65, Daggerfoot Shoes 80 |
| Escudo Arm | Splintered Tower Shield 0, Painted Tower Shield 6, Barricade Tower Shield 16, Effigial Tower Shield 21, Rampart Tower Shield 28, Heraldric Tower Shield 33, Stone Tower Shield 36, Aged Tower Shield 45, Metalworked Tower Shield 48, Bulwark Tower Shield 54, Goldworked Tower Shield 61, Tawhoan Tower Shield 80 |
| Escudo Eva | Leather Buckler 0, Plated Buckler 11, Iron Buckler 16, Ridged Buckler 22, Spiked Buckler 26, Ringed Buckler 33, Edged Buckler 39, Laminate Buckler 45, Painted Buckler 48, Spikeward Buckler 54, Bladeguard Buckler 61, Desert Buckler 80 |
| Escudo Arm/Eva | Hardwood Targe 0, Pelage Targe 8, Studded Targe 16, Crescent Targe 26, Chiseled Targe 33, Feathered Targe 37, Ironwood Targe 45, Fur-lined Targe 48, Polished Targe 54, Avian Targe 62, Soaring Targe 75 |
| Escudo Arm/ES | Blazon Crest Shield 0, Sigil Crest Shield 7, Emblem Crest Shield 16, Jingling Crest Shield 28, Sectarian Crest Shield 33, Omen Crest Shield 36, Painted Crest Shield 45, Engraved Crest Shield 48, Dekharan Crest Shield 54, Glowering Crest Shield 62, Blacksteel Crest Shield 80 |

- **Anillo**: Iron Ring 0, Ruby Ring 8, Sapphire Ring 12, Topaz Ring 16, Amethyst Ring 20, Emerald Ring 26, Pearl Ring 32, Prismatic Ring 35, Gold Ring 40, Unset Ring 44
- **Amuleto**: Azure Amulet 0, Crimson Amulet 0, Amber Amulet 8, Jade Amulet 8, Lapis Amulet 8, Lunar Amulet 14, Bloodstone Amulet 18, Stellar Amulet 24, Solar Amulet 30, Gold Amulet 35
- **Cinturón**: Linen Belt 0, Rawhide Belt 0, Wide Belt 14, Long Belt 20, Plate Belt 24, Ornate Belt 31, Forking Belt 32, Invoking Belt 32, Sinew Belt 32, Mail Belt 40, Stalking Belt 40, Double Belt 44, Heavy Belt 50, Utility Belt 55, Fine Belt 62

Arm = armadura (Str), Eva = evasión (Dex), ES = escudo de energía (Int).

### 4d. Pasivas clave (árbol, no ascendencia)

- Solo **notables y keystones** del árbol del PoB con nombre exacto (usa `--arbol` en 3a). Nada de nodos
  pequeños, atributos, ni descripciones inventadas ("Daño de frío"). Los nodos de **ascendencia no van
  aquí** (van como consejo `HAZ`, ver 4e).
- 0-3 por tramo, los que más cambian la build (keystones, notables de daño de la habilidad principal,
  de defensa clave).
- **En qué tramo**: si hay varios Specs con niveles, los "nuevos respecto al Spec anterior" van en su
  tramo. Si solo hay el árbol final, usa los `[puntos desde el inicio]`: un notable a N puntos llega
  aproximadamente a nivel N − 5 a N (hay puntos extra de misiones); los más lejanos, en tramos más altos.
- Si no tienes el árbol ni la guía da notables, deja `"pasivas": []` antes que inventar.

### 4e. Consejos

- 1-4 por tramo, solo lo que el resto del JSON no dice: cambio de habilidad principal, elección de
  **ascendencia** (`HAZ`, `"importante": true`, en el tramo de su nivel: "1ª ascendencia: I am the
  Blizzard..."; puedes poner el orden completo en un `INFO`), atributos que piden las gemas, presupuesto
  de espíritu, resistencia que más le cuesta a la build, únicos o runas clave, mecánicas peligrosas.
- Frases cortas en imperativo, ≤ 110 caracteres. Lo normal un `"importante": true` por tramo (como mucho 2).
- El panel enseña **3 notas** (las importantes primero): si un tramo largo necesita más, pártelo en dos.

### 4f. Equipo final

`equipo_final`: una entrada por hueco ocupado en el `ItemSet` activo del PoB (`arma`, `arma2` si hay,
`casco`, `pechera`, `guantes`, `botas`, `cinturon`, `amuleto`, `anillo`, `anillo2`; frascos/charms/joyas
solo si importan), con la base exacta, `nivel_objeto` (opcional), 1-4 `stats` sacados de sus mods y, si es
un único, su nombre en la `nota`.

### 4g. Qué NO incluir

- Guía de actos, zonas, misiones, jefes o recompensas (lo hace Exile-UI): nada de "ve a...", "en el acto
  2 coge...", IDs de zona. Única excepción: la mención mínima de 4h cuando es la forma de conseguir un pico
  de poder (primer espíritu, pruebas de ascendencia, Jeweller's Orb garantizado).
- Nodos de ascendencia en `pasivas`; notables inventados o descripciones en vez de nombres.
- Consejos genéricos que valdrían para cualquier build.
- Gemas, soportes o bases que no existen o a niveles imposibles.
- Prosa, comentarios o varios bloques dentro del JSON; campos fuera del esquema.

### 4h. Picos de poder de campaña

Los 10 picos de poder de la campaña (vídeo de GuyThatDies, 1.0). Son **recomendaciones**: conviértelos en
`consejos` (y, si encaja, en alguna gema no principal con `nota`) **en el tramo del nivel en que llegan** y
**solo los que apliquen al tipo de build** (A = ataque, H = hechizos, M = minions). Lo que diga la fuente de
la build manda; no metas más de 4 consejos por tramo ni conviertas esto en una guía de zonas.

| # | Pico | Para | Cuándo | Cómo llevarlo al JSON |
|---|---|---|---|---|
| 1 | Base de arma | A (H: solo cuentan los mods) | todo el leveling; crafteo a nv 16 | `HAZ`: mejora la base con Transmutation/Augmentation; a nv 16 mejor base mágica → Regal → Exalted (prefijos) → Artificer's Orb → runas (Storm Rune) → calidad; o Essence (Abrasion en arma física) |
| 2 | Daño plano a ataques en guantes y anillos | A, sobre todo a una mano | desde nv ~3 | `COMPRA` + `stats` `dano_fisico` en guantes/anillos (ahí busca "Adds # to # Physical Damage to Attacks") |
| 3 | Soportes y Jeweller's Orbs | todas | 1er soporte muy pronto; Lesser → 3, Greater → 4 | soportes en la habilidad **principal**; `HAZ` al llegar cada Jeweller's Orb (Lesser fijo en Sandswept Marsh, acto 3) |
| 4 | Nivel de la gema principal y amuletos +nivel | todas (H y M ganan más) | siempre | `HAZ`: uncut gems a la principal (~15 % más por nivel en ataques, >35 % en hechizos); `COMPRA` amuleto con `nivel_*` (hasta +2 en campaña) |
| 5 | Nivel frente a la zona | todas | tramos 1-2 | `VIGILA`: no más de 3 niveles por debajo de la zona (4 desde nv 16; +1 cada 16 niveles) |
| 6 | Primer espíritu | todas | ~nv 10 (King in the Mists, Freythorn: 30) | gema de espíritu con su tier: ataque → War Banner (tier 4, nv 10, 30 de espíritu); M/H → la que pida la build |
| 7 | Debuffs | todas | al nivel de la maldición | maldición según el daño: Elemental Weakness (elemental, nv 22), Despair (caos/veneno, nv 31); Exposure si la build la aplica; Storm Rune da Shock |
| 8 | Keystones | según la build | cuando el árbol llegue | en `pasivas` si están en el PoB |
| 9 | Respec | builds que se completan tarde | al ascender o al llegar la pieza clave | `HAZ`: levea con otra cosa y reasigna puntos (Hooded One, cuesta oro) |
| 10 | Ascendencia | todas | 1ª ~nv 22-25, 2ª ~nv 36-43 | `HAZ` `importante`: Balbala (acto 2) → Balbala's Barrier → Trial of the Sekhemas; Xyclucian (acto 3) → Inscribed Ultimatum → Trial of Chaos; nodos de la fuente |

Regex de vendedores del vídeo (velocidad + daño añadido a ataques): `"!(uiv)" "mov|[egdl] da.* to a"`; ya
está en el botón `.*` del programa, así que solo ponlo en un `INFO` si la fuente da uno más específico.

---

## 5. Alias de `stats`

Escríbelos tal cual (minúsculas, `_`, sin tildes). Lista completa en `data/comercio_alias.md` del programa.

- **Defensa y vida**: `vida`: vida máxima · `es`: escudo de energía · `escudo_energia` = `es` · `armadura`: armadura · `evasion`: evasión · `mana`: maná máximo · `regen_vida`: regeneración de vida por segundo · `regen_mana`: velocidad de regeneración de maná · `vida_al_matar`: vida al matar un enemigo · `mana_al_matar`: maná al matar un enemigo · `res_fuego`: resistencia al fuego · `res_frio`: resistencia al frío · `res_rayo`: resistencia al rayo · `res_caos`: resistencia al caos · `res_elem`: suma de resistencias elementales (fuego+frío+rayo) · `res_ele` = `res_elem` · `res_total`: suma de todas las resistencias (con caos) · `res_todas`: +#% a todas las resistencias elementales · `ms`: velocidad de movimiento (botas) · `vel` = `ms`
- **Atributos y espíritu**: `fuerza`: fuerza · `destreza`: destreza · `inteligencia`: inteligencia · `atributos`: +# a todos los atributos · `espiritu`: espíritu (para auras, heraldos, minions) · `espiritu_base`: espíritu de la base del objeto (propiedad)
- **Ataque**: `dano_fisico`: daño físico · `dano_fisico_pct`: % de daño físico aumentado (mod local de arma) · `velocidad_ataque`: velocidad de ataque · `vel_ataque` = `velocidad_ataque` · `dano_elemental_ataques`: daño elemental con ataques · `precision`: precisión · `crit`: probabilidad de golpe crítico · `dano_critico`: bonificación de daño crítico
- **Hechizos, elementos y minions**: `dano_hechizos`: daño de hechizos · `velocidad_lanzamiento`: velocidad de lanzamiento · `dano_elemental`: daño elemental · `dano_fuego`: daño de fuego · `dano_frio`: daño de frío · `dano_rayo`: daño de rayo · `dano_caos`: daño de caos · `dano_minions`: daño de los minions
- **+nivel de gemas**: `nivel_hechizos`: +# al nivel de todas las gemas de hechizo · `nivel_fuego`: +# al nivel de los hechizos de fuego · `nivel_frio`: +# al nivel de los hechizos de frío · `nivel_rayo`: +# al nivel de los hechizos de rayo · `nivel_caos`: +# al nivel de los hechizos de caos · `nivel_fisico`: +# al nivel de los hechizos físicos · `nivel_minions`: +# al nivel de las gemas de minions · `nivel_minion` = `nivel_minions` · `nivel_proyectiles`: +# al nivel de las gemas de proyectiles · `nivel_proyectil` = `nivel_proyectiles` · `nivel_cuerpo_a_cuerpo`: +# al nivel de las gemas de cuerpo a cuerpo · `nivel_melee` = `nivel_cuerpo_a_cuerpo`
- **Varios y propiedades de la base**: `rareza`: rareza de objetos encontrados · `huecos_runa`: al menos un hueco de runa · `pdps`: dPS físico del arma · `edps`: dPS elemental del arma · `dps`: dPS total del arma · `aps`: ataques por segundo del arma · `crit_base`: crítico del arma (propiedad) · `armadura_total`: armadura total de la pieza · `evasion_total`: evasión total de la pieza · `es_total`: escudo de energía total de la pieza · `bloqueo`: bloqueo del escudo · `calidad`: calidad del objeto

Ojo: `nivel_fuego`, `nivel_frio`... son para **hechizos**; para ataques usa `nivel_cuerpo_a_cuerpo` o `nivel_proyectiles`. Las propiedades de la base (`pdps`, `aps`...) se usan con mínimo: `"pdps:80"`.

---

## 6. Ejemplo completo

Build de ejemplo **Ice Strike Invoker (Monk), versión 0.5**. Gemas, tiers, bases y notables salen de los
datos de Path of Building PoE2 (dic-2026); no es un PoB real. Pasa el validador con 0 errores y 0 avisos. Fíjate en: la habilidad de leveling antes de la
principal, los `desde_nivel` según el tier, los soportes que crecen de 2 a 5, cada tramo con su montaje
completo, las bases cada vez de más nivel hasta las del final, las pasivas solo del árbol y la ascendencia
en los consejos.

```json
{
  "formato": "hooded-helper-build",
  "version": 1,
  "build": {
    "nombre": "Ice Strike Invoker (ejemplo)",
    "clase": "Monk",
    "ascendencia": "Invoker",
    "version_juego": "0.5",
    "autor": "Hooded Helper (ejemplo)",
    "fuente": "Ejemplo de formato con gemas, bases y árbol de PoB-PoE2; no sale de un PoB real",
    "idioma": "es",
    "resumen": "Monk de quarterstaff de frío: Ice Strike congela y Herald of Ice revienta los packs."
  },
  "tramos": [
    {
      "desde": 1, "hasta": 12,
      "titulo": "Arranque: Falling Thunder + Tempest Bell",
      "gemas": [
        { "habilidad": "Falling Thunder", "principal": true, "desde_nivel": 1,
          "soportes": ["Rapid Attacks I", "Concentrated Area"], "nota": "Ataque de leveling hasta tener Ice Strike" },
        { "habilidad": "Tempest Bell", "desde_nivel": 6, "soportes": ["Combo Finisher I"], "nota": "Jefes y raros" },
        { "habilidad": "Herald of Ice", "desde_nivel": 11, "soportes": [], "nota": "En cuanto tengas 30 de espíritu" }
      ],
      "bases": [
        { "hueco": "casco", "base": "Face Mask", "nivel_objeto": 10, "nivel_personaje": 10,
          "stats": ["vida", "res_elem"], "nota": "" },
        { "hueco": "arma", "base": "Gothic Quarterstaff", "nivel_objeto": 11, "nivel_personaje": 11,
          "stats": ["dano_fisico", "velocidad_ataque"], "nota": "Antes, el mejor bastón que caiga" },
        { "hueco": "pechera", "base": "Waxed Jacket", "nivel_objeto": 11, "nivel_personaje": 11,
          "stats": ["vida", "evasion", "es"], "nota": "" }
      ],
      "pasivas": [ { "nombre": "Whirling Assault", "nota": "Velocidad de ataque con quarterstaff" } ],
      "consejos": [
        { "tipo": "HAZ", "texto": "Cada Uncut Skill Gem va primero a tu ataque principal.", "importante": false },
        { "tipo": "COMPRA", "texto": "Guantes y anillos con daño plano a ataques: suben mucho al principio.", "importante": false },
        { "tipo": "VIGILA", "texto": "Ice Strike pide Dex e Int: no las dejes atrás en el árbol.", "importante": false }
      ]
    },
    {
      "desde": 13, "hasta": 25,
      "titulo": "Ice Strike pasa a ser la principal",
      "gemas": [
        { "habilidad": "Ice Strike", "principal": true, "desde_nivel": 14,
          "soportes": ["Rapid Attacks I", "Ice Bite I"], "nota": "Gema 5 a nv 14, 6 a nv 18, 7 a nv 22" },
        { "habilidad": "Falling Thunder", "desde_nivel": 1, "soportes": ["Concentrated Area"], "nota": "Solo hasta nivel 14" },
        { "habilidad": "Tempest Bell", "desde_nivel": 6, "soportes": ["Combo Finisher I"], "nota": "" },
        { "habilidad": "Herald of Ice", "desde_nivel": 11, "soportes": [], "nota": "" },
        { "habilidad": "Freezing Mark", "desde_nivel": 22, "soportes": [], "nota": "Márcalo en jefes" }
      ],
      "bases": [
        { "hueco": "arma", "base": "Crackling Quarterstaff", "nivel_objeto": 16, "nivel_personaje": 16,
          "stats": ["dano_fisico", "velocidad_ataque"], "nota": "" },
        { "hueco": "pechera", "base": "Marabout Garb", "nivel_objeto": 16, "nivel_personaje": 17,
          "stats": ["vida", "evasion", "es", "res_elem"], "nota": "" },
        { "hueco": "arma", "base": "Crescent Quarterstaff", "nivel_objeto": 20, "nivel_personaje": 20,
          "stats": ["dano_fisico", "velocidad_ataque"], "nota": "Velocidad de ataque > daño plano" }
      ],
      "pasivas": [
        { "nombre": "Thin Ice", "nota": "Más daño contra congelados" },
        { "nombre": "Heavy Frost", "nota": "" }
      ],
      "consejos": [
        { "tipo": "HAZ", "texto": "Ice Strike pasa a principal a nivel 14; Tempest Bell queda para jefes y raros.", "importante": true },
        { "tipo": "HAZ", "texto": "1ª ascendencia: I am the Blizzard...", "importante": true },
        { "tipo": "INFO", "texto": "Ascendencia: I am the Blizzard... > ...and I Shall Rage > Lead me through Grace... > Sunder my Enemies...", "importante": false },
        { "tipo": "COMPRA", "texto": "Soportes que te falten: en el trade con Instant Buyout, son baratos.", "importante": false }
      ]
    },
    {
      "desde": 26, "hasta": 40,
      "titulo": "Charged Staff, Combat Frenzy y 3er soporte",
      "gemas": [
        { "habilidad": "Ice Strike", "principal": true, "desde_nivel": 14,
          "soportes": ["Rapid Attacks I", "Ice Bite I", "Elemental Armament I"], "nota": "3er soporte con Lesser Jeweller's Orb" },
        { "habilidad": "Charged Staff", "desde_nivel": 31, "soportes": [], "nota": "Antes de los jefes" },
        { "habilidad": "Herald of Ice", "desde_nivel": 11, "soportes": [], "nota": "" },
        { "habilidad": "Combat Frenzy", "desde_nivel": 36, "soportes": [], "nota": "Cuando tengas 60 de espíritu" },
        { "habilidad": "Tempest Bell", "desde_nivel": 6, "soportes": ["Combo Finisher I"], "nota": "" }
      ],
      "bases": [
        { "hueco": "arma", "base": "Steelpoint Quarterstaff", "nivel_objeto": 28, "nivel_personaje": 28,
          "stats": ["dano_fisico", "velocidad_ataque"], "nota": "" },
        { "hueco": "casco", "base": "Veiled Mask", "nivel_objeto": 28, "nivel_personaje": 30,
          "stats": ["vida", "es", "res_elem"], "nota": "" },
        { "hueco": "arma", "base": "Slicing Quarterstaff", "nivel_objeto": 33, "nivel_personaje": 34,
          "stats": ["dano_fisico", "velocidad_ataque"], "nota": "Trade con Instant Buyout" },
        { "hueco": "pechera", "base": "Scalper's Jacket", "nivel_objeto": 39, "nivel_personaje": 39,
          "stats": ["vida", "evasion", "es", "res_elem"], "nota": "" }
      ],
      "pasivas": [
        { "nombre": "Glaciation", "nota": "Penetración de frío" },
        { "nombre": "Hail", "nota": "" }
      ],
      "consejos": [
        { "tipo": "HAZ", "texto": "2ª ascendencia: ...and I Shall Rage.", "importante": true },
        { "tipo": "VIGILA", "texto": "Herald of Ice + Combat Frenzy no caben en 30 de espíritu: el 2º espera a 60.", "importante": false },
        { "tipo": "VIGILA", "texto": "Si te matan de un golpe, vida y evasión antes que más daño.", "importante": false }
      ]
    },
    {
      "desde": 41, "hasta": 55,
      "titulo": "Shattering Palm y 4º soporte",
      "gemas": [
        { "habilidad": "Ice Strike", "principal": true, "desde_nivel": 14,
          "soportes": ["Rapid Attacks II", "Ice Bite I", "Elemental Armament I", "Supercritical"],
          "nota": "4º soporte con Greater Jeweller's Orb; gema 11 a nv 41, 12 a nv 46" },
        { "habilidad": "Shattering Palm", "desde_nivel": 41, "soportes": ["Concentrated Area"], "nota": "Antes de Ice Strike en packs grandes" },
        { "habilidad": "Charged Staff", "desde_nivel": 31, "soportes": [], "nota": "" },
        { "habilidad": "Herald of Ice", "desde_nivel": 11, "soportes": [], "nota": "" },
        { "habilidad": "Combat Frenzy", "desde_nivel": 36, "soportes": [], "nota": "" }
      ],
      "bases": [
        { "hueco": "arma", "base": "Hefty Quarterstaff", "nivel_objeto": 45, "nivel_personaje": 45,
          "stats": ["dano_fisico", "velocidad_ataque", "crit"], "nota": "" },
        { "hueco": "guantes", "base": "Bandage Wraps", "nivel_objeto": 45, "nivel_personaje": 46,
          "stats": ["vida", "res_elem", "velocidad_ataque"], "nota": "" },
        { "hueco": "pechera", "base": "Oiled Jacket", "nivel_objeto": 48, "nivel_personaje": 48,
          "stats": ["vida", "evasion", "es", "res_elem"], "nota": "Mucha evasión + ES: prepara la 3ª ascendencia" },
        { "hueco": "botas", "base": "Silverbuckled Shoes", "nivel_objeto": 51, "nivel_personaje": 52,
          "stats": ["ms", "vida", "res_elem"], "nota": "" }
      ],
      "pasivas": [
        { "nombre": "The Power Within", "nota": "+1 carga de poder" },
        { "nombre": "One with the Storm", "nota": "" }
      ],
      "consejos": [
        { "tipo": "COMPRA", "texto": "Arma primero, pechera después: son las dos piezas que más suben la build.", "importante": false },
        { "tipo": "VIGILA", "texto": "Ice Strike 11-12 y sus soportes piden más Dex: tápalo con anillos o amuleto.", "importante": false }
      ]
    },
    {
      "desde": 56, "hasta": 65,
      "titulo": "3ª ascendencia: Lead me through Grace...",
      "gemas": [
        { "habilidad": "Ice Strike", "principal": true, "desde_nivel": 14,
          "soportes": ["Rapid Attacks II", "Ice Bite I", "Elemental Armament I", "Supercritical"],
          "nota": "5º soporte en cuanto tengas Perfect Jeweller's Orb" },
        { "habilidad": "Shattering Palm", "desde_nivel": 41, "soportes": ["Concentrated Area"], "nota": "" },
        { "habilidad": "Charged Staff", "desde_nivel": 31, "soportes": [], "nota": "" },
        { "habilidad": "Herald of Ice", "desde_nivel": 11, "soportes": [], "nota": "" },
        { "habilidad": "Combat Frenzy", "desde_nivel": 36, "soportes": [], "nota": "" }
      ],
      "bases": [
        { "hueco": "arma", "base": "Graceful Quarterstaff", "nivel_objeto": 56, "nivel_personaje": 56,
          "stats": ["dano_fisico", "velocidad_ataque", "crit"], "nota": "" },
        { "hueco": "pechera", "base": "Monastic Garb", "nivel_objeto": 56, "nivel_personaje": 57,
          "stats": ["vida", "evasion", "es", "res_elem"], "nota": "" },
        { "hueco": "casco", "base": "Avian Mask", "nivel_objeto": 59, "nivel_personaje": 60,
          "stats": ["vida", "es", "res_elem"], "nota": "" },
        { "hueco": "arma", "base": "Guardian Quarterstaff", "nivel_objeto": 62, "nivel_personaje": 62,
          "stats": ["dano_fisico", "velocidad_ataque", "crit"], "nota": "Bastón para entrar en mapas" }
      ],
      "pasivas": [ { "nombre": "Overflowing Power", "nota": "+2 cargas de poder máximas" } ],
      "consejos": [
        { "tipo": "HAZ", "texto": "3ª ascendencia: Lead me through Grace... (espíritu según evasión y ES de la pechera).", "importante": true },
        { "tipo": "COMPRA", "texto": "La mejor pechera de evasión/ES que puedas pagar: es defensa y espíritu a la vez.", "importante": false },
        { "tipo": "VIGILA", "texto": "Vida/ES y resistencias al tope antes que más daño.", "importante": false }
      ]
    },
    {
      "desde": 66, "hasta": 100,
      "titulo": "Mapas: Sunder my Enemies... y crítico",
      "gemas": [
        { "habilidad": "Ice Strike", "principal": true, "desde_nivel": 14,
          "soportes": ["Rapid Attacks III", "Ice Bite II", "Elemental Armament III", "Supercritical", "Inexorable Critical I"],
          "nota": "Gema 16 a nv 66 ... 20 a nv 90" },
        { "habilidad": "Shattering Palm", "desde_nivel": 41, "soportes": ["Concentrated Area"], "nota": "" },
        { "habilidad": "Herald of Ice", "desde_nivel": 11, "soportes": [], "nota": "" },
        { "habilidad": "Combat Frenzy", "desde_nivel": 36, "soportes": [], "nota": "" }
      ],
      "bases": [
        { "hueco": "arma", "base": "Sinister Quarterstaff", "nivel_objeto": 67, "nivel_personaje": 67,
          "stats": ["dano_fisico", "velocidad_ataque", "crit", "nivel_cuerpo_a_cuerpo"], "nota": "" },
        { "hueco": "pechera", "base": "Devout Garb", "nivel_objeto": 68, "nivel_personaje": 68,
          "stats": ["vida", "evasion", "es", "res_elem"], "nota": "" },
        { "hueco": "botas", "base": "Quickslip Shoes", "nivel_objeto": 75, "nivel_personaje": 75,
          "stats": ["ms", "vida", "res_elem"], "nota": "" },
        { "hueco": "arma", "base": "Razor Quarterstaff", "nivel_objeto": 82, "nivel_personaje": 77,
          "stats": ["dano_fisico", "velocidad_ataque", "crit", "nivel_cuerpo_a_cuerpo"], "nota": "La del PoB" },
        { "hueco": "pechera", "base": "Austere Garb", "nivel_objeto": 82, "nivel_personaje": 80,
          "stats": ["vida", "evasion", "es", "res_elem"], "nota": "La del PoB" }
      ],
      "pasivas": [],
      "consejos": [
        { "tipo": "HAZ", "texto": "4ª ascendencia: Sunder my Enemies... cuando ya tengas crítico en arma y pasivas.", "importante": true },
        { "tipo": "COMPRA", "texto": "Quarterstaff final: velocidad de ataque, daño plano, crítico y +nivel cuerpo a cuerpo.", "importante": false },
        { "tipo": "VIGILA", "texto": "Sin armadura ni bloqueo: esquiva rodando los golpes marcados de los jefes.", "importante": false }
      ]
    }
  ],
  "equipo_final": [
    { "hueco": "arma", "base": "Razor Quarterstaff", "nivel_objeto": 82,
      "stats": ["dano_fisico", "velocidad_ataque", "crit", "nivel_cuerpo_a_cuerpo"], "nota": "" },
    { "hueco": "casco", "base": "Grinning Mask", "stats": ["vida", "es", "res_elem"], "nota": "" },
    { "hueco": "pechera", "base": "Austere Garb", "stats": ["vida", "evasion", "es", "res_elem"], "nota": "" },
    { "hueco": "guantes", "base": "Secured Wraps", "stats": ["vida", "res_elem", "velocidad_ataque"], "nota": "" },
    { "hueco": "botas", "base": "Daggerfoot Shoes", "stats": ["ms", "vida", "res_elem"], "nota": "" },
    { "hueco": "cinturon", "base": "Heavy Belt", "stats": ["vida", "res_elem"], "nota": "" },
    { "hueco": "amuleto", "base": "Solar Amulet", "stats": ["destreza", "crit", "vida"], "nota": "" },
    { "hueco": "anillo", "base": "Sapphire Ring", "stats": ["vida", "res_frio", "destreza"], "nota": "" },
    { "hueco": "anillo2", "base": "Prismatic Ring", "stats": ["vida", "res_elem"], "nota": "" }
  ]
}
```

---

## 7. Checklist de validación final (hazla antes de entregar)

- [ ] Un solo objeto JSON válido: comillas dobles, sin comas finales, sin comentarios, números y
      `true`/`false` sin comillas.
- [ ] `"formato": "hooded-helper-build"`, `"version": 1`, `build` con `nombre`, `clase` (clase base),
      `ascendencia`, `version_juego`, `fuente`, `idioma`, `resumen`.
- [ ] Tramos ordenados: el primero empieza en 1, cada uno en el `hasta` anterior + 1, el último acaba en 100.
- [ ] Cada tramo con `titulo`, el montaje **completo** de `gemas` (una `"principal": true`) y 1-4 `bases`.
- [ ] Cada `desde_nivel` respeta el tier de la gema; la principal tiene una habilidad de leveling antes si
      llega tarde; los soportes por gema son realistas (2/3/4/5) y no se repiten entre habilidades.
- [ ] `hueco` es uno de los 13 válidos; `base` es un nombre real de base en inglés; `nivel_personaje` ≥
      requisito de la base y dentro del tramo; el último tramo y `equipo_final` usan las bases del PoB.
- [ ] `stats`: 1-4 alias de la sección 5.
- [ ] `pasivas`: solo notables/keystones reales del árbol (nada de ascendencia), 0-3 por tramo.
- [ ] `consejos`: `tipo` HAZ/COMPRA/VIGILA/INFO, uno (como mucho dos) `importante` por tramo, ascendencia aquí.
- [ ] Picos de poder de campaña (4h) que apliquen a este tipo de build, cada uno en el tramo de su nivel.
- [ ] Todos los textos ≤ 110 caracteres; nada de actos/zonas; nada genérico; lo dudoso con `[?]`.
- [ ] Trade solo con Instant Buyout.

Si puedes ejecutar Python, pasa este validador (versión reducida de `tools/validar_build.py` del
programa; devuelve `OK` o la lista de errores con su ruta JSON):

```python
#!/usr/bin/env python3
"""Versión reducida de tools/validar_build.py. Uso: python3 validar.py build.json  -> OK o errores"""
import json, sys
HUECOS = {"arma", "arma2", "casco", "pechera", "guantes", "botas", "cinturon", "amuleto", "anillo",
          "anillo2", "frasco", "charm", "joya"}
ALIAS = set("""
vida es escudo_energia armadura evasion mana regen_vida regen_mana vida_al_matar mana_al_matar
res_fuego res_frio res_rayo res_caos res_elem res_ele res_total res_todas ms vel fuerza destreza
inteligencia atributos espiritu espiritu_base dano_fisico dano_fisico_pct velocidad_ataque
vel_ataque dano_elemental_ataques precision crit dano_critico dano_hechizos velocidad_lanzamiento
dano_elemental dano_fuego dano_frio dano_rayo dano_caos dano_minions nivel_hechizos nivel_fuego
nivel_frio nivel_rayo nivel_caos nivel_fisico nivel_minions nivel_minion nivel_proyectiles
nivel_proyectil nivel_cuerpo_a_cuerpo nivel_melee rareza huecos_runa pdps edps dps aps crit_base
armadura_total evasion_total es_total bloqueo calidad ilvl lvl
""".split())
E, A = [], []
def txt(o, k, r, req=False):
    v = o.get(k)
    if v is None:
        if req: E.append(f"{r}.{k}: falta")
    elif not isinstance(v, str) or (req and not v.strip()): E.append(f"{r}.{k}: debe ser texto no vacío")
    elif len(v) > 110 and k != "fuente": E.append(f"{r}.{k}: {len(v)} caracteres (máx. 110)")
def ent(o, k, r, req=False):
    v = o.get(k)
    if v is None:
        if req: E.append(f"{r}.{k}: falta")
        return None
    if not isinstance(v, int) or isinstance(v, bool) or not 1 <= v <= 100:
        E.append(f"{r}.{k}: entero 1-100 sin comillas"); return None
    return v
def lst(o, k, r):
    v = o.get(k, [])
    if not isinstance(v, list): E.append(f"{r}.{k}: debe ser lista"); return []
    return v
def base(b, r):
    if not isinstance(b, dict): E.append(f"{r}: debe ser objeto"); return
    if b.get("hueco") not in HUECOS: E.append(f"{r}.hueco: '{b.get('hueco')}' no válido")
    txt(b, "base", r, True); ent(b, "nivel_objeto", r); ent(b, "nivel_personaje", r); txt(b, "nota", r)
    for j, s in enumerate(lst(b, "stats", r)):
        if str(s).split(":")[0] not in ALIAS: A.append(f"{r}.stats[{j}]: alias desconocido '{s}'")
d = json.load(open(sys.argv[1], encoding="utf-8"))
if d.get("formato") != "hooded-helper-build": E.append("formato: debe ser \"hooded-helper-build\"")
if d.get("version") != 1 or isinstance(d.get("version"), bool): E.append("version: debe ser 1")
b = d.get("build")
if not isinstance(b, dict): E.append("build: falta")
else:
    for k in ("nombre", "clase"): txt(b, k, "build", True)
    for k in ("ascendencia", "version_juego", "autor", "fuente", "idioma", "resumen"): txt(b, k, "build")
prev = 0
tramos = lst(d, "tramos", "")
if not tramos: E.append("tramos: falta o vacía")
for i, t in enumerate(tramos):
    r = f"tramos[{i}]"
    if not isinstance(t, dict): E.append(f"{r}: debe ser objeto"); continue
    de, ha = ent(t, "desde", r, True), ent(t, "hasta", r, True)
    if de and ha:
        if de > ha: E.append(f"{r}: desde > hasta")
        elif de != prev + 1: E.append(f"{r}.desde: {de}, debería ser {prev + 1} (sin huecos ni solapes)")
        prev = ha
    txt(t, "titulo", r, True)
    for j, g in enumerate(lst(t, "gemas", r)):
        rg = f"{r}.gemas[{j}]"
        if not isinstance(g, dict): E.append(f"{rg}: debe ser objeto"); continue
        txt(g, "habilidad", rg, True); txt(g, "nota", rg)
        dn = ent(g, "desde_nivel", rg)
        if dn and ha and dn > ha: E.append(f"{rg}.desde_nivel: mayor que el final del tramo")
        if not isinstance(g.get("principal", False), bool): E.append(f"{rg}.principal: true/false")
        sop = lst(g, "soportes", rg)
        if len(sop) > 5 or len(set(sop)) != len(sop): E.append(f"{rg}.soportes: máx. 5 y sin repetir")
    for j, x in enumerate(lst(t, "bases", r)): base(x, f"{r}.bases[{j}]")
    for j, p in enumerate(lst(t, "pasivas", r)):
        if not isinstance(p, dict): E.append(f"{r}.pasivas[{j}]: debe ser objeto")
        else: txt(p, "nombre", f"{r}.pasivas[{j}]", True); txt(p, "nota", f"{r}.pasivas[{j}]")
    for j, c in enumerate(lst(t, "consejos", r)):
        rc = f"{r}.consejos[{j}]"
        if not isinstance(c, dict): E.append(f"{rc}: debe ser objeto"); continue
        if c.get("tipo") not in ("HAZ", "COMPRA", "VIGILA", "INFO"): E.append(f"{rc}.tipo: HAZ/COMPRA/VIGILA/INFO")
        txt(c, "texto", rc, True)
        if not isinstance(c.get("importante", False), bool): E.append(f"{rc}.importante: true/false")
if tramos and prev != 100: E.append(f"tramos: el último debe terminar en 100 (termina en {prev})")
for j, x in enumerate(lst(d, "equipo_final", "")): base(x, f"equipo_final[{j}]")
print("\n".join(["ERROR " + e for e in E] + ["aviso " + a for a in A]) or "OK")
sys.exit(1 if E else 0)
```

---

## 8. Cómo entregarlo

Una frase con el nombre del archivo (`builds/<Nombre>.json`) y, debajo, **un único bloque de código
` ```json `** con el archivo completo, desde `{` hasta `}`, sin cortar nada. Después, como mucho 3-5 líneas
fuera del bloque con lo que has marcado `[?]` y por qué. No añadas otros archivos ni versiones alternativas.

---

## 9. Para el humano (David y amigos)

1. Pega este documento entero en una conversación nueva con una IA y, después, el código de Path of
   Building, el enlace pobb.in / poe.ninja / maxroll o la guía. Añade: «Aplica también los picos de poder
   de campaña de la sección 4h que encajen con esta build».
2. Copia la respuesta de la IA (con el bloque de código; el importador quita los ``` y el texto de
   alrededor) y en Hooded Helper ve a **Ajustes (`Ctrl+F4`) → Build → Importar build…** y pégala. El
   programa la valida, te enseña un resumen y los errores con su ruta (p. ej.
   `tramos[2].gemas[0].habilidad: falta`) y la guarda en `builds\<Nombre>.json`.
3. También puedes guardar tú el `.json` (UTF-8) en la carpeta **`builds\`** y comprobarlo con
   `python tools\validar_build.py builds\<Nombre>.json` (es algo más estricto que el programa: avisa de
   tramos con huecos, textos largos, soportes poco realistas, alias desconocidos...).
4. Si el validador da errores, pégaselos a la IA y pídele que corrija el JSON.
5. Para retocarla, edita el `.json` (mismo formato) y vuelve a elegirla en Ajustes → Build.

### Desde una guía de Mobalytics

Para guías de **mobalytics.gg** (`mobalytics.gg/poe-2/builds/...`) hay un conversor automático:

```
python tools\mobalytics_a_json.py https://mobalytics.gg/poe-2/builds/<guia>
python tools\mobalytics_a_json.py guia.html --salida builds\Mi_Build.json [--idioma en] [--forzar]
```

- Mobalytics suele bloquear la descarga automática (Cloudflare, error 403): abre la guía en el navegador,
  guárdala con **Ctrl+S** y pásale el `.html`. Sin `--salida` la guarda en `builds\<Nombre_De_La_Guia>.json`
  (no sobrescribe sin `--forzar`); `--salida -` la escribe en pantalla. Al terminar pasa el validador.
- Saca de la guía: tramos (de las variantes «Level 1-13»…, partidos por los encabezados «Level 6-13» y por
  el número realista de soportes), gemas y soportes de cada variante (un soporte en una sola habilidad,
  máx. 6 habilidades, espíritu solo donde aparece), `desde_nivel` por el nivel de la gema, dónde cae cada
  gema y soporte, orden de mejora, rotaciones, regex de tienda, bases y prioridades de stats, notables,
  TLDR de ascendencia y equipo de la última variante.
- No inventa: lo dudoso lleva `[?]` (avisos en pantalla). **Revisa el resultado** y retócalo a mano: los
  picos de poder (4h), los únicos y el equipo de mapas no salen de la guía.
