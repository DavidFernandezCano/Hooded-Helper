# Hooded Helper

Leveling overlay for **Path of Exile 2** (Windows 10/11, AutoHotkey v2). It reads the game log
(`Client.txt`) while you play and tells you what to do, what to buy and what to watch out for, based on
your level, your class and the zone you are in.

> **Language.** This is the English version of `LEEME.md`. Hooded Helper is adding a language setting in
> `config.ini`:
>
> ```ini
> [general]
> idioma=auto
> ```
>
> `auto` picks the language automatically, `es` forces Spanish and `en` forces English. Until then (and in
> older versions) the interface is in Spanish; the Spanish names of windows and buttons are shown in
> parentheses below. The tip file format (headers like `[nivel 1-10]` and the `HAZ:` / `COMPRA:` /
> `VIGILA:` / `INFO:` prefixes) stays in Spanish whatever language you choose; see section 4.

## 1. What it does

- **Reads `Client.txt` live** (read-only): level, class/ascendancy, zone, area level, deaths and
  permanent rewards received.
- **Act checklist**: permanent rewards (resistances, spirit, life, passive skill books,
  ascendancy...). They tick themselves when the log confirms them; the ones that leave no trace are ticked
  by hand. Progress is saved per character in `estado\<character>.ini`.
- **Pop-up notifications** when you enter a zone, level up and die (they close on their own).
- **"NOW" block** (*AHORA*): DO / BUY / WATCH / INFO tips (*HAZ / COMPRA / VIGILA / INFO*), filtered by
  level, class, act and zone.
- **Status line**: deaths, resistance penalty, next gem level, and whether you are outside the zone's
  XP band.
- **Your notes** (`mis_notas.txt`): same format as the tips, always shown first (label "TU NOTA").

### More features
- **Builds** (`builds\`): build-specific tips, generated with any AI from a Path of Building code (see `builds\HOW_TO_CREATE_A_BUILD.md`) and imported in *Settings → Build → Import build…*.
- **Trade** (`Ctrl+F5`): opens the trade search for the current BUY tip in your browser, always Instant Buyout.
- **Regex button** (`.*` above the panel): click copies a vendor/stash search regex; right-click to choose.
- **Vendor reminder** when you go back to town after levelling up.
- **Mascot** (Hooded or Rogue, in *Settings*): blue/purple fire on important alerts, big jump with a GOD sign on level up.
- Spanish / English, scaling for big screens, first-run wizard, start/close with the game, "Play PoE2 + Hooded Helper" shortcut, automatic tip updates from GitHub and a **Create diagnostics** button (zip without chat).

## 2. Installation

1. Install **AutoHotkey v2.0.x** from <https://www.autohotkey.com> ("Download v2.0" button). v1.1 will not work.
2. Unzip the `HoodedHelper` folder anywhere **except `Program Files`**
   (e.g. `C:\Games\HoodedHelper` or `Documents`). The program writes to its own folder
   (`config.ini`, `estado\`, `zonas_desconocidas.txt`...) and Windows does not allow that in `Program Files`.
3. Double-click **`HoodedHelper.ahk`**. Its icon appears in the system tray (next to the clock).
4. In PoE2: *Options > Graphics > Display mode* = **Windowed Fullscreen** (borderless window).
   In exclusive fullscreen the overlay is not drawn on top of the game.
5. **Do not run PoE2 or Steam as administrator.** If you do, Windows blocks the hotkeys of a normal
   program and you would also have to run the script as administrator (right-click >
   *Run as administrator*). The recommended setup is that neither runs as administrator.

To start it with Windows: `Win+R` > `shell:startup` and put a shortcut to `HoodedHelper.ahk` there.

### Where Client.txt is

The program looks for it automatically, in this order:

1. The path in `config.ini` (`rutaLog`), if it is not empty.
2. The game folder, if PoE2 is running (path of the process executable).
3. Your Steam libraries (Windows registry + `libraryfolders.vdf`), including other drives.
4. Default paths, e.g.:
   - Steam: `C:\Program Files (x86)\Steam\steamapps\common\Path of Exile 2\logs\Client.txt`
   - GGG client: `C:\Program Files (x86)\Grinding Gear Games\Path of Exile 2\logs\Client.txt`

If it cannot find it, set it by hand:

- **Settings** (`Ctrl+F4` > *Settings* / *Ajustes* tab): **Browse…** (*Buscar…*) button, pick
  `Client.txt` and click **Save settings** (*Guardar ajustes*).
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
| `Ctrl+F2` | Move/edit mode: drag the panel by its header and tick/untick boxes (gold border). Press again to exit |
| `F3` | Show the latest notifications again |
| `Ctrl+F4` | Settings and notes window |
| `Ctrl+F3` | View another act's checklist (goes back to the current act by itself when you change act) |
| `Ctrl+Alt+PgUp` / `Ctrl+Alt+PgDn` | Panel and notifications more opaque / more transparent (5 % steps) |

### Transparency
- In *Settings* > *Transparency* (*Ajustes* > *Transparencia*): opacity of the **panel** and of the
  **notifications**, set separately (20-100 %), with live preview.
- **Auto-dim** (on by default): if nothing happens for 20 s, the panel fades to 35 %;
  it comes back when you change zone, level up, get a reward or press `Ctrl+F2`.
- By default the overlay is only visible while PoE2 is in the foreground. If you want it always visible
  (e.g. on a second monitor), set `soloConJuego=0` under `[general]` in `config.ini`.

- **Hotkeys only work when PoE2 or one of the program's windows is in the foreground.** In your browser
  or IDE, `F2`/`F3` keep doing whatever they normally do.
- Outside move mode, the overlay lets clicks pass through to the game (it does not get in the way).
- Change them in *Settings* or in `config.ini` (`[atajos]`, AHK syntax: `^` Ctrl, `!` Alt, `+` Shift, `#` Win).
- **Tray icon menu** (right-click): show/hide, settings and notes, open the folder,
  reload and exit. Useful if a hotkey clashes with another program.

## 4. My notes (`mis_notas.txt`)

Edit them in `Ctrl+F4` > *My notes* (*Mis notas*) (**Save and reload** / *Guardar y recargar* button) or
with any editor (VS Code, Notepad++...), saving as **UTF-8**. When you save, the program **reloads by
itself** within a few seconds. Your notes take priority over the general tips.

An English-commented template is included as `mis_notas_en.txt`: copy its content into `mis_notas.txt`
(the program only reads `mis_notas.txt`).

> **Note: the format is not translated.** Headers (`[nivel ...]`, `[zona ...]`, `[acto ...]`,
> `[clase ...]`, `[siempre]`, `[evento ...]`) and prefixes (`HAZ:`, `COMPRA:`, `VIGILA:`, `INFO:`) are
> keywords the program parses, so they must be written in Spanish exactly as shown, even with
> `idioma=en`. The tip text after the prefix can be in any language.

**Headers** (in square brackets; the block lasts until the next header):

| Header | Active when... |
|---|---|
| `[nivel 1-10]` / `[nivel 33]` / `[nivel 40+]` | your level is in the range (inclusive) (*nivel* = level) |
| `[zona G1_2]` / `[zona G2_4_1, G2_4_2]` | you are in that zone (ID, case-insensitive) (*zona* = zone) |
| `[acto 2]` / `[acto I1]` | the current zone belongs to that act (1-6, interludes I1-I3) (*acto* = act) |
| `[clase Monk]` | base class or ascendancy, **in English** (also with the Spanish client) (*clase* = class) |
| `[siempre]` | always (*siempre* = always) |
| `[evento subida]` | pop-up notification on level up (*evento* = event, *subida* = level up) |
| `[evento muerte]` | pop-up notification on death (*muerte* = death) |
| `[evento zona G1_2]` | pop-up notification when entering that zone (`[evento zona]` alone = every zone) |

They can be combined in the same header: `[clase Monk nivel 1-20]`, `[acto 2 nivel 25-30]`,
`[evento subida nivel 31]`.

**Lines** (one per tip, max. ~110 characters so it fits in 2 lines):

```
HAZ: what to do
COMPRA: what to buy or craft
VIGILA: what to watch out for
INFO: useful fact
!VIGILA: with "!" in front = important (highlighted and may show as a notification)
# comment
```

**Full example:**

```
# My notes — DavidMonk
[siempre]
INFO: Goal: reach maps with 75% resists and 2000 life.

[nivel 1-12]
HAZ: Falling Thunder + Tempest Flurry; Killing Palm on bosses.

[clase Invoker nivel 30+]
COMPRA: Quarterstaff with +level to melee skills every act (Instant Buyout).

[acto 2]
!VIGILA: Lightning resist for Jamanra; carry a spare ring.

[zona G2_6]
HAZ: Place both relics on the altar before moving on.

[evento subida nivel 31]
!COMPRA: You can now level gems to 9: Uncut Skill Gem on your main skill.

[evento muerte]
VIGILA: Resists capped? Check the act penalty.

[evento zona G1_15]
!HAZ: Count Geonor: cold. Equip the Sapphire Ring before going in.
```

Lines that do not follow the format are ignored (they do not break anything). **Zone IDs** are in
`data/zonas.txt` (first column: `G1_2|1|Clearfell|Sierraclara|...`). The *Status* (*Estado*) tab in
Settings shows the ID of the zone you are in right now.

## 5. Can I get banned?

Honest summary: the program does the same as widely used tools such as **Exile-UI** or
**Exiled Exchange 2**: it reads the log file that the game itself writes to your disk.

**What it does:**
- Opens `Client.txt` **read-only** and shared (the game keeps writing to it normally).
- Looks in the registry and the process list for **where** the game is installed (just the path).
- Shows its own windows on top of the game and opens links in your browser.

**What it does NOT do:**
- It does not read or write the game's memory.
- It does not send keys, clicks or commands to the game (no macros, no chat, no `/hideout`).
- It does not read the screen or capture images. It does not touch the game's network traffic.
- It does not modify any game file.
- The hotkeys **only affect the program's own windows**.

GGG's third-party tool policy allows reading log files as long as the user is informed
(that is what this section is). Even so, **GGG never guarantees any third-party tool**:
use it at your own risk. This program is **not affiliated with or endorsed by Grinding Gear Games**.
Official policy: <https://www.pathofexile.com/developer/docs> (*Third-Party Policy* section).

## 6. Patch 1.0 (December 11)

The data was written for 0.5.5. With 1.0 (acts 5 and 6, Interludes removed, Duelist and
Shadow, new passive tree):

- **Acts 5-6 and the new classes** (Duelist, Shadow and their ascendancies) **have no zone tips yet**
  nor rewards in the checklist. The general level-based tips still work.
- Tips marked `[0.5]` (Interludes) will stop applying; tips marked `[?]` are uncertain data.
- The program records what it does not recognise, so it can be filled in later:
  - `zonas_desconocidas.txt`: `ID|area_level|on_screen_name|date` for each new zone.
  - `frases_desconocidas.txt`: log lines **in Spanish** that mention your character and that it does not
    understand (death, bonuses... not yet verified in ES). They are used to fix the patterns.

**Adding a zone** to `data/zonas.txt` (UTF-8, `|` separator):

```
ID|acto|nombre_en|nombre_es|nivel_area_aprox|notas
G5_1|5|<English name>|<Spanish name>|66|
```

(Columns: ID, act, English name, Spanish name, approximate area level, notes.) Copy the ID and level from
`zonas_desconocidas.txt`; the Spanish name can be left empty. Then add its tips to `mis_notas.txt`
(`[zona G5_1]`) or to a new file, e.g. `consejos/acto5.txt` (every `.txt` in `consejos/` is loaded).
Restart the program after changing anything in `data/`.

## 7. Troubleshooting

**It does not detect the log / "Client.txt no encontrado" (not found)**
- Start PoE2 once (the file is created when the game starts) and check the path in `Ctrl+F4` > *Status*.
- Set it by hand (section 2). Careful with PoE1: its `Client.txt` is in `Path of Exile\logs`, without the "2".

**The overlay does not show on top of the game**
- Game in **Windowed Fullscreen**, not fullscreen. Press `F2` in case it is hidden.
- If you moved it off-screen (another monitor), delete `panelX`/`panelY` in `config.ini`
  with the program closed: it goes back to the automatic position.

**Hotkeys do not work**
- PoE2 (or the overlay) has to be in the foreground.
- If PoE2 or Steam run as administrator, the script must too (better: neither).
- Another program may be using the same key (Discord, OBS, GeForce/Radeon overlay): change it in *Settings*.
- Check that you have AutoHotkey **v2** (with v1 the script will not even start).

**Spanish client**
- It works: level-ups and zones are verified; Spanish class names are translated to English
  automatically for the `[clase ...]` headers.
- Death, permanent bonuses and passive points in ES are **not verified yet**: if a reward does not
  tick itself, tick it with `Ctrl+F2` and check `frases_desconocidas.txt`.

**Level shows "?"**
- On start-up, the program rereads the end of the log (about 2 MB) to recover character and level. If
  your last level-up is older than that, it shows "?" **until you level up**. Zone and act tips still
  work; changing zone updates the zone immediately.

**A reward was ticked wrongly or does not tick**
- `Ctrl+F2` and click the box. Manual ticks are respected.

**Accented characters in `config.ini` look wrong**
- Edit it from *Settings*, or save it as "Unicode" / UTF-16. That is how the program saves it.

## 8. Folder structure

```
HoodedHelper/
  HoodedHelper.ahk         main program (double-click here)
  config.ini                settings: log path, hotkeys, opacity, notifications, positions, language (created automatically)
  mis_notas.txt             YOUR tips (highest priority)
  mis_notas_en.txt          template for mis_notas.txt with English explanations
  LEEME.md                  readme in Spanish
  README_EN.md              this file
  lib/                      AHK modules (LogTail, LogParser, GamePaths, GameState, Tips,
                            Rewards, Config, ChecklistPanel, Toasts, SettingsWindow)
  data/
    zonas.txt               zone table: ID|act|name_en|name_es|level|notes
    recompensas.txt         checklist of permanent rewards per act
    tablas.ini              gem levels, boots, flasks, resistance penalty, XP band
  builds/                   build tip files (see builds/HOW_TO_CREATE_A_BUILD.md)
  consejos/                 general tips (actoN, interludes, classes, general_niveles, endgame_y_1.0)
  estado/                   checklist progress per character (<character>.ini)
  zonas_desconocidas.txt    created by the program: zones not in data/zonas.txt
  frases_desconocidas.txt   created by the program: unrecognised Spanish log lines
```

If you update the program, keep `mis_notas.txt`, `config.ini` and `estado/`.
