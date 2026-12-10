# How to turn a Path of Exile 2 build into a JSON file for Hooded Helper

> **For the AI reading this.** You have no context other than this document and what the user pastes
> (a Path of Building code, a pobb.in / poe.ninja / maxroll link, or the text or link of a guide).
> Follow the sections in order and deliver **a single JSON file** in one code block. Free text goes in
> **clear English** (unless the user asks for Spanish); game names (gems, bases, notables, ascendancies)
> stay **in English** exactly as in the client or in Path of Building.

> **Important: the JSON keys and fixed values are NOT translated.** The program reads them, so they stay
> **in Spanish, exactly as written here**, even in an English build: keys such as `formato`, `tramos`
> (level stages), `desde`/`hasta` (from/to), `titulo` (title), `gemas` (gems), `habilidad` (skill),
> `soportes` (supports), `bases`, `pasivas` (passives), `consejos` (tips), `equipo_final` (final gear);
> slot values (`hueco`) such as `arma`, `casco`, `pechera`; tip types `HAZ` (DO), `COMPRA` (BUY), `VIGILA`
> (WATCH), `INFO`; and the stat aliases of section 5. Only the values of `nombre`, `resumen`, `titulo`,
> `nota` and `texto` are free text. The Python scripts below print their messages in Spanish.

---

## 0. What Hooded Helper is (minimum context)

Hooded Helper (folder `PoE2Consejero`) is an overlay for **Path of Exile 2** made in AutoHotkey v2. It
reads the game log (`Client.txt`) and knows the character's **level** and **class/ascendancy**. With your
JSON it shows, for the current level, a panel with:

- **GEMS**: up to 4 skills of the current stage (the main one highlighted), their supports, and a "NEW"
  tag on the ones just unlocked (from `desde_nivel`).
- **NEXT BASE**: the next 1-2 item bases worth looking for, with a button/hotkey that opens the official
  trade site for that base, its stats and the right level (always **Instant Buyout**).
- **KEY PASSIVES**: up to 3 notables/keystones of the passive tree for that stage.
- **NOTES**: up to 3 tips for the stage (HAZ / COMPRA / VIGILA / INFO = do / buy / watch / info).
- **Pop-ups** on level up: a stage starts, a gem unlocks, time to change a base.

**The act/zone guide is done by another program (Exile-UI).** Your JSON does **not** say where to go,
which quest to do, which reward to take or where anything is: only **what to use and what to buy for THIS
build at each level**.

### Game data you need (Dec 2026)

- Live version: **0.5.5**. **1.0 releases on 11 Dec 2026** (acts 5 and 6, no Interludes, Duelist and
  Shadow classes, new tree, rebalanced supports). If the build is for 1.0 and the source does not confirm
  something that depends on those changes, end the `nota` or `texto` with `[?]`.
- **Gem level → minimum character level** (gems level up with Uncut Skill Gems):

  | Gem | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16 | 17 | 18 | 19 | 20 |
  |---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
  | Char | 1 | 3 | 6 | 10 | 14 | 18 | 22 | 26 | 31 | 36 | 41 | 46 | 52 | 58 | 64 | 66 | 72 | 78 | 84 | 90 |

- **Skill gem tier** (PoB: the `Tier` field of `src/Data/Gems.lua`; also on the wiki / poe2db): a tier T
  gem can only be cut from an Uncut Skill Gem of level ≥ T and comes out at that level, so **the character
  can use it from the table level for gem level T**. Examples (PoB data, Dec 2026): Falling Thunder tier 1
  → lvl 1; Tempest Bell tier 3 → lvl 6; Herald of Ice tier 4 → lvl 10; Ice Strike tier 5 → lvl 14;
  Freezing Mark tier 7 → lvl 22; Combat Frenzy tier 8 → lvl 26; Charged Staff tier 9 → lvl 31; Shattering
  Palm tier 11 → lvl 41. Spirit gems (heralds, auras, persistent buffs) follow the same rule with Uncut
  Spirit Gems and also need free spirit.
- **Supports**: every gem starts with **2 support sockets**; the 3rd, 4th and 5th are opened with Lesser,
  Greater and Perfect Jeweller's Orbs. Realistic: **2 supports until ~lvl 20, 3 until ~40, 4 until ~60 and
  5 in maps**. Each support gem goes **in only one skill at a time**. Supports with roman numerals (Rapid
  Attacks I / II / III) are tiers: high ones (III) show up late; tier 0 supports in PoB (Ahn's Citadel,
  Kalisa's Crescendo...) are lineage supports that only drop in the endgame.
- **Spirit** (0.5): 30 from ~lvl 11, 60 from ~lvl 36 and 100 from ~lvl 62 (quest rewards), plus what gear
  gives (sceptres, amulets, some body armours). In 1.0 the last +40 may move `[?]`.
- **Ascendancy**: 1st ~lvl 22-25, 2nd ~lvl 36-40, 3rd ~lvl 62-70, 4th ~lvl 78-85 (2 points each).
- **Typical levels** (to convert guides that talk about acts): end of act 1 ~lvl 15, end of act 2 ~30,
  end of act 3 ~43, end of act 4 ~52, campaign done ~60-63, maps 60-65+.

---

## 1. What you deliver: the build JSON (format v1)

A file `builds/<Name>.json` (`<Name>` without spaces or accents, e.g. `Ice_Strike_Invoker.json`), UTF-8,
with **a single JSON object**. Strict JSON: double quotes, no trailing commas, no comments (`//` does not
exist in JSON), numbers without quotes, `true`/`false` without quotes.

### Root

| Field | Required | What to put |
|---|---|---|
| `formato` | yes | Always `"hooded-helper-build"` |
| `version` | yes | Always `1` (number) |
| `build` | yes | Object with the metadata (below) |
| `tramos` | yes | List of level stages, ordered, **no gaps or overlaps, from 1 to 100** |
| `equipo_final` | recommended | List of the PoB's final gear pieces (same format as a base) |

### `build`

| Field | Required | What to put |
|---|---|---|
| `nombre` (name) | yes | Readable name: `"Ice Strike Invoker"` |
| `clase` (class) | yes | **Base** class in English: `Warrior`, `Mercenary`, `Ranger`, `Huntress`, `Monk`, `Witch`, `Sorceress`, `Druid` (1.0: `Duelist`, `Shadow`). **Never** the ascendancy here |
| `ascendencia` (ascendancy) | yes (may be `""`) | Exact English name: `Invoker`, `Gemling Legionnaire`, `Acolyte of Chayula`... The program picks the build automatically when the character has this ascendancy (or this class if empty) |
| `version_juego` (game version) | yes | `"0.5"`, `"1.0"`... the version the build is for |
| `autor` (author) | no | Build author or `""` |
| `fuente` (source) | yes | The link you were given, the guide URL or `"PoB code"` (no length limit) |
| `idioma` (language) | yes | `"en"` (language of the free text) |
| `resumen` (summary) | yes | One sentence describing the build (≤ 110 characters) |

### Each stage in `tramos`

| Field | Required | What to put |
|---|---|---|
| `desde`, `hasta` (from, to) | yes | Integer levels 1-100. The first stage starts at `1`, each one starts at the previous `hasta` + 1 and the last ends at `100` |
| `titulo` (title) | yes | What happens in this stage, short (shown in the panel header: "lvl 27 · <title>"). Ideally ≤ 45 characters |
| `gemas` (gems) | yes | **The COMPLETE skill setup of that stage** (not just what changes): the panel only shows the current stage |
| `bases` | yes | 1-4 item bases to look for in that stage |
| `pasivas` (passives) | no | 0-3 tree notables/keystones for that stage |
| `consejos` (tips) | no | 0-4 short tips for the stage |

### Each gem in `gemas`

| Field | Required | What to put |
|---|---|---|
| `habilidad` (skill) | yes | Exact English name of the active gem (spirit gems included: heralds, auras, buffs) |
| `principal` (main) | in one | `true` in **only one** gem per stage: the skill that does the damage. In the rest, `false` or omitted |
| `desde_nivel` (from level) | yes | Character level from which it can be used (tier table). If the gem comes from a previous stage, **repeat the same** `desde_nivel` (so it is not shown as "NEW" again) |
| `soportes` (supports) | yes (may be `[]`) | Exact English names, **in priority order**, no repeats, with the realistic count for the level |
| `nota` (note) | no | Short hint: what it is for or when it changes ("Bosses and rares", "Gem 9 at lvl 31") |

Order the gems by importance: main, secondary (bosses/clear), utilities, spirit buffs. The panel shows the
first 4.

### Each base in `bases` (and each piece in `equipo_final`)

| Field | Required | What to put |
|---|---|---|
| `hueco` (slot) | yes | One of: `arma` (weapon), `arma2` (off-hand: shield, buckler, focus, quiver or 2nd weapon), `casco` (helmet), `pechera` (body armour), `guantes` (gloves), `botas` (boots), `cinturon` (belt), `amuleto` (amulet), `anillo` (ring), `anillo2` (2nd ring), `frasco` (flask), `charm`, `joya` (jewel) |
| `base` | yes | **Exact English** base type name: `Crackling Quarterstaff`, `Marabout Garb`, `Sapphire Ring` (not a rare's name) |
| `nivel_objeto` (item level) | yes in stages | Minimum item level for the search. Leveling: the base's required level. Maps: 75-82 if the build wants top mods [rough guide] |
| `nivel_personaje` (character level) | yes in stages | Level at which to look for it/equip it: **≥ the base's required level** and **inside the stage** |
| `stats` | yes | 1-4 aliases from section 5, most important first. Optional `"alias:N"` to force a minimum (`"vida:60"`); usually not needed |
| `nota` (note) | no | Short hint ("Attack speed > flat damage", "Unique: <name>") |

How the program uses them: "NEXT BASE" shows the bases with `nivel_personaje` ≥ current level − 2
(sorted); it pops up when you reach `nivel_personaje`; and the trade button searches **that exact base**,
no uniques, minimum `nivel_objeto`, level requirement ≤ character level + 2 and the `stats` turned into
filters, **always with Instant Buyout**.

### Each passive in `pasivas`

| Field | Required | What to put |
|---|---|---|
| `nombre` (name) | yes | Exact English name of a **passive tree notable or keystone** (not ascendancy) |
| `nota` (note) | no | Why it matters, short |

### Each tip in `consejos`

| Field | Required | What to put |
|---|---|---|
| `tipo` (type) | yes | `HAZ` (DO: skill switch, ascendancy, how to play it), `COMPRA` (BUY: uniques, runes, supports to buy/craft), `VIGILA` (WATCH: attributes, spirit, critical resistance, dangerous mechanic) or `INFO` (useful fact that is not an action) |
| `texto` (text) | yes | ≤ 110 characters, short imperative sentence, no line breaks |
| `importante` (important) | no | `true` = highlighted and shown as a pop-up. Normally 1 per stage; at most 2 if both are critical |

---

## 2. Rules (mandatory)

1. **Valid JSON, a single object**, with `"formato": "hooded-helper-build"` and `"version": 1`.
2. **Stages**: ordered from low to high, the first `"desde": 1`, each `desde` = previous `hasta` + 1, the
   last `"hasta": 100`. No gaps, no overlaps. 5-8 stages is normal.
3. **Valid slots**: only the 13 values of the table (`arma`, `arma2`, `casco`, `pechera`, `guantes`,
   `botas`, `cinturon`, `amuleto`, `anillo`, `anillo2`, `frasco`, `charm`, `joya`), lowercase, no accents.
4. **Stats**: only aliases from section 5. An unknown alias breaks nothing, but that filter is lost.
5. **Free text** (`resumen`, `titulo`, `nota`, `texto`, `nombre`) ≤ **110 characters**, no line breaks.
6. **Levels**: integers 1-100 without quotes. `desde_nivel` ≤ its stage's `hasta`; `nivel_personaje`
   inside the stage.
7. **Real names**: gems, supports, bases and notables exactly as in PoB or the game. Nothing invented: if
   a fact comes neither from the source nor from this document, end the `nota`/`texto` with `[?]`.
8. **Realistic gems**: never a gem before its tier level; supports according to level; a support in only
   one skill; the main skill with `"principal": true` in every stage.
9. **Trade**: if a text mentions trade, always "with Instant Buyout"; never "online / in person".
10. **No act or zone guide** (no zone IDs like `G2_13`), no quest rewards, no tips that would fit any
    build ("sell everything for gold", "boots with movement speed").
11. Fields that are not in this schema are ignored: do not add them.

---

## 3. How to read the input

### 3a. Path of Building (PoE2) code

A PoB code is a long string (usually starting with `eN`) that is **zlib-compressed XML encoded in URL-safe
base64** (`-` instead of `+`, `_` instead of `/`; the `=` padding may be missing).

If you can run Python, use this script (tested with zlib codes, raw deflate, no padding and with line
breaks). `--resumen` prints the important parts; with `--arbol tree.json` it also **names the tree
notables and keystones**, sorted by the points from the class start (≈ the order they are taken),
separates the ascendancy ones and, if the PoB has several trees (Specs), says which notables are new in
each one. Download `tree.json` from
`https://raw.githubusercontent.com/PathOfBuildingCommunity/PathOfBuilding-PoE2/dev/src/TreeData/<treeVersion>/tree.json`
(`<treeVersion>` is in the summary, e.g. `0_5`).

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

Usage: `python3 pob_decode.py --resumen --arbol tree.json "eNrtXVtz..."` or
`python3 pob_decode.py --resumen < code.txt`.

**XML nodes that matter** (Path of Building Community PoE2, repo
`PathOfBuildingCommunity/PathOfBuilding-PoE2`; root `<PathOfBuilding2>`):

| Node | Useful attributes / content | What you use it for |
|---|---|---|
| `<Build>` | `className` (base class), `ascendClassName` (`None` if none), `level`, `targetVersion`, `mainSocketGroup` (index of the main skill group, starts at 1) | `build.clase`, `build.ascendencia`, `version_juego`; level the PoB is planned for |
| `<Build>/<PlayerStat stat=".." value=".."/>` | `Life`, `EnergyShield`, `Mana`, `Spirit`, `Evasion`, `Armour`, resistances, `Str`/`Dex`/`Int`, `TotalDPS`/`CombinedDPS` | Real final targets (life/ES, spirit, attributes) for the tips |
| `<Skills activeSkillSet="..">` → `<SkillSet id title>` → `<Skill enabled label slot mainActiveSkill>` → `<Gem nameSpec level quality enabled skillId/>` | `nameSpec` = gem name; the first active `Gem` of a `Skill` is usually the skill and the rest its supports; `enabled="false"` = disabled | `gemas` and `soportes`. Several `SkillSet`s titled "Leveling", "Act 1-3", "Endgame" = ready-made stages |
| `<Items activeItemSet="..">` → `<Item id>` (text: `Rarity`, name, base, `Item Level`, mods) and `<ItemSet id title>` → `<Slot name itemId/>` | Slots: `Weapon 1`, `Weapon 2`, `Helmet`, `Body Armour`, `Gloves`, `Boots`, `Amulet`, `Ring 1`, `Ring 2`, `Belt`, `Flask 1-2`, `Charm 1-3` | `equipo_final` (rares/uniques: the line after the name is the base; normal: the line after `Rarity`; magic: the name without prefix/suffix), stats from the mods, uniques |
| `<Tree activeSpec="..">` → `<Spec title treeVersion classId ascendClassId nodes>` | `nodes` = node IDs (with `--arbol` you get the names) | `pasivas` (notables/keystones). Several Specs titled with levels = which notables go in each stage |
| `<Notes>` | Author's free text (colour codes `^7`, `^xRRGGBB`: ignore them) | Very valuable: leveling order, gems per act, ascendancy |
| `<Config>` | Calculation assumptions | Only to understand the DPS |

### 3b. Links (if you can browse)

Download the **raw code** and decode it as in 3a:

| Link | Raw code |
|---|---|
| `https://pobb.in/<id>` | `https://pobb.in/<id>/raw` (also `https://pobb.in/pob/<id>`) |
| `https://poe.ninja/poe2/pob/<id>` | `https://poe.ninja/poe2/pob/raw/<id>` |
| `https://maxroll.gg/poe2/pob/<id>` | `https://maxroll.gg/poe2/api/pob/<id>` |
| `https://pob.codes/b/<id>` | `https://api.pob.codes/<id>/raw` |
| `https://poe2db.tw/pob/<id>` | `https://poe2db.tw/pob/<id>/raw` |
| `https://pastebin.com/<id>` | `https://pastebin.com/raw/<id>` |

A poe.ninja character profile (`poe.ninja/poe2/builds/...`) is not a PoB: read the page (class,
ascendancy, gems, gear, tree) and treat it as a guide (3c). If a web guide (maxroll, mobalytics,
poe-vault...) includes a PoB or a "Copy PoB" button, use it as well as the text.

### 3c. Text or web guide

Extract, in this order: game version; class and ascendancy (and ascendancy node order); skills and
supports **by act or level** (what you start with, when you switch to the main skill); spirit buffs;
weapon and gear by stage (weapon type, defence, stats, uniques); key tree notables; attributes the gems
need. Convert acts into levels with the "Typical levels" table.

### 3d. If you cannot run code or browse

**Do not make the build up.** Say so and ask for one of these: that the user opens the code in Path of
Building PoE2 and pastes class/ascendancy, gems from the Skills tab (with levels), gear, main notables and
notes; or decodes it with the script in 3a and pastes the `--resumen --arbol` output; or pastes the
guide text.

---

## 4. How to build each part of the JSON

### 4a. Stages

- If the PoB has several `SkillSet`/`ItemSet`/`Spec` titled with levels or acts ("Lvl 1-12", "Act 2",
  "Endgame"), use those cuts.
- If not, use these (they fit the campaign) and adjust them to when something important changes in the
  build (the main skill arrives, one more support, weapon change): **1-12, 13-25, 26-40, 41-55, 56-65,
  66-100**.
- Each stage gets a `titulo` that says what changes ("Ice Strike becomes the main skill").

### 4b. Gems and supports per stage

1. From the final PoB take the main skill (`mainSocketGroup`), the secondary ones, the spirit ones and
   their supports.
2. For each gem, its **tier** → `desde_nivel` (table in section 0). Spirit gems, also when they fit in the
   available spirit (30 / 60 / 100 + gear); say so in the `nota`.
3. **Leveling skill**: if the main skill arrives late (high tier, `desde_nivel` > ~12) or needs gear or
   spirit you will not have early, put a leveling skill as `principal` in the first stages (the one the
   guide says, or a tier 1-3 skill using **the same weapon type**) and, in the stage where the main skill
   arrives, a `HAZ` tip with `"importante": true` ("Ice Strike becomes main at lvl 14"). Both can live
   together in the transition stage (note "Only until level 14").
4. **Every stage repeats the full setup** (gems that stay + new ones). The ones that stay keep their
   original `desde_nivel`.
5. **Supports are scarce early**: at most 2 per gem until ~lvl 20, 3 until ~40, 4 until ~60, 5 in maps.
   Pick first the PoB supports that add the most and add the rest in later stages. Use the low tier (I)
   early and the PoB's version (II/III) later. Lineage supports (tier 0), only in maps. The same support
   cannot be in two skills at once.
6. In the main skill's `nota` you can put the gem levels for the stage ("Gem 9 at lvl 31, 10 at lvl 36").
   **Never** recommend a gem level the character cannot have yet.

### 4c. Item bases per stage

- **1-4 bases per stage**, spread over different levels. The **weapon** changes most often (every ~8-12
  levels for attack builds); body armour every ~15-20; the rest when there is a clear jump or the build
  needs it (boots with `ms`, amulet with `espiritu`...).
- **Defence type**: that of the PoB's final pieces (if the final body armour is Evasion/ES, level with
  Evasion/ES bases). **Weapon type**: the one the gems require (quarterstaff skills need a quarterstaff).
- **Last stage**: the **exact PoB bases** (the line after the rare's name in the XML) with their
  `nivel_objeto` (the PoB's `Item Level` or 75-82) and `nivel_personaje` ≥ the base's requirement.
- `nivel_personaje` ≥ the base's required level (table below) and inside the stage.
- `stats` (1-4, most important first), by slot and build:
  attack weapon `dano_fisico`, `velocidad_ataque`, `crit`, `dano_elemental_ataques`,
  `nivel_cuerpo_a_cuerpo` or `nivel_proyectiles`; caster weapon `nivel_hechizos`, `dano_hechizos`,
  `velocidad_lanzamiento`; armour `vida`/`es` + `res_elem` (+ `evasion`/`armadura` if the build scales
  defence); boots `ms` first; jewellery `vida`, resistances, the missing attribute, `espiritu`
  (amulet/sceptre), `mana` (casters).
- For the final gear, turn the PoB mods into aliases: "Adds # to # Physical Damage" → `dano_fisico`;
  "#% increased Attack Speed" → `velocidad_ataque`; "+# to maximum Life" → `vida`; "+#% to Cold
  Resistance" → `res_frio` (or `res_elem` if there are several); "+# to Level of all Melee Skills" →
  `nivel_cuerpo_a_cuerpo`; "+# to Spirit" → `espiritu`; "#% increased Movement Speed" → `ms`.
- **Uniques**: the program's trade search looks for rares (no uniques). Put the unique's base in `base`,
  its name in the `nota` ("Unique: Atziri's Step") and a `COMPRA` tip in the stage where it can be worn.

**Leveling bases** (required level; Path of Building PoE2 data, Dec 2026; 1.0 may add more). Pick the
highest-level one the character can wear in that stage:

| Weapon (the row word is omitted: Long → Long Quarterstaff) | Bases · required level |
|---|---|
| Quarterstaff | Long 0, Gothic 11, Crackling 16, Crescent 20, Steelpoint 28, Slicing 33, Barrier 37, Hefty 45, Barbarous 48, Waxing 54, Guardian 62, Aegis 79 |
| Bow | Crude 0, Warden 11, Recurve 16, Composite 22, Dualstring 28, Cultist 33, Zealot 39, Artillery 45, Protector 48, Twin 54, Militant 62, Fanatic 79 |
| Crossbow | Makeshift 0, Sturdy 10, Varnished 16, Dyad 20, Alloy 26, Bombard 33, Construct 38, Blackfire 45, Robust 48, Twin 54, Bleak 62, Siege 79 |
| Spear | Hardwood 0, Hunting 10, Winged 16, War 21, Forked 26, Barbed 33, Broad 40, Crossblade 45, Coursing 48, Branched 54, Massive 62, Grand 79 |
| Two-handed mace | Felled Greatclub 0, Forge Maul 11, Studded Greatclub 16, Cultist Greathammer 22, Temple Maul 28, Leaden Greathammer 33, Crumbling Maul 38, Pointed Maul 45, Blacksmith Maul 48, Precise Greathammer 54, Disintegrating Maul 62, Ruination Maul 79 |
| One-handed mace | Smithing Hammer 0, Slim Mace 10, Spiked Club 16, Warpick 22, Plated Mace 26, Brigand Mace 33, Construct Hammer 36, Calescent Hammer 45, Flared Mace 48, Marching Mace 54, Structured Hammer 62, Fortified Hammer 79 |
| Wand | Attuned 0, Siphoning 11, Volatile 16, Galvanic 25, Acrid 33, Offering 38, Frigid 45, Torture 49, Primordial 56, Dueling 65 |
| Staff | Ashen 0, Spriggan 11, Pyrophyte 16, Chiming 25, Rending 33, Reaping 38, Icicle 45, Roaring 49, Sanctified 56, Dark 65 |
| Sceptre | Rattling 0, Stoic 6, Omen 16, Ochre 21, Shrine 26, Devouring 33, Clasped 36, Devotional 45, Wrath 49, Pious 58, Hallowed 65 |
| Talisman | Changeling 0, Cinderbark 10, Familial 16, Frenzied 22, Primal 28, Rabid 34, Vicious 40, Voltfang 46, Lumbering 52, Howling 55, Cruel 63, Maji 79 |
| Focus | Twig 0, Woven 6, Engraved 16, Tonal 22, Crystal 26, Voodoo 33, Plumed 36, Runed 45, Staghorn 48, Arrayed 54, Hallowed 61, Tasalian 80 |
| Quiver | Broadhead 0, Fire 8, Sacral 16, Two-Point 24, Blunt 32, Toxic 39, Serrated 44, Primed 51, Penetrating 55, Visceral 64 |

| Piece · defence | Bases · required level |
|---|---|
| Body armour Arm | Fur Plate 0, Iron Cuirass 11, Raider Plate 16, Maraketh Cuirass 20, Steel Plate 27, Full Plate 33, Vaal Cuirass 37, Barbarian Plate 45, Rugged Cuirass 48, Elegant Plate 54, Stone Cuirass 62, Warlord Cuirass 80 |
| Body armour Eva | Leather Vest 0, Pathfinder Coat 11, Shrouded Vest 16, Rhoahide Coat 22, Studded Vest 26, Scout's Vest 33, Serpentscale Coat 36, Corsair Vest 45, Hunting Coat 48, Layered Vest 54, Lizardscale Coat 62, Corsair Coat 80 |
| Body armour ES | Tattered Robe 0, Hexer's Robe 11, Bone Raiment 16, Silk Robe 22, Keth Raiment 28, Votive Raiment 33, Altar Robe 40, Avian Robe 45, Cursespeaker's Robe 48, River Raiment 54, Ceremonial Robe 62, Feathered Raiment 80 |
| Body armour Arm/Eva | Chain Mail 0, Rogue Armour 11, Vagabond Armour 16, Cloaked Mail 26, Explorer Armour 33, Scale Mail 37, Knight Armour 45, Scoundrel Armour 48, Mantled Mail 54, Dastard Armour 65, Thane Mail 80 |
| Body armour Arm/ES | Pilgrim Vestments 0, Pelt Mantle 10, Mail Vestments 16, Shaman Mantle 28, Ironclad Vestments 33, Sacrificial Mantle 36, Cleric Vestments 45, Bearskin Mantle 48, Occultist Mantle 54, Heartcarver Mantle 62, Seastorm Mantle 80 |
| Body armour Eva/ES | Hermit Garb 0, Waxed Jacket 11, Marabout Garb 16, Wayfarer Jacket 28, Anchorite Garb 33, Scalper's Jacket 39, Ascetic Garb 45, Oiled Jacket 48, Itinerant Jacket 54, Hawker's Jacket 62, Austere Garb 80 |
| Helmet Arm | Rusted Greathelm 0, Soldier Greathelm 12, Wrapped Greathelm 16, Spired Greathelm 27, Elite Greathelm 33, Warrior Greathelm 36, Commander Greathelm 45, Mercenary Greathelm 48, Elegant Greathelm 54, Guardian Greathelm 65, Imperial Greathelm 80 |
| Helmet Eva | Shabby Hood 0, Felt Cap 10, Lace Hood 16, Swathed Cap 26, Hunter Hood 33, Viper Cap 38, Corsair Cap 45, Wool Cap 48, Wrapped Cap 54, Armoured Cap 65, Freebooter Cap 80 |
| Helmet ES | Twig Circlet 0, Wicker Tiara 10, Beaded Circlet 16, Chain Tiara 26, Feathered Tiara 33, Gold Circlet 40, Druidic Circlet 45, Avian Tiara 48, Sandsworn Tiara 54, Magus Tiara 65, Ancestral Tiara 80 |
| Helmet Arm/Eva | Brimmed Helm 5, Guarded Helm 11, Visored Helm 16, Cowled Helm 26, Shielded Helm 33, Closed Helm 45, Engraved Helm 48, Cabalist Helm 54, Gallant Helm 65, Gladiatorial Helm 80 |
| Helmet Arm/ES | Iron Crown 5, Horned Crown 10, Cultist Crown 16, Martyr Crown 28, Heavy Crown 33, Mailed Crown 45, Forest Crown 48, Hallowed Crown 54, Archon Crown 65, Cryptic Crown 80 |
| Helmet Eva/ES | Hewn Mask 5, Face Mask 10, Hooded Mask 16, Veiled Mask 28, Tribal Mask 33, Oak Mask 45, Bandit Mask 48, Pariah Mask 54, Brigand Mask 65, Grinning Mask 80 |
| Gloves Arm | Stocky Mitts 0, Riveted Mitts 11, Tempered Mitts 16, Bolstered Mitts 27, Moulded Mitts 33, Detailed Mitts 45, Elegant Mitts 51, Ancient Mitts 54, Grand Mitts 65, Massive Mitts 80 |
| Gloves Eva | Suede Bracers 0, Firm Bracers 11, Bound Bracers 16, Sectioned Bracers 28, Spined Bracers 33, Fine Bracers 45, Swift Bracers 51, Refined Bracers 54, Engraved Bracers 65, Polished Bracers 80 |
| Gloves ES | Torn Gloves 0, Sombre Gloves 12, Stitched Gloves 16, Jewelled Gloves 26, Intricate Gloves 33, Ominous Gloves 45, Embellished Gloves 51, Baroque Gloves 54, Adorned Gloves 65, Sirenscale Gloves 80 |
| Gloves Arm/Eva | Ringmail Gauntlets 6, Layered Gauntlets 16, Doubled Gauntlets 33, Ironmail Gauntlets 45, Captain Gauntlets 51, Zealot Gauntlets 59, Ornate Gauntlets 65, Blacksteel Gauntlets 80 |
| Gloves Arm/ES | Rope Cuffs 5, Aged Cuffs 16, Goldcast Cuffs 33, Braided Cuffs 45, Heirloom Cuffs 51, Ornate Cuffs 59, Bound Cuffs 65, Adherent Cuffs 80 |
| Gloves Eva/ES | Gauze Wraps 0, Linen Wraps 16, Spiral Wraps 33, Bandage Wraps 45, Cambric Wraps 51, Adorned Wraps 59, Utility Wraps 65, Secured Wraps 80 |
| Boots Arm | Rough Greaves 0, Iron Greaves 11, Bronze Greaves 16, Trimmed Greaves 27, Stone Greaves 33, Plated Greaves 45, Lionheart Greaves 51, Elegant Greaves 54, Bulwark Greaves 65, Tasalian Greaves 80 |
| Boots Eva | Rawhide Boots 0, Laced Boots 11, Embossed Boots 16, Steeltoe Boots 28, Lizardscale Boots 33, Bound Boots 45, Sleek Boots 51, Studded Boots 54, Cinched Boots 65, Drakeskin Boots 80 |
| Boots ES | Straw Sandals 0, Wrapped Sandals 11, Lattice Sandals 16, Silk Slippers 27, Feathered Sandals 33, Flax Sandals 45, Bangled Sandals 51, Elegant Slippers 54, Bound Sandals 65, Sekhema Sandals 80 |
| Boots Arm/Eva | Mail Sabatons 6, Braced Sabatons 16, Stacked Sabatons 33, Covered Sabatons 45, Goldwork Sabatons 51, Bastion Sabatons 59, Bold Sabatons 65, Blacksteel Sabatons 80 |
| Boots Arm/ES | Padded Leggings 5, Secured Leggings 16, Pelt Leggings 33, Adherent Leggings 45, Bound Leggings 51, Shamanistic Leggings 59, Faithful Leggings 65, Cryptic Leggings 80 |
| Boots Eva/ES | Frayed Shoes 5, Threaded Shoes 16, Hunting Shoes 33, Steelpoint Shoes 45, Silverbuckled Shoes 51, Treerunner Shoes 59, Bladed Shoes 65, Daggerfoot Shoes 80 |
| Shield Arm | Splintered Tower Shield 0, Painted Tower Shield 6, Barricade Tower Shield 16, Effigial Tower Shield 21, Rampart Tower Shield 28, Heraldric Tower Shield 33, Stone Tower Shield 36, Aged Tower Shield 45, Metalworked Tower Shield 48, Bulwark Tower Shield 54, Goldworked Tower Shield 61, Tawhoan Tower Shield 80 |
| Shield Eva | Leather Buckler 0, Plated Buckler 11, Iron Buckler 16, Ridged Buckler 22, Spiked Buckler 26, Ringed Buckler 33, Edged Buckler 39, Laminate Buckler 45, Painted Buckler 48, Spikeward Buckler 54, Bladeguard Buckler 61, Desert Buckler 80 |
| Shield Arm/Eva | Hardwood Targe 0, Pelage Targe 8, Studded Targe 16, Crescent Targe 26, Chiseled Targe 33, Feathered Targe 37, Ironwood Targe 45, Fur-lined Targe 48, Polished Targe 54, Avian Targe 62, Soaring Targe 75 |
| Shield Arm/ES | Blazon Crest Shield 0, Sigil Crest Shield 7, Emblem Crest Shield 16, Jingling Crest Shield 28, Sectarian Crest Shield 33, Omen Crest Shield 36, Painted Crest Shield 45, Engraved Crest Shield 48, Dekharan Crest Shield 54, Glowering Crest Shield 62, Blacksteel Crest Shield 80 |

- **Ring**: Iron Ring 0, Ruby Ring 8, Sapphire Ring 12, Topaz Ring 16, Amethyst Ring 20, Emerald Ring 26, Pearl Ring 32, Prismatic Ring 35, Gold Ring 40, Unset Ring 44
- **Amulet**: Azure Amulet 0, Crimson Amulet 0, Amber Amulet 8, Jade Amulet 8, Lapis Amulet 8, Lunar Amulet 14, Bloodstone Amulet 18, Stellar Amulet 24, Solar Amulet 30, Gold Amulet 35
- **Belt**: Linen Belt 0, Rawhide Belt 0, Wide Belt 14, Long Belt 20, Plate Belt 24, Ornate Belt 31, Forking Belt 32, Invoking Belt 32, Sinew Belt 32, Mail Belt 40, Stalking Belt 40, Double Belt 44, Heavy Belt 50, Utility Belt 55, Fine Belt 62

Arm = armour (Str), Eva = evasion (Dex), ES = energy shield (Int).

### 4d. Key passives (tree, not ascendancy)

- Only **notables and keystones** of the PoB tree with their exact name (use `--arbol` in 3a). No small
  nodes, attributes or made-up descriptions ("Cold damage"). **Ascendancy nodes do not go here** (they go
  in a `HAZ` tip, see 4e).
- 0-3 per stage, the ones that change the build the most (keystones, damage notables for the main skill,
  key defence).
- **Which stage**: if there are several Specs with levels, the ones listed as `nuevos respecto al Spec
  anterior` (new compared to the previous Spec) go in their stage. If there is only the final tree, use the
  `[puntos desde el inicio]` numbers (points from the class start): a notable N points away arrives roughly at level N − 5 to N (there are extra quest points); the farthest ones go
  in higher stages.
- If you have no tree and the guide gives no notables, use `"pasivas": []` rather than inventing.

### 4e. Tips

- 1-4 per stage, only what the rest of the JSON does not say: main skill switch, **ascendancy** choice
  (`HAZ`, `"importante": true`, in the stage of its level: "1st ascendancy: I am the Blizzard..."; you can
  put the full order in an `INFO`), attributes the gems need, spirit budget, the resistance the build
  struggles with, key uniques or runes, dangerous mechanics.
- Short imperative sentences, ≤ 110 characters. Normally one `"importante": true` per stage (at most 2).
- The panel shows **3 notes** (important ones first): if a long stage needs more, split it in two.

### 4f. Final gear

`equipo_final`: one entry per occupied slot in the PoB's active `ItemSet` (`arma`, `arma2` if any,
`casco`, `pechera`, `guantes`, `botas`, `cinturon`, `amuleto`, `anillo`, `anillo2`; flasks/charms/jewels
only if they matter), with the exact base, `nivel_objeto` (optional), 1-4 `stats` from its mods and, if it
is a unique, its name in the `nota`.

### 4g. What NOT to include

- Act, zone, quest, boss or reward guidance (Exile-UI does that): no "go to...", "in act 2 take...", zone
  IDs. Only exception: the minimal mention in 4h when it is how you get a power spike (first spirit,
  ascendancy trials, guaranteed Jeweller's Orb).
- Ascendancy nodes in `pasivas`; invented notables or descriptions instead of names.
- Generic tips that would fit any build.
- Gems, supports or bases that do not exist, or at impossible levels.
- Prose, comments or several blocks inside the JSON; fields outside the schema.

### 4h. Campaign power spikes

The 10 campaign power spikes (GuyThatDies video, 1.0). They are **recommendations**: turn them into
`consejos` (and, if it fits, a non-main gem with a `nota`) **in the stage of the level where they arrive**,
and **only the ones that fit the build type** (A = attack, S = spells, M = minions). The build source wins;
no more than 4 tips per stage, and do not turn this into a zone guide.

| # | Spike | For | When | How to put it in the JSON |
|---|---|---|---|---|
| 1 | Weapon base | A (S: only the mods matter) | all of leveling; craft at lvl 16 | `HAZ`: upgrade the base with Transmutation/Augmentation; at lvl 16 best magic base → Regal → Exalted (prefixes) → Artificer's Orb → runes (Storm Rune) → quality; or an Essence (Abrasion on a physical weapon) |
| 2 | Flat added attack damage on gloves and rings | A, one-handers above all | from lvl ~3 | `COMPRA` + `stats` `dano_fisico` on gloves/rings (there it searches "Adds # to # Physical Damage to Attacks") |
| 3 | Supports and Jeweller's Orbs | all | 1st support very early; Lesser → 3, Greater → 4 | supports on the **main** skill; `HAZ` when each Jeweller's Orb arrives (guaranteed Lesser in Sandswept Marsh, act 3) |
| 4 | Main gem level and +level amulets | all (S and M gain most) | always | `HAZ`: uncut gems into the main skill (~15% more per level for attacks, >35% for spells); `COMPRA` amulet with `nivel_*` (up to +2 in the campaign) |
| 5 | Level vs zone | all | stages 1-2 | `VIGILA`: no more than 3 levels below the zone (4 from lvl 16; +1 every 16 levels) |
| 6 | First spirit | all | ~lvl 10 (King in the Mists, Freythorn: 30) | spirit gem at its tier: attacks → War Banner (tier 4, lvl 10, 30 spirit); M/S → whatever the build uses |
| 7 | Debuffs | all | at the curse's level | curse by damage type: Elemental Weakness (elemental, lvl 22), Despair (chaos/poison, lvl 31); Exposure if the build applies it; Storm Rune shocks |
| 8 | Keystones | build-dependent | when the tree reaches them | in `pasivas` if they are in the PoB |
| 9 | Respec | builds that come online late | on ascending or when the key piece arrives | `HAZ`: level with something else and refund points (Hooded One, costs gold) |
| 10 | Ascendancy | all | 1st ~lvl 22-25, 2nd ~lvl 36-43 | `HAZ` `importante`: Balbala (act 2) → Balbala's Barrier → Trial of the Sekhemas; Xyclucian (act 3) → Inscribed Ultimatum → Trial of Chaos; nodes from the source |

Vendor regex from the video (movement speed + added attack damage): `"!(uiv)" "mov|[egdl] da.* to a"`; it is
already in the program's `.*` button, so only put a regex in an `INFO` if the source gives a more specific one.

---

## 5. `stats` aliases

Write them exactly as shown (lowercase, `_`, Spanish words without accents). Full list in the program's
`data/comercio_alias.md`.

- **Defence and life**: `vida`: maximum life · `es`: energy shield · `escudo_energia` = `es` · `armadura`: armour · `evasion`: evasion · `mana`: maximum mana · `regen_vida`: life regeneration per second · `regen_mana`: mana regeneration rate · `vida_al_matar`: life on kill · `mana_al_matar`: mana on kill · `res_fuego`: fire resistance · `res_frio`: cold resistance · `res_rayo`: lightning resistance · `res_caos`: chaos resistance · `res_elem`: total elemental resistance (fire+cold+lightning) · `res_ele` = `res_elem` · `res_total`: total resistance incl. chaos · `res_todas`: +% to all elemental resistances · `ms`: movement speed (boots) · `vel` = `ms`
- **Attributes and spirit**: `fuerza`: strength · `destreza`: dexterity · `inteligencia`: intelligence · `atributos`: + to all attributes · `espiritu`: spirit (auras, heralds, minions) · `espiritu_base`: spirit of the base (property)
- **Attack**: `dano_fisico`: physical damage (weapon: pDPS; elsewhere: adds physical damage to attacks) · `dano_fisico_pct`: % increased physical damage (local weapon mod) · `velocidad_ataque`: attack speed · `vel_ataque` = `velocidad_ataque` · `dano_elemental_ataques`: elemental damage with attacks (weapon: eDPS) · `precision`: accuracy · `crit`: critical hit chance · `dano_critico`: critical damage bonus
- **Spells, elements and minions**: `dano_hechizos`: spell damage · `velocidad_lanzamiento`: cast speed · `dano_elemental`: elemental damage · `dano_fuego`: fire damage · `dano_frio`: cold damage · `dano_rayo`: lightning damage · `dano_caos`: chaos damage · `dano_minions`: minion damage
- **+gem levels**: `nivel_hechizos`: + level of all spell skills · `nivel_fuego`: + level of fire spell skills · `nivel_frio`: + level of cold spell skills · `nivel_rayo`: + level of lightning spell skills · `nivel_caos`: + level of chaos spell skills · `nivel_fisico`: + level of physical spell skills · `nivel_minions`: + level of minion skills · `nivel_minion` = `nivel_minions` · `nivel_proyectiles`: + level of projectile skills · `nivel_proyectil` = `nivel_proyectiles` · `nivel_cuerpo_a_cuerpo`: + level of melee skills · `nivel_melee` = `nivel_cuerpo_a_cuerpo`
- **Misc and base properties**: `rareza`: item rarity · `huecos_runa`: at least one rune socket · `pdps`: weapon physical DPS · `edps`: weapon elemental DPS · `dps`: weapon total DPS · `aps`: weapon attacks per second · `crit_base`: weapon base crit (property) · `armadura_total`: total armour of the piece · `evasion_total`: total evasion of the piece · `es_total`: total energy shield of the piece · `bloqueo`: shield block · `calidad`: quality

Careful: `nivel_fuego`, `nivel_frio`... are for **spells**; for attacks use `nivel_cuerpo_a_cuerpo` or `nivel_proyectiles`. Base properties (`pdps`, `aps`...) are used with a minimum: `"pdps:80"`.

---

## 6. Full example

Example build **Ice Strike Invoker (Monk), version 0.5**. Gems, tiers, bases and notables come from Path
of Building PoE2 data (Dec 2026); it is not a real PoB. It passes the validator with 0 errors and 0
warnings. Notice: the leveling skill before the main one, `desde_nivel` from the
tier, supports growing from 2 to 5, every stage with its full setup, bases of increasing level up to the
final ones, passives only from the tree and the ascendancy in the tips.

```json
{
  "formato": "hooded-helper-build",
  "version": 1,
  "build": {
    "nombre": "Ice Strike Invoker (example)",
    "clase": "Monk",
    "ascendencia": "Invoker",
    "version_juego": "0.5",
    "autor": "Hooded Helper (example)",
    "fuente": "Format example with PoB-PoE2 gems, bases and tree; not from a real PoB",
    "idioma": "en",
    "resumen": "Cold quarterstaff Monk: Ice Strike freezes and Herald of Ice shatters the packs."
  },
  "tramos": [
    {
      "desde": 1, "hasta": 12,
      "titulo": "Start: Falling Thunder + Tempest Bell",
      "gemas": [
        { "habilidad": "Falling Thunder", "principal": true, "desde_nivel": 1,
          "soportes": ["Rapid Attacks I", "Concentrated Area"], "nota": "Leveling attack until you get Ice Strike" },
        { "habilidad": "Tempest Bell", "desde_nivel": 6, "soportes": ["Combo Finisher I"], "nota": "Bosses and rares" },
        { "habilidad": "Herald of Ice", "desde_nivel": 11, "soportes": [], "nota": "As soon as you have 30 spirit" }
      ],
      "bases": [
        { "hueco": "casco", "base": "Face Mask", "nivel_objeto": 10, "nivel_personaje": 10,
          "stats": ["vida", "res_elem"], "nota": "" },
        { "hueco": "arma", "base": "Gothic Quarterstaff", "nivel_objeto": 11, "nivel_personaje": 11,
          "stats": ["dano_fisico", "velocidad_ataque"], "nota": "Before that, the best staff that drops" },
        { "hueco": "pechera", "base": "Waxed Jacket", "nivel_objeto": 11, "nivel_personaje": 11,
          "stats": ["vida", "evasion", "es"], "nota": "" }
      ],
      "pasivas": [ { "nombre": "Whirling Assault", "nota": "Attack speed with quarterstaves" } ],
      "consejos": [
        { "tipo": "HAZ", "texto": "Every Uncut Skill Gem goes to your main attack first.", "importante": false },
        { "tipo": "COMPRA", "texto": "Gloves and rings with flat attack damage: a big boost early on.", "importante": false },
        { "tipo": "VIGILA", "texto": "Ice Strike needs Dex and Int: do not neglect them in the tree.", "importante": false }
      ]
    },
    {
      "desde": 13, "hasta": 25,
      "titulo": "Ice Strike becomes the main skill",
      "gemas": [
        { "habilidad": "Ice Strike", "principal": true, "desde_nivel": 14,
          "soportes": ["Rapid Attacks I", "Ice Bite I"], "nota": "Gem 5 at lvl 14, 6 at lvl 18, 7 at lvl 22" },
        { "habilidad": "Falling Thunder", "desde_nivel": 1, "soportes": ["Concentrated Area"], "nota": "Only until level 14" },
        { "habilidad": "Tempest Bell", "desde_nivel": 6, "soportes": ["Combo Finisher I"], "nota": "" },
        { "habilidad": "Herald of Ice", "desde_nivel": 11, "soportes": [], "nota": "" },
        { "habilidad": "Freezing Mark", "desde_nivel": 22, "soportes": [], "nota": "Mark bosses with it" }
      ],
      "bases": [
        { "hueco": "arma", "base": "Crackling Quarterstaff", "nivel_objeto": 16, "nivel_personaje": 16,
          "stats": ["dano_fisico", "velocidad_ataque"], "nota": "" },
        { "hueco": "pechera", "base": "Marabout Garb", "nivel_objeto": 16, "nivel_personaje": 17,
          "stats": ["vida", "evasion", "es", "res_elem"], "nota": "" },
        { "hueco": "arma", "base": "Crescent Quarterstaff", "nivel_objeto": 20, "nivel_personaje": 20,
          "stats": ["dano_fisico", "velocidad_ataque"], "nota": "Attack speed > flat damage" }
      ],
      "pasivas": [
        { "nombre": "Thin Ice", "nota": "More damage against frozen enemies" },
        { "nombre": "Heavy Frost", "nota": "" }
      ],
      "consejos": [
        { "tipo": "HAZ", "texto": "Ice Strike becomes main at level 14; Tempest Bell stays for bosses and rares.", "importante": true },
        { "tipo": "HAZ", "texto": "1st ascendancy: I am the Blizzard...", "importante": true },
        { "tipo": "INFO", "texto": "Ascendancy: I am the Blizzard... > ...and I Shall Rage > Lead me through Grace... > Sunder my Enemies...", "importante": false },
        { "tipo": "COMPRA", "texto": "Missing supports: on trade with Instant Buyout, they are cheap.", "importante": false }
      ]
    },
    {
      "desde": 26, "hasta": 40,
      "titulo": "Charged Staff, Combat Frenzy and 3rd support",
      "gemas": [
        { "habilidad": "Ice Strike", "principal": true, "desde_nivel": 14,
          "soportes": ["Rapid Attacks I", "Ice Bite I", "Elemental Armament I"], "nota": "3rd support with a Lesser Jeweller's Orb" },
        { "habilidad": "Charged Staff", "desde_nivel": 31, "soportes": [], "nota": "Before bosses" },
        { "habilidad": "Herald of Ice", "desde_nivel": 11, "soportes": [], "nota": "" },
        { "habilidad": "Combat Frenzy", "desde_nivel": 36, "soportes": [], "nota": "When you have 60 spirit" },
        { "habilidad": "Tempest Bell", "desde_nivel": 6, "soportes": ["Combo Finisher I"], "nota": "" }
      ],
      "bases": [
        { "hueco": "arma", "base": "Steelpoint Quarterstaff", "nivel_objeto": 28, "nivel_personaje": 28,
          "stats": ["dano_fisico", "velocidad_ataque"], "nota": "" },
        { "hueco": "casco", "base": "Veiled Mask", "nivel_objeto": 28, "nivel_personaje": 30,
          "stats": ["vida", "es", "res_elem"], "nota": "" },
        { "hueco": "arma", "base": "Slicing Quarterstaff", "nivel_objeto": 33, "nivel_personaje": 34,
          "stats": ["dano_fisico", "velocidad_ataque"], "nota": "Trade with Instant Buyout" },
        { "hueco": "pechera", "base": "Scalper's Jacket", "nivel_objeto": 39, "nivel_personaje": 39,
          "stats": ["vida", "evasion", "es", "res_elem"], "nota": "" }
      ],
      "pasivas": [
        { "nombre": "Glaciation", "nota": "Cold penetration" },
        { "nombre": "Hail", "nota": "" }
      ],
      "consejos": [
        { "tipo": "HAZ", "texto": "2nd ascendancy: ...and I Shall Rage.", "importante": true },
        { "tipo": "VIGILA", "texto": "Herald of Ice + Combat Frenzy do not fit in 30 spirit: the 2nd waits for 60.", "importante": false },
        { "tipo": "VIGILA", "texto": "If you get one-shot, life and evasion before more damage.", "importante": false }
      ]
    },
    {
      "desde": 41, "hasta": 55,
      "titulo": "Shattering Palm and 4th support",
      "gemas": [
        { "habilidad": "Ice Strike", "principal": true, "desde_nivel": 14,
          "soportes": ["Rapid Attacks II", "Ice Bite I", "Elemental Armament I", "Supercritical"],
          "nota": "4th support with a Greater Jeweller's Orb; gem 11 at lvl 41, 12 at lvl 46" },
        { "habilidad": "Shattering Palm", "desde_nivel": 41, "soportes": ["Concentrated Area"], "nota": "Before Ice Strike on big packs" },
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
          "stats": ["vida", "evasion", "es", "res_elem"], "nota": "High evasion + ES: sets up the 3rd ascendancy" },
        { "hueco": "botas", "base": "Silverbuckled Shoes", "nivel_objeto": 51, "nivel_personaje": 52,
          "stats": ["ms", "vida", "res_elem"], "nota": "" }
      ],
      "pasivas": [
        { "nombre": "The Power Within", "nota": "+1 power charge" },
        { "nombre": "One with the Storm", "nota": "" }
      ],
      "consejos": [
        { "tipo": "COMPRA", "texto": "Weapon first, body armour next: the two pieces that boost the build most.", "importante": false },
        { "tipo": "VIGILA", "texto": "Ice Strike 11-12 and its supports need more Dex: cover it with rings or amulet.", "importante": false }
      ]
    },
    {
      "desde": 56, "hasta": 65,
      "titulo": "3rd ascendancy: Lead me through Grace...",
      "gemas": [
        { "habilidad": "Ice Strike", "principal": true, "desde_nivel": 14,
          "soportes": ["Rapid Attacks II", "Ice Bite I", "Elemental Armament I", "Supercritical"],
          "nota": "5th support as soon as you have a Perfect Jeweller's Orb" },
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
          "stats": ["dano_fisico", "velocidad_ataque", "crit"], "nota": "Staff to start maps with" }
      ],
      "pasivas": [ { "nombre": "Overflowing Power", "nota": "+2 maximum power charges" } ],
      "consejos": [
        { "tipo": "HAZ", "texto": "3rd ascendancy: Lead me through Grace... (spirit from body armour evasion and ES).", "importante": true },
        { "tipo": "COMPRA", "texto": "The best evasion/ES body armour you can afford: it is defence and spirit at once.", "importante": false },
        { "tipo": "VIGILA", "texto": "Life/ES and capped resistances before more damage.", "importante": false }
      ]
    },
    {
      "desde": 66, "hasta": 100,
      "titulo": "Maps: Sunder my Enemies... and crit",
      "gemas": [
        { "habilidad": "Ice Strike", "principal": true, "desde_nivel": 14,
          "soportes": ["Rapid Attacks III", "Ice Bite II", "Elemental Armament III", "Supercritical", "Inexorable Critical I"],
          "nota": "Gem 16 at lvl 66 ... 20 at lvl 90" },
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
          "stats": ["dano_fisico", "velocidad_ataque", "crit", "nivel_cuerpo_a_cuerpo"], "nota": "The PoB's base" },
        { "hueco": "pechera", "base": "Austere Garb", "nivel_objeto": 82, "nivel_personaje": 80,
          "stats": ["vida", "evasion", "es", "res_elem"], "nota": "The PoB's base" }
      ],
      "pasivas": [],
      "consejos": [
        { "tipo": "HAZ", "texto": "4th ascendancy: Sunder my Enemies... once you have crit on weapon and passives.", "importante": true },
        { "tipo": "COMPRA", "texto": "Final quarterstaff: attack speed, flat damage, crit and +level of melee skills.", "importante": false },
        { "tipo": "VIGILA", "texto": "No armour or block: dodge-roll the telegraphed boss hits.", "importante": false }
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

## 7. Final validation checklist (do it before delivering)

- [ ] A single valid JSON object: double quotes, no trailing commas, no comments, numbers and
      `true`/`false` without quotes.
- [ ] `"formato": "hooded-helper-build"`, `"version": 1`, `build` with `nombre`, `clase` (base class),
      `ascendencia`, `version_juego`, `fuente`, `idioma` (`"en"`), `resumen`.
- [ ] Ordered stages: the first starts at 1, each at the previous `hasta` + 1, the last ends at 100.
- [ ] Each stage with `titulo`, the **full** `gemas` setup (one `"principal": true`) and 1-4 `bases`.
- [ ] Every `desde_nivel` respects the gem tier; the main skill has a leveling skill before it if it
      arrives late; supports per gem are realistic (2/3/4/5) and not repeated across skills.
- [ ] `hueco` is one of the 13 valid values; `base` is a real English base name; `nivel_personaje` ≥ the
      base's requirement and inside the stage; the last stage and `equipo_final` use the PoB bases.
- [ ] `stats`: 1-4 aliases from section 5.
- [ ] `pasivas`: only real tree notables/keystones (no ascendancy), 0-3 per stage.
- [ ] `consejos`: `tipo` HAZ/COMPRA/VIGILA/INFO, one (at most two) `importante` per stage, ascendancy here.
- [ ] Campaign power spikes (4h) that fit this build type, each in the stage of its level.
- [ ] All texts ≤ 110 characters; no acts/zones; nothing generic; uncertain things with `[?]`.
- [ ] Trade only with Instant Buyout.

If you can run Python, run this validator (a reduced version of the program's `tools/validar_build.py`;
it prints `OK` or the list of errors with their JSON path, in Spanish):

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

## 8. How to deliver it

One sentence with the file name (`builds/<Name>.json`) and, below it, **a single ` ```json ` code
block** with the complete file, from `{` to `}`, without cutting anything. Then, at most 3-5 lines
outside the block with what you marked `[?]` and why. Do not add other files or alternative versions.

---

## 9. For the human (David and friends)

1. Paste this whole document into a new conversation with an AI and, after it, the Path of Building
   code, the pobb.in / poe.ninja / maxroll link or the guide. Add: "Also apply the campaign power spikes
   from section 4h that fit this build".
2. Copy the AI's answer (with the code block; the importer strips the ``` and the surrounding text) and in
   Hooded Helper go to **Settings (`Ctrl+F4`) → Build → Import build…** and paste it. The program validates
   it, shows a summary and the errors with their path (e.g. `tramos[2].gemas[0].habilidad: falta` =
   missing) and saves it as `builds\<Name>.json`.
3. You can also save the `.json` (UTF-8) in the **`builds\`** folder yourself and check it with
   `python tools\validar_build.py builds\<Name>.json` (a bit stricter than the program: it warns about
   stages with gaps, long texts, unrealistic supports, unknown aliases...).
4. If the validator reports errors, paste them to the AI and ask it to fix the JSON.
5. To tweak it, edit the `.json` (same format) and select it again in Settings → Build.

### From a Mobalytics guide

For **mobalytics.gg** guides (`mobalytics.gg/poe-2/builds/...`) there is an automatic converter:

```
python tools\mobalytics_a_json.py https://mobalytics.gg/poe-2/builds/<guide>
python tools\mobalytics_a_json.py guide.html --salida builds\My_Build.json [--idioma en] [--forzar]
```

- Mobalytics often blocks automatic downloads (Cloudflare, error 403): open the guide in your browser,
  save it with **Ctrl+S** and pass the `.html`. Without `--salida` it is saved as
  `builds\<Guide_Name>.json` (never overwritten without `--forzar`); `--salida -` prints it. The
  validator runs at the end. `--idioma en` writes the notes in English (default `es`).
- It takes from the guide: stages (from the "Level 1-13"... variants, split by "Level 6-13" headings and
  by the realistic number of supports), gems and supports per variant (each support on one skill only,
  max 6 skills, spirit gems only where they first appear), `desde_nivel` from the gem level, where each
  gem and support drops, gem levelling order, rotations, vendor regex, bases and stat priorities,
  notables, ascendancy TLDR and the last variant's gear.
- It does not make things up: anything uncertain gets `[?]` (warnings on screen). **Review the result**
  and tweak it by hand: power spikes (4h), uniques and endgame gear do not come from the guide.
