# Pruebas de Hooded Helper (Windows)

## Requisitos

- Windows 10/11.
- **AutoHotkey v2** (`C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe`, o en el PATH, o con `-Ahk <ruta>`).
- **Python 3** en el PATH (`python` o `py`) para la prueba de `tools\validar_build.py`, el actualizador
  (`test_updater.ps1`, que levanta un `python -m http.server` en 127.0.0.1) y para regenerar el log de ejemplo.
- Windows PowerShell 5.1 (el que trae Windows). Los `.ps1` están en UTF-8 con BOM.

## Cómo se ejecutan

Desde la raíz del repo:

```powershell
# Todas las pruebas, en serie, con tabla resumen al final (código de salida 0 = todo bien, 1 = algún fallo)
powershell -ExecutionPolicy Bypass -File tests\ejecutar_pruebas.ps1

# Solo algunas (subcadena o comodines; separadas por comas)
powershell -ExecutionPolicy Bypass -File tests\ejecutar_pruebas.ps1 -Solo demo_wizard
powershell -ExecutionPolicy Bypass -File tests\ejecutar_pruebas.ps1 -Solo test_json,test_trade

# Ver toda la salida de cada prueba (si no, solo la de las que fallan)
powershell -ExecutionPolicy Bypass -File tests\ejecutar_pruebas.ps1 -Detalle

# Con capturas de pantalla
powershell -ExecutionPolicy Bypass -File tests\ejecutar_pruebas.ps1 -Capturas -Solo demo_buildpanel

# Viendo las ventanas en tu escritorio (el modo de antes)
powershell -ExecutionPolicy Bypass -File tests\ejecutar_pruebas.ps1 -Visible
```

Otros parámetros: `-Ahk <ruta de AutoHotkey64.exe>` y `-Timeout <segundos por prueba>` (120 por defecto;
`test_updater` tiene al menos 300 s e `integracion` al menos 900 s).

Una prueba falla si su código de salida no es 0, si imprime alguna línea que empieza por `FAIL` o
`FALLO`, si escribe algo en stderr o si se pasa de tiempo (se mata el proceso y sus hijos).

Para una sola prueba AHK sin el lanzador:

```powershell
& "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe" /ErrorStdOut=UTF-8 tests\test_json.ahk
```

## Modo oculto (por defecto) y `-Visible`

Por defecto **no se ve nada en pantalla** y puedes seguir trabajando mientras corren. Cada prueba se lanza
con `CreateProcess` en un escritorio Win32 nuevo, `hh_pruebas_<PID>_<n>` (`CreateDesktop` en la estación
`WinSta0` y `STARTUPINFO.lpDesktop`), que nunca se muestra; todo lo que abre (ventanas de AHK, el programa de
la integración...) nace allí. Uno por prueba y no uno para todas: un escritorio oculto guarda estado de
activación de las pruebas anteriores, y con uno compartido `demo_regex` fallaba o se colgaba en el menú
después de `demo_wizard`. Un *job* con `KILL_ON_JOB_CLOSE` mata la prueba y todo lo que haya abierto al
acabar, al pasarse de tiempo o con Ctrl+C, y el escritorio desaparece solo cuando ya no queda nada en él.

En un escritorio que no es el de entrada Windows no da ventana en primer plano (`GetForegroundWindow` y
`WinExist("A")` devuelven 0) y bloquea la entrada simulada (`SendInput`, `Click`, `Send`, `SetCursorPos`
fallan con acceso denegado; no se escapa nada a tu escritorio). Por eso el lanzador pone
`HH_ESCRITORIO_OCULTO=1` y dos demos cambian de método:

- `demo_toasts`: «no roba el foco» se comprueba con la ventana activa del hilo (`GetActiveWindow`); el
  «juego» falso y los avisos son del mismo hilo, así que un aviso que se activase por error también se vería.
- `demo_regex`: igual para el foco; los clics reales se mandan como mensajes (`WM_LBUTTONDOWN/UP`,
  `WM_RBUTTONDOWN/UP`), que recorren el mismo código del botón, y en el menú el ayudante elige la entrada con
  los mensajes de la ventana `#32768` (`MN_SELECTITEM` y `MN_BUTTONDOWN/UP`, comprobando el resaltado) en vez
  de con las flechas e Intro: los `WM_KEYDOWN` enviados al menú se perdían a veces y la prueba se colgaba.
  Lo que no se prueba así es la ruta del ratón y el teclado físicos (que Windows genere `WM_MOUSEACTIVATE`
  al hacer clic); `WM_MOUSEACTIVATE -> MA_NOACTIVATE` se comprueba aparte con `SendMessage`. El menú sale
  pegado al borde derecho porque no se puede mover el cursor (en las capturas se ve así).
  «Al cerrar el menú se devuelve el foco a la ventana del juego» **se salta** (sale un `aviso:`): sin
  ventana en primer plano `RegexButton` no sabe a quién devolverlo y el resultado dependería del escritorio,
  no del código. Por eso en modo oculto `demo_regex` da un PASS menos que con `-Visible`.

Un cuadro de diálogo (por ejemplo el de error de AHK) en un escritorio oculto no lo cierra nadie: la prueba
acaba por **tiempo agotado**. Para verlo, repítela con `-Capturas` (la captura sale con el cuadro) o con
`-Visible`. Por eso `integracion_driver.ahk` tiene su propio `OnError` (imprime `FALLO` y sale) y reintenta
hasta 3 s si `Client.txt` está ocupado un instante (error 32 al añadir líneas; pasaba de vez en cuando en
el modo `en` y avisa con `aviso: Client.txt ocupado...`).

Para probarlo todo con entrada real usa **`-Visible`** (el modo de siempre): las ventanas salen en tu
escritorio y entonces **no toques el ratón ni el teclado** mientras corren las demos (abren ventanas, simulan
clics y miran qué ventana tiene el foco). En los dos modos las pruebas van una detrás de otra, nunca en
paralelo, y **no lances dos ejecuciones a la vez**: aunque cada prueba tenga su escritorio, comparten el
portapapeles y las carpetas de `%TEMP%` (`hh_demo_regex`, `hh_it_<modo>`...).

Ojo en los dos modos: el portapapeles es de la estación de ventanas, no del escritorio, así que `demo_regex`
sigue cambiando **tu** portapapeles.

## Capturas (`-Capturas`)

El lanzador crea una carpeta temporal y la pasa a las pruebas en la variable `AHKCAP_DIR`. Cuando una demo
quiere una captura crea `<AHKCAP_DIR>\req_<nombre>` y espera a que aparezca `done_<nombre>`. Un vigilante en
segundo plano del propio lanzador ve la petición, captura la pantalla virtual completa (todos los monitores)
y la guarda en `tests\capturas\<prueba>\<nombre>.png`. En el modo oculto no hay pantalla que copiar
(`CopyFromScreen` falla con «controlador no válido»): un hilo que se pasa al escritorio de la prueba
(`SetThreadDesktop`) pinta cada ventana visible con `PrintWindow`, de abajo arriba en el orden Z, sobre fondo
negro y en su sitio de la pantalla virtual. Salen con el marco clásico de Windows y sin la transparencia de los avisos; para capturas idénticas
a lo que ve el jugador usa `-Capturas -Visible`. Sin `-Capturas` no hay `AHKCAP_DIR` y las demos se
saltan las capturas. `demo_ajustes` y `demo_settings_v11` reciben además el argumento `cap`.
`tests\capturas\` está en el `.gitignore`.

## Qué hace cada prueba

| Prueba | Qué comprueba |
|---|---|
| `test_json` | `lib\Json.ahk`: Load/Dump, escapes, Unicode, números y errores de sintaxis. |
| `test_builddata` | `lib\BuildData.ahk`: Validate, Load, tramos por nivel, siguientes bases, eventos de subida, ListBuilds y FindBuildFor. |
| `test_trade` | `lib\TradeLinks.ahk` + `data\comercio.txt` y los alias de `data\comercio_alias.md`: URLs del trade (siempre «securable»). |
| `test_tips` | `lib\Tips.ahk`: lectura de `mis_notas.txt` ([nivel], [zona], [clase], [evento ...]). |
| `test_config_avisos` | `lib\Config.ahk`: sección [avisos], migraciones de [posicion], [atajos] ocultarCon y NormBuild. |
| `test_motor` | LogParser + GameState + LogTail con el log de ejemplo: eventos, nivel, zonas, muertes, bonus y pasivas. |
| `demo_buildpanel` | Panel de la build: vm de ejemplo, sin build, gema nueva, bases, botones de comercio, escala 1,5 e inglés. |
| `demo_buildpreview` | Ventana de vista previa de una build (tramos y detalle) con `builds\Ejemplo_Monk_Invoker.json`. |
| `demo_import` | Importar build: pegar JSON / abrir .json, validar, vista previa y guardar (en %TEMP%). |
| `demo_settings_v11` | Ajustes v1.1: pestañas Avisos, Atajos y Build en español e inglés (copias en %TEMP%). |
| `demo_ajustes` | Ventana de Ajustes completa y Config.ahk (Mis notas, Ajustes, Atajos, Regex, Más, Estado...). |
| `demo_toasts` | Avisos emergentes: ancho, dirección, modo interactivo y colocar avisos con el fantasma. |
| `demo_wizard` | Asistente del primer arranque: recorre los 6 pasos y comprueba la configuración final. |
| `demo_regex` | Botón «.*» de regex: copiar al portapapeles y menú con clic derecho (un segundo AHK pulsa las teclas del menú). |
| `validar_build` | `tools\validar_build.py` contra ~35 builds rotas a propósito (`tests\validar_build\probar_validar_build.py`). |
| `test_updater` | `tests\test_updater.ps1`: actualizador de datos por HTTP local, hashes SHA-256, rutas maliciosas y manifest. |
| `test_autoupdate` | Actualización automática del programa (`lib\AutoUpdate.ahk`) sin red: assets (zip, SHA256SUMS.txt y .sig), firma con la clave de prueba, decisión, archivos protegidos, extracción segura (zip slip, rutas absolutas, `~`, punto/espacio final...), instalar y restaurar en local, exe renombrado, viejo colgado, versión nueva sin marca de arranque, carpeta sin permisos y marcador `.hh_pruebas`. |
| `test_autoupdate_e2e` | `tests\test_autoupdate.ps1`: compila la versión actual y una 9.9.9, «GitHub» local con `python -m http.server` y `HH_PRUEBAS_URL_RELEASES`; sin marcador `.hh_pruebas`, juego abierto, exe renombrado, `backup\` no escribible, hash malo, firma mala (clave de prueba de `fixtures\firma_prueba`), fallo con restauración, versión nueva que falla al cargar y actualización completa (al menos 600 s). |
| `integracion` | `tests\integracion.ps1`: arranca el programa real en %TEMP% y le va añadiendo el log (modos normal, es, en, full, sinlog). |

`test_updater` e `integracion` solo se ejecutan si existen sus `.ps1`.

**Ganchos de prueba y marcador.** `HH_PRUEBAS_URL_RELEASES`, `HH_PRUEBAS_RUTA_JUEGO`, `HH_PRUEBAS_SIN_FIRMA=1` y `HH_PRUEBAS_CLAVE_FIRMA` solo se aceptan si existe el archivo `<carpeta del programa>\.hh_pruebas` (el zip de la release nunca lo trae; `test_autoupdate.ps1` e `integracion.ps1` lo crean en sus copias temporales). `HH_PRUEBAS_SIN_LOG` no lo necesita (solo desactiva cosas).

## El log de partida es sintético

`tests\fixtures\Client_ejemplo.txt` no es un log real del juego: lo genera
`tests\fixtures\generar_log_ejemplo.py` (un Monk Invoker del nivel 1 al 30, actos 1 y 2, con el formato real
del Client.txt). Para regenerarlo:

```powershell
python tests\fixtures\generar_log_ejemplo.py
```

