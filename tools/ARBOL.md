# Árbol de pasivas para el minimapa (`data/arbol_pasivas.json`)

El minimapa de pasivas lee `data/arbol_pasivas.json`, generado con `tools/generar_arbol.py` a partir
del árbol que exporta **Path of Building PoE2** (PoB). Esto explica cómo regenerarlo en 5 minutos
cuando salga un árbol nuevo (p. ej. la **1.0**, 11-dic-2026).

## 1. Descargar el árbol nuevo

PoB guarda cada versión en `src/TreeData/<versión>/` (`0_5`, y la 1.0 será probablemente `1_0`).
Mira qué carpetas hay (la API de GitHub solo lista; no hace falta clonar nada):

```
curl -s "https://api.github.com/repos/PathOfBuildingCommunity/PathOfBuilding-PoE2/contents/src/TreeData?ref=dev"
```

Descarga solo `tree.json` (o `tree.lua` si no hay json) a una carpeta **nueva y vacía** de `%TEMP%`
(son datos de fuera: no ejecutes nada de esa carpeta):

```
mkdir "%TEMP%\arbol_1_0" && cd /d "%TEMP%\arbol_1_0"
curl -fO https://raw.githubusercontent.com/PathOfBuildingCommunity/PathOfBuilding-PoE2/dev/src/TreeData/1_0/tree.json
```

- 0.5 (la usada hoy, datos 0.5.5, commit «Export 0.5.5 data» del 10-sep-2026):
  `https://raw.githubusercontent.com/PathOfBuildingCommunity/PathOfBuilding-PoE2/dev/src/TreeData/0_5/tree.json`
- Si la carpeta `1_0` aún no está en `dev`, prueba la rama `master` o espera a que PoB publique el
  árbol (suele tardar horas). Para saber la versión exacta: últimos commits de esa carpeta:
  `https://api.github.com/repos/PathOfBuildingCommunity/PathOfBuilding-PoE2/commits?path=src/TreeData/1_0&sha=dev&per_page=3`
- Si PoB cambia cómo calcula las posiciones, mira `src/Classes/PassiveTree.lua`
  (funciones `ProcessNode` y `CalcOrbitAngles`) y compáralo con `convertir()` del script.

## 2. Generar

Desde la raíz del repo (Python 3, sin dependencias; `-I` para no cargar nada de la carpeta actual):

```
python -I tools/generar_arbol.py "%TEMP%\arbol_1_0\tree.json" --juego 1.0.0 ^
  --fuente https://raw.githubusercontent.com/PathOfBuildingCommunity/PathOfBuilding-PoE2/dev/src/TreeData/1_0/tree.json
```

Opciones: `--salida` (por defecto `data/arbol_pasivas.json`), `--juego`, `--fuente`, `--fecha AAAA-MM-DD`
(por defecto hoy). Acepta `.json` o `.lua` (el `.lua` se lee como datos, no se ejecuta; ambos dan
el mismo resultado byte a byte con la 0.5).

## 3. Comprobar

El script imprime nodos por tipo, conexiones, límites, inicios y avisos. Referencia:

| Dato | 0.5.5 | 1.0.0 (11-dic-2026, PoB `TreeData/1_0/tree.lua`; solo hay .lua) |
|---|---|---|
| Nodos | 4093 (2781 s, 293 A, 968 N, 33 K, 12 J, 6 I) | 4458 (3000 s, 305 A, 1049 N, 38 K, 60 J, 6 I) |
| Excluidos | 431 ascendencia, 368 maestrías, 22 aislados | 23 aislados (huecos «Sinister», notables sueltos) |
| Tamaño | ~349 KB | ~381 KB |
| Límites | [-12576, -12361, 12638, 12650] | [-12807, -12392, 12638, 12655] |

Fuente oficial alternativa: https://github.com/grindinggear/poe2-skilltree-export (tag `1.0.0`, `data.json`,
formato distinto al de PoB: el script lee el de PoB).

Revisa que:
- **No** haya aviso de «nodos no alcanzables desde los inicios» (el grafo debe ser conexo).
- Estén las 12 claves de `inicios` (en la 0.5 son 6 zonas compartidas: Shadow/Monk, Marauder/Warrior,
  Ranger/Huntress, Duelist/Mercenary, Witch/Sorceress, Templar/Druid). Si la 1.0 añade clases, saldrán
  solas (vienen del campo `classesStart` del nodo de inicio).
- Existan los notables de las builds. Comprobación rápida:

```
python -I -c "import json;d=json.load(open('data/arbol_pasivas.json',encoding='utf-8'));n={v['n'] for v in d['nodos'].values()};print([x for x in ['Flow Like Water','Essence of the Storm','Concussive Attack','Mystic Stance'] if x not in n] or 'todos están')"
```

- Que el overlay lo dibuje bien (Monk/Shadow arriba a la derecha, Witch arriba, Duelist/Mercenary abajo).

## 4. Publicar por el actualizador

```
python tools/generar_manifest.py . --version AAAA.MM.DD-N --notas "Árbol de pasivas 1.0"
```

Escribe `manifest2.txt` (es la salida por defecto) y actualiza `data/version.txt`.
**No toques `manifest.txt`**: está congelado para los .exe v1.0. Después, commit en rama propia y PR
(David hace el merge); el actualizador baja el archivo desde raw.githubusercontent.com.

## Formato (contrato con lib/)

```
{"formato":"hooded-helper-arbol","version":1,"juego":"0.5.x","fuente":"<url>","generado":"AAAA-MM-DD",
 "limites":[xmin,ymin,xmax,ymax],
 "nodos":{"<id>":{"n":"Flow Like Water","x":-1234,"y":567,"t":"N","c":["<id>",...]}, ...},
 "inicios":{"Shadow":"<id>","Monk":"<id>",...}}
```

`t`: `s` pequeño · `A` atributo · `N` notable · `K` keystone · `J` hueco de joya · `I` inicio de clase.
`c`: vecinos en ambos sentidos, solo entre nodos incluidos. `x`,`y` enteros en unidades del árbol, con
`y` hacia abajo (como en pantalla), calculados como PoB: `x = grupo.x + sin(a)·r`, `y = grupo.y − cos(a)·r`.
JSON compacto, UTF-8 sin BOM. Nombres de notable repetidos son posibles (en la 0.5, «Puppet Master
chance»): el lector coge el primero.

## Cómo lo usa la app (para tocarlo sin buscar)

| Pieza | Qué hace |
|---|---|
| `lib/TreeMap.ahk` | Carga el JSON (perezoso, ~200 ms con 4000 nodos), `Find(nombre, clase)`, `Path()` (BFS), `Inicio(clase)` y `RenderBitmap()`: dibujo propio con GDI+ (nada de arte de GGG), ~3-30 ms. |
| `lib/TreeMapPopup.ahk` | Ventanita layered de 300×300 que no roba el foco y deja pasar los clics: `Show/Hide/Toggle(nombre, clase, x, y)`. Pie con «Árbol <juego>» para ver si los datos son viejos. |
| `lib/BuildPanel.ahk` | En modo interactivo (Ctrl+F2) y con `vm["arbol"] = true`, los nombres de PASIVAS CLAVE salen en dorado; clic → `OnPassiveClick(nombre, x, y)`. |
| `HoodedHelper.ahk` | Si existe `data/arbol_pasivas.json` crea `App.arbol := TreeMapPopup(...)`; `App.ShowTreeMap()` alterna el minimapa con la clase base del personaje (o la de la build); se oculta al salir del modo interactivo. Sin el archivo, todo sigue como antes. |
| `lang/*_arbol.ini` | Textos del minimapa (`treemap.*`). |

- **Por qué no se cierra con Esc:** las teclas del juego solo se escuchan con PoE2 en primer plano
  (CLAUDE.md §2). Se cierra pulsando otra vez la misma pasiva o saliendo del modo interactivo.
- **Pruebas:** `tests\ejecutar_pruebas.ps1 -Solo demo_treemap,demo_buildpanel` (fixture
  `tests/fixtures/arbol_mini.json` + el real si existe). El modo oculto no capta ventanas layered: para
  ver el popup en captura usa `-Visible -Capturas`; los dibujos también se guardan como PNG en
  `tests/capturas/demo_treemap/render_*.png`.
- **Nombres de las builds:** la pasiva clave se busca por nombre exacto en inglés (sin distinguir
  mayúsculas). Si un notable cambia de nombre en la 1.0, el minimapa dice que no lo encuentra: corrige el
  nombre en la build. Los nodos de **ascendencia** (Prospero's Blade, Reaper's Touch...) no están en el
  archivo, así que para ellos no hay minimapa.

## Checklist de mañana (1.0)

1. Cuando PoB publique `TreeData/1_0`: pasos 1-3 de arriba (5 min).
2. Comprobar con el minimapa (Ctrl+F2 → clic en una pasiva) que los 4 notables de Shadow Daggers siguen
   existiendo y en su sitio; si no, corregir `tests/gen_shadow_daggers.py` y regenerar la build.
3. `tests\ejecutar_pruebas.ps1 -Solo demo_treemap` y publicar con el paso 4.
