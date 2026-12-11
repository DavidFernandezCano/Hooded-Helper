# Hooded Helper 1.2.1

Overlay para **Path of Exile 2** (Windows 10/11, AutoHotkey v2) centrado en **tu build**. Lee el log del
juego (`Client.txt`) para saber tu nivel y tu clase, y con la build que hayas importado te dice qué gemas
y soportes usar, qué bases de objeto buscar, qué pasivas coger y de qué estar pendiente.

> **¿Y la guía de actos?** Desde la 1.1 Hooded Helper **no** guía la campaña (zonas, misiones,
> recompensas del acto). Para eso usa **Exile-UI**; los dos programas funcionan a la vez sin estorbarse.

## 1. Qué hace

- **Lee `Client.txt` en vivo** (solo lectura): nivel, clase/ascendencia, zona (para saber si estás en la
  ciudad), nivel de área y muertes.
- **Panel de la build** (a la izquierda por defecto), según la build importada y tu nivel:
  - **GEMAS**: habilidades y soportes del tramo actual de la build (la principal destacada, "NUEVA" en
    las recién desbloqueadas). Cada soporte lleva el color de su atributo: verde (destreza), azul
    (inteligencia) o rojo (fuerza).
  - **SIGUIENTE BASE**: las 2 próximas bases de objeto que buscar, con hueco, ilvl, nivel requerido y
    stats mínimos. `Ctrl+F5` (o el botón **Comercio** en modo interactivo) abre el trade oficial con esa
    búsqueda, siempre con **Compra instantánea** (Instant Buyout).
  - **PASIVAS CLAVE** del tramo: las que ya has cogido salen con ✓ verde y las pendientes van primero.
    Deja el ratón quieto encima de una (o, en modo interactivo, haz clic) para ver su **minimapa del árbol** (apartado 5).
  - **NOTAS**: hasta 3, primero las tuyas (`mis_notas.txt`) y luego los consejos importantes de la build.
  - Pie: muertes de la sesión y si estás dentro de la banda de XP de la zona.
- **Fila "Liga → recompensa"**: en las zonas de campaña cuya mecánica de liga da una recompensa
  garantizada, el panel muestra una fila fija con su icono y la recompensa en inglés (ver apartado 6).
- **Avisos emergentes**:
  - al **subir de nivel**: gema nueva, toca cambiar de base, empieza un tramo nuevo de la build (y la
    mascota salta con el cartel **GOD**);
  - al **volver a la ciudad** tras subir de nivel: qué bases de la build te faltan por buscar en los vendedores;
  - al **morir**, y tus propias notas de `[evento subida]` / `[evento muerte]`.
- **Se oculta al abrir la tienda del juego** (`M`) y vuelve al cerrarla (apartado 3).
- **Botón de regex** (`.*` junto al panel): clic = copia la expresión para buscar en vendedores/alijo;
  clic derecho = elegir otra.
- **Mascota** (Encapuchado o Pícaro), **transparencia**, **escala** para pantallas grandes, **idioma**
  español / inglés, **asistente** de primer arranque, **arranque y cierre con el juego**, acceso directo
  «Jugar PoE2 + Hooded Helper», **actualizador** de datos desde GitHub, **aviso de versión nueva** del
  programa (apartado 9) y botón **Crear diagnóstico**.

## 2. Instalación

1. Descomprime la carpeta `HoodedHelper` donde quieras **que no sea `Program Files`**
   (p. ej. `C:\Juegos\HoodedHelper` o `Documentos`). El programa escribe en su carpeta
   (`config.ini`, `builds\`, `estado\`...) y en `Program Files` Windows no le deja.
2. Abre **`HoodedHelper.exe`**. Si prefieres el script, instala **AutoHotkey v2.0.x** desde
   <https://www.autohotkey.com> (la v1.1 no vale) y abre **`HoodedHelper.ahk`**.
3. El **asistente** te guía: Client.txt, posición del panel y de los avisos, tamaño, aviso de prueba y build.
   Aparece el icono en la bandeja del sistema (junto al reloj).
4. En PoE2: *Opciones > Gráficos > Modo de pantalla* = **Ventana sin bordes** (*Windowed Fullscreen*).
   En pantalla completa exclusiva el overlay no se ve encima del juego.
5. **No ejecutes PoE2 ni Steam como administrador.** Si lo haces, Windows bloquea los atajos de un
   programa normal y tendrías que ejecutar también Hooded Helper como administrador.

Arranque con Windows y cierre con el juego: *Ajustes → Más → Arranque*.

### Dónde está Client.txt

El programa lo busca solo, en este orden:

1. La ruta de `config.ini` (`rutaLog`), si no está vacía.
2. La carpeta del juego si PoE2 está abierto.
3. Tus bibliotecas de Steam (también en otros discos).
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
| `Ctrl+F2` | Modo interactivo (borde dorado): arrastrar el panel y los avisos visibles, botón **Comercio** en cada base y clic en una pasiva clave para ver el minimapa del árbol. Vuelve a pulsar para salir |
| `F3` | Volver a ver los últimos avisos |
| `Ctrl+F4` | Ventana de ajustes y notas |
| `Ctrl+F5` | Abrir en el trade (Compra instantánea) la siguiente base de la build |
| `Ctrl+Alt+RePág` / `Ctrl+Alt+AvPág` | Panel y avisos más opacos / más transparentes (pasos de 5 %) |

- **Solo funcionan con PoE2 o una ventana del programa en primer plano.** En el navegador o en tu
  IDE, `F2`/`F3` siguen haciendo lo de siempre.
- Fuera del modo interactivo, el overlay deja pasar los clics al juego.
- Se cambian en *Ajustes → Atajos* (clic en la casilla y pulsa la combinación; `Supr` = sin atajo) o en
  `config.ini` (`[atajos]`, sintaxis AHK: `^` Ctrl, `!` Alt, `+` Mayús, `#` Win).
- **Menú del icono de la bandeja** (clic derecho): mostrar/ocultar, modo mover, **Colocar los avisos…**,
  volver a ver avisos, buscar en el comercio, ajustes y notas, **Importar build…**, crear acceso directo,
  recargar, abrir carpeta, crear diagnóstico y salir. Útil si un atajo choca con otro programa.

### Ocultar al abrir la tienda

Al pulsar `M` en el juego (la tienda) el overlay se oculta para no tapar nada. Vuelve al pulsar otra vez
`M`, `Esc` o al cambiar de zona. Mientras escribes en el chat (`Intro`) no cuenta.
Las teclas se cambian en *Ajustes → Atajos → Ocultar al abrir*: lista separada por comas (vacía = no
ocultar nunca). Esas teclas **solo se escuchan** con el juego delante: el juego las recibe igual y el
programa no le envía nada.

### Transparencia
- *Ajustes → Ajustes → Transparencia*: opacidad del **panel** y de los **avisos** por separado
  (20-100 %), con vista previa en vivo.
- **Atenuado automático** (activado por defecto): si en 20 s no pasa nada, el panel baja al 35 %;
  vuelve al subir de nivel, morir o pulsar `Ctrl+F2`.
- Por defecto el overlay solo se ve con PoE2 en primer plano. Si lo quieres siempre visible (p. ej. en
  un segundo monitor), pon `soloConJuego=0` en `[general]` de `config.ini`.

## 4. Avisos: colocarlos y ajustarlos

En el asistente eliges una posición inicial; después se ajusta todo en **Ajustes → Avisos**:

- **Colocar avisos…** (también en el menú de la bandeja, *Colocar los avisos…*): sale un aviso fantasma;
  arrástralo donde quieras y pulsa **Intro** (o clic derecho) para aceptar, **Esc** para cancelar.
- **Posiciones rápidas**: arriba a la derecha, arriba en el centro, derecha centro, abajo a la derecha
  (apilan hacia arriba) e izquierda.
- **Ancho** (260-460 px), **máximo visibles** a la vez (1-6), **dirección** (hacia abajo / hacia arriba),
  **duración** (8 s por defecto) y **duración de los importantes** (15 s).
- En modo interactivo (`Ctrl+F2`) también puedes arrastrar los avisos que estén en pantalla.
- La casilla **Mostrar avisos emergentes** los desactiva del todo (`F3` sigue enseñando los últimos).

## 5. Builds

Todo lo que enseña el panel sale de un archivo **JSON** (formato v1) en la carpeta `builds\`.

**Crear una build con IA** a partir de un código de Path of Building, un enlace (pobb.in, poe.ninja,
maxroll...) o una guía: sigue [`builds/COMO_CREAR_UNA_BUILD.md`](builds/COMO_CREAR_UNA_BUILD.md)
(en inglés: [`builds/HOW_TO_CREATE_A_BUILD.md`](builds/HOW_TO_CREATE_A_BUILD.md)). Resumen: pegas la guía
entera en un chat de IA, añades tu PoB o enlace y te devuelve el JSON.

**Importar**: *Ajustes → Build → Importar build…* (o *Importar build…* en la bandeja).
1. Pega la respuesta de la IA (con o sin los ``` del chat) o abre un `.json` con **Abrir .json…**.
2. Se valida al momento: los errores salen con su ruta (p. ej. `tramos[2].gemas[0].habilidad: falta`) y
   un clic te lleva a la línea. Si pegas un código de PoB, un enlace o una build `.txt` antigua, te
   avisa de que hay que pasarlo antes por la IA.
3. **Revisar e importar…** abre la **vista previa** con todo lo que trae: gemas, bases, pasivas y
   consejos de cada tramo, y el equipo final. **Importar** la guarda en `builds\<Nombre>.json` y la activa.

**Elegir build**: en *Ajustes → Build* eliges la build activa y ves su **ficha** (nombre, clase y
ascendencia, autor, versión del juego, fuente con enlace; en rojo si tiene errores) y su **Vista previa**.
Con **Elegir sola según mi personaje** (activado por defecto) se activa la build cuya ascendencia, o si
no su clase, coincide con la de tu personaje. Si editas el `.json` activo, se recarga solo.

**Desde una guía de Mobalytics**: guarda la página de la guía con **Ctrl+S** y pásala por
`python tools\mobalytics_a_json.py guia.html` (está en el repositorio de GitHub; necesita Python 3). Deja
la build en `builds\` y lo dudoso marcado con `[?]`: revísala antes de usarla. Detalles en
[`builds/COMO_CREAR_UNA_BUILD.md`](builds/COMO_CREAR_UNA_BUILD.md#desde-una-guía-de-mobalytics).

**Comprobar a mano**: `python tools\validar_build.py builds\<Nombre>.json` (está en el repositorio de
GitHub; necesita Python 3.8). Es algo más estricto que el programa.

**Pasivas clave con check automático**: el programa lee del log las pasivas que asignas (y las que
quitas). En *PASIVAS CLAVE* las ya cogidas salen con ✓ verde y atenuadas, y las pendientes primero; al
coger una sale el aviso «Pasiva clave hecha: X». Se guarda por personaje en `estado\pasivas_<personaje>.txt`.
Ojo: se compara por el nombre en inglés; con el cliente en español puede que el log traiga el nombre
traducido y no se marque.

**Minimapa del árbol**: deja el ratón quieto medio segundo sobre el nombre de una *PASIVA CLAVE* y se abre
una ventanita con el nodo, el camino desde el inicio de tu clase y «a N puntos del inicio»; se cierra al
apartar el ratón (no sale con un botón del ratón pulsado ni con el panel atenuado; se quita en Ajustes →
Build). También con clic: en modo interactivo (`Ctrl+F2`) los nombres salen en dorado y un clic la deja
abierta hasta otro clic o salir del modo interactivo. Es un dibujo propio hecho con
`data/arbol_pasivas.json` (árbol 1.0.0 de Path of Building; los cambios llegan solos con el
actualizador). Los nodos de ascendencia no tienen minimapa.

**Builds incluidas:**
- `Shadow_Daggers_League_Starter.json`: Shadow de dagas para la 1.0, basada en la guía
  **"The ULTIMATE Shadow Levelling Build"** de **GuyThatDies** en Mobalytics
  (<https://mobalytics.gg/poe-2/builds/shadow-daggers-league-starter>). Todo el mérito es suyo.
  Rehecha con la versión de la guía del 10-dic: Assassin, notables y dónde cae cada gema y soporte.
  Es **teórica**: se hizo antes de la salida de la 1.0 y no está probada en el juego.
- `Ejemplo_Monk_Invoker.json`: ejemplo del formato (Ice Strike Invoker, 0.5); no sale de un PoB real.

## 6. Mecánica de liga: "Liga → recompensa"

En la campaña, cada zona puede dar una recompensa **garantizada** (una vez por zona) por completar su
mecánica de liga. Si la zona en la que estás tiene una, el panel muestra una fila fija
«Liga → recompensa» con el icono y la recompensa en inglés, como sale en el juego y en el trade
(Exalted Orb, Uncut Skill Gem, Regal Orb...). En la ciudad no sale.

Los datos están en `data/mecanica_liga.txt` y vienen de la tabla de Mobalytics de la **0.4**
(*League Mechanic Reward Cheat Sheet*). **La 1.0 cambia la mecánica**, así que pueden no cuadrar:
cuando haya datos nuevos se publicarán y te llegarán con el actualizador (apartado 9).

## 7. Mis notas (`mis_notas.txt`)

Tus notas salen en la sección NOTAS del panel **antes que los consejos de la build** (máx. 3 en total,
en lila con la etiqueta TU NOTA). Se editan en `Ctrl+F4` > *Mis notas* (botón **Guardar y recargar**) o
con cualquier editor guardando en **UTF-8**; al guardar, el programa recarga solo.

**Cabeceras** (entre corchetes; el bloque vale hasta la siguiente cabecera):

| Cabecera | Activa cuando... |
|---|---|
| `[nivel 1-10]` / `[nivel 33]` / `[nivel 40+]` | tu nivel está en el rango (incluido) |
| `[clase Monk]` | clase base o ascendencia, **en inglés** (también con cliente en español) |
| `[zona G2_8]` / `[acto 2]` | estás en esa zona (ID de `data/zonas.txt`; la pestaña *Estado* enseña la actual) o en ese acto |
| `[siempre]` | siempre |
| `[evento subida]` | aviso emergente al subir de nivel |
| `[evento muerte]` | aviso emergente al morir |

Se combinan en la misma cabecera: `[clase Monk nivel 1-20]`, `[evento subida nivel 31]`.

**Líneas** (una por nota, máx. ~110 caracteres):

```
HAZ: qué hacer
COMPRA: qué comprar o craftear
VIGILA: de qué estar pendiente
INFO: dato útil
!VIGILA: con "!" delante = importante (se resalta)
# comentario
```

**Ejemplo:**

```
[siempre]
INFO: Objetivo: llegar a mapas con resist al 75% y 2000 de vida.

[clase Invoker nivel 30+]
COMPRA: Quarterstaff con +nivel a skills de melee en cada acto.

[evento subida nivel 31]
!COMPRA: Ya puedes subir gemas a nivel 9: Uncut Skill Gem en la principal.

[evento muerte]
VIGILA: ¿Resistencias al tope? Revisa frascos antes de volver a entrar.
```

Las líneas que no siguen el formato se ignoran (no rompen nada).

## 8. ¿Me pueden banear?

Resumen honesto: el programa hace lo mismo que herramientas muy usadas como **Exile-UI** o
**Exiled Exchange 2**: leer el archivo de log que el propio juego escribe en tu disco.

**Qué hace:**
- Abre `Client.txt` en **solo lectura** y compartido (el juego sigue escribiendo con normalidad).
- Busca en el registro y en la lista de procesos **dónde** está instalado el juego (solo la ruta).
- Muestra sus propias ventanas encima del juego y abre enlaces del trade en tu navegador.
- Con el juego delante **escucha** las teclas `M` (o las que pongas en *Ocultar al abrir*), `Intro` y
  `Esc` para saber si abres la tienda o el chat. **No las bloquea**: el juego las recibe igual.

**Qué NO hace:**
- No lee ni escribe la memoria del juego.
- No envía teclas, clics ni comandos al juego (ni macros, ni chat, ni `/hideout`).
- No lee la pantalla ni captura imágenes. No toca la red del juego.
- No modifica ningún archivo del juego.
- Sus atajos (`F2`, `Ctrl+F4`...) **solo controlan las ventanas del programa**.

La política de herramientas de terceros de GGG permite leer los archivos de log siempre que se informe
al usuario (eso es esta sección). Aun así, **GGG nunca garantiza ninguna herramienta de terceros**:
úsala bajo tu responsabilidad. Este programa **no está afiliado ni respaldado por Grinding Gear Games**.
Política oficial: <https://www.pathofexile.com/developer/docs> (*Third-Party Policy*).

## 9. Actualizaciones y parche 1.0

- **Actualizador** (*Ajustes → Más → Actualizaciones*; por defecto comprueba al arrancar): baja de
  GitHub solo **datos** (`data/`, `builds/`, `assets/`), nunca programas. Cada archivo se verifica con
  **SHA-256** antes de tocar nada y se guarda una copia de lo sustituido en `backup\`. No toca
  `config.ini`, `mis_notas.txt` ni `estado\`. Para desactivarlo del todo, deja vacía la URL en
  *Ajustes → Más* (o `url=` en `[actualizacion]` de `config.ini`).
- **El programa se actualiza solo** (desde la 1.2): al arrancar, con el juego cerrado, descarga la
  última versión de las releases oficiales de GitHub, la comprueba con SHA-256, guarda una copia en
  `backup\` y se vuelve a abrir. No toca tu `config.ini`, tus notas ni tus builds; si algo falla,
  restaura la versión anterior. Se cambia en *Ajustes → Más → Programa*: **Auto** (por defecto),
  **Avisar** (solo avisa y abre la página de la release) o **No**. Con la URL vacía o sin comprobar al
  arrancar, no se conecta a nada.
- **Liga del comercio**: con `liga=auto` (por defecto) las búsquedas van a Standard hasta la salida de la
  1.0 (11 de diciembre) y después a la liga nueva. Si el nombre no cuadra, escríbelo en
  *Ajustes → Más → Comercio* tal como sale en la web del trade.
- Zonas nuevas de la 1.0 que el programa no conoce se apuntan en `zonas_desconocidas.txt`; sirven para
  completar `data/zonas.txt` (detección de ciudad y fila de liga).

## 10. Solución de problemas

**No detecta el log / "Client.txt no encontrado"**
- Abre PoE2 una vez (el archivo se crea al arrancar el juego) y comprueba la ruta en `Ctrl+F4` > *Estado*.
- Ponla a mano (apartado 2). Ojo con PoE1: su `Client.txt` está en `Path of Exile\logs`, sin el "2".

**El overlay no se ve encima del juego**
- Juego en **Ventana sin bordes**, no pantalla completa. Pulsa `F2` por si está oculto.
- ¿Has pulsado `M`? Está oculto por la tienda: pulsa `M` otra vez o `Esc`.
- Si lo moviste fuera de la pantalla (otro monitor), *Ajustes → Ajustes → Restablecer posiciones*, o
  borra `panelX`/`panelY` en `config.ini` con el programa cerrado.

**Los avisos salen en mal sitio o tapan algo**
- *Ajustes → Avisos → Colocar avisos…* o una posición rápida (apartado 4).

**El panel dice "SIN BUILD"**
- Importa una (apartado 5) o elígela en *Ajustes → Build*. Con *Elegir sola* hace falta que la clase o
  ascendencia de la build coincida con la de tu personaje y que el programa ya la haya detectado.

**El botón de comercio no encuentra nada**
- Revisa la liga (apartado 9). Si la base es rara o los stats muy exigentes, quita filtros en la web.

**Los atajos no van**
- PoE2 (o el overlay) tiene que estar en primer plano.
- Si PoE2 o Steam se ejecutan como administrador, Hooded Helper también debe serlo (mejor: ninguno).
- Puede que otro programa use la misma tecla (Discord, OBS, GeForce/Radeon overlay): cámbiala en
  *Ajustes → Atajos*.
- Si usas el `.ahk`, comprueba que tienes AutoHotkey **v2** (con v1 el script ni arranca).

**El nivel sale "?"**
- Al arrancar, el programa relee el final del log (unos 2 MB) para recuperar personaje y nivel. Si la
  última subida de nivel es más antigua, sale "?" **hasta que subas de nivel** (mientras, el panel
  enseña el primer tramo de la build).

**Cliente en español**
- Funciona: subida de nivel y zonas están verificadas; las clases en español se traducen solas.
  Las muertes en ES aún no están verificadas: las frases que no entiende se apuntan en
  `frases_desconocidas.txt`.

**Algo falla**
- *Ajustes → Más → Crear diagnóstico para enviar*: crea un zip en el Escritorio (sin chat ni susurros).

**Los acentos de `config.ini` salen raros**
- Edítalo desde *Ajustes*, o guárdalo como "Unicode" / UTF-16. El programa lo guarda así.

## 11. Estructura de carpetas

```
HoodedHelper/
  HoodedHelper.exe / .ahk   programa principal
  config.ini                ajustes: ruta del log, atajos, opacidad, avisos, build, idioma (se crea solo)
  mis_notas.txt             TUS notas (prioridad máxima)
  mis_notas_en.txt          plantilla de mis_notas.txt explicada en inglés
  LEEME.md / README_EN.md   este archivo (español / inglés)
  lib/                      módulos AHK del programa
  data/
    comercio.txt            búsquedas del trade (categorías, alias de stats, mínimos, liga)
    comercio_alias.md       lista de alias de stats válidos para el JSON de las builds
    mecanica_liga.txt       recompensa garantizada de la mecánica de liga por zona
    regex.txt               expresiones de serie del botón de regex
    gemas_soporte.txt       atributo de cada gema de soporte (color de los soportes)
    arbol_pasivas.json      árbol de pasivas para el minimapa
    zonas.txt               tabla de zonas: ID|acto|nombre_en|nombre_es|nivel|notas
    tablas.ini              niveles de gema, banda de XP y otras tablas
    version.txt             versión de los datos (la usa el actualizador)
  builds/                   builds *.json + COMO_CREAR_UNA_BUILD.md / HOW_TO_CREATE_A_BUILD.md
  assets/
    mascota/                animaciones de la mascota (encapuchado, picaro)
    iconos/                 iconos de las recompensas de liga
  lang/                     textos de la interfaz (es / en)
  estado/                   datos internos del programa, p. ej. pasivas cogidas por personaje (se crea solo)
  zonas_desconocidas.txt    lo crea el programa: zonas que no están en data/zonas.txt
  frases_desconocidas.txt   lo crea el programa: frases del log en español sin reconocer
```

Si actualizas el programa a mano, conserva `mis_notas.txt`, `config.ini`, `estado/` y tus builds de `builds/`.
