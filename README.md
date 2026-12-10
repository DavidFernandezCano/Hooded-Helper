# Hooded Helper

**Overlay de leveling para Path of Exile 2** · [English version](README_EN.md)

Hooded Helper lee el archivo de registro del juego (`Client.txt`) en **solo lectura** y te va diciendo qué hacer, qué comprar y de qué estar pendiente según tu nivel, tu clase y la zona en la que estás.

![Hooded Helper en partida](docs/img/partida.png)

## Qué hace

- **Checklist del acto**: recompensas permanentes (resistencias, espíritu, vida, puntos de pasiva de misión, ascendencias) que se marcan solas al detectarlas en el log, con la de tu zona resaltada.
- **Avisos emergentes** al entrar en una zona, subir de nivel, morir, conseguir una recompensa o volver a la ciudad tras subir de nivel (revisar vendedores).
- **Consejos** de qué hacer / comprar / vigilar por zona, acto, nivel y clase (más de 580), en español e inglés.
- **Builds**: carpeta `builds/` con consejos específicos de una build; se generan con cualquier IA a partir de un código de Path of Building ([guía](builds/COMO_CREAR_UNA_BUILD.md)) y se importan desde la app.
- **Comercio**: un atajo abre la búsqueda del trade del consejo de compra actual, siempre con **Instant Buyout**.
- **Botón de regex** para buscar en vendedores y alijo (copia al portapapeles).
- **Mascota animada** (Encapuchado o Pícaro): fuego al recibir un aviso importante, salto con cartel **GOD** al subir de nivel.
- Transparencia ajustable, atenuado automático, escala para pantallas grandes, asistente de primer arranque, arranque/cierre con el juego, actualización automática de consejos desde este repositorio y botón de diagnóstico.

## Instalación

1. Descarga el zip de la última [Release](../../releases) y descomprímelo fuera de `Program Files`.
2. Abre **`HoodedHelper.exe`** (o `HoodedHelper.ahk` si tienes [AutoHotkey v2](https://www.autohotkey.com/)).
3. Pon el juego en **Ventana sin bordes**. El asistente te guía el resto.

Más detalles, atajos y solución de problemas en el [LEEME](LEEME.md).

## ¿Me pueden banear?

Hooded Helper solo **lee** `Client.txt` (como Exile-UI y otras herramientas conocidas). No lee la memoria del juego, no lee la pantalla, no envía teclas ni clics al juego y no modifica archivos del juego. Los atajos solo controlan sus propias ventanas. Cumple la [política de herramientas de terceros de GGG](https://www.pathofexile.com/developer/docs), aunque GGG nunca garantiza ninguna herramienta de terceros.

*No afiliado a Grinding Gear Games. Path of Exile es una marca de Grinding Gear Games.*

## Contribuir

- **Consejos**: archivos de texto en `consejos/` (español) y `consejos_en/` (inglés). Formato en [SPEC](LEEME.md#4-mis-notas-mis_notastxt).
- **Builds**: añade tu `.txt` a `builds/` con un pull request.
- **Fallos**: abre un issue y adjunta el zip de *Ajustes → Más → Crear diagnóstico* (no incluye chat).
- Publicar actualizaciones de consejos: ver [ACTUALIZAR.md](ACTUALIZAR.md).

Licencia MIT.
