#!/usr/bin/env python3
"""Internacionaliza los textos visibles de HoodedHelper.ahk (el script principal).

    python3 tools/i18n_main.py [ruta/HoodedHelper.ahk] [--lang DIR] [--solo-ini] [--comprobar]

- Sustituye en el .ahk los textos en español visibles para el usuario (aviso del primer arranque,
  títulos/cabeceras/líneas de avisos, menú de la bandeja, tooltips, textos de estado y de
  actualización) por I18n.T("main.xxx"), y añade lo necesario para que funcione:
  #Include lib\\I18n.ahk, I18n.Load + I18n.SetLang en App.Start() y el cambio de idioma en
  App.ApplyConfig() (vuelve a montar el menú de la bandeja).
- Añade/actualiza las claves main.* en la sección [main] de <lang>/es.ini y <lang>/en.ini
  (por defecto la carpeta lang junto al .ahk).
- Idempotente: lo ya convertido se salta; se puede ejecutar las veces que haga falta.
- Si un texto no está (ni sin convertir ni convertido), no escribe NADA y sale con código 1
  diciendo qué texto falta (p. ej. porque el main se ha cambiado a mano).
- --solo-ini: solo escribe las claves en los .ini (no toca el .ahk).
- --comprobar: no escribe nada; dice qué cambiaría (código 0 si todo está o se puede aplicar).

No traduce: nombres de pestañas de SettingsWindow ("Ajustes", "Mis notas"), tipos internos de
aviso ("muerte", "importante"...), textos de errores.txt (LogError) ni "Hooded Helper".
"""
import os, re, sys

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
import i18n_ini  # noqa: E402

SECCION = "main"

# ---------------------------------------------------------------- claves (clave, español exacto, inglés)
CLAVES = [
    ("main.avisoInicial",
     "Hooded Helper lee el archivo de registro del juego (Client.txt) en modo SOLO lectura para saber tu nivel, "
     "la zona en la que estás, tus muertes y las recompensas que consigues, y con eso te muestra consejos.\n\n"
     "No envía teclas ni clics al juego, no lee su memoria ni la pantalla, y no manda nada a internet.\n\n"
     "Atajos (solo con el juego o el overlay en primer plano):\n"
     "  F2  mostrar / ocultar\n  Ctrl+F2  modo mover / marcar casillas\n"
     "  F3  volver a ver los avisos\n  Ctrl+F4  ajustes y notas\n"
     "  Ctrl+Alt+RePág / AvPág  más / menos transparente\n\n"
     "No está afiliado a Grinding Gear Games.",
     "Hooded Helper reads the game's log file (Client.txt) in READ-ONLY mode to know your level, the zone "
     "you're in, your deaths and the rewards you pick up, and uses that to show you tips.\n\n"
     "It never sends keys or clicks to the game, doesn't read its memory or screen, and sends nothing to the internet.\n\n"
     "Hotkeys (only while the game or the overlay is in the foreground):\n"
     "  F2  show / hide\n  Ctrl+F2  move mode / tick boxes\n"
     "  F3  show the pop-ups again\n  Ctrl+F4  settings and notes\n"
     "  Ctrl+Alt+PgUp / PgDn  more / less transparent\n\n"
     "Not affiliated with Grinding Gear Games."),
    # aviso de prueba del asistente
    ("main.prueba.titulo", "¡Así se verán los avisos!", "This is how pop-ups will look!"),
    ("main.prueba.cab", "PRUEBA", "TEST"),
    ("main.prueba.texto", "Los importantes salen en rojo y la mascota se enciende con fuego azul.",
     "Important ones show up in red and the mascot lights up with blue fire."),
    # sin Client.txt
    ("main.sinLog.titulo", "No encuentro Client.txt", "Can't find Client.txt"),
    ("main.sinLog.cab", "CONFIGURACIÓN", "SETUP"),
    ("main.sinLog.texto", "Abre Ajustes (Ctrl+F4) y elige la carpeta logs de Path of Exile 2.",
     "Open Settings (Ctrl+F4) and pick the Path of Exile 2 logs folder."),
    # eventos
    ("main.muerte.titulo", "Has muerto", "You died"),
    ("main.muerte.cab", "MUERTE · {1} EN LA SESIÓN", "DEATH · {1} THIS SESSION"),
    ("main.conseguido", "Conseguido: {1}", "Got it: {1}"),
    ("main.recompensa.cab", "RECOMPENSA PERMANENTE", "PERMANENT REWARD"),
    ("main.zona.aqui", "Aquí: {1} ({2})", "Here: {1} ({2})"),
    ("main.zona.cab", "ZONA · ACTO {1}", "ZONE · ACT {1}"),
    ("main.zona.cabNivel", " · NV ÁREA {1}", " · AREA LV {1}"),
    ("main.zona.alto", "VAS ALTO DE NIVEL", "OVER-LEVELLED"),
    ("main.zona.bajo", "VAS BAJO DE NIVEL", "UNDER-LEVELLED"),
    ("main.zona.titulo", "Has entrado en {1}", "You entered {1}"),
    ("main.nivel.gema", "Próxima gema: nivel {1} al nivel {2}.", "Next gem: level {1} at character level {2}."),
    ("main.nivel.titulo", "¡Nivel {1}!", "Level {1}!"),
    ("main.nivel.cab", "SUBIDA DE NIVEL", "LEVEL UP"),
    ("main.ciudad.subido1", "Has subido {1} nivel desde la última vez: mira armas, botas y anillos en los vendedores.",
     "You've gained {1} level since last time: check vendors for weapons, boots and rings."),
    ("main.ciudad.subidoN", "Has subido {1} niveles desde la última vez: mira armas, botas y anillos en los vendedores.",
     "You've gained {1} levels since last time: check vendors for weapons, boots and rings."),
    ("main.ciudad.titulo", "Revisa los vendedores", "Check the vendors"),
    ("main.ciudad.cab", "CIUDAD · NIVEL {1} · COMERCIO: {2}", "TOWN · LEVEL {1} · TRADE: {2}"),
    ("main.acceso.titulo", "Acceso directo creado", "Shortcut created"),
    ("main.acceso.cab", "ESCRITORIO", "DESKTOP"),
    ("main.acceso.texto", "«Jugar PoE2 + Hooded Helper» abre el juego y el programa a la vez.",
     "\"Jugar PoE2 + Hooded Helper\" launches the game and the program together."),
    ("main.build.activada", "Build activada: {1}", "Build enabled: {1}"),
    ("main.build.texto", "Sus consejos ya salen en el panel y en los avisos.",
     "Its tips now show up in the panel and in the pop-ups."),
    # texto de estado (Ajustes y sistema.txt del diagnóstico)
    ("main.estado.noEncontrado", "NO ENCONTRADO", "NOT FOUND"),
    ("main.estado.lineas", "Líneas leídas: {1}", "Lines read: {1}"),
    ("main.estado.personaje", "Personaje: {1}", "Character: {1}"),
    ("main.estado.pj", "{1} ({2}) nivel {3}", "{1} ({2}) level {3}"),
    ("main.estado.sinPj", "— (sube de nivel o reinicia el juego para detectarlo)",
     "— (level up or restart the game to detect it)"),
    ("main.estado.zona", "Zona: {1} [{2}] · acto {3} · nivel de área {4}", "Zone: {1} [{2}] · act {3} · area level {4}"),
    ("main.estado.consejos", "Consejos: {1} bloques, {2} consejos, {3} líneas ignoradas",
     "Tips: {1} blocks, {2} tips, {3} lines ignored"),
    ("main.estado.build", "Build activa: {1}", "Active build: {1}"),
    ("main.estado.ninguna", "ninguna", "none"),
    ("main.estado.desconocidas", "Zonas desconocidas: ver zonas_desconocidas.txt · frases no reconocidas: frases_desconocidas.txt",
     "Unknown zones: see zonas_desconocidas.txt · unrecognised lines: frases_desconocidas.txt"),
    # comercio, diagnóstico, recarga
    ("main.comercio.abriendo", "Abriendo el comercio (Instant Buyout)…", "Opening the trade site (Instant Buyout)…"),
    ("main.diag.titulo", "Diagnóstico creado", "Diagnostics created"),
    ("main.diag.cab", "DIAGNÓSTICO", "DIAGNOSTICS"),
    ("main.diag.texto", "Está en tu Escritorio. Mándalo a quien te pasó el programa.",
     "It's on your Desktop. Send it to whoever gave you the program."),
    ("main.diag.error", "No se pudo crear el diagnóstico", "Couldn't create the diagnostics"),
    ("main.diag.errorTexto", "Mira errores.txt en la carpeta del programa.", "Check errores.txt in the program folder."),
    ("main.recarga.titulo", "Consejos recargados", "Tips reloaded"),
    ("main.recarga.cab", "MIS NOTAS", "MY NOTES"),
    ("main.recarga.texto", "{1} consejos cargados.", "{1} tips loaded."),
    # bandeja
    ("main.menu.mostrar", "Mostrar / ocultar overlay", "Show / hide overlay"),
    ("main.menu.mover", "Modo mover / marcar casillas", "Move mode / tick boxes"),
    ("main.menu.acto", "Cambiar acto de la checklist", "Switch checklist act"),
    ("main.menu.avisos", "Volver a ver avisos", "Show pop-ups again"),
    ("main.menu.comercio", "Buscar en el comercio (Instant Buyout)", "Search trade (Instant Buyout)"),
    ("main.menu.ajustes", "Ajustes y notas…", "Settings and notes…"),
    ("main.menu.importar", "Importar build…", "Import build…"),
    ("main.menu.acceso", "Crear acceso directo «Jugar PoE2 + Hooded Helper»", "Create \"Jugar PoE2 + Hooded Helper\" shortcut"),
    ("main.menu.recargar", "Recargar consejos", "Reload tips"),
    ("main.menu.carpeta", "Abrir carpeta del programa", "Open program folder"),
    ("main.menu.diag", "Crear diagnóstico para enviar", "Create diagnostics to send"),
    ("main.menu.salir", "Salir", "Exit"),
    # actualizaciones
    ("main.upd.desactivadas", "Actualizaciones desactivadas (sin URL).", "Updates disabled (no URL)."),
    ("main.upd.noComprobar", "No se pudo comprobar: {1}", "Couldn't check: {1}"),
    ("main.upd.alDia", "Ya tienes la última versión ({1}).", "You already have the latest version ({1})."),
    ("main.upd.error", "Error al actualizar: {1}", "Update failed: {1}"),
    ("main.upd.resumen", "Versión {1} · {2} archivos", "Version {1} · {2} files"),
    ("main.upd.hecho", "Actualizado: {1}", "Updated: {1}"),
    ("main.upd.titulo", "Consejos actualizados", "Tips updated"),
    ("main.upd.cab", "ACTUALIZACIÓN", "UPDATE"),
    ("main.opacidad", "Opacidad {1} %", "Opacity {1} %"),
]
ES = {k: es for k, es, en in CLAVES}


def lit(clave):
    """Literal AHK "..." con el texto español de la clave (sin saltos ni comillas en estos textos)."""
    return '"' + ES[clave] + '"'


def T(clave, *args):
    return 'I18n.T("' + clave + '"' + "".join(", " + a for a in args) + ")"


# ---------------------------------------------------------------- sustituciones en el .ahk (antes, después)
# Textos sueltos: el literal "texto" pasa a I18n.T("clave") en todas sus apariciones.
SUELTOS = ["main.prueba.titulo", "main.prueba.cab", "main.prueba.texto",
           "main.sinLog.titulo", "main.sinLog.cab", "main.sinLog.texto",
           "main.recompensa.cab", "main.nivel.cab", "main.ciudad.titulo",
           "main.acceso.titulo", "main.acceso.cab", "main.acceso.texto", "main.build.texto",
           "main.estado.noEncontrado", "main.estado.desconocidas", "main.comercio.abriendo",
           "main.diag.titulo", "main.diag.cab", "main.diag.texto", "main.diag.error", "main.diag.errorTexto",
           "main.recarga.titulo", "main.recarga.cab",
           "main.menu.mostrar", "main.menu.mover", "main.menu.acto", "main.menu.avisos", "main.menu.comercio",
           "main.menu.ajustes", "main.menu.importar", "main.menu.acceso", "main.menu.recargar",
           "main.menu.carpeta", "main.menu.diag", "main.menu.salir",
           "main.upd.desactivadas", "main.upd.titulo", "main.upd.cab"]

REGLAS = [(f"texto {k}", lit(k), T(k)) for k in SUELTOS]

# Textos con variables o repartidos en varias líneas: fragmento exacto de código -> código nuevo.
REGLAS += [
    ("aviso del primer arranque (MsgBox)",
     '''MsgBox("Hooded Helper lee el archivo de registro del juego (Client.txt) en modo SOLO lectura "
            . "para saber tu nivel, la zona en la que estás, tus muertes y las recompensas que consigues, "
            . "y con eso te muestra consejos.`n`n"
            . "No envía teclas ni clics al juego, no lee su memoria ni la pantalla, y no manda nada a internet.`n`n"
            . "Atajos (solo con el juego o el overlay en primer plano):`n"
            . "  F2  mostrar / ocultar`n  Ctrl+F2  modo mover / marcar casillas`n"
            . "  F3  volver a ver los avisos`n  Ctrl+F4  ajustes y notas`n"
            . "  Ctrl+Alt+RePág / AvPág  más / menos transparente`n`n"
            . "No está afiliado a Grinding Gear Games.", "Hooded Helper", "Iconi")''',
     'MsgBox(' + T("main.avisoInicial") + ', "Hooded Helper", "Iconi")'),
    ("aviso de muerte",
     '"Has muerto", "MUERTE · " this.gs.deaths " EN LA SESIÓN")',
     T("main.muerte.titulo") + ", " + T("main.muerte.cab", "this.gs.deaths") + ")"),
    ("recompensa conseguida",
     '"Conseguido: " it["nombre"]', T("main.conseguido", 'it["nombre"]')),
    ("recompensa pendiente en la zona",
     '"Aquí: " it["nombre"] " (" it["premio"] ")"', T("main.zona.aqui", 'it["nombre"]', 'it["premio"]')),
    ("cabecera del aviso de zona",
     'cab := "ZONA · ACTO " this.gs.act (this.gs.areaLevel ? " · NV ÁREA " this.gs.areaLevel : "")',
     'cab := ' + T("main.zona.cab", "this.gs.act") + ' (this.gs.areaLevel ? ' + T("main.zona.cabNivel", "this.gs.areaLevel") + ' : "")'),
    ("nivel alto/bajo en el aviso de zona",
     'cab .= " · " (this.gs.levelDiff > 0 ? "VAS ALTO" : "VAS BAJO") " DE NIVEL"',
     'cab .= " · " I18n.T(this.gs.levelDiff > 0 ? "main.zona.alto" : "main.zona.bajo")'),
    ("título del aviso de zona",
     '"Has entrado en " this.gs.zoneName', T("main.zona.titulo", "this.gs.zoneName")),
    ("próxima gema",
     '"Próxima gema: nivel " this.gs.nextGemLevel " al nivel " this.gs.nextGemAt "."',
     T("main.nivel.gema", "this.gs.nextGemLevel", "this.gs.nextGemAt")),
    ("título de subida de nivel",
     '"¡Nivel " this.gs.level "!"', T("main.nivel.titulo", "this.gs.level")),
    ("niveles subidos (vendedores)",
     '''"Has subido " subidos (subidos = 1 ? " nivel" : " niveles")
            . " desde la última vez: mira armas, botas y anillos en los vendedores."''',
     'I18n.T(subidos = 1 ? "main.ciudad.subido1" : "main.ciudad.subidoN", subidos)'),
    ("cabecera de ciudad",
     '"CIUDAD · NIVEL " lv " · COMERCIO: " StrUpper(StrReplace(StrReplace(hk, "^", "Ctrl+"), "!", "Alt+"))',
     T("main.ciudad.cab", "lv", 'StrUpper(StrReplace(StrReplace(hk, "^", "Ctrl+"), "!", "Alt+"))')),
    ("build activada",
     '"Build activada: " bn', T("main.build.activada", "bn")),
    ("estado: líneas leídas",
     '"Líneas leídas: " this.linesRead', T("main.estado.lineas", "this.linesRead")),
    ("estado: personaje",
     '"Personaje: " (this.gs.character != "" ? this.gs.character " (" this.gs.cls ") nivel " this.gs.level : "— (sube de nivel o reinicia el juego para detectarlo)")',
     T("main.estado.personaje", 'this.gs.character != "" ? ' + T("main.estado.pj", "this.gs.character", "this.gs.cls", "this.gs.level")
       + " : " + T("main.estado.sinPj"))),
    ("estado: zona",
     '"Zona: " this.gs.zoneName " [" this.gs.areaId "] · acto " this.gs.act " · nivel de área " this.gs.areaLevel',
     T("main.estado.zona", "this.gs.zoneName", "this.gs.areaId", "this.gs.act", "this.gs.areaLevel")),
    ("estado: consejos",
     '"Consejos: " st["bloques"] " bloques, " st["consejos"] " consejos, " st["ignoradas"] " líneas ignoradas`n"',
     T("main.estado.consejos", 'st["bloques"]', 'st["consejos"]', 'st["ignoradas"]') + ' "`n"'),
    ("estado: build activa",
     '"Build activa: " (this.tips.BuildPath() != "" ? this.tips.BuildInfo()["nombre"] : "ninguna")',
     T("main.estado.build", 'this.tips.BuildPath() != "" ? this.tips.BuildInfo()["nombre"] : ' + T("main.estado.ninguna"))),
    ("consejos recargados",
     'this.tips.Stats()["consejos"] " consejos cargados."', T("main.recarga.texto", 'this.tips.Stats()["consejos"]')),
    ("actualizar: no se pudo comprobar",
     '"No se pudo comprobar: " r["error"]', T("main.upd.noComprobar", 'r["error"]')),
    ("actualizar: ya al día",
     '"Ya tienes la última versión (" r["versionLocal"] ")."', T("main.upd.alDia", 'r["versionLocal"]')),
    ("actualizar: error",
     '"Error al actualizar: " a["error"]', T("main.upd.error", 'a["error"]')),
    ("actualizar: resumen",
     'txt := "Versión " a["version"] " · " a["actualizados"].Length " archivos"',
     'txt := ' + T("main.upd.resumen", 'a["version"]', 'a["actualizados"].Length')),
    ("actualizar: hecho",
     '"Actualizado: " txt', T("main.upd.hecho", "txt")),
    ("tooltip de opacidad",
     'ToolTip("Opacidad " pp " %")', 'ToolTip(' + T("main.opacidad", "pp") + ')'),
]

# Puesta en marcha de I18n en el main: (descripción, marca de "ya hecho" (regex), antes, después)
MONTAJE = [
    ("#Include lib\\I18n.ahk", r"(?m)^#Include\s+.*I18n\.ahk",
     "#Include lib\\Config.ahk\n", "#Include lib\\Config.ahk\n#Include lib\\I18n.ahk\n"),
    ("I18n.Load + SetLang en App.Start()", r"I18n\.Load\(",
     "        this.cfg := Config.Load(this.cfgPath)\n",
     "        this.cfg := Config.Load(this.cfgPath)\n"
     "        I18n.Load(this.dir \"\\lang\"), I18n.SetLang(this.Lang())     ; textos de la interfaz (lang\\*.ini)\n"),
    ("cambio de idioma en App.ApplyConfig()", r"lang0 := I18n\.Lang",
     "        oldLog := this.cfg[\"general\"][\"rutaLog\"]\n        this.cfg := c\n",
     "        oldLog := this.cfg[\"general\"][\"rutaLog\"]\n        lang0 := I18n.Lang\n        this.cfg := c\n"
     "        if (I18n.SetLang(this.Lang()) != lang0) {      ; idioma cambiado en Ajustes\n"
     "            this.BuildTray()\n"
     "            this.importer := \"\"                      ; la ventana de importar se crea de nuevo en el idioma nuevo\n"
     "        }\n"),
]


def convertir(src):
    """Devuelve (src_nuevo, hechos, ya, faltan)."""
    hechos, ya, faltan = [], [], []
    for desc, marca, antes, despues in MONTAJE:
        if re.search(marca, src):
            ya.append(desc)
        elif src.count(antes) == 1:
            src = src.replace(antes, despues)
            hechos.append(desc)
        else:
            faltan.append((desc, antes))
    for desc, antes, despues in REGLAS:
        if antes in src:
            src = src.replace(antes, despues)
            hechos.append(desc)
        elif despues in src:
            ya.append(desc)
        else:
            faltan.append((desc, antes))
    return src, hechos, ya, faltan


def escribir_ini(dir_lang):
    os.makedirs(dir_lang, exist_ok=True)
    i18n_ini.set_keys(os.path.join(dir_lang, "es.ini"), "es", SECCION, [(k, es) for k, es, en in CLAVES])
    i18n_ini.set_keys(os.path.join(dir_lang, "en.ini"), "en", SECCION, [(k, en) for k, es, en in CLAVES])


def main(argv):
    import argparse
    ap = argparse.ArgumentParser(description="Internacionaliza los textos visibles de HoodedHelper.ahk")
    ap.add_argument("ahk", nargs="?", default=os.path.join(os.path.dirname(AQUI), "HoodedHelper.ahk"))
    ap.add_argument("--lang", help="carpeta de es.ini/en.ini (por defecto: lang junto al .ahk)")
    ap.add_argument("--solo-ini", action="store_true", help="solo escribe las claves en los .ini")
    ap.add_argument("--comprobar", action="store_true", help="no escribe nada; dice qué cambiaría")
    o = ap.parse_args(argv)
    ahk = os.path.abspath(o.ahk)
    dir_lang = o.lang or os.path.join(os.path.dirname(ahk), "lang")

    if o.solo_ini:
        escribir_ini(dir_lang)
        print(f"Claves main.* ({len(CLAVES)}) escritas en {dir_lang}/es.ini y en.ini")
        return 0
    if not os.path.isfile(ahk):
        print(f"ERROR: no existe {ahk}", file=sys.stderr)
        return 1
    raw = open(ahk, "rb").read()
    bom = raw.startswith(b"\xef\xbb\xbf")
    crlf = b"\r\n" in raw
    src = raw.decode("utf-8-sig").replace("\r\n", "\n")
    nuevo, hechos, ya, faltan = convertir(src)
    if faltan:
        print(f"ERROR: {len(faltan)} texto(s) no encontrados en {ahk} (ni en español ni ya convertidos). "
              "No se ha escrito nada. Revisa si ese código ha cambiado y actualiza REGLAS en tools/i18n_main.py:",
              file=sys.stderr)
        for desc, antes in faltan:
            print(f"  - {desc}: se esperaba  {antes.splitlines()[0][:110]}", file=sys.stderr)
        return 1
    if o.comprobar:
        print(f"OK: {len(hechos)} cambios pendientes, {len(ya)} ya hechos. (No se ha escrito nada.)")
        return 0
    if nuevo != src:
        out = nuevo.replace("\n", "\r\n") if crlf else nuevo
        open(ahk, "wb").write((b"\xef\xbb\xbf" if bom else b"") + out.encode("utf-8"))
    escribir_ini(dir_lang)
    print(f"{ahk}: {len(hechos)} cambios, {len(ya)} ya estaban. Claves main.* ({len(CLAVES)}) en {dir_lang}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
