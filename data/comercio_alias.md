# Alias de stats para las builds de Hooded Helper

Esta lista es para quien escribe (o genera con una IA) el JSON de una build. En cada base de
`tramos[].bases[]` y de `equipo_final[]`, el campo `stats` es una lista de **alias** de esta tabla.
Hooded Helper los traduce a filtros del trade oficial de PoE2 cuando el jugador pulsa "Comercio"
(o el atajo Ctrl+F5). La búsqueda es SIEMPRE de compra inmediata (Instant Buyout).

## Reglas rápidas

- Escribe el alias **tal cual** (minúsculas, con `_`, sin tildes ni ñ: `dano_fisico`, no `daño físico`).
- Pon **de 1 a 4 alias** por base, el más importante primero. Más filtros = menos resultados.
- Un alias que no está en la tabla **no rompe nada**: simplemente no se usa en la búsqueda.
- El programa pone solo el **mínimo** según el nivel del personaje (columna "Mínimo"). Si quieres
  otro, escribe `"alias:N"` (p. ej. `"vida:60"`), pero normalmente no hace falta.
- Un mismo alias busca cosas distintas según el hueco (es lo correcto): p. ej. `dano_fisico` en un
  arma filtra por pDPS del arma, y en un anillo o unos guantes por "Adds # to # Physical Damage to Attacks".
- La búsqueda ya incluye: nombre exacto de la base (`base`), categoría del hueco, sin únicos,
  nivel de objeto mínimo = `nivel_objeto` y requisito de nivel máximo = nivel del personaje + 2.
- `base` debe ser el nombre **exacto en inglés** de la base del juego (p. ej. `Crackling Quarterstaff`,
  `Hunting Shoes`, `Sapphire Ring`). Para armas y segunda mano la categoría se deduce del nombre
  (Quarterstaff, Staff, Crossbow, Bow, Spear, Mace/Club/Hammer, Greatclub/Maul, Sceptre, Wand, Dagger,
  Sword, Axe, Claw, Flail, Talisman, Buckler, Shield/Targe, Focus, Quiver...).

## Huecos válidos (campo `hueco`)

- arma → arma principal (categoría según el nombre de la base)
- arma2 → segunda mano: escudo, buckler, foco, carcaj o una segunda arma
- casco, pechera, guantes, botas → armaduras
- cinturon, amuleto, anillo, anillo2 → joyería
- frasco, charm, joya

Grupos que usa la tabla: **arma** (cualquier arma), **defensa** (casco, pechera, guantes, botas,
escudo, buckler, foco) y **joyería** (amuleto, anillos, cinturón, carcaj, joyas, frascos, charms).

## Tabla de alias

Mínimo: valor mínimo que pone el programa según el nivel del personaje, en el formato
`nivel:mínimo` (p. ej. `1:10, 16:15` = 10 hasta nivel 15 y 15 desde nivel 16). "—" = sin mínimo
(solo exige que el objeto tenga ese stat).

### Defensa y vida

| Alias | Qué es (español) | Stat del trade (según hueco) | Mínimo | Ejemplo |
|---|---|---|---|---|
| `vida` | Vida máxima | +# total maximum Life (pseudo) | 1:10, 15:20, 30:35, 45:50, 60:65, 75:80 | `"stats": ["vida", "res_elem"]` |
| `es` | Escudo de energía | defensa: mod local "+# to maximum Energy Shield" o "#% increased Energy Shield" (uno de los dos); resto: +# to maximum Energy Shield | defensa —; resto 1:8, 20:15, 40:25, 60:35 | pechera de Sorceress: `["es", "vida"]` |
| `escudo_energia` | Igual que `es` (sinónimo); en un preset sin hueco = ES total de la pieza | igual que `es` | igual que `es` | `["escudo_energia"]` |
| `armadura` | Armadura | defensa: mod local "+# to Armour" o "#% increased Armour"; resto: +# to Armour | defensa —; resto 1:10, 20:25, 40:50, 60:80 | casco de Warrior: `["armadura", "vida"]` |
| `evasion` | Evasión | defensa: mod local "+# to Evasion Rating" o "#% increased Evasion Rating"; resto: +# to Evasion Rating | defensa —; resto 1:10, 20:25, 40:50, 60:80 | pechera de Ranger: `["evasion", "vida"]` |
| `mana` | Maná máximo | +# to maximum Mana | 1:10, 15:20, 30:35, 45:50, 60:65 | anillo de caster: `["mana", "res_elem"]` |
| `regen_vida` | Regeneración de vida por segundo | # Life Regeneration per second | 1:2, 20:4, 40:8, 60:12 | `["vida", "regen_vida"]` |
| `regen_mana` | Velocidad de regeneración de maná | #% increased Mana Regeneration Rate | 1:10, 25:20, 45:30, 60:40 | amuleto: `["regen_mana"]` |
| `vida_al_matar` | Vida al matar un enemigo | Gain # Life per enemy killed | — | `["vida_al_matar"]` |
| `mana_al_matar` | Maná al matar un enemigo | Gain # Mana per enemy killed | — | `["mana_al_matar"]` |
| `res_fuego` | Resistencia al fuego | +#% total to Fire Resistance (pseudo) | 1:10, 12:15, 25:20, 40:25, 55:30 | `["res_fuego"]` |
| `res_frio` | Resistencia al frío | +#% total to Cold Resistance (pseudo) | 1:10, 12:15, 25:20, 40:25, 55:30 | `["res_frio"]` |
| `res_rayo` | Resistencia al rayo | +#% total to Lightning Resistance (pseudo) | 1:10, 12:15, 25:20, 40:25, 55:30 | `["res_rayo"]` |
| `res_caos` | Resistencia al caos | +#% total to Chaos Resistance (pseudo) | 1:5, 30:8, 50:12, 65:15 | `["res_caos"]` |
| `res_elem` | Suma de resistencias elementales (fuego+frío+rayo) | +#% total Elemental Resistance (pseudo) | 1:10, 12:20, 25:30, 40:40, 55:50, 70:60 | botas: `["ms", "res_elem"]` |
| `res_ele` | Igual que `res_elem` (sinónimo) | igual que `res_elem` | igual | `["res_ele"]` |
| `res_total` | Suma de todas las resistencias (con caos) | +#% total Resistance (pseudo) | 1:10, 12:20, 25:30, 40:40, 55:50, 70:60 | `["res_total"]` |
| `res_todas` | "+#% a todas las resistencias elementales" | +#% total to all Elemental Resistances (pseudo) | 1:5, 30:8, 50:10 | anillo prismático: `["res_todas"]` |
| `ms` | Velocidad de movimiento (botas) | #% increased Movement Speed | 1:10, 16:15, 33:20, 46:25, 65:30 | botas: `["ms", "vida", "res_elem"]` |
| `vel` | Igual que `ms` (sinónimo) | igual que `ms` | igual | `["vel"]` |

### Atributos y espíritu

| Alias | Qué es (español) | Stat del trade (según hueco) | Mínimo | Ejemplo |
|---|---|---|---|---|
| `fuerza` | Fuerza | +# total to Strength (pseudo) | 1:5, 20:10, 40:15, 60:20 | `["fuerza", "vida"]` |
| `destreza` | Destreza | +# total to Dexterity (pseudo) | 1:5, 20:10, 40:15, 60:20 | `["destreza"]` |
| `inteligencia` | Inteligencia | +# total to Intelligence (pseudo) | 1:5, 20:10, 40:15, 60:20 | `["inteligencia"]` |
| `atributos` | "+# a todos los atributos" | +# to all Attributes | 1:3, 30:6, 55:9 | amuleto: `["atributos"]` |
| `espiritu` | Espíritu (para auras, heraldos, minions) | cetro: Spirit de la base (propiedad); resto: +# to Spirit | cetro —; resto 1:10, 30:20, 55:30 | amuleto: `["espiritu", "vida"]` |
| `espiritu_base` | Espíritu de la base del objeto (propiedad) | Spirit (filtro de equipo) | — | cetro: `["espiritu_base"]` |

### Ataque

| Alias | Qué es (español) | Stat del trade (según hueco) | Mínimo | Ejemplo |
|---|---|---|---|---|
| `dano_fisico` | Daño físico | arma: pDPS del arma; resto: Adds # to # Physical Damage to Attacks | arma 1 mano 1:8, 10:12, 20:22, 30:35, 40:50, 50:70, 60:90, 70:120 · arma 2 manos 1:12, 10:18, 20:35, 30:55, 40:80, 50:110, 60:145, 70:190; resto — | bastón: `["dano_fisico", "velocidad_ataque"]` |
| `dano_fisico_pct` | "% de daño físico aumentado" (mod local de arma) | #% increased Physical Damage | 1:15, 20:30, 40:50, 60:70 | `["dano_fisico_pct"]` |
| `velocidad_ataque` | Velocidad de ataque | arma: #% increased Attack Speed (local); resto (guantes, carcaj, anillo): #% increased Attack Speed | arma 1:5, 40:8, 60:11; resto 1:5, 40:7, 60:9 | guantes: `["velocidad_ataque", "vida"]` |
| `vel_ataque` | Igual que `velocidad_ataque` (sinónimo) | igual | igual | `["vel_ataque"]` |
| `dano_elemental_ataques` | Daño elemental con ataques | arma: eDPS del arma; resto: #% increased Elemental Damage with Attacks | arma 1:8, 15:15, 30:30, 45:50, 60:75; resto 1:10, 25:15, 45:20, 60:25 | arco de rayo: `["dano_elemental_ataques"]` |
| `precision` | Precisión | arma: +# to Accuracy Rating (local); resto: +# to Accuracy Rating | 1:20, 20:50, 40:100, 60:150 | casco de Ranger: `["precision"]` |
| `crit` | Probabilidad de golpe crítico | arma: +#% to Critical Hit Chance (local); resto: #% increased Critical Hit Chance | arma —; resto 1:10, 30:15, 50:20, 65:25 | `["crit", "dano_critico"]` |
| `dano_critico` | Bonificación de daño crítico | #% increased Critical Damage Bonus | 1:10, 30:15, 55:20 | `["dano_critico"]` |

### Hechizos, elementos y minions

| Alias | Qué es (español) | Stat del trade (según hueco) | Mínimo | Ejemplo |
|---|---|---|---|---|
| `dano_hechizos` | Daño de hechizos | #% increased Spell Damage | 1:10, 15:20, 30:30, 45:45, 60:60 (bastón: 1:20, 15:35, 30:55, 45:75, 60:100) | varita: `["dano_hechizos", "nivel_hechizos"]` |
| `velocidad_lanzamiento` | Velocidad de lanzamiento | #% increased Cast Speed | 1:6, 25:10, 45:14, 60:18 | `["velocidad_lanzamiento"]` |
| `dano_elemental` | Daño elemental | #% increased Elemental Damage | 1:10, 25:20, 45:30, 60:40 | `["dano_elemental"]` |
| `dano_fuego` | Daño de fuego | #% increased Fire Damage | 1:10, 25:20, 45:30, 60:40 | `["dano_fuego"]` |
| `dano_frio` | Daño de frío | #% increased Cold Damage | 1:10, 25:20, 45:30, 60:40 | `["dano_frio"]` |
| `dano_rayo` | Daño de rayo | #% increased Lightning Damage | 1:10, 25:20, 45:30, 60:40 | `["dano_rayo"]` |
| `dano_caos` | Daño de caos | #% increased Chaos Damage | 1:10, 25:20, 45:30, 60:40 | `["dano_caos"]` |
| `dano_minions` | Daño de los minions | Minions deal #% increased Damage | 1:10, 25:20, 45:30, 60:40 | cetro: `["dano_minions", "nivel_minions"]` |

### +nivel de gemas

| Alias | Qué es (español) | Stat del trade (según hueco) | Mínimo | Ejemplo |
|---|---|---|---|---|
| `nivel_hechizos` | +# al nivel de todas las gemas de hechizo | +# to Level of all Spell Skills | 1:1 (bastón: 1:1, 30:2, 55:3) | bastón: `["nivel_hechizos", "dano_hechizos"]` |
| `nivel_fuego` | +# al nivel de los hechizos de fuego | +# to Level of all Fire Spell Skills | 1:1 | `["nivel_fuego"]` |
| `nivel_frio` | +# al nivel de los hechizos de frío | +# to Level of all Cold Spell Skills | 1:1 | `["nivel_frio"]` |
| `nivel_rayo` | +# al nivel de los hechizos de rayo | +# to Level of all Lightning Spell Skills | 1:1 | `["nivel_rayo"]` |
| `nivel_caos` | +# al nivel de los hechizos de caos | +# to Level of all Chaos Spell Skills | 1:1 | `["nivel_caos"]` |
| `nivel_fisico` | +# al nivel de los hechizos físicos | +# to Level of all Physical Spell Skills | 1:1 | `["nivel_fisico"]` |
| `nivel_minions` | +# al nivel de las gemas de minions | +# to Level of all Minion Skills | 1:1 | `["nivel_minions"]` |
| `nivel_minion` | Igual que `nivel_minions` (sinónimo) | igual | 1:1 | `["nivel_minion"]` |
| `nivel_proyectiles` | +# al nivel de las gemas de proyectiles | +# to Level of all Projectile Skills | 1:1 | carcaj: `["nivel_proyectiles"]` |
| `nivel_proyectil` | Igual que `nivel_proyectiles` (sinónimo) | igual | 1:1 | `["nivel_proyectil"]` |
| `nivel_cuerpo_a_cuerpo` | +# al nivel de las gemas de cuerpo a cuerpo | +# to Level of all Melee Skills | 1:1 | amuleto de Monk: `["nivel_cuerpo_a_cuerpo"]` |
| `nivel_melee` | Igual que `nivel_cuerpo_a_cuerpo` (sinónimo) | igual | 1:1 | `["nivel_melee"]` |

### Varios y propiedades de la base

Estos filtran por propiedades del objeto (lo que sale arriba en la descripción), no por mods.

| Alias | Qué es (español) | Stat del trade (según hueco) | Mínimo | Ejemplo |
|---|---|---|---|---|
| `rareza` | Rareza de objetos encontrados | #% increased Rarity of Items found | 1:8, 30:12, 55:18 | `["rareza"]` |
| `huecos_runa` | Al menos un hueco de runa | Rune Sockets (filtro de equipo) | 1 | pechera: `["vida", "huecos_runa"]` |
| `pdps` | DPS físico del arma | Physical DPS (filtro de equipo) | 1 (mejor usa `dano_fisico`) | `["pdps:80"]` |
| `edps` | DPS elemental del arma | Elemental DPS (filtro de equipo) | 1 | `["edps:50"]` |
| `dps` | DPS total del arma | Total DPS (filtro de equipo) | 1 | `["dps:120"]` |
| `aps` | Ataques por segundo del arma | Attacks per Second (filtro de equipo) | 1 | `["aps:1.4"]` |
| `crit_base` | Crítico del arma (propiedad) | Critical Hit Chance (filtro de equipo) | 1 | `["crit_base:8"]` |
| `armadura_total` | Armadura total de la pieza | Armour (filtro de equipo) | 1 | `["armadura_total:300"]` |
| `evasion_total` | Evasión total de la pieza | Evasion (filtro de equipo) | 1 | `["evasion_total:300"]` |
| `es_total` | Escudo de energía total de la pieza | Energy Shield (filtro de equipo) | 1 | `["es_total:100"]` |
| `bloqueo` | Bloqueo del escudo | Block (filtro de equipo) | 1 | escudo: `["bloqueo:25"]` |
| `calidad` | Calidad del objeto | Quality | 1 | `["calidad:10"]` |
| `ilvl` | Nivel de objeto mínimo (mejor usa `nivel_objeto` de la base) | Item Level | 1 | — |
| `lvl` | Requisito de nivel mínimo (no suele hacer falta) | Level requirement | 1 | — |

## Ejemplo completo de una base

```json
{ "hueco": "arma", "base": "Crackling Quarterstaff", "nivel_objeto": 10, "nivel_personaje": 8,
  "stats": ["dano_fisico", "velocidad_ataque"], "nota": "Cambia de bastón cada acto" }
```

Con el personaje a nivel 8 busca: Crackling Quarterstaff, categoría Quarterstaff, sin únicos,
nivel de objeto ≥ 10, requisito de nivel ≤ 10, pDPS ≥ 12 y velocidad de ataque local ≥ 5 %,
solo compra inmediata.

## Para mantener esta lista

Los alias y sus IDs están en `data/comercio.txt` (secciones `[stats]`, `[minimos]` y
`[categorias]`). Si añades un alias allí, añádelo aquí también: `tests/test_trade.ahk` comprueba
que las dos listas coinciden.
