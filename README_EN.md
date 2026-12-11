# Hooded Helper 1.2.1

Overlay for **Path of Exile 2** (Windows 10/11, AutoHotkey v2) focused on **your build**. It reads the game
log (`Client.txt`) to know your level and class, and with the build you imported it tells you which gems
and supports to use, which item bases to look for, which passives to take and what to watch out for.

> **What about the act guide?** Since 1.1 Hooded Helper **no longer** guides the campaign (zones, quests,
> act rewards). Use **Exile-UI** for that; both programs run side by side without getting in each other's way.

> **Language.** Choose it in *Settings → Settings → Language* (*Ajustes → Idioma*) or in `config.ini`
> (`[general]` `idioma=auto|es|en`; `auto` = your Windows language). Where a window or button may still
> show its Spanish name, it is given in parentheses below.

## 1. What it does

- **Reads `Client.txt` live** (read-only): level, class/ascendancy, zone (to know whether you are in
  town), area level and deaths.
- **Build panel** (on the left by default), based on the imported build and your level:
  - **GEMS**: skills and supports for the build's current stage (main skill highlighted, "NEW" on the ones
    just unlocked). Each support shows its attribute colour: green (Dexterity), blue (Intelligence) or
    red (Strength).
  - **NEXT BASE**: the next 2 item bases to look for, with slot, ilvl, required level and minimum stats.
    `Ctrl+F5` (or the **Trade** button in interactive mode) opens the official trade site with that
    search, always **Instant Buyout**.
  - **KEY PASSIVES** for the stage: the ones you have already taken show a green ✓ and the pending ones
    come first. Rest the mouse on one (or click it in interactive mode) to see its **passive tree minimap** (section 5).
  - **NOTES**: up to 3, yours first (`mis_notas.txt`), then the build's important tips.
  - Footer: deaths this session and whether you are inside the zone's XP band.
- **"League → reward" row**: in campaign zones whose league mechanic gives a guaranteed reward, the panel
  shows a fixed row with its icon and the reward in English (see section 6).
- **Pop-up notifications**:
  - on **level up**: new gem, time to change a base, a new build stage starts (and the mascot jumps with
    the **GOD** sign);
  - when you **go back to town** after levelling up: which build bases you still need to check at vendors;
  - on **death**, plus your own `[evento subida]` / `[evento muerte]` notes.
- **Hides when you open the in-game shop** (`M`) and comes back when you close it (section 3).
- **Regex button** (`.*` next to the panel): click copies a vendor/stash search regex; right-click to
  choose another.
- **Mascot** (Hooded or Rogue), **transparency**, **scaling** for big screens, **Spanish / English**,
  first-run **wizard**, **start/close with the game**, "Jugar PoE2 + Hooded Helper" shortcut, data
  **updater** from GitHub, **new version notice** for the program (section 9) and a **Create diagnostics**
  button.

## 2. Installation

1. Unzip the `HoodedHelper` folder anywhere **except `Program Files`**
   (e.g. `C:\Games\HoodedHelper` or `Documents`). The program writes to its own folder
   (`config.ini`, `builds\`, `estado\`...) and Windows does not allow that in `Program Files`.
2. Open **`HoodedHelper.exe`**. If you prefer the script, install **AutoHotkey v2.0.x** from
   <https://www.autohotkey.com> (v1.1 will not work) and open **`HoodedHelper.ahk`**.
3. The **wizard** guides you through: Client.txt, panel and pop-up position, size, a test pop-up and the
   build. Its icon appears in the system tray (next to the clock).
4. In PoE2: *Options > Graphics > Display mode* = **Windowed Fullscreen** (borderless window).
   In exclusive fullscreen the overlay is not drawn on top of the game.
5. **Do not run PoE2 or Steam as administrator.** If you do, Windows blocks the hotkeys of a normal
   program and you would also have to run Hooded Helper as administrator.

Start with Windows and close with the game: *Settings → More → Startup*.

### Where Client.txt is

The program looks for it automatically, in this order:

1. The path in `config.ini` (`rutaLog`), if it is not empty.
2. The game folder, if PoE2 is running.
3. Your Steam libraries (including other drives).
4. Default paths, e.g.:
   - Steam: `C:\Program Files (x86)\Steam\steamapps\common\Path of Exile 2\logs\Client.txt`
   - GGG client: `C:\Program Files (x86)\Grinding Gear Games\Path of Exile 2\logs\Client.txt`

If it cannot find it, set it by hand:

- **Settings** (`Ctrl+F4` > *Settings* tab): **Browse…** (*Buscar…*), pick `Client.txt` and click
  **Save settings** (*Guardar ajustes*).
- Or in `config.ini`, with the program closed:
  ```ini
  [general]
  rutaLog=D:\SteamLibrary\steamapps\common\Path of Exile 2\logs\Client.txt
  ```
  Tip: in Steam, right-click PoE2 > *Manage* > *Browse local files* > `logs` folder.

## 3. Hotkeys

| Hotkey | What it does |
|---|---|
| `F2` | Show / hide the overlay |
| `Ctrl+F2` | Interactive mode (gold border): drag the panel and the visible pop-ups, a **Trade** button on each base, and click a key passive to see the tree minimap. Press again to exit |
| `F3` | Show the latest pop-ups again |
| `Ctrl+F4` | Settings and notes window |
| `Ctrl+F5` | Open the build's next base on the trade site (Instant Buyout) |
| `Ctrl+Alt+PgUp` / `Ctrl+Alt+PgDn` | Panel and pop-ups more opaque / more transparent (5 % steps) |

- **Hotkeys only work when PoE2 or one of the program's windows is in the foreground.** In your browser
  or IDE, `F2`/`F3` keep doing whatever they normally do.
- Outside interactive mode, the overlay lets clicks pass through to the game.
- Change them in *Settings → Hotkeys* (*Atajos*: click the box and press the combination; `Del` = no
  hotkey) or in `config.ini` (`[atajos]`, AHK syntax: `^` Ctrl, `!` Alt, `+` Shift, `#` Win).
- **Tray icon menu** (right-click): show/hide, move mode, **Place the alerts…**, show pop-ups again,
  search trade, settings and notes, **Import build…**, create shortcut, reload, open folder, create
  diagnostics and exit. Useful if a hotkey clashes with another program.

### Hide when the shop opens

When you press `M` in the game (the shop) the overlay hides so it does not cover anything. It comes back
when you press `M` again, `Esc`, or change zone. While you are typing in chat (`Enter`) it is ignored.
Change the keys in *Settings → Hotkeys → Hide when opening* (*Atajos → Ocultar al abrir*): a
comma-separated list (empty = never hide). These keys are **only listened to** while the game is in
front: the game still receives them and the program sends nothing to it.

### Transparency
- *Settings → Settings → Transparency*: opacity of the **panel** and of the **pop-ups**, set separately
  (20-100 %), with live preview.
- **Auto-dim** (on by default): if nothing happens for 20 s, the panel fades to 35 %; it comes back when
  you level up, die or press `Ctrl+F2`.
- By default the overlay is only visible while PoE2 is in the foreground. If you want it always visible
  (e.g. on a second monitor), set `soloConJuego=0` under `[general]` in `config.ini`.

## 4. Pop-ups: placing and tuning them

The wizard sets a starting position; afterwards everything is in **Settings → Alerts** (*Avisos*):

- **Place alerts…** (*Colocar avisos…*; also *Place the alerts…* in the tray menu): a ghost pop-up
  appears; drag it where you want and press **Enter** (or right-click) to accept, **Esc** to cancel.
- **Quick positions**: top right, top centre, right centre, bottom right (stacks upwards) and left.
- **Width** (260-460 px), **max visible** at once (1-6), **direction** (downwards / upwards),
  **duration** (8 s by default) and **duration of important ones** (15 s).
- In interactive mode (`Ctrl+F2`) you can also drag the pop-ups currently on screen.
- The **Show pop-ups** box turns them off completely (`F3` still shows the latest ones).

## 5. Builds

Everything the panel shows comes from a **JSON** file (format v1) in the `builds\` folder.

**Create a build with AI** from a Path of Building code, a link (pobb.in, poe.ninja, maxroll...) or a
guide: follow [`builds/HOW_TO_CREATE_A_BUILD.md`](builds/HOW_TO_CREATE_A_BUILD.md) (Spanish:
[`builds/COMO_CREAR_UNA_BUILD.md`](builds/COMO_CREAR_UNA_BUILD.md)). In short: paste the whole guide into
an AI chat, add your PoB code or link, and it returns the JSON.

**Import**: *Settings → Build → Import build…* (or *Import build…* in the tray menu).
1. Paste the AI's answer (with or without the chat's ```) or open a `.json` with **Open .json…**.
2. It is validated as you go: errors show their path (e.g. `tramos[2].gemas[0].habilidad: falta`) and a
   click takes you to the line. If you paste a PoB code, a link or an old `.txt` build, it tells you to
   run it through the AI first.
3. **Review and import…** opens the **preview** with everything in it: gems, bases, passives and tips for
   each stage, and the final gear. **Import** saves it as `builds\<Name>.json` and activates it.

**Choosing a build**: in *Settings → Build* you pick the active build and see its **summary card** (name,
class and ascendancy, author, game version, source with link; in red if it has errors) and its
**Preview**. With **Pick one automatically for my character** (on by default) the build whose ascendancy,
or otherwise class, matches your character is activated. If you edit the active `.json`, it reloads by itself.

**From a Mobalytics guide**: save the guide's page with **Ctrl+S** and run it through
`python tools\mobalytics_a_json.py guide.html` (in the GitHub repository; needs Python 3). It puts the
build in `builds\` and marks anything doubtful with `[?]`: review it before using it. Details in
[`builds/HOW_TO_CREATE_A_BUILD.md`](builds/HOW_TO_CREATE_A_BUILD.md#from-a-mobalytics-guide).

**Check by hand**: `python tools\validar_build.py builds\<Name>.json` (in the GitHub repository; needs
Python 3.8). It is a bit stricter than the program.

**Key passives with automatic check**: the program reads from the log the passives you allocate (and
unallocate). In *KEY PASSIVES* the ones already taken show a green ✓ and are dimmed, and the pending ones
come first; when you take one you get the pop-up "Key passive done: X". It is saved per character in
`estado\pasivas_<character>.txt`. Note: it compares by the English name; with the Spanish client the log
may bring the translated name and it will not be ticked.

**Passive tree minimap**: rest the mouse for half a second on a *KEY PASSIVE* name and a small window
opens with the node, the path from your class's start and "N points from the start"; it closes when you
move the mouse away (it does not open while a mouse button is held or while the panel is dimmed; turn it off
in Settings → Build). Clicking works too: in interactive mode (`Ctrl+F2`) the names turn gold and a click
keeps it open until another click or leaving interactive mode. It is our own drawing made from
`data/arbol_pasivas.json` (Path of Building's 1.0.0 tree; changes arrive on their own with the
updater). Ascendancy nodes have no minimap.

**Included builds:**
- `Shadow_Daggers_League_Starter.json`: dagger Shadow for 1.0, based on the guide
  **"The ULTIMATE Shadow Levelling Build"** by **GuyThatDies** on Mobalytics
  (<https://mobalytics.gg/poe-2/builds/shadow-daggers-league-starter>). All credit to him.
  Remade with the 10 Dec version of the guide: Assassin, notables and where each gem and support drops.
  It is **theoretical**: written before 1.0 came out and not tested in game. Its texts are in Spanish.
- `Ejemplo_Monk_Invoker.json`: format example (Ice Strike Invoker, 0.5); not taken from a real PoB.

## 6. League mechanic: "League → reward"

In the campaign, each zone may give a **guaranteed** reward (once per zone) for completing its league
mechanic. If the zone you are in has one, the panel shows a fixed "League → reward" row with the icon and
the reward in English, as it appears in the game and on the trade site (Exalted Orb, Uncut Skill Gem,
Regal Orb...). It is not shown in town.

The data is in `data/mecanica_liga.txt` and comes from Mobalytics' **0.4** table
(*League Mechanic Reward Cheat Sheet*). **1.0 changes the mechanic**, so it may not match: once there is
new data it will be published and reach you through the updater (section 9).

## 7. My notes (`mis_notas.txt`)

Your notes appear in the panel's NOTES section **before the build's tips** (max. 3 in total, in purple
with the label TU NOTA). Edit them in `Ctrl+F4` > *My notes* (**Save and reload** button) or with any
editor, saving as **UTF-8**; when you save, the program reloads by itself. `mis_notas_en.txt` is a
template with English explanations: copy its content into `mis_notas.txt` (the only file it reads).

> **The format is not translated.** Headers and prefixes are keywords the program parses, so they stay in
> Spanish exactly as shown, even with the English interface. The note text can be in any language.

**Headers** (in square brackets; the block lasts until the next header):

| Header | Active when... |
|---|---|
| `[nivel 1-10]` / `[nivel 33]` / `[nivel 40+]` | your level is in the range (inclusive) |
| `[clase Monk]` | base class or ascendancy, **in English** (also with the Spanish client) |
| `[zona G2_8]` / `[acto 2]` | you are in that zone (ID from `data/zonas.txt`; the *Status* tab shows the current one) or act |
| `[siempre]` | always |
| `[evento subida]` | pop-up on level up |
| `[evento muerte]` | pop-up on death |

They can be combined in one header: `[clase Monk nivel 1-20]`, `[evento subida nivel 31]`.

**Lines** (one note per line, max. ~110 characters):

```
HAZ: what to do
COMPRA: what to buy or craft
VIGILA: what to watch out for
INFO: useful fact
!VIGILA: with "!" in front = important (highlighted)
# comment
```

**Example:**

```
[siempre]
INFO: Goal: reach maps with 75% resists and 2000 life.

[clase Invoker nivel 30+]
COMPRA: Quarterstaff with +level to melee skills every act.

[evento subida nivel 31]
!COMPRA: You can now level gems to 9: Uncut Skill Gem on your main skill.

[evento muerte]
VIGILA: Resists capped? Check flasks before going back in.
```

Lines that do not follow the format are ignored (they do not break anything).

## 8. Can I get banned?

Honest summary: the program does the same as widely used tools such as **Exile-UI** or
**Exiled Exchange 2**: it reads the log file that the game itself writes to your disk.

**What it does:**
- Opens `Client.txt` **read-only** and shared (the game keeps writing to it normally).
- Looks in the registry and the process list for **where** the game is installed (just the path).
- Shows its own windows on top of the game and opens trade links in your browser.
- While the game is in front it **listens** to `M` (or the keys you set in *Hide when opening*), `Enter`
  and `Esc` to know whether you open the shop or the chat. **It does not block them**: the game receives
  them as usual.

**What it does NOT do:**
- It does not read or write the game's memory.
- It does not send keys, clicks or commands to the game (no macros, no chat, no `/hideout`).
- It does not read the screen or capture images. It does not touch the game's network traffic.
- It does not modify any game file.
- Its hotkeys (`F2`, `Ctrl+F4`...) **only control the program's own windows**.

GGG's third-party tool policy allows reading log files as long as the user is informed (that is what this
section is). Even so, **GGG never guarantees any third-party tool**: use it at your own risk. This program
is **not affiliated with or endorsed by Grinding Gear Games**.
Official policy: <https://www.pathofexile.com/developer/docs> (*Third-Party Policy*).

## 9. Updates and patch 1.0

- **Updater** (*Settings → More → Updates*; checks on start-up by default): downloads only **data** from
  GitHub (`data/`, `builds/`, `assets/`), never programs. Every file is checked with **SHA-256** before
  anything is touched, and a copy of what it replaces is kept in `backup\`. It never touches
  `config.ini`, `mis_notas.txt` or `estado\`. To turn it off completely, leave the URL empty in
  *Settings → More* (or `url=` under `[actualizacion]` in `config.ini`).
- **The program updates itself** (since 1.2): at start-up, with the game closed, it downloads the latest
  version from the official GitHub releases, verifies it with SHA-256, keeps a backup in `backup\` and
  reopens. Your `config.ini`, notes and builds are never touched; if anything fails, the previous version
  is restored. Change it in *Settings → More → Program*: **Auto** (default), **Notify** (only tells you
  and opens the release page) or **Off**. With an empty URL or start-up checks off, it connects nowhere.
- **Trade league**: with `liga=auto` (default) searches go to Standard until 1.0 is released
  (December 11) and to the new league afterwards. If the name does not match, type it in
  *Settings → More → Trade* (*Más → Comercio*) exactly as it appears on the trade site.
- New 1.0 zones the program does not know are logged in `zonas_desconocidas.txt`; they are used to fill
  in `data/zonas.txt` (town detection and league row).

## 10. Troubleshooting

**It does not detect the log / "Client.txt no encontrado" (not found)**
- Start PoE2 once (the file is created when the game starts) and check the path in `Ctrl+F4` > *Status*.
- Set it by hand (section 2). Careful with PoE1: its `Client.txt` is in `Path of Exile\logs`, without the "2".

**The overlay does not show on top of the game**
- Game in **Windowed Fullscreen**, not fullscreen. Press `F2` in case it is hidden.
- Did you press `M`? It is hidden for the shop: press `M` again or `Esc`.
- If you moved it off-screen (another monitor), use the panel position **Reset** button in *Settings → Settings*, or delete `panelX`/`panelY` in `config.ini` with the program closed.

**Pop-ups appear in the wrong place or cover something**
- *Settings → Alerts → Place alerts…* or a quick position (section 4).

**The panel says "NO BUILD"**
- Import one (section 5) or pick it in *Settings → Build*. With *Pick one automatically* the build's class
  or ascendancy must match your character's, and the program must have detected it already.

**The trade button finds nothing**
- Check the league (section 9). If the base is rare or the stats very demanding, remove filters on the site.

**Hotkeys do not work**
- PoE2 (or the overlay) has to be in the foreground.
- If PoE2 or Steam run as administrator, Hooded Helper must too (better: neither).
- Another program may be using the same key (Discord, OBS, GeForce/Radeon overlay): change it in
  *Settings → Hotkeys*.
- If you use the `.ahk`, check that you have AutoHotkey **v2** (with v1 the script will not even start).

**Level shows "?"**
- On start-up, the program rereads the end of the log (about 2 MB) to recover character and level. If
  your last level-up is older than that, it shows "?" **until you level up** (meanwhile the panel shows
  the build's first stage).

**Spanish client**
- It works: level-ups and zones are verified; Spanish class names are translated automatically.
  Deaths in ES are not verified yet: lines it does not understand are logged in `frases_desconocidas.txt`.

**Something is broken**
- *Settings → More → Create diagnostics to send*: creates a zip on your Desktop (no chat or whispers).

**Accented characters in `config.ini` look wrong**
- Edit it from *Settings*, or save it as "Unicode" / UTF-16. That is how the program saves it.

## 11. Folder structure

```
HoodedHelper/
  HoodedHelper.exe / .ahk   main program
  config.ini                settings: log path, hotkeys, opacity, pop-ups, build, language (created automatically)
  mis_notas.txt             YOUR notes (highest priority)
  mis_notas_en.txt          template for mis_notas.txt with English explanations
  LEEME.md / README_EN.md   readme (Spanish / this file)
  lib/                      the program's AHK modules
  data/
    comercio.txt            trade searches (categories, stat aliases, minimums, league)
    comercio_alias.md       list of valid stat aliases for build JSON files
    mecanica_liga.txt       guaranteed league mechanic reward per zone
    regex.txt               built-in expressions for the regex button
    gemas_soporte.txt       attribute of each support gem (support colours)
    arbol_pasivas.json      passive tree for the minimap
    zonas.txt               zone table: ID|act|name_en|name_es|level|notes
    tablas.ini              gem levels, XP band and other tables
    version.txt             data version (used by the updater)
  builds/                   *.json builds + HOW_TO_CREATE_A_BUILD.md / COMO_CREAR_UNA_BUILD.md
  assets/
    mascota/                mascot animations (encapuchado, picaro)
    iconos/                 league reward icons
  lang/                     interface texts (es / en)
  estado/                   the program's internal data, e.g. passives taken per character (created automatically)
  zonas_desconocidas.txt    created by the program: zones not in data/zonas.txt
  frases_desconocidas.txt   created by the program: unrecognised Spanish log lines
```

If you update the program by hand, keep `mis_notas.txt`, `config.ini`, `estado/` and your builds in `builds/`.

**Developers**: automated tests are in `tests\` in the GitHub repository
(`powershell -ExecutionPolicy Bypass -File tests\ejecutar_pruebas.ps1`; they run on a hidden desktop;
see [`tests/LEEME.md`](tests/LEEME.md), in Spanish).
