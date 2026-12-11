# Hooded Helper

**El asistente de tu build en Path of Exile 2** · [English version](README_EN.md)

Hooded Helper lee el archivo de registro del juego (`Client.txt`) en **solo lectura** para saber tu nivel y tu clase, y con la build que importes te dice qué gemas usar, qué bases de objeto buscar, qué pasivas coger y de qué estar pendiente.

La guía de la campaña (zonas, misiones, recompensas de cada acto) no está incluida: para eso recomendamos **Exile-UI**, que funciona a la vez sin problemas.

![Hooded Helper en partida](docs/img/partida.png)

## Qué hace (v1.2)

- **Panel de la build** según tu nivel: gemas y soportes del tramo actual, las 2 siguientes bases de objeto que buscar (tipo de base, ilvl, nivel requerido y stats mínimos), pasivas clave y hasta 3 notas (las tuyas primero, luego los consejos importantes de la build). Los soportes salen con el color de su atributo: verde (destreza), azul (inteligencia) o rojo (fuerza).
- **Pasivas clave con check automático**: lee del log las pasivas que asignas; las ya cogidas salen con ✓ verde y atenuadas, las pendientes primero, y te avisa con «Pasiva clave hecha: X». Se guarda por personaje.
- **Minimapa del árbol**: en modo interactivo (`Ctrl+F2`) haz clic en una pasiva clave (en dorado) y verás el nodo, el camino desde el inicio de tu clase y a cuántos puntos está.
- **Comercio**: `Ctrl+F5` o el botón *Comercio* abren el trade oficial con esa base, siempre con **Compra instantánea** (Instant Buyout).
- **Liga → recompensa**: en las zonas de campaña con recompensa garantizada de la mecánica de liga, una fila fija con su icono y la recompensa en inglés, como sale en el juego y el trade (datos de la 0.4: la 1.0 cambia la mecánica y pueden no cuadrar).
- **Avisos emergentes** al subir de nivel (gema nueva, nueva base, nuevo tramo de la build), al volver a la ciudad (bases pendientes en vendedores), al morir y con tus propias notas. Se colocan y ajustan cuando quieras en *Ajustes → Avisos*.
- **Se oculta al abrir la tienda** (`M`, configurable) y vuelve al cerrarla.
- **Builds en JSON** que se crean con cualquier IA a partir de un código de Path of Building ([guía](builds/COMO_CREAR_UNA_BUILD.md) · [guide](builds/HOW_TO_CREATE_A_BUILD.md)) y se importan con validación y **vista previa** completa. Las guías de Mobalytics se convierten con `tools/mobalytics_a_json.py` ([cómo](builds/COMO_CREAR_UNA_BUILD.md#desde-una-guía-de-mobalytics)). Incluye una build de Shadow para la 1.0 rehecha con la guía de GuyThatDies (Mobalytics) del 10-dic: Assassin, notables y dónde cae cada gema y soporte.
- **Se actualiza solo**: al arrancar, con el juego cerrado, instala la última versión de las releases de GitHub (comprobada con SHA-256, con copia de seguridad y vuelta atrás si falla). No toca tu configuración, tus notas ni tus builds. Se puede dejar en «solo avisar» o apagar en *Ajustes → Más → Programa*.
- **Botón de regex** para buscar en vendedores y alijo, **mascota animada** (Encapuchado o Pícaro, con cartel **GOD** al subir de nivel), transparencia, escala, español/inglés, asistente de primer arranque, arranque/cierre con el juego, actualización de datos desde este repositorio (se desactiva dejando vacía la URL en *Ajustes → Más*) y botón de diagnóstico.

## Instalación

1. Descarga el zip de la última [Release](../../releases) y descomprímelo fuera de `Program Files`.
2. Abre **`HoodedHelper.exe`** (o `HoodedHelper.ahk` si tienes [AutoHotkey v2](https://www.autohotkey.com/)).
3. Pon el juego en **Ventana sin bordes**. El asistente te guía el resto.
4. Importa tu build en *Ajustes → Build → Importar build…*.

Más detalles, atajos y solución de problemas en el [LEEME](LEEME.md).

## ¿Me pueden banear?

Hooded Helper solo **lee** `Client.txt` (como Exile-UI y otras herramientas conocidas). No lee la memoria del juego, no lee la pantalla ni la red, no envía teclas ni clics al juego y no modifica archivos del juego. Para ocultarse con la tienda escucha `M`, `Intro` y `Esc` sin bloquearlas: el juego las recibe igual y no se le envía nada. Sus atajos solo controlan sus propias ventanas. Cumple la [política de herramientas de terceros de GGG](https://www.pathofexile.com/developer/docs), aunque GGG nunca garantiza ninguna herramienta de terceros.

*No afiliado a Grinding Gear Games. Path of Exile es una marca de Grinding Gear Games.*

## Contribuir

- **Builds**: añade tu `.json` a `builds/` con un pull request. Compruébalo antes con `python tools/validar_build.py builds/<Nombre>.json`.
- **Datos**: recompensas de liga (`data/mecanica_liga.txt`), zonas (`data/zonas.txt`), búsquedas de comercio (`data/comercio.txt`) y regex (`data/regex.txt`).
- **Fallos**: abre un issue y adjunta el zip de *Ajustes → Más → Crear diagnóstico para enviar* (no incluye chat).
- **Pruebas automáticas** en `tests\`: `powershell -ExecutionPolicy Bypass -File tests\ejecutar_pruebas.ps1` (corren en un escritorio oculto; ver [tests/LEEME.md](tests/LEEME.md)).
- Publicar actualizaciones de datos: ver [ACTUALIZAR.md](ACTUALIZAR.md).

Licencia MIT.
