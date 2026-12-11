#Requires AutoHotkey v2.0
; =============================================================================
; Config.ahk — leer y guardar config.ini de Hooded Helper
;
;   cfg := Config.Load(A_ScriptDir "\config.ini")      ; Map de Maps, siempre completo
;   cfg["general"]["opacidadPanel"]  ; 20-100 (%)
;   cfg["atajos"]["mostrar"]         ; "F2" (sintaxis de Hotkey de AHK)
;   cfg["posicion"]["panelX"]        ; Integer o "" (= automático)
;   Config.Save(A_ScriptDir "\config.ini", cfg)
;   alfa := Config.Alpha(cfg, "opacidadAvisos")   ; % -> 0-255 para WinSetTransparent (defecto: opacidadPanel)
;   f := Config.Factor(cfg)        ; factor de escala para el overlay (escala × tamanoLetra), p. ej. 1.25
;
; Formato (secciones y claves):
;   [general]  rutaLog (vacío = detectar), opacidadPanel (20-100, 85), opacidadAvisos (20-100, 90),
;              atenuar (1/0, 1), atenuarSeg (5-120, 20), opacidadAtenuada (10-100, 35),
;              avisos (1/0, 1), diseño (checklist = panel de la build),
;              build (archivo .json dentro de builds\, vacío = ninguna; se guarda solo el nombre,
;              ".json" se añade si falta y un ".txt" antiguo pasa a ".json"), buildAuto (1/0, 1: sin
;              build elegida, activar la primera de builds\ cuya ascendencia o clase case con el
;              personaje; ver BuildData.FindBuildFor)
;              escala ("auto" | 100 | 125 | 150 | 200, "auto" = A_ScreenDPI/96; otro número se
;              ajusta al más cercano de la lista), tamanoLetra (80-150 %, 100),
;              mascota (1/0, 1), mascotaAlto (60-140 px a escala 1, 84), sonido (1/0, 0, reservado),
;              asistenteHecho (1/0, 0: el asistente de inicio ya se completó),
;              idioma ("auto" | "es" | "en", "auto" = el de Windows, ver Config.Idioma),
;              conWindows (1/0, 0: acceso directo en la carpeta Inicio de Windows),
;              esperarJuego (1/0, 1: sin el juego abierto, esperar en la bandeja sin mostrar nada),
;              cerrarConJuego (1/0, 0: salir al cerrarse PoE2), botonRegex (1/0, 1: botón de regex junto al panel),
;              mascotaPersonaje (carpeta de assets\mascota\<id>\, "encapuchado"; otra: "picaro";
;              se guarda en minúsculas, solo a-z 0-9 _ -),
;              arbolAlPasar (1/0, 1: minimapa del árbol al dejar el ratón quieto sobre una pasiva clave del panel)
;              Compatibilidad: si solo existe la clave vieja "opacidad", vale para panel y avisos
;              (Save la sustituye por las dos nuevas).
;   [atajos]   mostrar=F2, interactivo=^F2, avisos=F3, ajustes=^F4, masOpaco=^!PgUp, menosOpaco=^!PgDn,
;              comercio=^F5 (abre la búsqueda de comercio de la siguiente base de la build),
;              ocultarCon=M (teclas del JUEGO, separadas por comas, que abren paneles a pantalla completa,
;              p. ej. la tienda: el overlay se oculta mientras están abiertos; solo se escuchan, nunca se
;              envía nada; vacío = no ocultar)
;              (^ Ctrl, ! Alt, + Mayús, # Win)
;   [posicion] panelX, panelY   (px de pantalla; vacío = automático)
;              avisosX, avisosY: claves ANTIGUAS. Siguen en Defaults() (vacías) para quien las lea, pero
;              ya no se guardan: si llegan con valor (config.ini viejo o un Map hecho por código antiguo)
;              Normalize las pasa a [avisos] x, y (ganan ellas) y las deja vacías; Save las borra del archivo.
;   [avisos]   posición y formato de los avisos emergentes (Toasts):
;              x, y (px de pantalla de la esquina del primer aviso; vacío = automático; con
;              direccion=arriba, y es el borde de ABAJO del primer aviso), ancho (260-460 px a escala 1, 340),
;              maxVisibles (1-6, 3), direccion ("abajo" | "arriba", abajo), duracion (3-60 s, 8),
;              duracionImportante (3-120 s, 15)
;   [comercio] liga (texto, "Standard"; vacío -> "Standard")
;   [regex]    entradas del usuario "nombre=expresión" (vacía por defecto). Se leen tal cual (sin
;              quitar comillas ni ";"): cfg["regex"] es un Map nombre -> expresión. Save borra del
;              archivo las que ya no estén en el Map. Los presets de serie están en data\regex.txt.
;   [actualizacion] url (URL base del manifest, por defecto Config.UrlOficial; vacío = desactivado;
;              sin "/" final), auto (1/0, 1), programa ("auto" | "avisar" | "no", auto: versión nueva
;              del PROGRAMA desde las releases de GitHub; ver lib\AutoUpdate.ahk)
;
; El archivo se guarda en UTF-16 LE con BOM: es la única codificación con la que
; IniRead/IniWrite (API de Windows) leen bien acentos y eñes (clave "diseño", rutas
; con tildes). Si el usuario lo guarda en UTF-8, Load lo lee igualmente (vía copia
; temporal) y Save lo convierte a UTF-16 conservando los comentarios.
; Las claves desconocidas se conservan. Si al guardar falta en el archivo alguna clave
; del esquema (config.ini de una versión anterior), se añade con su comentario de
; DefaultText() al final de su sección. Nunca lanza excepciones en Load.
; =============================================================================

class Config {
    ; Orden de secciones y claves (también el orden de escritura)
    static Esquema := [
        ["general", ["rutaLog", "opacidadPanel", "opacidadAvisos", "atenuar", "atenuarSeg",
            "opacidadAtenuada", "avisos", "diseño", "build", "buildAuto", "escala", "tamanoLetra",
            "mascota", "mascotaAlto", "sonido", "asistenteHecho", "idioma", "conWindows", "esperarJuego",
            "cerrarConJuego", "botonRegex", "mascotaPersonaje", "arbolAlPasar"]],
        ["atajos", ["mostrar", "interactivo", "avisos", "ajustes", "masOpaco", "menosOpaco", "comercio", "ocultarCon"]],
        ["posicion", ["panelX", "panelY"]],
        ["avisos", ["x", "y", "ancho", "maxVisibles", "direccion", "duracion", "duracionImportante"]],
        ["comercio", ["liga"]],
        ["actualizacion", ["url", "auto", "programa"]],
        ["regex", []]]                       ; claves libres (nombre=expresión)

    ; Actualizaciones: URL base por defecto (raíz del repositorio = carpeta del programa, con
    ; manifest.txt en la raíz) y página del proyecto
    static UrlOficial := "https://raw.githubusercontent.com/DavidFernandezCano/Hooded-Helper/main"
    static UrlProyecto := "https://github.com/DavidFernandezCano/Hooded-Helper"

    ; Valores válidos de general.escala (además de "auto")
    static Escalas := [100, 125, 150, 200]

    static Defaults() {
        return Map(
            "general", Map("rutaLog", "", "opacidadPanel", 85, "opacidadAvisos", 90, "atenuar", 1,
                "atenuarSeg", 20, "opacidadAtenuada", 35, "avisos", 1, "diseño", "checklist",
                "build", "", "buildAuto", 1, "escala", "auto", "tamanoLetra", 100, "mascota", 1,
                "mascotaAlto", 84, "sonido", 0, "asistenteHecho", 0, "idioma", "auto", "conWindows", 0,
                "esperarJuego", 1, "cerrarConJuego", 0, "botonRegex", 1, "mascotaPersonaje", "encapuchado",
                "arbolAlPasar", 1),
            "atajos", Map("mostrar", "F2", "interactivo", "^F2", "avisos", "F3", "ajustes", "^F4",
                "masOpaco", "^!PgUp", "menosOpaco", "^!PgDn", "comercio", "^F5", "ocultarCon", "M"),
            "posicion", Map("panelX", "", "panelY", "", "avisosX", "", "avisosY", ""),
            "avisos", Map("x", "", "y", "", "ancho", 340, "maxVisibles", 3, "direccion", "abajo",
                "duracion", 8, "duracionImportante", 15),
            "comercio", Map("liga", "auto"),
            "actualizacion", Map("url", Config.UrlOficial, "auto", 1, "programa", "auto"),
            "regex", Map())
    }

    ; Devuelve un Map de Maps con todos los valores (los que falten, por defecto).
    static Load(ruta) {
        cfg := Config.Defaults()
        if (ruta = "" || !FileExist(ruta))
            return cfg
        leer := ruta, tmp := "", vistas := Map()
        try {
            if !Config._EsUtf16(ruta) {
                ; IniRead interpretaría UTF-8 como ANSI: leer desde una copia UTF-16
                tmp := A_Temp "\poe2cfg_" A_TickCount "_" Random(1000, 9999) ".ini"
                Config._EscribirUtf16(tmp, FileRead(ruta, "UTF-8"))
                leer := tmp
            }
            for _, sec in Config.Esquema {
                nombre := sec[1]
                bloque := ""
                try bloque := IniRead(leer, nombre)
                for _, linea in StrSplit(bloque, "`n", "`r") {
                    p := InStr(linea, "=")
                    if (p < 2)
                        continue
                    k := Trim(SubStr(linea, 1, p - 1))
                    v := Trim(SubStr(linea, p + 1))
                    if (nombre = "regex") {             ; tal cual: las expresiones llevan comillas y ;
                        if (k != "" && SubStr(k, 1, 1) != ";")
                            cfg["regex"][k] := v
                        continue
                    }
                    v := RegExReplace(v, "\s+;.*$")        ; comentario al final de la línea
                    if (StrLen(v) >= 2 && SubStr(v, 1, 1) = '"' && SubStr(v, -1) = '"')
                        v := SubStr(v, 2, -1)
                    clave := Config._ClaveCanonica(cfg[nombre], k)
                    cfg[nombre][clave] := v
                    vistas[nombre "." clave] := true
                }
            }
            ; compatibilidad: "opacidad" (versión anterior) -> panel y avisos
            g := cfg["general"]
            if g.Has("opacidad") {
                for k in ["opacidadPanel", "opacidadAvisos"]
                    if !vistas.Has("general." k)
                        g[k] := g["opacidad"]
                g.Delete("opacidad")
            }
        }
        if (tmp != "")
            try FileDelete(tmp)
        return Config.Normalize(cfg)
    }

    ; Escribe cfg en ruta. Crea el archivo comentado si no existe. Devuelve true/false.
    static Save(ruta, cfg) {
        try {
            cfg := Config.Normalize(Config.Clone(cfg))
            if !FileExist(ruta)
                Config.WriteDefault(ruta)
            else if !Config._EsUtf16(ruta)
                Config._EscribirUtf16(ruta, FileRead(ruta, "UTF-8"))
            try Config._AnadirClavesQueFaltan(ruta)         ; claves nuevas con su comentario
            try IniDelete(ruta, "general", "opacidad")      ; clave antigua
            for k in ["avisosX", "avisosY"] {                ; claves antiguas: ahora [avisos] x, y
                try IniDelete(ruta, "posicion", k)
                cfg["posicion"].Delete(k)
            }
            try Config._BorrarRegexQuitadas(ruta, cfg["regex"])
            for nombre, claves in cfg {
                if !IsObject(claves)
                    continue
                for k, v in claves
                    IniWrite(String(v), ruta, nombre, k)
            }
            return true
        } catch {
            return false
        }
    }

    ; Escribe el config.ini por defecto, comentado (UTF-16 LE con BOM, CRLF)
    static WriteDefault(ruta) {
        Config._EscribirUtf16(ruta, Config.DefaultText())
    }

    ; Ajusta tipos y rangos (opacidades, segundos, 1/0, posiciones Integer o "")
    static Normalize(cfg) {
        d := Config.Defaults()
        for nombre, claves in d {
            if !cfg.Has(nombre) || !IsObject(cfg[nombre])
                cfg[nombre] := Map()
            for k, v in claves
                if !cfg[nombre].Has(k)
                    cfg[nombre][k] := v
        }
        g := cfg["general"]
        g["rutaLog"] := Trim(String(g["rutaLog"]), " `t`"")
        if g.Has("opacidad") {                      ; clave antigua en un Map hecho a mano
            for k in ["opacidadPanel", "opacidadAvisos"]
                if (g[k] = d["general"][k])
                    g[k] := g["opacidad"]
            g.Delete("opacidad")
        }
        for k, r in Config.Rangos
            g[k] := Max(r[1], Min(r[2], Config._Int(g[k], d["general"][k])))
        for k in ["avisos", "atenuar", "buildAuto", "mascota", "sonido", "asistenteHecho", "conWindows",
                "esperarJuego", "cerrarConJuego", "botonRegex", "arbolAlPasar"]
            g[k] := Config._Bool(g[k], d["general"][k])
        g["escala"] := Config.NormEscala(g["escala"])
        idi := StrLower(Trim(String(g["idioma"])))
        g["idioma"] := (idi = "es" || idi = "en") ? idi : "auto"
        mp := StrLower(Trim(String(g["mascotaPersonaje"]), " `t`"\/"))
        g["mascotaPersonaje"] := RegExMatch(mp, "^[a-z0-9_\-]+$") ? mp : d["general"]["mascotaPersonaje"]
        if (Trim(String(g["diseño"])) = "")
            g["diseño"] := "checklist"
        g["build"] := Config.NormBuild(g["build"])
        for k, v in cfg["atajos"]
            cfg["atajos"][k] := Trim(String(v))
        oc := ""                                    ; "m, i ,," -> "m,i"
        for t in StrSplit(cfg["atajos"]["ocultarCon"], ",", " `t")
            if (t != "")
                oc .= (oc = "" ? "" : ",") t
        cfg["atajos"]["ocultarCon"] := oc
        for k, v in cfg["posicion"] {
            s := Trim(String(v))
            cfg["posicion"][k] := RegExMatch(s, "^-?\d+$") ? Integer(s) : ""
        }
        av := cfg["avisos"]
        for k in ["x", "y"] {
            s := Trim(String(av[k]))
            av[k] := RegExMatch(s, "^-?\d+$") ? Integer(s) : ""
        }
        ; claves antiguas [posicion] avisosX/avisosY: si traen valor, pasan a [avisos] x, y
        p := cfg["posicion"]
        if (p["avisosX"] != "" && p["avisosY"] != "")
            av["x"] := p["avisosX"], av["y"] := p["avisosY"]
        p["avisosX"] := "", p["avisosY"] := ""
        for k, r in Config.RangosAvisos
            av[k] := Max(r[1], Min(r[2], Config._Int(av[k], d["avisos"][k])))
        av["direccion"] := Config.NormDireccion(av["direccion"])
        liga := Trim(String(cfg["comercio"]["liga"]), " `t`"")
        cfg["comercio"]["liga"] := (liga = "") ? d["comercio"]["liga"] : liga
        u := cfg["actualizacion"]
        u["url"] := RTrim(Trim(String(u["url"]), " `t`""), "/")
        u["auto"] := Config._Bool(u["auto"], d["actualizacion"]["auto"])
        u["programa"] := Config.NormProgramaUpd(u["programa"])
        rx := Map(), rx.CaseSense := "Off"     ; como el .ini: "Botas" y "botas" son la misma
        for k, v in cfg["regex"] {
            k := Trim(String(k)), v := Trim(StrReplace(StrReplace(String(v), "`r"), "`n", " "))
            if Config.NombreRegexValido(k) && (v != "")
                rx[k] := v
        }
        cfg["regex"] := rx
        return cfg
    }

    ; Nombre válido para [regex]: no vacío, sin "=", sin saltos de línea, sin "[" ni ";" al principio
    static NombreRegexValido(k) {
        k := Trim(String(k))
        return (k != "" && !InStr(k, "=") && !RegExMatch(k, "[\r\n]") && !RegExMatch(k, "^[\[;]"))
    }

    ; Idioma efectivo: "es" o "en". "auto" = el de Windows (A_Language: el byte bajo del LANGID
    ; = 0A es español, p. ej. 0C0A, 040A, 080A; cualquier otro -> inglés)
    static Idioma(cfg, lang := A_Language) {
        g := (cfg is Map && cfg.Has("general")) ? cfg["general"] : Map()
        i := g.Has("idioma") ? StrLower(Trim(String(g["idioma"]))) : "auto"
        if (i = "es" || i = "en")
            return i
        return (StrUpper(SubStr(lang, -2)) = "0A") ? "es" : "en"
    }

    ; Presets de serie de data\regex.txt: [preset Nombre] + regex=... + nivel=A-B (+ otras claves).
    ; -> Array de Map(nombre, regex, nivel, nivelMin, nivelMax, ...). Sin archivo -> [].
    static LeerPresetsRegex(ruta) {
        out := []
        if (ruta = "" || !FileExist(ruta))
            return out
        txt := ""
        try txt := FileRead(ruta, "UTF-8")
        cur := ""
        for _, l in StrSplit(txt, "`n", "`r") {
            lt := Trim(l, " `t" Chr(0xFEFF))
            if (lt = "" || SubStr(lt, 1, 1) = "#" || SubStr(lt, 1, 1) = ";")
                continue
            if RegExMatch(lt, "i)^\[\s*preset\s+(.+?)\s*\]$", &m) {
                cur := Map("nombre", m[1], "regex", "", "nivel", "", "nivelMin", "", "nivelMax", "")
                out.Push(cur)
                continue
            }
            if (SubStr(lt, 1, 1) = "[") {
                cur := ""
                continue
            }
            p := InStr(lt, "=")
            if (!IsObject(cur) || p < 2)
                continue
            k := StrLower(Trim(SubStr(lt, 1, p - 1))), v := Trim(SubStr(lt, p + 1))
            cur[k] := v
            if (k = "nivel" && RegExMatch(v, "^(\d+)\s*-\s*(\d+)$", &mn))
                cur["nivelMin"] := Integer(mn[1]), cur["nivelMax"] := Integer(mn[2])
        }
        res := []
        for _, p in out
            if (p["regex"] != "")
                res.Push(p)
        return res
    }

    ; "auto", "", "AUTO" -> "auto"; "125", "125%", 1.25 -> 125; otro número -> el más cercano de Escalas
    static NormEscala(v) {
        s := StrLower(Trim(String(v), " `t`"%"))
        if (s = "" || s = "auto")
            return "auto"
        if !IsNumber(s)
            return "auto"
        n := Number(s)
        if (n > 0 && n <= 3)              ; factor escrito a mano (1.25)
            n := n * 100
        mejor := Config.Escalas[1]
        for e in Config.Escalas
            if (Abs(e - n) < Abs(mejor - n))
                mejor := e
        return mejor
    }

    ; Factor de escala del overlay: (escala "auto" ? dpi/96 : escala/100) × tamanoLetra/100,
    ; redondeado a 2 decimales, como Float (1.0 = como en la versión sin escala)
    static Factor(cfg, dpi := A_ScreenDPI) {
        g := cfg.Has("general") ? cfg["general"] : Map()
        e := Config.NormEscala(g.Has("escala") ? g["escala"] : "auto")
        base := (e = "auto") ? (dpi > 0 ? dpi : 96) / 96 : e / 100
        r := Config.Rangos["tamanoLetra"]
        letra := Max(r[1], Min(r[2], Config._Int(g.Has("tamanoLetra") ? g["tamanoLetra"] : 100, 100)))
        return Round(base * letra) / 100      ; Float limpio (1.8, no "1.80")
    }

    ; "builds\Mi build" -> "Mi build.json"; "Vieja.txt" (formato antiguo) -> "Vieja.json";
    ; "(ninguna)", "ninguna" o "" -> ""
    static NormBuild(v) {
        s := Trim(String(v), " `t`"")
        if (s = "")
            return ""
        SplitPath(StrReplace(s, "/", "\"), &s)
        s := Trim(s)
        if (s = "" || RegExMatch(s, "i)^\(?(ninguna|none)\)?$"))
            return ""
        s := RegExReplace(s, "i)\.txt$")
        if !RegExMatch(s, "i)\.json$")
            s .= ".json"
        return s
    }

    ; Dirección de apilado de los avisos: "arriba" (arriba, up, ↑) o "abajo" (todo lo demás)
    ; [actualizacion] programa: "auto" (instalar sola la versión nueva), "avisar" o "no"; otro -> "auto"
    static NormProgramaUpd(v) {
        s := StrLower(Trim(String(v), " `t`""))
        return (s = "avisar" || s = "no") ? s : "auto"
    }

    static NormDireccion(v) {
        s := StrLower(Trim(String(v), " `t`""))
        return (s = "arriba" || s = "up" || s = "↑" || s = "hacia arriba") ? "arriba" : "abajo"
    }

    ; Rangos válidos de los valores numéricos de [general]
    static Rangos := Map("opacidadPanel", [20, 100], "opacidadAvisos", [20, 100],
        "atenuarSeg", [5, 120], "opacidadAtenuada", [10, 100], "tamanoLetra", [80, 150],
        "mascotaAlto", [60, 140])

    ; Rangos de [avisos] (ancho en px a escala 1, duraciones en segundos)
    static RangosAvisos := Map("ancho", [260, 460], "maxVisibles", [1, 6], "duracion", [3, 60],
        "duracionImportante", [3, 120])

    ; % de la clave indicada (opacidadPanel, opacidadAvisos, opacidadAtenuada) -> 0-255
    static Alpha(cfg, clave := "opacidadPanel") {
        g := cfg["general"]
        pct := g.Has(clave) ? Config._Int(g[clave], 85) : 85
        return Round(Max(0, Min(100, pct)) * 255 / 100)
    }

    static Clone(cfg) {
        out := Map()
        for k, v in cfg
            out[k] := (v is Map) ? Config.Clone(v) : v
        return out
    }

    static DefaultText() {
        t := "
        (
; =============================================================================
; Hooded Helper — config.ini
; Lo normal es cambiarlo desde la ventana de ajustes (Ctrl+F4). Si lo editas a
; mano, guárdalo con el programa cerrado. Las líneas que empiezan por ; son
; comentarios. Guarda el archivo como "Unicode" (UTF-16) si usas acentos.
; =============================================================================

[general]
; Ruta completa de Client.txt. Vacío = detectarla sola (juego abierto, Steam,
; rutas por defecto). Ejemplo:
; rutaLog=C:\Program Files (x86)\Steam\steamapps\common\Path of Exile 2\logs\Client.txt
rutaLog=
; Opacidad en %: 100 = opaco; cuanto más bajo, más translúcido.
; Panel de la build, de 20 a 100:
opacidadPanel=85
; Avisos emergentes, de 20 a 100:
opacidadAvisos=90
; Atenuar el panel cuando no pasa nada: 1 = sí, 0 = no. Tras atenuarSeg segundos
; sin eventos (subida de nivel, muerte, vuelta a la ciudad...) el panel baja a
; opacidadAtenuada y vuelve a su opacidad normal en cuanto pasa algo.
atenuar=1
; Segundos sin eventos antes de atenuar (5 a 120)
atenuarSeg=20
; Opacidad del panel atenuado en % (10 a 100)
opacidadAtenuada=35
; Avisos emergentes (subida de nivel, gemas y bases nuevas de la build, muerte...):
; 1 = sí, 0 = no. Su posición y formato están en la sección [avisos].
avisos=1
; Diseño del overlay. De momento solo existe "checklist" (el panel de la build).
diseño=checklist
; Build activa: nombre del archivo .json dentro de la carpeta builds\ (p. ej.
; build=Ice Strike Invoker.json). Mejor elígela en Ajustes → Build.
; Vacío = ninguna (o la automática, ver buildAuto).
build=
; Si build está vacío: 1 = activar sola la primera build de builds\ cuya
; ascendencia o clase coincida con la del personaje detectado; 0 = ninguna.
buildAuto=1
; Tamaño del overlay (panel, avisos y mascota): auto = el de Windows (escala de
; pantalla), o 100, 125, 150 o 200 (%).
escala=auto
; Tamaño de la letra en %, de 80 a 150. Se multiplica por la escala.
tamanoLetra=100
; Mascota (el encapuchado junto al panel): 1 = mostrarla, 0 = no.
mascota=1
; Alto de la mascota en píxeles a escala 100 %, de 60 a 140.
mascotaAlto=84
; Qué mascota: nombre de su carpeta en assets\mascota\ (encapuchado, picaro...).
mascotaPersonaje=encapuchado
; Sonidos: 1 = sí, 0 = no. Reservado para una versión futura (ahora no hace nada).
sonido=0
; Idioma: auto = el de Windows (español si Windows está en español; si no, inglés),
; es = español, en = inglés.
idioma=auto
; Arrancar con Windows: 1 = sí (acceso directo en la carpeta Inicio), 0 = no.
; Cámbialo desde la ventana de ajustes para que se cree o se quite el acceso directo.
conWindows=0
; 1 = si el juego no está abierto, esperar en la bandeja sin mostrar nada hasta que
; se abra; 0 = mostrar el panel siempre.
esperarJuego=1
; 1 = cerrar el programa cuando se cierre Path of Exile 2; 0 = seguir abierto.
cerrarConJuego=0
; Botón de regex (búsquedas para tiendas y alijo) junto al panel: 1 = sí, 0 = no.
botonRegex=1
; Minimapa del árbol al dejar el ratón quieto (medio segundo) sobre una pasiva
; clave del panel: 1 = sí, 0 = no (sigue funcionando el clic con Ctrl+F2).
arbolAlPasar=1
; 1 = el asistente de inicio ya se completó (no se vuelve a abrir solo).
; Ponlo a 0 para que salga otra vez al arrancar.
asistenteHecho=0

[atajos]
; Sintaxis de AutoHotkey: ^ = Ctrl, ! = Alt, + = Mayús, # = Windows.
; Ejemplos: F2, ^F2 (Ctrl+F2), +F5 (Mayús+F5), !q (Alt+Q). Solo controlan
; las ventanas del programa: nunca se envía nada al juego.
; Mostrar u ocultar el overlay
mostrar=F2
; Modo interactivo: mover el panel y los avisos (vuelve a pulsar para salir)
interactivo=^F2
; Volver a ver los últimos avisos
avisos=F3
; Abrir esta ventana de ajustes y notas
ajustes=^F4
; Panel más opaco / menos opaco (pasos de 5 %). PgUp = RePág, PgDn = AvPág
masOpaco=^!PgUp
menosOpaco=^!PgDn
; Abrir en el navegador la búsqueda de comercio de la siguiente base de la build
comercio=^F5
; Ocultar el overlay al abrir paneles del juego a pantalla completa (la tienda...):
; teclas del juego separadas por comas (p. ej. M o M,I). Solo se escucha la tecla
; (nunca se envía nada al juego); vuelve con la misma tecla, Esc o al cambiar de zona.
; Vacío = no ocultar.
ocultarCon=M

[posicion]
; Posición del panel en píxeles de pantalla (esquina superior izquierda).
; Vacío = automática. Se guarda sola al arrastrarlo en modo interactivo.
panelX=
panelY=

[avisos]
; Posición de los avisos emergentes en píxeles de pantalla: esquina superior
; izquierda del primer aviso (con direccion=arriba, y es su borde de abajo).
; Vacío = automática (arriba a la derecha). Mejor colócalos desde Ajustes → Avisos
; → «Colocar avisos…» o arrastrándolos en modo interactivo.
x=
y=
; Ancho de cada aviso en píxeles a escala 100 %, de 260 a 460.
ancho=340
; Cuántos avisos se ven a la vez como máximo, de 1 a 6.
maxVisibles=3
; Hacia dónde se apilan: abajo (el primero arriba) o arriba (el primero abajo).
direccion=abajo
; Segundos que se ve cada aviso (3 a 60) y los importantes (3 a 120).
duracion=8
duracionImportante=15

[comercio]
; Liga de las búsquedas de comercio (pathofexile.com/trade2), siempre con compra
; instantánea. auto = Standard hasta la salida de la 1.0 (11-dic-2026) y después la liga
; nueva "Conquerors of Wraeclast" (data\comercio.txt). También puedes escribir el nombre exacto.
liga=auto

[actualizacion]
; Dirección base (GitHub) de donde descargar datos y builds nuevos: se lee
; <url>/manifest.txt. Vacío = actualizaciones desactivadas.
; Proyecto: https://github.com/DavidFernandezCano/Hooded-Helper
url=https://raw.githubusercontent.com/DavidFernandezCano/Hooded-Helper/main
; Comprobar si hay actualizaciones al arrancar: 1 = sí, 0 = no.
auto=1
; Versión nueva del programa (exe): auto = se instala sola al arrancar con el juego
; cerrado; avisar = solo avisa; no = nada. Con auto=0 o url vacía, nada.
programa=auto

[regex]
; Tus expresiones para buscar en tiendas y en el alijo (Ctrl+F en el juego), una
; por línea: nombre=expresión. Ejemplo:
; botas rápidas="movement speed"
; Las de serie están en data\regex.txt. Mejor añádelas desde la ventana de ajustes.
        )"
        return StrReplace(StrReplace(t, "`r`n", "`n"), "`n", "`r`n") "`r`n"
    }

    ; ---------------------------------------------------------------- internos --
    ; Añade al archivo (UTF-16) las claves del esquema que falten, con el comentario que
    ; las precede en DefaultText(), al final de su sección (o la sección entera si falta).
    static _AnadirClavesQueFaltan(ruta) {
        txt := LTrim(FileRead(ruta, "UTF-16"), Chr(0xFEFF))
        lineas := StrSplit(StrReplace(txt, "`r`n", "`n"), "`n")
        bloques := Config._BloquesPorDefecto()
        cambiado := false
        for _, sec in Config.Esquema {
            nombre := sec[1]
            ; rango de la sección: [ini, fin] (índices de línea, fin = última línea antes de la siguiente sección)
            ini := 0, fin := lineas.Length
            for i, l in lineas {
                lt := Trim(l)
                if (!ini && lt = "[" nombre "]")
                    ini := i
                else if (ini && RegExMatch(lt, "^\[.*\]$")) {
                    fin := i - 1
                    break
                }
            }
            if (!sec[2].Length) {               ; sección de claves libres ([regex])
                if !ini {
                    if (lineas.Length && Trim(lineas[lineas.Length]) != "")
                        lineas.Push("")
                    for _, l in Config._CabeceraSeccion(nombre)
                        lineas.Push(l)
                    cambiado := true
                }
                continue
            }
            faltan := []
            for _, k in sec[2] {
                presente := false
                if ini
                    Loop fin - ini {
                        l := lineas[ini + A_Index]
                        if RegExMatch(l, "i)^\s*\Q" k "\E\s*=") || (k = "diseño" && RegExMatch(l, "i)^\s*diseno\s*=")) {
                            presente := true
                            break
                        }
                    }
                if !presente && bloques.Has(nombre "." k)
                    faltan.Push(bloques[nombre "." k])
            }
            if !faltan.Length
                continue
            cambiado := true
            nuevas := []
            for _, b in faltan
                for _, l in b
                    nuevas.Push(l)
            if !ini {
                if (lineas.Length && Trim(lineas[lineas.Length]) != "")
                    lineas.Push("")
                lineas.Push("[" nombre "]")
                for _, l in nuevas
                    lineas.Push(l)
                continue
            }
            ; insertar tras la última línea no vacía de la sección
            pos := fin
            while (pos > ini && Trim(lineas[pos]) = "")
                pos -= 1
            for j, l in nuevas
                lineas.InsertAt(pos + j, l)
        }
        if !cambiado
            return false
        out := ""
        for i, l in lineas
            out .= (i > 1 ? "`n" : "") l
        Config._EscribirUtf16(ruta, out)
        return true
    }

    ; Líneas de DefaultText() desde "[nombre]" hasta la siguiente sección (sin líneas vacías finales)
    static _CabeceraSeccion(nombre) {
        out := [], dentro := false
        for _, l in StrSplit(StrReplace(Config.DefaultText(), "`r`n", "`n"), "`n") {
            if RegExMatch(Trim(l), "^\[(.+)\]$", &m) {
                if dentro
                    break
                dentro := (m[1] = nombre)
            }
            if dentro
                out.Push(l)
        }
        while (out.Length && Trim(out[out.Length]) = "")
            out.Pop()
        return out
    }

    ; Borra de [regex] del archivo las entradas que no están en rx (las comentadas se quedan)
    static _BorrarRegexQuitadas(ruta, rx) {
        bloque := ""
        try bloque := IniRead(ruta, "regex")
        for _, linea in StrSplit(bloque, "`n", "`r") {
            p := InStr(linea, "=")
            if (p < 2)
                continue
            k := Trim(SubStr(linea, 1, p - 1))
            if (SubStr(k, 1, 1) != ";" && !rx.Has(k))
                IniDelete(ruta, "regex", k)
        }
    }

    ; "seccion.clave" -> Array de líneas (comentarios que la preceden + "clave=valor") de DefaultText()
    static _BloquesPorDefecto() {
        static cache := ""
        if IsObject(cache)
            return cache
        cache := Map()
        sec := "", coment := []
        for _, l in StrSplit(StrReplace(Config.DefaultText(), "`r`n", "`n"), "`n") {
            lt := Trim(l)
            if RegExMatch(lt, "^\[(.+)\]$", &m) {
                sec := m[1], coment := []
            } else if (SubStr(lt, 1, 1) = ";") {
                coment.Push(l)
            } else if (sec != "" && RegExMatch(lt, "^([^=;]+?)\s*=", &m)) {
                b := []
                for _, c in coment
                    b.Push(c)
                b.Push(l)
                cache[sec "." m[1]] := b
                coment := []
            } else
                coment := []
        }
        return cache
    }

    static _EsUtf16(ruta) {
        try {
            f := FileOpen(ruta, "r")
            enc := f.Encoding
            f.Close()
            return (enc = "UTF-16")
        }
        return false
    }

    static _EscribirUtf16(ruta, texto) {
        texto := StrReplace(StrReplace(texto, "`r`n", "`n"), "`n", "`r`n")
        f := FileOpen(ruta, "w", "UTF-16")      ; escribe BOM FF FE
        f.Write(texto)
        f.Close()
    }

    ; Respeta mayúsculas del esquema aunque el archivo diga "RUTALOG" o "diseno"
    static _ClaveCanonica(sec, k) {
        for clave, _ in sec
            if (clave = k)
                return clave
        if (k = "diseno")
            return "diseño"
        return k
    }

    ; 1/0, sí/no, true/false, on/off -> 1 o 0; vacío o desconocido -> def
    static _Bool(v, def) {
        b := StrLower(Trim(String(v)))
        if (b = "0" || b = "no" || b = "false" || b = "off")
            return 0
        if (b = "1" || b = "sí" || b = "si" || b = "yes" || b = "true" || b = "on")
            return 1
        if (b = "")
            return def ? 1 : 0
        return IsNumber(b) ? (Number(b) != 0 ? 1 : 0) : (def ? 1 : 0)
    }

    static _Int(v, def) {
        s := Trim(String(v), " `t%")
        return RegExMatch(s, "^-?\d+$") ? Integer(s) : def
    }
}
