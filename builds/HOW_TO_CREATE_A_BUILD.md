# How to turn a Path of Exile 2 build into a tip file for Hooded Helper

> **For the AI reading this.** You have no context other than this document and what the user pastes
> (a Path of Building code, a pobb.in / poe.ninja / maxroll link, or the text or link of a guide).
> Follow the sections in order and deliver **a single file** in one code block. Write the tip text in
> **clear English** (unless the user asks for Spanish); proper names from the game (gems, items, zones,
> nodes) stay **in English**, exactly as they appear in the client.

> **Important: the tip format is NOT translated.** The program parses certain words, so they must stay
> **in Spanish, exactly as written here**, even in an English build file:
>
> - **Metadata keys**: `# build:`, `# clase:` (class), `# ascendencia:` (ascendancy), `# version:`,
>   `# autor:` (author), `# fuente:` (source).
> - **Header keywords**: `nivel` (level), `zona` (zone), `acto` (act), `clase` (class), `siempre` (always),
>   `evento` (event) with `subida` (level up), `muerte` (death) or `zona` (zone).
> - **Tip prefixes**: `HAZ:` (DO), `COMPRA:` (BUY), `VIGILA:` (WATCH), `INFO:` (INFO).
>
> Only the text after the prefix (and comments) is free text. The Python scripts below are the original
> ones, unchanged: their messages are in Spanish.

---

## 0. What Hooded Helper is (minimum context)

Hooded Helper (folder `PoE2Consejero`) is a leveling overlay for **Path of Exile 2** made in
AutoHotkey v2. It reads the game log (`Client.txt`) and always knows: **character level**,
**class** (base class or, after ascending, the ascendancy), **current zone** (internal ID, e.g. `G2_8`)
and **act**. With that it filters text files of tips and shows them in four lists: **HAZ / COMPRA /
VIGILA / INFO** (do / buy / watch / info), plus pop-up notifications on level up, death or entering a zone.

The program **already ships** general tips that are always shown, so your file must **NOT** repeat them:

- By level: sell everything for gold, check vendors, movement speed boots (10/15/20/25/30%), new flasks
  at 4/10/16/23/30/40/50/60, how to use Transmute/Augment/Regal, don't spend Exalts early, XP band,
  waystone tiers, when to use trade.
- By zone/act: permanent rewards (resistances, +30/+30/+40 spirit, life, passive skill books),
  bosses, resistance penalty when changing act, where the ascendancy trials are,
  quest items you should not skip.
- By class: 3-4 generic tips per base class and per ascendancy (e.g. "Monk: upgrade your
  quarterstaff every act").

**Your file adds ONLY what is specific to the build**: which skills and supports to use in each stage and
when to switch, which weapon and stats to buy for THIS build, how much spirit it needs and for what, which
attributes ITS gems require, in what order to take ITS ascendancy nodes and what to watch because the build
demands it.

### Game data you need (Dec 2026)

- Live version: **0.5.5**. **1.0 releases on 11 Dec 2026**: adds acts 5 and 6, **removes the Interludes**,
  adds the Duelist (Knight, Master-at-Arms) and Shadow (Assassin, Infiltrator) classes, a new passive tree,
  rebalanced supports and reworks of Mercenary, Infernalist, Blood Mage and Acolyte of Chayula.
  If the build is for 1.0, everything that depends on those changes gets `[?]` unless the source confirms it.
- **Gem level → minimum character level** (gems only level up with Uncut Skill Gems):

  | Gem | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16 | 17 | 18 | 19 | 20 |
  |---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
  | Char | 1 | 3 | 6 | 10 | 14 | 18 | 22 | 26 | 31 | 36 | 41 | 46 | 52 | 58 | 64 | 66 | 72 | 78 | 84 | 90 |

  A gem that is level 20 in the PoB is levelled up along the way: do not recommend it at a gem level
  the character cannot have yet.
- **Supports**: each gem starts with **2 support sockets**; the 3rd, 4th and 5th are opened with Lesser,
  Greater and Perfect Jeweller's Orbs. In acts 2-3 supports are scarce: realistically you have 2
  supports on the main skill until ~act 2-3, 3 in act 3-4 and 4-5 in maps. Missing supports are
  bought on trade (the trade site always with **Instant Buyout**, never "online / in person").
- **Spirit** (0.5): +30 in Freythorn (act 1, ~level 11), +30 in Azak Bog (act 3, ~level 36),
  +40 in Kriar Village (Interlude 3, ~level 62) → 30 / 60 / 100 not counting gear. It can also come from
  body armour, sceptres or amulets. In 1.0 it is unknown where the last +40 ends up `[?]`.
- **Resistances**: cap 75%. 0.5 penalty: −10% after act 1, −20% after act 2, −30% in act 4,
  −40% / −50% in the interludes (area level 54 / 60) and **−60% in maps** (you need ~135% on gear
  to be capped). Chaos has no penalty. In 1.0 probably −10% per act up to −60% `[?]`.
  The program already warns about the penalty: you only say which resistance matters MOST to this build
  and where to get it (e.g. "resistance runes in the body armour because the other pieces go for damage").
- **Ascendancy**: 1st (2 points) in the **Trial of the Sekhemas**, act 2 (zone `G2_13`, area level 22,
  recommended level 22-25). 2nd (2 more points) in the **Trial of Chaos**, act 3 (zones `G3_10_Airlock` /
  `G3_10`, area level 38, recommended 36-40). 3rd ~level 62-70 (Sekhemas with Djinn Barya or Chaos with
  a level 75+ Ultimatum). 4th ~level 78-85.
- **Typical levels**: end of act 1 ~15, end of act 2 ~30, end of act 3 ~43, end of act 4 ~52, end of
  interludes ~60-63, maps 60-65.

---

## 1. Goal and deliverable

You deliver **ONE text file** named `builds/<Name>.txt` (`<Name>` without spaces or accents, e.g.
`Ice_Strike_Invoker.txt`), in UTF-8, with this content:

1. **Metadata header** (6 comment lines, exactly in this order and with these keys, which stay in Spanish;
   the program reads them):

```
# build: <Readable name>
# clase: <Base class in English>
# ascendencia: <Ascendancy in English or empty>
# version: <game version it is for, e.g. 0.5 or 1.0>
# autor: <optional>
# fuente: <pobb.in link / guide / "PoB code">
```

   - `clase` (class) is one of: `Warrior`, `Mercenary`, `Ranger`, `Huntress`, `Monk`, `Witch`, `Sorceress`,
     `Druid`, `Duelist`, `Shadow` (just the value; do not copy the list).
   - `ascendencia` (ascendancy) in English exactly as in the game (`Invoker`, `Gemling Legionnaire`,
     `Acolyte of Chayula`...). If the build does not specify one, leave `# ascendencia:` empty.
   - `autor` (author) can be empty (`# autor:`), but the line must be there.
   - `fuente` (source): the link you were given, the guide URL or the text `PoB code`.
2. Optionally more `#` comment lines (build summary, what is uncertain).
3. **Tip blocks** in the format of section 3 (between **40 and 80 tips** in total).

---

## 2. How to read the input

### 2a. Path of Building (PoE2) code

A PoB code is a long string (it usually starts with `eN`) that is **XML compressed with zlib and
encoded in URL-safe base64** (`-` instead of `+`, `_` instead of `/`; the `=` padding may be missing).
Path of Building generates it like this: `base64(Deflate(xml))` with `+`→`-` and `/`→`_`.

If you can run Python, use this script (tested with zlib codes, raw deflate, missing padding and with
line breaks). `--resumen` (summary) prints the important parts; without it, it prints the whole XML.

```python
#!/usr/bin/env python3
"""Decodifica un código de Path of Building (PoE2) y muestra el XML o un resumen.
Uso: python3 pob_decode.py CODIGO            (o  python3 pob_decode.py --resumen CODIGO)
     python3 pob_decode.py --resumen < codigo.txt"""
import base64, sys, zlib, xml.etree.ElementTree as ET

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

def resumen(xml_text: str) -> str:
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
        for ss in sk.findall("SkillSet"):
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
        for sp in tr.findall("Spec"):
            n = len([x for x in (sp.get("nodes") or "").split(",") if x])
            out.append(f"  Spec '{sp.get('title') or ''}' treeVersion={sp.get('treeVersion')} nodos={n}")
    notes = root.find("Notes")
    if notes is not None and (notes.text or "").strip():
        out.append("notes:\n" + notes.text.strip())
    return "\n".join(out)

if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--resumen"]
    code = args[0] if args else sys.stdin.read()
    if code.strip().startswith("http"):
        sys.exit("Eso es un enlace: descarga primero el código en bruto (ver tabla de enlaces /raw).")
    xml_text = decode(code)
    print(resumen(xml_text) if "--resumen" in sys.argv else xml_text)
```

Usage: `python3 pob_decode.py --resumen "eNrtXVtz..."` or `python3 pob_decode.py --resumen < codigo.txt`.

**XML nodes that matter** (Path of Building Community PoE2, repo
`PathOfBuildingCommunity/PathOfBuilding-PoE2`; root `<PathOfBuilding2>`):

| Node | Useful attributes / content | What you use it for |
|---|---|---|
| `<Build>` | `className` (base class), `ascendClassName` (`None` if there is none), `level`, `targetVersion`, `mainSocketGroup` (index of the main skill group, starts at 1) | Metadata and the level the PoB is planned for |
| `<Build>/<PlayerStat stat=".." value=".."/>` | `Life`, `EnergyShield`, `Mana`, `Spirit`, `Evasion`, `Armour`, `FireResist`/`ColdResist`/`LightningResist`/`ChaosResist`, `Str`/`Dex`/`Int`, `TotalDPS`/`CombinedDPS` | Real final targets (life/ES, spirit, attributes). Do not make them up: take them from here |
| `<Skills activeSkillSet="..">` → `<SkillSet id title>` → `<Skill enabled label slot mainActiveSkill>` → `<Gem nameSpec level quality enabled skillId/>` | `nameSpec` = gem name in English; the first active `Gem` of a `Skill` is usually the skill and the rest its supports; `enabled="false"` = disabled | Skills and supports. If there are several `SkillSet`s with titles like "Leveling", "Act 1-3", "Endgame", use them as stages |
| `<Items activeItemSet="..">` → `<Item id>` (text: `Rarity`, name, base, `Item Level`, mods, one line per mod) and `<ItemSet id title>` → `<Slot name itemId/>` | Slots: `Weapon 1`, `Weapon 2`, `Weapon 1 Swap`, `Helmet`, `Body Armour`, `Gloves`, `Boots`, `Amulet`, `Ring 1`, `Ring 2`, `Belt`, `Flask 1-2`, `Charm 1-3` | Weapon type and base, key stats, must-have uniques → BUY (`COMPRA:`) tips |
| `<Tree activeSpec="..">` → `<Spec title treeVersion classId ascendClassId nodes>` + `<URL>` | `nodes` = node IDs separated by commas (they have no names); `title` sometimes gives the level ("Lvl 30", "Act 2") | See how many specs there are (planning by level). Ascendancy node names are not in the XML: take them from the `Notes` or the guide |
| `<Notes>` | Free text from the author (may contain colour codes `^7`, `^xRRGGBB`: ignore them) | Very valuable: ascendancy order, leveling, gems per act |
| `<Config>` → `<ConfigSet>` → `<Input name number|boolean|string>` | Calculation assumptions (boss enemy, charges, active buffs) | Only to understand the DPS; rarely gives tips |

If a PoB only has the final state (level 90+), work out the progression from the gem level table and
section 3, and mark with `[?]` whatever does not come from the source.

### 2b. Links (if you can browse)

Download the **raw code** and decode it as in 2a:

| Link | Raw code |
|---|---|
| `https://pobb.in/<id>` | `https://pobb.in/<id>/raw` (also `https://pobb.in/pob/<id>`, which is what PoB uses) |
| `https://poe.ninja/poe2/pob/<id>` | `https://poe.ninja/poe2/pob/raw/<id>` |
| `https://maxroll.gg/poe2/pob/<id>` | `https://maxroll.gg/poe2/api/pob/<id>` |
| `https://pob.codes/b/<id>` | `https://api.pob.codes/<id>/raw` |
| `https://poe2db.tw/pob/<id>` | `https://poe2db.tw/pob/<id>/raw` |
| `https://pastebin.com/<id>` | `https://pastebin.com/raw/<id>` |

A poe.ninja character profile link (`poe.ninja/poe2/builds/...`) is not a PoB: read the page
(class, ascendancy, gems, gear) and treat it as a guide (2c). If the guide page (maxroll,
mobalytics, poe-vault...) includes a PoB or a "Copy PoB" button, use it as well as the text.

### 2c. Text or web guide

Extract, in this order:

1. Game version it was written for (if it is not the current one, say so in a comment and use `[?]`).
2. Class, ascendancy and order of the ascendancy nodes (1st/2nd/3rd/4th).
3. Skills and supports **per act or per level**: what you start with, when you switch to the main skill,
   what you drop (and when).
4. Spirit: which auras/heralds/buffs it uses and how much spirit they cost.
5. Weapon and gear: weapon type and base, stats by priority, key uniques for leveling or for the final build.
6. Defence: life / ES / evasion / armour, which resistance or mechanic is hardest for it.
7. Attributes required by the gems (e.g. high Dex for bow gems).

### 2d. If you cannot run code or browse

**Do not make up the build.** Say so clearly and ask for one of these:

- That the user opens the code in Path of Building PoE2 (Import/Export → Import) and pastes what
  they see: class/ascendancy, gems from the Skills tab (with levels), weapons and gear, notes.
- Or that they decode it with the script in 2a and paste the XML (or the `--resumen` output).
- Or that they paste the guide text.

---

## 3. How to turn the build into tips

### 3a. Tip file format

```
# comment (line starting with #)
[cabecera]
HAZ: text
!VIGILA: important text
```

(`[cabecera]` = `[header]`, a placeholder for one of the headers below.)

**Headers** (one per block; several conditions can be combined in the same header; all of them must
be met). The keywords stay in Spanish:

| Header | Active when... |
|---|---|
| `[nivel 14-25]` | the character level is between 14 and 25 (inclusive) |
| `[nivel 31]` | the level is exactly 31 |
| `[nivel 66+]` | the level is 66 or higher |
| `[zona G2_13]`, `[zona G3_10_Airlock, G3_10]` | the current zone ID is one of those |
| `[acto 2]` | the current zone belongs to act 2 (`[acto I1]` = interlude 1, 0.5 only) |
| `[clase Monk]` | the character is a Monk **or any of its ascendancies** (the program knows the base class) |
| `[clase Invoker]` | the character has already ascended to Invoker |
| `[siempre]` | always (avoid it in builds; use `[clase X]`) |
| `[evento subida clase Monk nivel 31]` | pop-up notification on reaching level 31 |
| `[evento zona G2_13 clase Monk]` | pop-up notification on entering that zone (put the IDs right after `evento zona`) |
| `[evento muerte clase Monk]` | pop-up notification on death |

**Header rules for builds**:

- **Every header includes `clase`**: that way, if someone enables your build with another character, it
  does not get mixed in. Use `[clase <Base> nivel A-B]` for what applies before and after ascending, and
  `[clase <Ascendancy> nivel A-B]` for what only makes sense once ascended (2nd ascendancy
  onwards, ~level 40+).
- Only valid keywords: `nivel`, `zona`, `acto`, `clase`, `siempre`, `evento` (with `subida`,
  `muerte` or `zona`). Nothing else inside the brackets.
- Useful zone IDs: `G2_13` Trial of the Sekhemas; `G3_10_Airlock` / `G3_10` Trial of Chaos;
  `G1_12` Freythorn (+30 spirit); `G3_7` The Azak Bog (+30 spirit); `G3_9` The Molten Vault
  (Reforging Bench); `G4_town` Kingsmarch; `P3_2` Kriar Village (+40 spirit, 0.5 only);
  `G_Endgame_Town` The Ziggurat Refuge. Act 1 = `G1_*`, act 2 = `G2_*`, etc. In 1.0 the IDs of
  acts 5-6 are unknown: use `[acto 5]` / `[acto 6]`, not `[zona ...]`.

**Tip lines** (one per line, inside a block). The prefixes stay in Spanish:

| Prefix | Use |
|---|---|
| `HAZ:` (DO) | what to do: gems, supports, skill switches, ascendancy nodes, how to play it |
| `COMPRA:` (BUY) | what to buy or craft: weapon, base, stats by priority, uniques, runes, supports on trade |
| `VIGILA:` (WATCH) | what to watch out for: attributes, spirit, critical resistance, life/ES, dangerous mechanics |
| `INFO:` | useful fact that is not an action (full ascendancy order, when the build "takes off") |
| `!` in front | important: highlighted and may show as a notification (`!HAZ:`). At most ~1 per block |

- Text after the prefix: **maximum 110 characters** (fits in 2 lines of the overlay). Short sentences,
  imperative, no filler ("Switch to X", "Buy Y", not "It would be advisable to...").
- Clear English for the text; game names in English (`Ice Strike`, `Uncut Skill Gem`, `Body Armour`,
  `Lesser Jeweller's Orb`). Curly or straight quotes, as you like; never line breaks inside a tip.
- Mark `[0.5]` what 1.0 removes (Interludes) and `[1.0]` what only applies in 1.0.
- Put `[?]` at the end of anything not confirmed by the source.
- Any line that is not a comment, header or tip is **ignored** (and counted as an error).

### 3b. Progression by level stages

Organise the tips into these stages (headers `[clase X nivel A-B]`), plus act/zone/event blocks
for the ascendancy:

| Stage | When | What to say |
|---|---|---|
| 1-12 | Act 1 | Starting skill (the one the class gives or the one the guide says) and a 2nd one for bosses; first support; which spirit buff to use when you unlock 30 in Freythorn; vendor weapon with which stat |
| 13-25 | End of act 1 and act 2 | When to cut the main skill if it is already available; 2 specific supports; utility skills (curse, mark); 1st ascendancy |
| 26-40 | End of act 2 and act 3 | Switch to the main skill if not done yet; 3rd support (Lesser Jeweller's Orb); 2nd spirit buff after Azak Bog; 2nd ascendancy; new weapon around 30-35 |
| 41-55 | Act 4 (+ start of interludes in 0.5) | Near-final gem setup; 4th support; gear the build needs before maps; start buying on trade |
| 56-65 | Interludes / acts 5-6 in 1.0 / first maps | 3rd ascendancy; overcap the resistance that is hardest for it; weapon and key pieces for maps |
| 66+ | Maps | 4th ascendancy; final PoB gear by priority; which uniques to chase; life/ES target from the PoB |

**Skills and supports**:

- Respect the **gem level table**: "Ice Strike gem level 9 at level 31", never "Ice Strike 20" in act 3.
- If the main skill has a high requirement (high-tier gem: it can only be cut with a level N Uncut Skill
  Gem), say at what character level it is possible and what to use in the meantime.
- Realistic supports: 2 at the start, 3 in act 3-4, 4-5 in maps. Say **which ones first** (the ones that
  add the most) and which are added later. Not all supports from the final PoB are available early.
- "When to switch to the main skill": state it with a `!HAZ:` in the corresponding stage and, if it
  helps, an `[evento subida clase X nivel N]`.

**COMPRA (BUY)** (based on the weapon and final gear in the PoB):

- Weapon type and specific base (e.g. "Quarterstaff", "Crossbow", "Voltaic Staff ilvl 36+").
- Key stats by priority, taken from the mods of the PoB weapon (e.g. "attack speed > flat cold
  > crit"). While leveling, 1-2 stats; in maps, the full list.
- Must-have or highly recommended uniques from the guide, with the level they can be worn at if known.
- When to check trade: from ~level 20 for supports and from act 3-4 for weapon/pieces; always write
  **"(trade, Instant Buyout)"** or "with Instant Buyout". Never "online / in person".
- Runes (Artificer's Orb) if the build depends on them.

**VIGILA (WATCH)**:

- Resistances: do not repeat the generic penalty; say **which resistance** matters most to the build and
  where to get it. Remember that in maps the penalty is −60% (0.5).
- Life/ES: if the PoB gives `Life`/`EnergyShield`, that is the final target; for intermediate stages, if
  the guide gives no figures, use at most a rough guideline marked `[?]`, or better a qualitative rule
  ("if you get one-shot, life before damage").
- Spirit: list the build's buffs/auras/heralds and when they fit (30 from ~11, 60 from ~36,
  100 from ~62 in 0.5, plus spirit from gear). If the build needs spirit from gear (sceptre,
  amulet, body armour), say so in COMPRA.
- Attributes: which attribute the main gems and their supports require as they level up; where to get it.
- Dangerous mechanics for that build (e.g. reflect, mana, running out of charges).

**Ascendancy**:

- `[clase <Base> acto 2]`: which node to take in the Trial of the Sekhemas (1st) and, in an `INFO:`, the
  full order.
- `[clase <Base> acto 3]`: which node to take in the Trial of Chaos (2nd).
- Optional: `[evento zona G2_13 clase <Base>]` and `[evento zona G3_10_Airlock, G3_10 clase <Base>]` with
  a short `!HAZ:` so the notification shows when entering.
- 3rd and 4th: in `[clase <Ascendancy> nivel 56-65]` and `[clase <Ascendancy> nivel 66+]`.
- Use the **exact node names** (in English, as in the game). If the source does not give them, describe
  the effect and add `[?]`.

### 3c. Realism rules (mandatory)

1. **Do not make up numbers**: gem levels (table), spirit, stats, life, DPS... come from the source or from
   the data in this document. If you estimate something, end the tip with `[?]`.
2. **Nothing generic**: if a tip would apply to any build ("buy boots with movement speed", "raise
   resistances when changing act", "sell everything for gold", "free the King in the Mists"), **leave it
   out**: the program already says it. Ask yourself: "would this change if the build were different?".
   If not, out.
3. **Between 40 and 80 tips** in total. Better 50 useful ones than 80 of filler.
4. Consistency with the version: do not mention Interludes in a 1.0 build nor acts 5-6 in a 0.5 one.
5. If the source and this document contradict each other on something about the game version, the source
   wins if it is for the same version; if not, mark it `[?]`.
6. If the source is for another version (e.g. a 0.4 guide and the user plays 0.5/1.0), say so in a `#`
   comment at the top and mark `[?]` whatever may have changed.

---

## 4. Full output example

Example build **Ice Strike Invoker (Monk), version 0.5**, based on public 0.5.5 guides. It has been
validated with the validator in section 5 (11 blocks, 42 tips, 0 ignored lines). Note: headers always
include `clase`, the stages, gem levels that respect the table, the `[?]` marks, that there are no generic
tips, and that headers, prefixes and metadata keys stay in Spanish while the tip text is in English.

```
# build: Ice Strike Invoker (example)
# clase: Monk
# ascendencia: Invoker
# version: 0.5
# autor: Hooded Helper (example)
# fuente: format example based on public 0.5.5 guides (poe-vault, mmoso); not from a real PoB
#
# Only tips for THIS build. Resistances per act, boots, flasks, quest spirit and
# rewards are already covered by the program. [?] = not confirmed by the source.

# ---------------------------------------------------------------- 1-13
[clase Monk nivel 1-13]
HAZ: Quarterstaff Strike + Tempest Bell on bosses; Falling Thunder to clear packs.
HAZ: Ice Strike is the skill for the whole build: cut it as soon as you have a suitable Uncut Skill Gem [?].
HAZ: First spirit (Freythorn): Herald of Ice, so frozen enemies explode in a chain.
COMPRA: Quarterstaff with attack speed and flat cold or physical damage: check vendors on every visit.
COMPRA: Gloves and rings with flat damage to attacks: they boost Ice Strike a lot early on.
VIGILA: Ice Strike needs Dex: if you cannot level the gem, get Dex from passives or rings.

# ---------------------------------------------------------------- 14-25
[clase Monk nivel 14-25]
!HAZ: Ice Strike becomes your main skill; Tempest Bell is now only for bosses and rares.
HAZ: Every Uncut Skill Gem goes to Ice Strike: gem level 5 at level 14, 6 at 18 and 7 at 22.
HAZ: Ice Strike supports: Concentrated Effect and Rapid Attacks; on Tempest Bell: Rage [?].
HAZ: Act 2: cut Elemental Weakness or Freezing Mark and use them on bosses.
COMPRA: Quarterstaff: attack speed > flat damage > % elemental damage with attacks.
COMPRA: Flat damage runes in the staff (Artificer's Orb); later, % physical damage runes.
COMPRA: Missing supports on trade with Instant Buyout: they are cheap and Ice Strike needs them now.
VIGILA: Dex and Int: each gem level needs more attributes; check before spending the Uncut.

[clase Monk acto 2]
!HAZ: Sekhemas (1st ascendancy): take "I am the Blizzard…".
INFO: Ascendancy order: Blizzard > …and I Shall Rage > Lead me through Grace… > Sunder my Enemies….

[evento zona G2_13 clase Monk]
!HAZ: Ascendancy: choose "I am the Blizzard…" (2 points).

# ---------------------------------------------------------------- 26-40
[clase Monk nivel 26-40]
HAZ: Cut Shattering Palm and use it before Ice Strike on big packs: it clears much faster [?].
HAZ: Charged Staff needs a level 9 Uncut Skill Gem (character 31): use it before bosses [?].
HAZ: Lesser Jeweller's Orb: the 3rd support goes to Ice Strike before any other gem.
HAZ: Combat Frenzy with a level 8 Uncut Spirit Gem (character 26): generates charges on freeze.
COMPRA: New Quarterstaff around level 30-35 (trade, Instant Buyout): attack speed and flat cold.
VIGILA: Herald of Ice + Combat Frenzy may not fit in 30 spirit: run both after Azak Bog.
VIGILA: If you get one-shot in act 3, life and evasion before more damage.

[clase Monk acto 3]
!HAZ: Trial of Chaos (2nd ascendancy): take "…and I Shall Rage" (unlocks Unbound Avatar).

[evento zona G3_10_Airlock, G3_10 clase Monk]
!HAZ: Ascendancy: choose "…and I Shall Rage" (Unbound Avatar).

[evento subida clase Monk nivel 31]
!HAZ: Level 31: Ice Strike can now go to gem level 9; Charged Staff available [?].

# ---------------------------------------------------------------- 41-55
[clase Invoker nivel 41-55]
HAZ: Ice Strike to gem level 11 (char 41) and 12 (char 46): it still gets the Uncut first.
HAZ: 4th support (Greater Jeweller's Orb) on Ice Strike: attack speed or crit [?].
HAZ: Unbound Avatar: use it on bosses and rare packs, not on single enemies [?].
COMPRA: Body armour with lots of evasion + energy shield: prepares Lead me through Grace….
COMPRA: Helmet, gloves, boots: resistances, evasion/ES and life; then attack damage and crit.
VIGILA: Attributes: Ice Strike 11-12 and supports need more Dex; fill the gap with rings or amulet.

# ---------------------------------------------------------------- 56-65
[clase Invoker nivel 56-65]
!HAZ: 3rd ascendancy: "Lead me through Grace…" (spirit based on body armour evasion and ES).
VIGILA: With Lead me through Grace… gear gives you no spirit [?]: don't pay for spirit on the amulet.
COMPRA: Best evasion/ES body armour you can afford: it is both defence and spirit.
COMPRA: Mapping Quarterstaff: attack speed, flat cold/physical damage and crit (Instant Buyout).
INFO: Ice Strike + Tempest Bell carry the build to ~level 70 with almost no gem changes.

# ---------------------------------------------------------------- 66+
[clase Invoker nivel 66+]
HAZ: 4th ascendancy: "Sunder my Enemies…" once you have crit on weapon and passives.
COMPRA: Endgame Quarterstaff: attack speed, flat cold/physical, crit and +level to melee skills.
COMPRA: Rings/amulet with flat damage to attacks, crit and whatever Dex you are missing.
VIGILA: No armour or block: dodge-roll the telegraphed hits of map bosses.
```

---

## 5. Final validation checklist (do it before delivering)

- [ ] The **first 6 lines** are exactly `# build:`, `# clase:`, `# ascendencia:`, `# version:`,
      `# autor:`, `# fuente:` (in that order; `autor` and `ascendencia` can be empty).
- [ ] `clase` is a base class in English from the list; `ascendencia` in English or empty.
- [ ] Every line is **one of three things**: comment (`#...`), header (`[...]`) or tip. No stray lines,
      no `-` bullets, no Markdown, no explanatory text outside comments.
- [ ] Every tip starts with `HAZ:`, `COMPRA:`, `VIGILA:` or `INFO:` (in Spanish, upper case, with an
      optional `!` in front and a space after the colon) and is **under a header**.
- [ ] Text of each tip **≤ 110 characters** (not counting the prefix).
- [ ] Headers only with `nivel`, `zona`, `acto`, `clase`, `siempre`, `evento subida|muerte|zona`;
      ranges `A-B` with A ≤ B, or `N`, or `N+`; real zone IDs. All of them include `clase`.
- [ ] Gem levels consistent with the table; realistic supports per stage.
- [ ] Ascendancy: 1st in `[clase <Base> acto 2]`, 2nd in `[clase <Base> acto 3]`, 3rd and 4th in stages 56-65 / 66+.
- [ ] Nothing generic that the program already says; nothing made up without `[?]`; 40-80 tips.
- [ ] Trade always with Instant Buyout.
- [ ] Clear English for the tip text, game names in English; keywords in Spanish.

If you can run Python, run this validator (it prints `OK` or the list of errors, in Spanish):

```python
#!/usr/bin/env python3
"""Valida un archivo de build de Hooded Helper. Uso: python3 validar_build.py builds/Mi_Build.txt"""
import re, sys
CLASES = {"Warrior", "Mercenary", "Ranger", "Huntress", "Monk", "Witch", "Sorceress", "Druid", "Duelist", "Shadow"}
META = ["build", "clase", "ascendencia", "version", "autor", "fuente"]
KW = r"(?:nivel|level|zona|zone|acto|act|clase|class|siempre|always|evento|event)"
lines = open(sys.argv[1], encoding="utf-8").read().splitlines()
err, meta, n_tips, in_block = [], {}, 0, False
for i, l in enumerate(lines, 1):
    s = l.strip().lstrip("﻿")
    m = re.match(r"^#\s*(build|clase|ascendencia|version|autor|fuente):\s*(.*)$", s)
    if m and i <= 10:
        meta[m.group(1)] = m.group(2).strip()
    if not s or s.startswith("#"):
        continue
    if s.startswith("["):
        if not re.match(r"^\[\s*" + KW + r"\b[^\]]*\]$", s, re.I):
            err.append(f"{i}: cabecera no válida: {s}")
        in_block = True
        continue
    m = re.match(r"^(!?)(HAZ|COMPRA|VIGILA|INFO): (\S.*)$", s)
    if not m:
        err.append(f"{i}: línea suelta o prefijo mal escrito: {s}")
    elif not in_block:
        err.append(f"{i}: consejo antes de la primera cabecera")
    else:
        n_tips += 1
        if len(m.group(3)) > 110:
            err.append(f"{i}: {len(m.group(3))} caracteres (máx. 110)")
for k in META:
    if k not in meta:
        err.append(f"falta la línea de metadatos '# {k}:'")
if [l.split(":")[0].lstrip("# ").strip() for l in lines[:6]] != META:
    err.append("las 6 primeras líneas deben ser los metadatos en este orden: " + ", ".join(META))
if meta.get("clase") and meta["clase"] not in CLASES:
    err.append(f"clase base desconocida: {meta['clase']}")
if not 40 <= n_tips <= 80:
    err.append(f"aviso: {n_tips} consejos (lo esperado es 40-80)")
print("\n".join(err) if err else f"OK: {n_tips} consejos, metadatos completos")
sys.exit(1 if any(not e.startswith("aviso") for e in err) else 0)
```

**How to deliver it**: one sentence with the file name (`builds/<Name>.txt`) and, below it, **a single
code block** with the complete file, from `# build:` to the last tip, without cutting anything.
Then, at most 3-5 lines outside the block with what you marked `[?]` and why. Do not add other
files or alternative versions.

---

## 6. For the human (David and friends)

1. Copy the code block the AI gave you into a new text file and save it as
   `<Name>.txt` in **UTF-8** (Windows 11 Notepad saves it that way by default) inside the
   program's **`builds\`** folder (`PoE2Consejero\builds\`).
2. Enable it in **Settings (`Ctrl+F4`) > Active build** (*Ajustes > Build activa*) and pick the build. If
   the option to choose it automatically is enabled in Settings, it will activate by itself when your
   character's class/ascendancy matches the `clase`/`ascendencia` in the header.
3. If you want to tweak something, edit the `.txt` (same format) and use **Reload tips**
   (*Recargar consejos*) in the tray icon menu. Badly written lines are ignored without breaking anything.
4. To ask for another build: paste this whole document into a new conversation with an AI, followed by the
   Path of Building code, the pobb.in / poe.ninja link or the guide.
