# Hooded Helper

Overlay de leveling para **Path of Exile 2** (Windows 10/11, AutoHotkey v2). Lee el log del juego
(`Client.txt`) mientras juegas y te dice qué hacer, qué comprar y qué vigilar según tu nivel, tu clase
y la zona en la que estás.

## 1. Qué hace

- **Lee `Client.txt` en vivo** (solo lectura): nivel, clase/ascendencia, zona, nivel de área, muertes
  y recompensas permanentes recibidas.
- **Checklist del acto**: recompensas permanentes (resistencias, espíritu, vida, libros de pasivas,
  ascendencia...). Se marcan solas cuando el log lo confirma; las que no dejan rastro se marcan a mano.
  El progreso se guarda por personaje en `estado\<personaje>.ini`.
- **Avisos emergentes** al entrar en una zona, al subir de nivel y al morir (se cierran solos).
- **Bloque "AHORA"**: consejos HAZ / COMPRA / VIGILA / INFO filtrados por nivel, clase, acto y zona.
- **Línea de estado**: muertes, penalización de resistencias, próximo nivel de gema, si estás fuera de
  la banda de XP de la zona.
- **Tus notas** (`mis_notas.txt`): mismo formato que los consejos, salen siempre primero (etiqueta "TU NOTA").
- **Builds** (`builds\`): consejos de una build concreta; créalos con cualquier IA desde un código de
  Path of Building (guía en `builds\COMO_CREAR_UNA_BUILD.md`) e impórtalos en *Ajustes → Build → Importar build…*.
- **Comercio** (`Ctrl+F5`): abre en el navegador la búsqueda del consejo de COMPRA actual, siempre con Instant Buyout.
- **Botón de regex** (`.*` sobre el panel): clic = copia la expresión para buscar en vendedores/alijo; clic derecho = elegir.
- **Aviso de vendedores** al volver a la ciudad si has subido de nivel desde la última visita.
- **Mascota** (Encapuchado o Pícaro, en *Ajustes*): fuego al llegar un aviso importante, salto con cartel GOD al subir de nivel.
- **Idioma** español / inglés, **escala** para pantallas grandes, **asistente** de primer arranque, **arranque y cierre con
  el juego**, acceso directo «Jugar PoE2 + Hooded Helper», **actualización automática** de consejos desde GitHub y
  botón **Crear diagnóstico** (zip sin chat para enviar si algo falla).

## 2. Instalación

1. Instala **AutoHotkey v2.0.x** desde <https://www.autohotkey.com> (botón "Download v2.0"). La v1.1 no vale.
2. Descomprime la carpeta `HoodedHelper` donde quieras **que no sea `Program Files`**
   (p. ej. `C:\Juegos\HoodedHelper` o `Documentos`). El programa escribe en su carpeta
   (`config.ini`, `estado\`, `zonas_desconocidas.txt`...) y en `Program Files` Windows no le deja.
3. Doble clic en **`HoodedHelper.ahk`**. Aparece el icono en la bandeja del sistema (junto al reloj).
4. En PoE2: *Opciones > Gráficos > Modo de pantalla* = **Ventana sin bordes** (*Windowed Fullscreen*).
   En pantalla completa exclusiva el overlay no se ve encima del juego.
5. **No ejecutes PoE2 ni Steam como administrador.** Si lo haces, Windows bloquea los atajos de un
   programa normal y tendrías que ejecutar también el script como administrador (clic derecho >
   *Ejecutar como administrador*). Lo recomendable es que ninguno de los dos lo sea.

Para que arranque con Windows: `Win+R` > `shell:startup` y pon ahí un acceso directo a `HoodedHelper.ahk`.

### Dónde está Client.txt

El programa lo busca solo, en este orden:

1. La ruta de `config.ini` (`rutaLog`), si no está vacía.
2. La carpeta del juego si PoE2 está abierto (ruta del ejecutable del proceso).
3. Tus bibliotecas de Steam (registro de Windows + `libraryfolders.vdf`), también en otros discos.
4. Rutas por defecto, p. ej.:
   - Steam: `C:\Program Files (x86)\Steam\steamapps\common\Path of Exile 2\logs\Client.txt`
   - Cliente de GGG: `C:\Program Files (x86)\Grinding Gear Games\Path of Exile 2\logs\Client.txt`

Si no lo encuentra, ponlo a mano:

- **Ajustes** (`Ctrl+F4` > pestaña *Ajustes*): botón **Buscar…**, eliges `Client.txt` y **Guardar ajustes**.
- O en `config.ini`, con el programa cerrado:
  ```ini
  [general]
  rutaLog=D:\SteamLibrary\steamapps\common\Path of Exile 2\logs\Client.txt
  ```
  Truco: en Steam, clic derecho en PoE2 > *Administrar* > *Ver archivos locales* > carpeta `logs`.

## 3. Atajos

| Atajo | Qué hace |
|---|---|
| `F2` | Mostrar / ocultar el overlay |
| `Ctrl+F2` | Modo mover/editar: arrastrar el panel por la cabecera y marcar/desmarcar casillas (borde dorado). Vuelve a pulsar para salir |
| `F3` | Volver a ver los últimos avisos |
| `Ctrl+F4` | Ventana de ajustes y notas |
| `Ctrl+F5` | Buscar en el comercio (Instant Buyout) el consejo de COMPRA actual |
| `Ctrl+F3` | Ver la checklist de otro acto (vuelve sola al acto actual al cambiar de acto) |
| `Ctrl+Alt+RePág` / `Ctrl+Alt+AvPág` | Panel y avisos más opacos / más transparentes (pasos de 5 %) |

### Transparencia
- En *Ajustes* > *Transparencia*: opacidad del **panel** y de los **avisos** por separado (20-100 %),
  con vista previa en vivo.
- **Atenuado automático** (activado por defecto): si en 20 s no pasa nada, el panel se apaga al 35 %;
  vuelve a verse al cambiar de zona, subir de nivel, conseguir una recompensa o pulsar `Ctrl+F2`.
- Por defecto el overlay solo se ve con PoE2 en primer plano. Si lo quieres siempre visible (p. ej. en
  un segundo monitor), pon `soloConJuego=0` en `[general]` de `config.ini`.

- **Solo funcionan con PoE2 o una ventana del programa en primer plano.** En el navegador o en tu
  IDE, `F2`/`F3` siguen haciendo lo de siempre.
- Fuera del modo mover, el overlay deja pasar los clics al juego (no estorba).
- Se cambian en *Ajustes* o en `config.ini` (`[atajos]`, sintaxis AHK: `^` Ctrl, `!` Alt, `+` Mayús, `#` Win).
- **Menú del icono de la bandeja** (clic derecho): mostrar/ocultar, ajustes y notas, abrir la carpeta,
  recargar y salir. Útil si un atajo choca con otro programa.

## 4. Mis notas (`mis_notas.txt`)

Se editan en `Ctrl+F4` > *Mis notas* (botón **Guardar y recargar**) o con cualquier editor (VS Code,
Notepad++...) guardando en **UTF-8**. Al guardar, el programa **recarga solo** en unos segundos.
Tus notas tienen prioridad sobre los consejos generales.

**Cabeceras** (entre corchetes; el bloque vale hasta la siguiente cabecera):

| Cabecera | Activa cuando... |
|---|---|
| `[nivel 1-10]` / `[nivel 33]` / `[nivel 40+]` | tu nivel está en el rango (incluido) |
| `[zona G1_2]` / `[zona G2_4_1, G2_4_2]` | estás en esa zona (ID, sin distinguir mayúsculas) |
| `[acto 2]` / `[acto I1]` | la zona actual es de ese acto (1-6, interludios I1-I3) |
| `[clase Monk]` | clase base o ascendencia, **en inglés** (también con cliente en español) |
| `[siempre]` | siempre |
| `[evento subida]` | aviso emergente al subir de nivel |
| `[evento muerte]` | aviso emergente al morir |
| `[evento zona G1_2]` | aviso emergente al entrar en esa zona (`[evento zona]` solo = en cada zona) |

Se combinan en la misma cabecera: `[clase Monk nivel 1-20]`, `[acto 2 nivel 25-30]`,
`[evento subida nivel 31]`.

**Líneas** (una por consejo, máx. ~110 caracteres para que quepa en 2 líneas):

```
HAZ: qué hacer
COMPRA: qué comprar o craftear
VIGILA: de qué estar pendiente
INFO: dato útil
!VIGILA: con "!" delante = importante (se resalta y puede salir como aviso)
# comentario
```

**Ejemplo completo:**

```
# Mis notas — DavidMonk
[siempre]
INFO: Objetivo: llegar a mapas con resist al 75% y 2000 de vida.

[nivel 1-12]
HAZ: Falling Thunder + Tempest Flurry; Killing Palm en jefes.

[clase Invoker nivel 30+]
COMPRA: Quarterstaff con +nivel a skills de melee en cada acto (Instant Buyout).

[acto 2]
!VIGILA: Resist rayo para Jamanra; lleva un anillo de repuesto.

[zona G2_6]
HAZ: Pon las dos reliquias en el altar antes de seguir.

[evento subida nivel 31]
!COMPRA: Ya puedes subir gemas a nivel 9: Uncut Skill Gem en la principal.

[evento muerte]
VIGILA: ¿Resistencias al tope? Mira la penalización del acto.

[evento zona G1_15]
!HAZ: Count Geonor: frío. Equipa el Sapphire Ring antes de entrar.
```

Las líneas que no siguen el formato se ignoran (no rompen nada). Los **IDs de zona** están en
`data/zonas.txt` (primera columna: `G1_2|1|Clearfell|Sierraclara|...`). La pestaña *Estado* de
Ajustes muestra el ID de la zona en la que estás ahora.

## 5. ¿Me pueden banear?

Resumen honesto: el programa hace lo mismo que herramientas muy usadas como **Exile-UI** o
**Exiled Exchange 2**: leer el archivo de log que el propio juego escribe en tu disco.

**Qué hace:**
- Abre `Client.txt` en **solo lectura** y compartido (el juego sigue escribiendo con normalidad).
- Busca en el registro y en la lista de procesos **dónde** está instalado el juego (solo la ruta).
- Muestra sus propias ventanas encima del juego y abre enlaces en tu navegador.

**Qué NO hace:**
- No lee ni escribe la memoria del juego.
- No envía teclas, clics ni comandos al juego (ni macros, ni chat, ni `/hideout`).
- No lee la pantalla ni captura imágenes. No toca la red del juego.
- No modifica ningún archivo del juego.
- Los atajos **solo afectan a las ventanas del programa**.

La política de herramientas de terceros de GGG permite leer los archivos de log siempre que se informe
al usuario (eso es esta sección). Aun así, **GGG nunca garantiza ninguna herramienta de terceros**:
úsala bajo tu responsabilidad. Este programa **no está afiliado ni respaldado por Grinding Gear Games**.
Política oficial: <https://www.pathofexile.com/developer/docs> (sección de políticas de terceros /
*Third-Party Policy*).

## 6. Parche 1.0 (11 de diciembre)

Los datos se escribieron con la 0.5.5. Con la 1.0 (actos 5 y 6, adiós a los Interludios, Duelist y
Shadow, árbol nuevo):

- **Actos 5-6 y clases nuevas** (Duelist, Shadow y sus ascendencias) **aún no tienen consejos de zona**
  ni recompensas en la checklist. Los consejos generales por nivel siguen funcionando.
- Los consejos marcados `[0.5]` (Interludios) dejarán de aplicar; los `[?]` son datos dudosos.
- El programa apunta solo lo que no conoce, para completarlo después:
  - `zonas_desconocidas.txt`: `ID|nivel_área|nombre_en_pantalla|fecha` de cada zona nueva.
  - `frases_desconocidas.txt`: frases del log **en español** que mencionan a tu personaje y no
    entiende (muerte, bonus... aún sin verificar en ES). Sirven para corregir los patrones.

**Añadir una zona** a `data/zonas.txt` (UTF-8, separador `|`):

```
ID|acto|nombre_en|nombre_es|nivel_area_aprox|notas
G5_1|5|<nombre inglés>|<nombre español>|66|
```

Copia el ID y el nivel de `zonas_desconocidas.txt`; el nombre ES puede quedar vacío. Después añade sus
consejos en `mis_notas.txt` (`[zona G5_1]`) o en un archivo nuevo, p. ej. `consejos/acto5.txt` (se
cargan todos los `.txt` de `consejos/`). Reinicia el programa tras tocar `data/`.

## 7. Solución de problemas

**No detecta el log / "Client.txt no encontrado"**
- Abre PoE2 una vez (el archivo se crea al arrancar el juego) y comprueba la ruta en `Ctrl+F4` > *Estado*.
- Ponla a mano (apartado 2). Ojo con PoE1: su `Client.txt` está en `Path of Exile\logs`, sin el "2".

**El overlay no se ve encima del juego**
- Juego en **Ventana sin bordes**, no pantalla completa. Pulsa `F2` por si está oculto.
- Si lo moviste fuera de la pantalla (otro monitor), borra `panelX`/`panelY` en `config.ini`
  con el programa cerrado: vuelve a la posición automática.

**Los atajos no van**
- PoE2 (o el overlay) tiene que estar en primer plano.
- Si PoE2 o Steam se ejecutan como administrador, el script también debe serlo (mejor: ninguno).
- Puede que otro programa use la misma tecla (Discord, OBS, GeForce/Radeon overlay): cámbiala en *Ajustes*.
- Comprueba que tienes AutoHotkey **v2** (con v1 el script ni arranca).

**Cliente en español**
- Funciona: subida de nivel y zonas están verificadas; las clases en español se traducen solas a
  inglés para las cabeceras `[clase ...]`.
- Muerte, bonus permanentes y puntos de pasiva en ES aún **no están verificados**: si una recompensa
  no se marca sola, márcala con `Ctrl+F2` y revisa `frases_desconocidas.txt`.

**El nivel sale "?"**
- Al arrancar, el programa relee el final del log (unos 2 MB) para recuperar personaje y nivel. Si la
  última subida de nivel es más antigua, sale "?" **hasta que subas de nivel**. Los consejos por zona y
  acto funcionan igualmente; cambiar de zona actualiza la zona al momento.

**Una recompensa se marcó mal o no se marca**
- `Ctrl+F2` y clic en la casilla. Las marcas manuales se respetan.

**Los acentos de `config.ini` salen raros**
- Edítalo desde *Ajustes*, o guárdalo como "Unicode" / UTF-16. El programa lo guarda así.

## 8. Estructura de carpetas

```
HoodedHelper/
  HoodedHelper.ahk         programa principal (doble clic aquí)
  config.ini                ajustes: ruta del log, atajos, opacidad, avisos, posiciones (se crea solo)
  mis_notas.txt             TUS consejos (prioridad máxima)
  LEEME.md                  este archivo
  lib/                      módulos AHK (LogTail, LogParser, GamePaths, GameState, Tips,
                            Rewards, Config, ChecklistPanel, Toasts, SettingsWindow)
  data/
    zonas.txt               tabla de zonas: ID|acto|nombre_en|nombre_es|nivel|notas
    recompensas.txt         checklist de recompensas permanentes por acto
    tablas.ini              niveles de gema, botas, frascos, penalización de resistencias, banda de XP
  consejos/                 consejos generales (actoN, interludios, clases, general_niveles, endgame_y_1.0)
  estado/                   progreso de la checklist por personaje (<personaje>.ini)
  zonas_desconocidas.txt    lo crea el programa: zonas que no están en data/zonas.txt
  frases_desconocidas.txt   lo crea el programa: frases del log en español sin reconocer
```

Si actualizas el programa, conserva `mis_notas.txt`, `config.ini` y `estado/`.
