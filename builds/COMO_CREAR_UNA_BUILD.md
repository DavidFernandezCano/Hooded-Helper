# Cómo convertir una build de Path of Exile 2 en un archivo de consejos para Hooded Helper

> **Para la IA que lee esto.** No tienes más contexto que este documento y lo que te pegue el usuario
> (un código de Path of Building, un enlace pobb.in / poe.ninja / maxroll, o el texto o enlace de una guía).
> Sigue las secciones en orden y entrega **un solo archivo** en un bloque de código. Escribe en
> **español de España**; los nombres propios del juego (gemas, objetos, zonas, nodos) van **en inglés**,
> tal como salen en el cliente.

---

## 0. Qué es Hooded Helper (contexto mínimo)

Hooded Helper (carpeta `PoE2Consejero`) es un overlay de leveling para **Path of Exile 2** hecho en
AutoHotkey v2. Lee el log del juego (`Client.txt`) y sabe en todo momento: **nivel del personaje**,
**clase** (base o, tras ascender, la ascendencia), **zona actual** (ID interno, p. ej. `G2_8`) y **acto**.
Con eso filtra archivos de texto con consejos y los muestra en cuatro listas: **HAZ / COMPRA / VIGILA /
INFO**, además de avisos emergentes al subir de nivel, morir o entrar en una zona.

El programa **ya trae** consejos generales que se muestran siempre, así que tu archivo **NO** debe repetirlos:

- Por nivel: vender todo por oro, mirar vendedores, botas de velocidad (10/15/20/25/30%), frascos nuevos
  en 4/10/16/23/30/40/50/60, cómo usar Transmute/Augment/Regal, no gastar Exalts pronto, banda de XP,
  tiers de waystone, cuándo usar trade.
- Por zona/acto: recompensas permanentes (resistencias, +30/+30/+40 de espíritu, vida, libros de pasivas),
  jefes, penalización de resistencias al cambiar de acto, dónde están las pruebas de ascendencia,
  objetos de misión que no hay que saltarse.
- Por clase: 3-4 consejos genéricos por clase base y por ascendencia (p. ej. "Monk: mejora el
  quarterstaff cada acto").

**Tu archivo aporta SOLO lo específico de la build**: qué habilidades y soportes usar en cada tramo y
cuándo cambiar, qué arma y stats comprar para ESTA build, qué espíritu necesita y para qué, qué atributos
piden SUS gemas, en qué orden coger SUS nodos de ascendencia y qué vigilar porque la build lo exige.

### Datos del juego que necesitas (dic-2026)

- Versión live: **0.5.5**. La **1.0 sale el 11-dic-2026**: añade actos 5 y 6, **elimina los Interludios**,
  añade las clases Duelist (Knight, Master-at-Arms) y Shadow (Assassin, Infiltrator), árbol de pasivas
  nuevo, soportes rebalanceados y reworks de Mercenary, Infernalist, Blood Mage y Acolyte of Chayula.
  Si la build es para 1.0, todo lo que dependa de esos cambios va con `[?]` salvo que la fuente lo confirme.
- **Nivel de gema → nivel mínimo de personaje** (las gemas solo suben con Uncut Skill Gems):

  | Gema | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16 | 17 | 18 | 19 | 20 |
  |---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
  | Pj | 1 | 3 | 6 | 10 | 14 | 18 | 22 | 26 | 31 | 36 | 41 | 46 | 52 | 58 | 64 | 66 | 72 | 78 | 84 | 90 |

  Una gema que en el PoB está a nivel 20 se va subiendo por el camino: no la recomiendes a un nivel
  de gema que el personaje aún no puede tener.
- **Soportes**: cada gema empieza con **2 huecos de soporte**; el 3º, 4º y 5º se abren con Lesser,
  Greater y Perfect Jeweller's Orb. En los actos 2-3 los soportes escasean: lo realista es tener 2
  soportes en la principal hasta ~acto 2-3, 3 en el acto 3-4 y 4-5 ya en mapas. Los soportes que falten se
  compran en trade (la web de trade siempre con **Instant Buyout**, nunca "online / in person").
- **Espíritu** (0.5): +30 en Freythorn (acto 1, ~nivel 11), +30 en Azak Bog (acto 3, ~nivel 36),
  +40 en Kriar Village (Interludio 3, ~nivel 62) → 30 / 60 / 100 sin contar equipo. Además puede venir de
  body armour, cetros o amuletos. En 1.0 se desconoce dónde queda el último +40 `[?]`.
- **Resistencias**: cap 75%. Penalización 0.5: −10% tras acto 1, −20% tras acto 2, −30% en acto 4,
  −40% / −50% en interludios (nivel de área 54 / 60) y **−60% en mapas** (hace falta ~135% en equipo
  para estar al cap). Caos sin penalización. En 1.0 probablemente −10% por acto hasta −60% `[?]`.
  El programa ya avisa de la penalización: tú solo di qué resistencia le importa MÁS a esta build y dónde
  sacarla (p. ej. "runas de resistencia en el body armour porque las demás piezas van a daño").
- **Ascendencia**: 1ª (2 puntos) en el **Trial of the Sekhemas**, acto 2 (zona `G2_13`, nivel de área 22,
  recomendable nivel 22-25). 2ª (2 puntos más) en el **Trial of Chaos**, acto 3 (zonas `G3_10_Airlock` /
  `G3_10`, nivel de área 38, recomendable 36-40). 3ª ~nivel 62-70 (Sekhemas con Djinn Barya o Chaos con
  Ultimatum de nivel 75+). 4ª ~nivel 78-85.
- **Niveles típicos**: fin acto 1 ~15, fin acto 2 ~30, fin acto 3 ~43, fin acto 4 ~52, fin interludios
  ~60-63, mapas 60-65.

---

## 1. Objetivo y entrega

Entregas **UN archivo de texto** llamado `builds/<Nombre>.txt` (`<Nombre>` sin espacios ni tildes, p. ej.
`Ice_Strike_Invoker.txt`), en UTF-8, con este contenido:

1. **Cabecera de metadatos** (6 líneas de comentario, exactamente en este orden y con estas claves; el
   programa las lee):

```
# build: <Nombre legible>
# clase: <Clase base en inglés>
# ascendencia: <Ascendencia en inglés o vacío>
# version: <versión del juego para la que es, p.ej. 0.5 o 1.0>
# autor: <opcional>
# fuente: <enlace pobb.in / guía / "código PoB">
```

   - `clase` es una de: `Warrior`, `Mercenary`, `Ranger`, `Huntress`, `Monk`, `Witch`, `Sorceress`,
     `Druid`, `Duelist`, `Shadow` (solo el valor; no copies la lista).
   - `ascendencia` en inglés tal cual sale en el juego (`Invoker`, `Gemling Legionnaire`,
     `Acolyte of Chayula`...). Si la build no la indica, deja `# ascendencia:` vacío.
   - `autor` puede quedar vacío (`# autor:`), pero la línea debe estar.
   - `fuente`: el enlace que te dieron, la URL de la guía o el texto `código PoB`.
2. Opcionalmente más líneas `#` de comentario (resumen de la build, qué es dudoso).
3. **Bloques de consejos** en el formato de la sección 3 (entre **40 y 80 consejos** en total).

---

## 2. Cómo leer la entrada

### 2a. Código de Path of Building (PoE2)

Un código PoB es una cadena larga (suele empezar por `eN`) que es **XML comprimido con zlib y
codificado en base64 URL-safe** (`-` en vez de `+`, `_` en vez de `/`; el relleno `=` puede faltar).
Path of Building lo genera así: `base64(Deflate(xml))` con `+`→`-` y `/`→`_`.

Si puedes ejecutar Python, usa este script (probado con códigos zlib, deflate crudo, sin relleno y con
saltos de línea). `--resumen` saca lo importante; sin él imprime el XML entero.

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

Uso: `python3 pob_decode.py --resumen "eNrtXVtz..."` o `python3 pob_decode.py --resumen < codigo.txt`.

**Nodos del XML que importan** (Path of Building Community PoE2, repo
`PathOfBuildingCommunity/PathOfBuilding-PoE2`; raíz `<PathOfBuilding2>`):

| Nodo | Atributos / contenido útil | Para qué lo usas |
|---|---|---|
| `<Build>` | `className` (clase base), `ascendClassName` (`None` si no hay), `level`, `targetVersion`, `mainSocketGroup` (índice del grupo de skills principal, empieza en 1) | Metadatos y nivel para el que está planificado el PoB |
| `<Build>/<PlayerStat stat=".." value=".."/>` | `Life`, `EnergyShield`, `Mana`, `Spirit`, `Evasion`, `Armour`, `FireResist`/`ColdResist`/`LightningResist`/`ChaosResist`, `Str`/`Dex`/`Int`, `TotalDPS`/`CombinedDPS` | Objetivos finales reales (vida/ES, espíritu, atributos). No te los inventes: sácalos de aquí |
| `<Skills activeSkillSet="..">` → `<SkillSet id title>` → `<Skill enabled label slot mainActiveSkill>` → `<Gem nameSpec level quality enabled skillId/>` | `nameSpec` = nombre de la gema en inglés; la primera `Gem` activa del `Skill` suele ser la habilidad y el resto sus soportes; `enabled="false"` = desactivada | Habilidades y soportes. Si hay varios `SkillSet` con títulos tipo "Leveling", "Act 1-3", "Endgame", úsalos como tramos |
| `<Items activeItemSet="..">` → `<Item id>` (texto: `Rarity`, nombre, base, `Item Level`, mods, una línea por mod) y `<ItemSet id title>` → `<Slot name itemId/>` | Slots: `Weapon 1`, `Weapon 2`, `Weapon 1 Swap`, `Helmet`, `Body Armour`, `Gloves`, `Boots`, `Amulet`, `Ring 1`, `Ring 2`, `Belt`, `Flask 1-2`, `Charm 1-3` | Tipo de arma y base, stats clave, uniques imprescindibles → consejos de COMPRA |
| `<Tree activeSpec="..">` → `<Spec title treeVersion classId ascendClassId nodes>` + `<URL>` | `nodes` = IDs de nodos separados por comas (no tienen nombre); `title` a veces indica el nivel ("Lvl 30", "Act 2") | Ver cuántos specs hay (planificación por niveles). Los nombres de nodos de ascendencia no salen en el XML: tómalos de las `Notes` o la guía |
| `<Notes>` | Texto libre del autor (puede traer códigos de color `^7`, `^xRRGGBB`: ignóralos) | Muy valioso: orden de ascendencia, leveling, gemas por acto |
| `<Config>` → `<ConfigSet>` → `<Input name number|boolean|string>` | Supuestos del cálculo (enemigo jefe, cargas, buffs activos) | Solo para entender el DPS; rara vez da consejos |

Si un PoB solo tiene el estado final (nivel 90+), deduce la progresión con la tabla de nivel de gema y la
sección 3, y marca con `[?]` lo que no sale de la fuente.

### 2b. Enlaces (si puedes navegar)

Descarga el **código en bruto** y decodifícalo como en 2a:

| Enlace | Código en bruto |
|---|---|
| `https://pobb.in/<id>` | `https://pobb.in/<id>/raw` (también `https://pobb.in/pob/<id>`, que es la que usa PoB) |
| `https://poe.ninja/poe2/pob/<id>` | `https://poe.ninja/poe2/pob/raw/<id>` |
| `https://maxroll.gg/poe2/pob/<id>` | `https://maxroll.gg/poe2/api/pob/<id>` |
| `https://pob.codes/b/<id>` | `https://api.pob.codes/<id>/raw` |
| `https://poe2db.tw/pob/<id>` | `https://poe2db.tw/pob/<id>/raw` |
| `https://pastebin.com/<id>` | `https://pastebin.com/raw/<id>` |

Un enlace de perfil de personaje de poe.ninja (`poe.ninja/poe2/builds/...`) no es un PoB: lee la página
(clase, ascendencia, gemas, equipo) y trátala como una guía (2c). Si la página de guía (maxroll,
mobalytics, poe-vault...) incluye un PoB o un botón "Copy PoB", úsalo además del texto.

### 2c. Guía en texto o web

Extrae, por este orden:

1. Versión del juego para la que está escrita (si no es la actual, dilo en un comentario y usa `[?]`).
2. Clase, ascendencia y orden de los nodos de ascendencia (1ª/2ª/3ª/4ª).
3. Habilidades y soportes **por acto o por nivel**: con qué se empieza, cuándo se cambia a la habilidad
   principal, qué se tira (y cuándo).
4. Espíritu: qué auras/heraldos/buffs usa y cuánto espíritu cuestan.
5. Arma y equipo: tipo de arma y base, stats por prioridad, uniques clave para levear o para la build final.
6. Defensa: vida / ES / evasión / armadura, qué resistencia o mecánica le cuesta más.
7. Atributos que piden las gemas (p. ej. Dex alta para gemas de arco).

### 2d. Si no puedes ejecutar código ni navegar

**No te inventes la build.** Dilo claramente y pide una de estas cosas:

- Que el usuario abra el código en Path of Building PoE2 (Importar/Exportar → Importar) y pegue lo que
  ves: clase/ascendencia, gemas de la pestaña Skills (con niveles), armas y equipo, notas.
- O que lo decodifique con el script de 2a y te pegue el XML (o la salida de `--resumen`).
- O que pegue el texto de la guía.

---

## 3. Cómo convertir la build en consejos

### 3a. Formato del archivo de consejos

```
# comentario (línea que empieza por #)
[cabecera]
HAZ: texto
!VIGILA: texto importante
```

**Cabeceras** (una por bloque; se pueden combinar varias condiciones en la misma cabecera; todas deben
cumplirse):

| Cabecera | Se activa cuando... |
|---|---|
| `[nivel 14-25]` | el nivel del personaje está entre 14 y 25 (incluidos) |
| `[nivel 31]` | el nivel es exactamente 31 |
| `[nivel 66+]` | el nivel es 66 o más |
| `[zona G2_13]`, `[zona G3_10_Airlock, G3_10]` | el ID de la zona actual es uno de esos |
| `[acto 2]` | la zona actual es del acto 2 (`[acto I1]` = interludio 1, solo 0.5) |
| `[clase Monk]` | el personaje es Monk **o cualquiera de sus ascendencias** (el programa conoce la clase base) |
| `[clase Invoker]` | el personaje ya ha ascendido a Invoker |
| `[siempre]` | siempre (evítalo en builds; usa `[clase X]`) |
| `[evento subida clase Monk nivel 31]` | aviso emergente al llegar a nivel 31 |
| `[evento zona G2_13 clase Monk]` | aviso emergente al entrar en esa zona (pon los IDs justo detrás de `evento zona`) |
| `[evento muerte clase Monk]` | aviso emergente al morir |

**Reglas de cabecera para builds**:

- **Todas las cabeceras llevan `clase`**: así, si alguien activa tu build con otro personaje, no se
  mezcla. Usa `[clase <Base> nivel A-B]` para lo que vale antes y después de ascender, y
  `[clase <Ascendencia> nivel A-B]` para lo que solo tiene sentido ya ascendido (2ª ascendencia en
  adelante, ~nivel 40+).
- Solo palabras clave válidas: `nivel`, `zona`, `acto`, `clase`, `siempre`, `evento` (con `subida`,
  `muerte` o `zona`). Nada más dentro de los corchetes.
- IDs de zona útiles: `G2_13` Trial of the Sekhemas; `G3_10_Airlock` / `G3_10` Trial of Chaos;
  `G1_12` Freythorn (+30 espíritu); `G3_7` The Azak Bog (+30 espíritu); `G3_9` The Molten Vault
  (Reforging Bench); `G4_town` Kingsmarch; `P3_2` Kriar Village (+40 espíritu, solo 0.5);
  `G_Endgame_Town` The Ziggurat Refuge. Acto 1 = `G1_*`, acto 2 = `G2_*`, etc. En 1.0 los IDs de los
  actos 5-6 no se conocen: usa `[acto 5]` / `[acto 6]`, no `[zona ...]`.

**Líneas de consejo** (una por línea, dentro de un bloque):

| Prefijo | Uso |
|---|---|
| `HAZ:` | qué hacer: gemas, soportes, cambios de habilidad, nodos de ascendencia, cómo jugarla |
| `COMPRA:` | qué comprar o craftear: arma, base, stats por prioridad, uniques, runas, soportes en trade |
| `VIGILA:` | de qué estar pendiente: atributos, espíritu, resistencia crítica, vida/ES, mecánicas peligrosas |
| `INFO:` | dato útil que no es una acción (orden completo de ascendencia, cuándo "despega" la build) |
| `!` delante | importante: se resalta y puede salir como aviso (`!HAZ:`). Máximo ~1 por bloque |

- Texto tras el prefijo: **máximo 110 caracteres** (cabe en 2 líneas del overlay). Frases cortas,
  imperativo, sin relleno ("Pasa a X", "Compra Y", no "Sería recomendable que...").
- Español de España; nombres del juego en inglés (`Ice Strike`, `Uncut Skill Gem`, `Body Armour`,
  `Lesser Jeweller's Orb`). Comillas tipográficas o rectas, como quieras; nunca saltos de línea dentro.
- Marca `[0.5]` lo que la 1.0 elimina (Interludios) y `[1.0]` lo que solo vale en 1.0.
- Marca `[?]` al final lo que no está confirmado por la fuente.
- Cualquier línea que no sea comentario, cabecera o consejo se **ignora** (y se cuenta como error).

### 3b. Progresión por tramos de nivel

Organiza los consejos en estos tramos (cabeceras `[clase X nivel A-B]`), más bloques de acto/zona/evento
para la ascendencia:

| Tramo | Momento | Qué decir |
|---|---|---|
| 1-12 | Acto 1 | Habilidad de arranque (la que da la clase o la que dice la guía) y la 2ª para jefes; primer soporte; qué buff de espíritu poner al liberar 30 en Freythorn; arma de vendedor con qué stat |
| 13-25 | Final acto 1 y acto 2 | Cuándo tallar la habilidad principal si ya está disponible; 2 soportes concretos; skills de utilidad (curse, mark); 1ª ascendencia |
| 26-40 | Final acto 2 y acto 3 | Cambio a la habilidad principal si aún no se ha hecho; 3er soporte (Lesser Jeweller's Orb); 2º buff de espíritu tras Azak Bog; 2ª ascendencia; arma nueva hacia 30-35 |
| 41-55 | Acto 4 (+ inicio interludios en 0.5) | Setup casi final de gemas; 4º soporte; equipo que la build necesita antes de los mapas; empezar a comprar en trade |
| 56-65 | Interludios / acto 5-6 en 1.0 / primeros mapas | 3ª ascendencia; overcap de la resistencia que más le cuesta; arma y piezas clave para mapas |
| 66+ | Mapas | 4ª ascendencia; equipo final del PoB por prioridad; qué uniques perseguir; objetivo de vida/ES del PoB |

**Habilidades y soportes**:

- Respeta la **tabla de nivel de gema**: "Ice Strike nivel 9 a nivel 31", nunca "Ice Strike 20" en acto 3.
- Si la habilidad principal tiene requisito alto (gema de tier alto: solo se talla con una Uncut Skill
  Gem de nivel N), di a qué nivel de personaje se puede y qué usar mientras tanto.
- Soportes realistas: 2 al principio, 3 en el acto 3-4, 4-5 en mapas. Di **cuáles primero** (los que más
  aportan) y cuáles se añaden después. Los soportes del PoB final no están todos disponibles al principio.
- "Cuándo cambiar a la habilidad principal": indícalo con un `!HAZ:` en el tramo correspondiente y, si
  aporta, un `[evento subida clase X nivel N]`.

**COMPRA** (según el arma y el equipo final del PoB):

- Tipo de arma y base concreta (p. ej. "Quarterstaff", "Crossbow", "Voltaic Staff ilvl 36+").
- Stats clave por prioridad, sacados de los mods del arma del PoB (p. ej. "velocidad de ataque > frío
  plano > crítico"). En leveling, 1-2 stats; en mapas, la lista completa.
- Uniques imprescindibles o muy recomendados por la guía, con el nivel al que se pueden llevar si se sabe.
- Cuándo mirar trade: desde ~nivel 20 para soportes y desde el acto 3-4 para arma/piezas; escribe
  siempre **"(trade, Instant Buyout)"** o "con Instant Buyout". Nunca "online / in person".
- Runas (Artificer's Orb) si la build depende de ellas.

**VIGILA**:

- Resistencias: no repitas la penalización genérica; di **qué resistencia** le importa más a la build y
  de dónde sacarla. Recuerda que en mapas la penalización es −60% (0.5).
- Vida/ES: si el PoB da `Life`/`EnergyShield`, el objetivo final es ese; para tramos intermedios, si la
  guía no da cifras, usa como mucho una orientación marcada `[?]`, o mejor una regla cualitativa ("si te
  matan de un golpe, vida antes que daño").
- Espíritu: lista los buffs/auras/heraldos de la build y cuándo caben (30 desde ~11, 60 desde ~36,
  100 desde ~62 en 0.5, más el espíritu del equipo). Si la build necesita espíritu de equipo (cetro,
  amuleto, body armour), dilo en COMPRA.
- Atributos: qué atributo piden las gemas principales y sus soportes al subir de nivel; dónde sacarlo.
- Mecánicas peligrosas para esa build (p. ej. reflejar, maná, quedarse sin cargas).

**Ascendencia**:

- `[clase <Base> acto 2]`: qué nodo coger en el Trial of the Sekhemas (1ª) y, en un `INFO:`, el orden
  completo.
- `[clase <Base> acto 3]`: qué nodo coger en el Trial of Chaos (2ª).
- Opcional: `[evento zona G2_13 clase <Base>]` y `[evento zona G3_10_Airlock, G3_10 clase <Base>]` con
  un `!HAZ:` corto para que salga el aviso al entrar.
- 3ª y 4ª: en `[clase <Ascendencia> nivel 56-65]` y `[clase <Ascendencia> nivel 66+]`.
- Usa los **nombres exactos de los nodos** (en inglés, como en el juego). Si la fuente no los da, describe
  el efecto y añade `[?]`.

### 3c. Reglas de realismo (obligatorias)

1. **No inventes números**: niveles de gema (tabla), espíritu, stats, vida, DPS... salen de la fuente o de
   los datos de este documento. Si estimas algo, termina el consejo con `[?]`.
2. **Nada genérico**: si un consejo valdría para cualquier build ("compra botas con velocidad", "sube
   resistencias al cambiar de acto", "vende todo por oro", "libera al King in the Mists"), **no lo
   pongas**: el programa ya lo dice. Pregúntate: "¿esto cambia si la build fuera otra?". Si no, fuera.
3. **Entre 40 y 80 consejos** en total. Mejor 50 útiles que 80 de relleno.
4. Coherencia con la versión: no menciones Interludios en una build 1.0 ni actos 5-6 en una 0.5.
5. Si la fuente y este documento se contradicen en algo de la versión del juego, gana la fuente si es de
   la misma versión; si no, márcalo `[?]`.
6. Si la fuente es para otra versión (p. ej. guía 0.4 y el usuario juega 0.5/1.0), dilo en un comentario
   `#` al principio y marca `[?]` lo que pueda haber cambiado.

---

## 4. Ejemplo completo de salida

Build de ejemplo **Ice Strike Invoker (Monk), versión 0.5**, basada en guías públicas de 0.5.5. Está
validada con el cargador real del programa (11 bloques, 42 consejos, 0 líneas ignoradas). Fíjate en: las
cabeceras siempre con `clase`, los tramos, los niveles de gema que respetan la tabla, los `[?]` y que no
hay consejos genéricos.

```
# build: Ice Strike Invoker (ejemplo)
# clase: Monk
# ascendencia: Invoker
# version: 0.5
# autor: Hooded Helper (ejemplo)
# fuente: ejemplo de formato basado en guías públicas 0.5.5 (poe-vault, mmoso); no sale de un PoB real
#
# Solo consejos de ESTA build. Resistencias por acto, botas, frascos, espíritu de misiones y
# recompensas ya los da el programa. [?] = dato sin confirmar en la fuente.

# ---------------------------------------------------------------- 1-13
[clase Monk nivel 1-13]
HAZ: Quarterstaff Strike + Tempest Bell en jefes; Falling Thunder para limpiar packs.
HAZ: Ice Strike es la habilidad de toda la build: tállala en cuanto tengas una Uncut Skill Gem que valga [?].
HAZ: Primer espíritu (Freythorn): Herald of Ice, para que los enemigos congelados exploten en cadena.
COMPRA: Quarterstaff con velocidad de ataque y daño plano de frío o físico: mira vendedores en cada visita.
COMPRA: Guantes y anillos con daño plano a ataques: suben mucho Ice Strike al principio.
VIGILA: Ice Strike pide Dex: si no puedes subir la gema, coge Dex en pasivos o anillos.

# ---------------------------------------------------------------- 14-25
[clase Monk nivel 14-25]
!HAZ: Ice Strike pasa a ser tu habilidad principal; Tempest Bell queda solo para jefes y raros.
HAZ: Cada Uncut Skill Gem va a Ice Strike: nivel 5 de gema a nivel 14, 6 a 18 y 7 a 22.
HAZ: Soportes de Ice Strike: Concentrated Effect y Rapid Attacks; en Tempest Bell: Rage [?].
HAZ: Acto 2: talla Elemental Weakness o Freezing Mark y úsalos en jefes.
COMPRA: Quarterstaff: velocidad de ataque > daño plano > % daño elemental con ataques.
COMPRA: Runas de daño plano en el bastón (Artificer's Orb); más adelante, runas de % daño físico.
COMPRA: Soportes que te falten en trade con Instant Buyout: son baratos y Ice Strike los necesita ya.
VIGILA: Dex e Int: cada nivel de gema pide más atributo; revísalo antes de gastar la Uncut.

[clase Monk acto 2]
!HAZ: Sekhemas (1ª ascendencia): coge "I am the Blizzard…".
INFO: Orden de ascendencia: Blizzard > …and I Shall Rage > Lead me through Grace… > Sunder my Enemies….

[evento zona G2_13 clase Monk]
!HAZ: Ascendencia: elige "I am the Blizzard…" (2 puntos).

# ---------------------------------------------------------------- 26-40
[clase Monk nivel 26-40]
HAZ: Talla Shattering Palm y úsala antes de Ice Strike en packs grandes: limpia mucho más rápido [?].
HAZ: Charged Staff pide Uncut Skill Gem de nivel 9 (personaje 31): úsala antes de jefes [?].
HAZ: Lesser Jeweller's Orb: el 3er soporte va a Ice Strike antes que a ninguna otra gema.
HAZ: Combat Frenzy con Uncut Spirit Gem de nivel 8 (personaje 26): genera cargas al congelar.
COMPRA: Quarterstaff nuevo hacia nivel 30-35 (trade, Instant Buyout): velocidad de ataque y frío plano.
VIGILA: Herald of Ice + Combat Frenzy quizá no caben en 30 de espíritu: activa ambos tras Azak Bog.
VIGILA: Si caes de un golpe en el acto 3, vida y evasión antes que más daño.

[clase Monk acto 3]
!HAZ: Trial of Chaos (2ª ascendencia): coge "…and I Shall Rage" (desbloquea Unbound Avatar).

[evento zona G3_10_Airlock, G3_10 clase Monk]
!HAZ: Ascendencia: elige "…and I Shall Rage" (Unbound Avatar).

[evento subida clase Monk nivel 31]
!HAZ: Nivel 31: Ice Strike ya puede subir a nivel 9 de gema; Charged Staff disponible [?].

# ---------------------------------------------------------------- 41-55
[clase Invoker nivel 41-55]
HAZ: Ice Strike a nivel 11 de gema (pj 41) y 12 (pj 46): sigue siendo la primera en recibir Uncut.
HAZ: 4º soporte (Greater Jeweller's Orb) en Ice Strike: velocidad de ataque o crítico [?].
HAZ: Unbound Avatar: actívalo en jefes y packs raros, no en enemigos sueltos [?].
COMPRA: Body armour con mucha evasión + escudo de energía: prepara Lead me through Grace….
COMPRA: Casco, guantes, botas: resistencias, evasión/ES y vida; luego daño de ataque y crítico.
VIGILA: Atributos: Ice Strike 11-12 y soportes piden más Dex; tapa el hueco con anillos o amuleto.

# ---------------------------------------------------------------- 56-65
[clase Invoker nivel 56-65]
!HAZ: 3ª ascendencia: "Lead me through Grace…" (espíritu según evasión y ES del body armour).
VIGILA: Con Lead me through Grace… el equipo no te da espíritu [?]: no pagues por espíritu en el amuleto.
COMPRA: Mejor body armour de evasión/ES que puedas pagar: es a la vez defensa y espíritu.
COMPRA: Quarterstaff de mapas: velocidad de ataque, daño plano de frío/físico y crítico (Instant Buyout).
INFO: Ice Strike + Tempest Bell llevan la build hasta ~nivel 70 casi sin cambios de gemas.

# ---------------------------------------------------------------- 66+
[clase Invoker nivel 66+]
HAZ: 4ª ascendencia: "Sunder my Enemies…" cuando ya tengas crítico en arma y pasivos.
COMPRA: Quarterstaff endgame: velocidad de ataque, frío/físico plano, crítico y +nivel a skills melee.
COMPRA: Anillos/amuleto con daño plano a ataques, crítico y la Dex que te falte.
VIGILA: Sin armadura ni bloqueo: rueda ante los golpes marcados de los jefes de mapas.
```

---

## 5. Checklist de validación final (hazla antes de entregar)

- [ ] Las **6 primeras líneas** son exactamente `# build:`, `# clase:`, `# ascendencia:`, `# version:`,
      `# autor:`, `# fuente:` (en ese orden; `autor` y `ascendencia` pueden ir vacíos).
- [ ] `clase` es una clase base en inglés de la lista; `ascendencia` en inglés o vacía.
- [ ] Cada línea es **una de tres cosas**: comentario (`#...`), cabecera (`[...]`) o consejo. Sin líneas
      sueltas, sin viñetas `-`, sin Markdown, sin texto explicativo fuera de comentarios.
- [ ] Cada consejo empieza por `HAZ:`, `COMPRA:`, `VIGILA:` o `INFO:` (en mayúsculas, con `!` delante
      opcional y un espacio tras los dos puntos) y está **debajo de una cabecera**.
- [ ] Texto de cada consejo **≤ 110 caracteres** (sin contar el prefijo).
- [ ] Cabeceras solo con `nivel`, `zona`, `acto`, `clase`, `siempre`, `evento subida|muerte|zona`;
      rangos `A-B` con A ≤ B, o `N`, o `N+`; IDs de zona reales. Todas llevan `clase`.
- [ ] Niveles de gema coherentes con la tabla; soportes realistas por tramo.
- [ ] Ascendencia: 1ª en `[clase <Base> acto 2]`, 2ª en `[clase <Base> acto 3]`, 3ª y 4ª en tramos 56-65 / 66+.
- [ ] Nada genérico que ya diga el programa; nada inventado sin `[?]`; 40-80 consejos.
- [ ] Trade siempre con Instant Buyout.
- [ ] Español de España, nombres del juego en inglés.

Si puedes ejecutar Python, pasa este validador (devuelve `OK` o la lista de errores):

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

**Cómo entregarlo**: una frase con el nombre del archivo (`builds/<Nombre>.txt`) y, debajo, **un único
bloque de código** con el archivo completo, desde `# build:` hasta el último consejo, sin cortar nada.
Después, como mucho 3-5 líneas fuera del bloque con lo que has marcado `[?]` y por qué. No añadas otros
archivos ni versiones alternativas.

---

## 6. Para el humano (David y amigos)

1. Copia el bloque de código que te dio la IA en un archivo de texto nuevo y guárdalo como
   `<Nombre>.txt` en **UTF-8** (el Bloc de notas de Windows 11 lo guarda así por defecto) dentro de la
   carpeta **`builds\`** del programa (`PoE2Consejero\builds\`).
2. Actívalo en **Ajustes (`Ctrl+F4`) > Build activa** y elige la build. Si en Ajustes está activada la
   opción de elegirla automáticamente, se activará sola cuando la clase/ascendencia de tu personaje
   coincida con la `clase`/`ascendencia` de la cabecera.
3. Si quieres retocar algo, edita el `.txt` (mismo formato) y usa **Recargar consejos** en el icono de
   la bandeja. Las líneas mal escritas se ignoran sin romper nada.
4. Para pedir otra build: pega este documento entero en una conversación nueva con una IA, y después el
   código de Path of Building, el enlace pobb.in / poe.ninja o la guía.
