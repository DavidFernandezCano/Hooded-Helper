#Requires AutoHotkey v2.0
#SingleInstance Force
#Include ..\lib\SettingsWindow.ahk
; Demo/test de SettingsWindow.ahk y Config.ahk — imprime PASS/FAIL por stdout.
; Uso: AutoHotkey64.exe /ErrorStdOut demo_ajustes.ahk [carpeta_capturas]
;      tests\ejecutar_pruebas.ps1 -Solo demo_ajustes [-Capturas]   (con -Capturas le pasa "cap": capturas v2)
; Con carpeta_capturas, en cada pestaña escribe <nombre>.req ("x y w h" de la ventana)
; y espera <nombre>.done (lo atiende un proceso externo que hace la captura).
; Nunca escribe en el mis_notas.txt ni en el config.ini reales: usa copias en %TEMP%.

global gPass := 0, gFail := 0
global PROG := A_ScriptDir "\.."
global TMP := A_Temp "\poe2_demo_ajustes"
global CAPV2 := A_Args.Length && A_Args[1] = "cap"
global SHOTS := (A_Args.Length && !CAPV2) ? A_Args[1] : ""

Out(s) => FileAppend(s "`n", "*", "UTF-8")

Check(nombre, got, esperado) {
    global gPass, gFail
    if (got == esperado) {
        gPass += 1
        Out("PASS " nombre)
    } else {
        gFail += 1
        Out("FAIL " nombre "`n     esperado: [" esperado "]`n     obtenido: [" got "]")
    }
}

Ser(cfg) => SettingsWindow._Serializar(cfg)

Shot(nombre, hwnd) {
    if CAPV2 {                    ; protocolo AHKCAP_DIR (req_/done_)
        Sleep(600)
        FileAppend("", EnvGet("AHKCAP_DIR") "\req_" nombre)
        t := A_TickCount
        while !FileExist(EnvGet("AHKCAP_DIR") "\done_" nombre) && (A_TickCount - t < 10000)
            Sleep(100)
        Out("INFO captura " nombre (FileExist(EnvGet("AHKCAP_DIR") "\done_" nombre) ? " ok" : " sin respuesta"))
        return
    }
    if (SHOTS = "")
        return
    Sleep(500)
    WinGetPos(&x, &y, &w, &h, "ahk_id " hwnd)
    FileAppend(x " " y " " w " " h, SHOTS "\" nombre ".req")
    t := A_TickCount
    while !FileExist(SHOTS "\" nombre ".done") && (A_TickCount - t < 10000)
        Sleep(100)
    Out("INFO captura " nombre (FileExist(SHOTS "\" nombre ".done") ? " ok" : " sin respuesta"))
}

; ------------------------------------------------------------------ preparar --
try DirDelete(TMP, true)
DirCreate(TMP)
logDir := TMP "\Steam\steamapps\common\Path of Exile 2\logs"
DirCreate(logDir)
FileAppend("2026/12/09 23:50:01 1234 abc [INFO Client 1] : DavidMonk (Monk) is now level 27`n", logDir "\Client.txt", "UTF-8")
DirCreate(TMP "\data")
FileAppend("
(
# presets de prueba
[preset Botas de velocidad]
regex="movement speed"
nivel=1-40
[preset Anillos y amuletos raros]
regex="rare.*ring"|"rare.*amu"
nivel=1-99
[preset sin regex]
nivel=1-10
[preset Gemas sin cortar]
nota=para la tienda
regex=uncut
)", TMP "\data\regex.txt", "UTF-8")
DirCreate(TMP "\assets\mascota\encapuchado")
DirCreate(TMP "\assets\mascota\picaro")
DirCreate(TMP "\assets\mascota\sin_info")
FileAppend("[general]`nnombre=Encapuchado`nalto=84`n", TMP "\assets\mascota\encapuchado\info.ini", "UTF-8")
for _, f in [PROG "\assets\mascota\encapuchado\icono.png", PROG "\assets\mascota\encapuchado\idle_00.png", PROG "\assets\mascota\idle_00.png"]
    if FileExist(f) {
        FileCopy(f, TMP "\assets\mascota\encapuchado\icono.png")
        break
    }
FileAppend("[idle]`nframes=24`n[general]`nnombre=Pícaro`n", TMP "\assets\mascota\picaro\info.ini", "UTF-8-RAW")
notasReal := PROG "\mis_notas.txt"
notasCopia := TMP "\mis_notas.txt"
FileCopy(notasReal, notasCopia)
realAntes := FileRead(notasReal, "UTF-8")
realFecha := FileGetTime(notasReal)

; ------------------------------------------------------------- Config: Load --
d := Config.Load(TMP "\no_existe.ini")
Check("Config.Load sin archivo = valores por defecto", Ser(d), Ser(Config.Defaults()))
Check("defecto opacidades panel/avisos/atenuada", d["general"]["opacidadPanel"] "/" d["general"]["opacidadAvisos"] "/" d["general"]["opacidadAtenuada"], "85/90/35")
Check("defecto atenuar y segundos", d["general"]["atenuar"] "/" d["general"]["atenuarSeg"], "1/20")
Check("defecto atajos de opacidad", d["atajos"]["masOpaco"] " " d["atajos"]["menosOpaco"], "^!PgUp ^!PgDn")
Check("defecto atajo interactivo", d["atajos"]["interactivo"], "^F2")
Check("defecto diseño", d["general"]["diseño"], "checklist")
Check("defecto panelX vacío", d["posicion"]["panelX"], "")

r := Config.Load(PROG "\config.ini")
Check("config.ini del programa = valores por defecto", Ser(r), Ser(Config.Defaults()))
Check("config.ini del programa en UTF-16", Config._EsUtf16(PROG "\config.ini"), true)

; ---------------------------------------------------- Config: ida y vuelta --
ini := TMP "\config.ini"
c := Config.Defaults()
c["general"]["rutaLog"] := logDir "\Client.txt"
c["general"]["opacidadPanel"] := 75
c["general"]["opacidadAvisos"] := 60
c["general"]["atenuar"] := 0
c["general"]["atenuarSeg"] := 45
c["general"]["opacidadAtenuada"] := 25
c["general"]["avisos"] := 0
c["atajos"]["masOpaco"] := "^Up"
c["atajos"]["mostrar"] := "+F5"
c["atajos"]["ajustes"] := ""
c["posicion"]["panelX"] := 1500
c["posicion"]["panelY"] := -20
Check("Config.Save archivo nuevo", Config.Save(ini, c), true)
Check("archivo nuevo en UTF-16", Config._EsUtf16(ini), true)
c2 := Config.Load(ini)
Check("ida y vuelta Save/Load", Ser(c2), Ser(c))
Check("ida y vuelta tipos (panelX Integer)", Type(c2["posicion"]["panelX"]), "Integer")
Check("comentarios conservados", InStr(FileRead(ini), "Opacidad en %") > 0, true)
c2["general"]["rutaLog"] := "C:\Juegos\Dávid ñandú\Path of Exile 2\logs\Client.txt"
c2["general"]["diseño"] := "checklist"
Config.Save(ini, c2)
Check("acentos en valores (UTF-16)", Config.Load(ini)["general"]["rutaLog"], c2["general"]["rutaLog"])
Config.Save(ini, c)
Check("GamePaths lee rutaLog del ini UTF-16", FindClientLog(ini), logDir "\Client.txt")

; config.ini guardado en UTF-8 a mano
ini8 := TMP "\config_utf8.ini"
FileAppend("; mío`n[general]`nrutaLog=C:\Dávid\Client.txt `; comentario`nopacidad=150`navisos=no`ndiseño=checklist`n[atajos]`nmostrar=!F1`n[otra]`nx=1`n", ini8, "UTF-8")
c8 := Config.Load(ini8)
Check("UTF-8: ruta con acento", c8["general"]["rutaLog"], "C:\Dávid\Client.txt")
Check("UTF-8: clave vieja opacidad=150 -> panel y avisos 100", c8["general"]["opacidadPanel"] "/" c8["general"]["opacidadAvisos"], "100/100")
Check("UTF-8: la clave vieja no queda en el Map", c8["general"].Has("opacidad"), false)
Check("UTF-8: avisos=no -> 0", c8["general"]["avisos"], 0)
Check("UTF-8: atajo leído", c8["atajos"]["mostrar"], "!F1")
Check("UTF-8: atajo que falta -> defecto", c8["atajos"]["avisos"], "F3")
Config.Save(ini8, c8)
Check("UTF-8: Save convierte a UTF-16", Config._EsUtf16(ini8), true)
t8 := FileRead(ini8)
Check("UTF-8: Save conserva comentario y sección ajena", InStr(t8, "; mío") && InStr(t8, "[otra]") ? 1 : 0, 1)
Check("UTF-8: ida y vuelta", Ser(Config.Load(ini8)), Ser(c8))
Check("Save quita la clave vieja opacidad=", RegExMatch(t8, "m)^opacidad=") ? 1 : 0, 0)
Check("Save escribe opacidadPanel", InStr(t8, "opacidadPanel=100") > 0, true)
iniV := TMP "\config_vieja.ini"
FileAppend("[general]`nopacidad=70`nopacidadAvisos=95`n", iniV, "UTF-8")
cv := Config.Load(iniV)
Check("clave vieja solo rellena lo que falta", cv["general"]["opacidadPanel"] "/" cv["general"]["opacidadAvisos"], "70/95")
Check("Normalize Map hecho a mano con opacidad", Config.Normalize(Map("general", Map("opacidad", 60)))["general"]["opacidadAvisos"], 60)
n := Config.Normalize(Map("general", Map("atenuarSeg", 500, "opacidadAtenuada", 3, "opacidadPanel", 5, "atenuar", "no")))
Check("Normalize rangos (seg 120, atenuada 10, panel 20, atenuar 0)", n["general"]["atenuarSeg"] " " n["general"]["opacidadAtenuada"] " " n["general"]["opacidadPanel"] " " n["general"]["atenuar"], "120 10 20 0")
Check("Normalize opacidad no numérica", Config.Normalize(Map("general", Map("opacidadPanel", "abc")))["general"]["opacidadPanel"], 85)
Check("Alpha(cfg) = panel 85 %", Config.Alpha(Config.Defaults()), 217)
Check("Alpha(cfg, opacidadAvisos) 90 %", Config.Alpha(Config.Defaults(), "opacidadAvisos"), 230)
Check("Alpha(cfg, opacidadAtenuada) 35 %", Config.Alpha(Config.Defaults(), "opacidadAtenuada"), 89)

; ------------------------------------------------- Config: claves nuevas v2 --
d := Config.Defaults()
Check("v2 defecto escala/letra/mascota/alto/sonido/asistente", d["general"]["escala"] "/" d["general"]["tamanoLetra"] "/" d["general"]["mascota"] "/" d["general"]["mascotaAlto"] "/" d["general"]["sonido"] "/" d["general"]["asistenteHecho"], "auto/100/1/84/0/0")
Check("v2 defecto atajo comercio", d["atajos"]["comercio"], "^F5")
Check("v2 defecto liga", d["comercio"]["liga"], "auto")
Check("v2 defecto actualización", d["actualizacion"]["url"] "|" d["actualizacion"]["auto"], "https://raw.githubusercontent.com/DavidFernandezCano/Hooded-Helper/main|1")
dt := Config.DefaultText()
Check("v2 DefaultText trae las claves nuevas", (InStr(dt, "`r`nescala=auto`r`n") && InStr(dt, "`r`ncomercio=^F5`r`n")
    && InStr(dt, "`r`n[comercio]`r`n") && InStr(dt, "`r`nliga=auto`r`n") && InStr(dt, "1.0")
    && InStr(dt, "`r`n[actualizacion]`r`n") && InStr(dt, "`r`nauto=1`r`n")) ? 1 : 0, 1)
iniN := TMP "\config_v2.ini"
cN := Config.Defaults()
cN["general"]["escala"] := 150, cN["general"]["tamanoLetra"] := 120, cN["general"]["mascota"] := 0
cN["general"]["mascotaAlto"] := 100, cN["general"]["sonido"] := 1, cN["general"]["asistenteHecho"] := 1
cN["atajos"]["comercio"] := "+F6"
cN["comercio"]["liga"] := "Dawn of the Hunt"
cN["actualizacion"]["url"] := "https://raw.githubusercontent.com/otro/repo/main", cN["actualizacion"]["auto"] := 0
Config.Save(iniN, cN)
cN2 := Config.Load(iniN)
Check("v2 ida y vuelta Save/Load de las claves nuevas", Ser(cN2), Ser(cN))
Check("v2 ida y vuelta escala Integer", Type(cN2["general"]["escala"]) "/" cN2["general"]["escala"], "Integer/150")
cN2["comercio"]["liga"] := "Ñandú Liga"
Config.Save(iniN, cN2)
Check("v2 liga con acentos", Config.Load(iniN)["comercio"]["liga"], "Ñandú Liga")
cN2["actualizacion"]["url"] := ""
Config.Save(iniN, cN2)
Check("v2 URL vacía (desactivado) se conserva al recargar", Config.Load(iniN)["actualizacion"]["url"], "")
; config.ini de la versión anterior (sin claves nuevas) -> defectos y Save añade lo que falta con comentarios
iniOld := TMP "\config_v1.ini"
Config._EscribirUtf16(iniOld, "[general]`nopacidadPanel=70`n[atajos]`nmostrar=F5`n[posicion]`npanelX=10`npanelY=20`n")
cO := Config.Load(iniOld)
Check("v1 -> v2: claves nuevas por defecto", cO["general"]["escala"] "/" cO["atajos"]["comercio"] "/" cO["comercio"]["liga"] "/" cO["actualizacion"]["auto"], "auto/^F5/auto/1")
Config.Save(iniOld, cO)
tO := FileRead(iniOld)
Check("v1 -> v2: Save añade secciones y comentarios", (InStr(tO, "[comercio]") && InStr(tO, "liga=auto") && InStr(tO, "[actualizacion]")
    && InStr(tO, "la salida de la 1.0") && InStr(tO, "mascotaAlto=84") && InStr(tO, "Abrir en el navegador la búsqueda")
    && InStr(tO, "url=https://raw.githubusercontent.com/DavidFernandezCano/Hooded-Helper/main")) ? 1 : 0, 1)
Check("v1 -> v2: ida y vuelta", Ser(Config.Load(iniOld)), Ser(cO))
Check("v1 -> v2: conserva lo que había", cO["general"]["opacidadPanel"] "/" cO["atajos"]["mostrar"] "/" cO["posicion"]["panelX"], "70/F5/10")
nz := Config.Normalize(Map("general", Map("escala", "125%", "tamanoLetra", 300, "mascotaAlto", 20, "sonido", "", "mascota", "", "asistenteHecho", "sí"),
    "comercio", Map("liga", "  "), "actualizacion", Map("url", " https://x.org/a/ ", "auto", "no")))
Check("Normalize v2 (125%, letra 150, alto 60, sonido 0, mascota 1, asistente 1)", nz["general"]["escala"] " " nz["general"]["tamanoLetra"] " " nz["general"]["mascotaAlto"] " " nz["general"]["sonido"] " " nz["general"]["mascota"] " " nz["general"]["asistenteHecho"], "125 150 60 0 1 1")
Check("Normalize v2 liga vacía -> auto, url sin / final, auto no -> 0", nz["comercio"]["liga"] "|" nz["actualizacion"]["url"] "|" nz["actualizacion"]["auto"], "auto|https://x.org/a|0")
Check("Normalize url vacía = desactivado", Config.Normalize(Map("actualizacion", Map("url", "")))["actualizacion"]["url"], "")
Check("NormEscala auto/AUTO/abc/1.5/180/90", Config.NormEscala("auto") Config.NormEscala("AUTO") Config.NormEscala("abc") " " Config.NormEscala("1.5") " " Config.NormEscala(180) " " Config.NormEscala(90), "autoautoauto 150 200 100")
Check("Normalize tamanoLetra 10 -> 80", Config.Normalize(Map("general", Map("tamanoLetra", 10)))["general"]["tamanoLetra"], 80)
Check("Factor auto a 120 DPI = 1.25", Config.Factor(Config.Defaults(), 120), 1.25)
Check("Factor auto a 96 DPI = 1", Config.Factor(Config.Defaults(), 96), 1.0)
Check("Factor 150 × letra 120 = 1.8", Config.Factor(cN), 1.8)
Check("Factor 200 × letra 80 = 1.6", Config.Factor(Map("general", Map("escala", 200, "tamanoLetra", 80))), 1.6)

; ------------------------------------------- Config: idioma, arranque y regex --
d := Config.Defaults()
Check("v3 defecto idioma/conWindows/esperarJuego/cerrarConJuego/botonRegex", d["general"]["idioma"] "/" d["general"]["conWindows"] "/" d["general"]["esperarJuego"] "/" d["general"]["cerrarConJuego"] "/" d["general"]["botonRegex"], "auto/0/1/0/1")
Check("v3 defecto [regex] vacía", Type(d["regex"]) "/" d["regex"].Count, "Map/0")
Check("v3 config.ini del programa: [regex] vacía y comentada", (Config.Load(PROG "\config.ini")["regex"].Count = 0 && InStr(FileRead(PROG "\config.ini"), "`r`n[regex]`r`n")) ? 1 : 0, 1)
Check("v3 Normalize idioma ES/xx", Config.Normalize(Map("general", Map("idioma", "ES")))["general"]["idioma"] "/" Config.Normalize(Map("general", Map("idioma", "fr")))["general"]["idioma"], "es/auto")
Check("v3 Idioma auto: 0C0A, 040A -> es; 0409, 0407 -> en", Config.Idioma(d, "0C0A") Config.Idioma(d, "040A") Config.Idioma(d, "0409") Config.Idioma(d, "0407"), "esesenen")
Check("v3 Idioma forzado", Config.Idioma(Map("general", Map("idioma", "en")), "0C0A"), "en")
iniR := TMP "\config_regex.ini"
cR := Config.Defaults()
cR["general"]["idioma"] := "en", cR["general"]["conWindows"] := 1, cR["general"]["esperarJuego"] := 0
cR["general"]["cerrarConJuego"] := 1, cR["general"]["botonRegex"] := 0
cR["regex"]["botas rápidas"] := '"movement speed"|"\d\d% inc.*mov"'
cR["regex"]["anillos `; raros"] := '"rare.*ring" `; ojo'
cR["regex"]["Ñandú"] := "!tier"
Config.Save(iniR, cR)
cR2 := Config.Load(iniR)
Check("v3 ida y vuelta (idioma, arranque, botonRegex, regex con comillas, punto y coma y acentos)", Ser(cR2), Ser(Config.Normalize(cR)))
Check("v3 regex con comillas tal cual", cR2["regex"]["botas rápidas"], '"movement speed"|"\d\d% inc.*mov"')
Check("v3 regex con punto y coma tal cual", cR2["regex"]["anillos `; raros"], '"rare.*ring" `; ojo')
cR2["regex"].Delete("Ñandú")
Config.Save(iniR, cR2)
Check("v3 Save borra del archivo las regex quitadas", Config.Load(iniR)["regex"].Count "/" (InStr(FileRead(iniR), "Ñandú=") ? 1 : 0), "2/0")
Check("v3 Save conserva el comentario de [regex]", InStr(FileRead(iniR), "una`r`n; por línea: nombre=expresión") || InStr(FileRead(iniR), "nombre=expresión") ? 1 : 0, 1)
nzr := Config.Normalize(Map("regex", Map("ok", "a", "", "b", "x=y", "c", "[mal", "d", "vacía", "  ", "Ok2", "e")))
Check("v3 Normalize regex quita nombres o expresiones no válidos", nzr["regex"].Count "/" nzr["regex"].Has("ok") "/" nzr["regex"].Has("OK2"), "2/1/1")
Check("v3 NombreRegexValido", Config.NombreRegexValido("botas") Config.NombreRegexValido("a=b") Config.NombreRegexValido(";x") Config.NombreRegexValido(" "), "1000")
pr := Config.LeerPresetsRegex(TMP "\data\regex.txt")
Check("v3 LeerPresetsRegex: 3 presets válidos", pr.Length, 3)
Check("v3 LeerPresetsRegex: nombre, regex tal cual y nivel", pr[1]["nombre"] "|" pr[1]["regex"] "|" pr[1]["nivel"] "|" pr[1]["nivelMin"] "-" pr[1]["nivelMax"], 'Botas de velocidad|"movement speed"|1-40|1-40')
Check("v3 LeerPresetsRegex sin archivo", Config.LeerPresetsRegex(TMP "\no\regex.txt").Length, 0)
iniV1 := TMP "\config_v1b.ini"
Config._EscribirUtf16(iniV1, "[general]`nopacidadPanel=70`n")
Config.Save(iniV1, Config.Load(iniV1))
Check("v3 config viejo: Save añade [regex] comentada e idioma", (InStr(FileRead(iniV1), "`r`n[regex]`r`n") && InStr(FileRead(iniV1), "idioma=auto") && InStr(FileRead(iniV1), "cerrarConJuego=0")) ? 1 : 0, 1)

; ----------------------------------------------------------- utilidades UI --
Check("HotkeyTexto ^F2", SettingsWindow.HotkeyTexto("^F2"), "Ctrl+F2")
Check("HotkeyTexto +!a", SettingsWindow.HotkeyTexto("+!a"), "Mayús+Alt+A")
Check("HotkeyTexto ^!PgUp", SettingsWindow.HotkeyTexto("^!PgUp"), "Ctrl+Alt+RePág")
Check("HotkeyTexto vacío", SettingsWindow.HotkeyTexto(""), "—")
Check("HotkeyTexto Numpad1", SettingsWindow.HotkeyTexto("#Numpad1"), "Win+Num 1")
v := SettingsWindow.ValidarNotas(FileRead(notasReal, "UTF-8"))
Check("mis_notas.txt de ejemplo: 1 consejo activo, 0 ignoradas", v["validos"] "/" v["ignoradas"].Length, "1/0")

notasMaqueta := "
(
# Mis notas: se muestran antes que consejos/*.txt

[clase Monk nivel 20-40]
HAZ: Probar Tempest Bell + Falling Thunder con soporte de área
COMPRA: Quarterstaff con más velocidad de ataque si cuesta limpiar

[zona G2_8]
!VIGILA: Comprar 2 anillos de topacio antes del jefe
HAZ: Entregar la Final Letter a Shambrin (+2 pasivas)

[acto 2]
VIGILA: Tras el acto 2 la penalización sube a −20%

[evento subida nivel 31]
INFO: Ya puedes usar Uncut Skill Gem de nivel 9

[evento muerte]
INFO: Mira resistencias antes de volver a entrar
)"
v := SettingsWindow.ValidarNotas(notasMaqueta)
Check("texto de la maqueta: 7 válidos, 0 ignoradas", v["validos"] "/" v["ignoradas"].Length, "7/0")
v := SettingsWindow.ValidarNotas("HAZ: sin cabecera`n[nivel 5]`nHAZ: bien`nHZ: mal`n[planeta 3]`nINFO: bloque malo")
Check("líneas mal escritas", v["validos"] " " Ser2(v["ignoradas"]), "1 1,4,5,6")
Ser2(a) {
    s := ""
    for x in a
        s .= (s = "" ? "" : ",") x
    return s
}

; --------------------------------------------------------------- ventana --
cb := {guardados: 0, cfg: ""}, previews := []
rutas := Map("misNotas", notasCopia, "carpetaConsejos", PROG "\consejos", "configIni", ini,
    "clientLog", logDir "\Client.txt")
cfg := Config.Load(ini)
cfg["general"]["rutaLog"] := ""             ; detección automática
cfg["general"]["opacidadPanel"] := 85
cfg["general"]["opacidadAvisos"] := 90
cfg["general"]["atenuar"] := 1
cfg["general"]["atenuarSeg"] := 20
cfg["general"]["opacidadAtenuada"] := 35
cfg["atajos"]["masOpaco"] := "^!PgUp"
cfg["general"]["avisos"] := 1
cfg["atajos"]["mostrar"] := "F2"
cfg["atajos"]["ajustes"] := "^F4"
cfg["posicion"]["panelX"] := "", cfg["posicion"]["panelY"] := ""
Config.Save(ini, cfg)
sw := SettingsWindow(rutas, cfg)
sw.OnSave := () => cb.guardados += 1
sw.OnConfigSave := (c) => cb.cfg := c
sw.OnOpacityPreview := (p, a) => previews.Push(p "/" a)
UltPrev() => previews.Length ? previews[previews.Length] : "ninguno"

; --- pestaña Mis notas
sw.Show("Mis notas")
Check("ventana visible", sw.IsVisible() ? 1 : 0, 1)
Check("Mis notas carga la copia", sw.GetNotesText(), StrReplace(FileRead(notasCopia, "UTF-8"), "`r`n", "`n"))
sw.SetNotesText(notasMaqueta)
Check("pie: recuento", sw.pnStatus.Value, "7 consejos válidos · 0 líneas ignoradas")
Check("pie: cambios sin guardar", sw.pnStatus2.Value, " · cambios sin guardar")
Check("resumen: Client.txt detectado", sw.rsLog.Value, "Detectado, leyendo")
Check("resumen: atajo ajustes", sw.rsAtajos["ajustes"].texto.Value, "Ctrl+F4")
Shot("notas", sw.g.Hwnd)

; --- Guardar y recargar (sobre la copia temporal)
ok := sw.SaveNotes()
Check("SaveNotes devuelve true", ok, true)
Check("OnSave llamado una vez", cb.guardados, 1)
f := FileOpen(notasCopia, "r")
Check("copia escrita en UTF-8 con BOM", f.Encoding, "UTF-8")
f.Close()
Check("copia contiene el texto (CRLF)", FileRead(notasCopia, "UTF-8"), StrReplace(notasMaqueta, "`n", "`r`n"))
Check("pie tras guardar", SubStr(sw.pnStatus2.Value, 1, 23), " · guardado y recargado")
Check("mis_notas.txt real intacto (contenido)", FileRead(notasReal, "UTF-8") == realAntes ? 1 : 0, 1)
Check("mis_notas.txt real intacto (fecha)", FileGetTime(notasReal), realFecha)

; --- pestaña Ajustes
sw.Show("Ajustes")
Check("Ajustes: ruta vacía = automático", sw.edRuta.Value, "")
Check("Ajustes: estado log", SubStr(sw.ajLog.Value, 1, 26), "Detectado automáticamente:")
sw.AplicarTecla("mostrar", "F5", "<+")
Check("captura de atajo Mayús+F5", sw.ajAtajos["mostrar"].texto.Value, "Mayús+F5")
sw.AplicarTecla("ajustes", "Delete", "")
Check("Supr deja sin atajo", sw.ajAtajos["ajustes"].texto.Value, "—")
sw.AplicarTecla("ajustes", "a", ">^")
sw._SliderPaso(["opacidadPanel", -5])
Check("OnOpacityPreview en vivo (panel 80)", UltPrev(), "80/90")
sw._SliderPaso(["opacidadPanel", -5])
Check("deslizador panel -10", sw.sliders["opacidadPanel"].txt.Value, "75%")
sw._SliderPaso(["opacidadAvisos", 5])
Check("OnOpacityPreview avisos 95", UltPrev(), "75/95")
sw._SliderPaso(["opacidadAtenuada", -5])
Check("preview del panel atenuado (30)", UltPrev(), "30/95")
Sleep(1700)
Check("tras 1,5 s vuelve a la opacidad normal", UltPrev(), "75/95")
sw._SegPaso(5)
Check("segundos de atenuación 25", sw.ajSeg.texto.Value, "25 s")
sw._ToggleCasilla("atenuar")
Check("casilla atenuar desmarcada", sw.checks["atenuar"].texto.Value, "")
sw._ToggleCasilla("atenuar")
sw.AplicarTecla("menosOpaco", "PgDn", "<^<+")
Check("atajo menos opaco", sw.ajAtajos["menosOpaco"].texto.Value, "Ctrl+Mayús+AvPág")
Check("pie Ajustes: cambios sin guardar", SubStr(sw.ajStatus.Value, 1, 19), "Cambios sin guardar")
Shot("ajustes", sw.g.Hwnd)
sw.AplicarTecla("interactivo", "F3", "")
Check("atajo repetido no se guarda", sw.SaveConfig(), false)
Check("mensaje de atajo repetido", InStr(sw.ajStatus.Value, "repetido") > 0, true)
sw.AplicarTecla("interactivo", "F2", "<^")
sw._ToggleCasilla("avisos")
Check("SaveConfig devuelve true", sw.SaveConfig(), true)
Check("OnConfigSave recibe opacidades", IsObject(cb.cfg) ? cb.cfg["general"]["opacidadPanel"] "/" cb.cfg["general"]["opacidadAvisos"] "/" cb.cfg["general"]["opacidadAtenuada"] "/" cb.cfg["general"]["atenuarSeg"] : "", "75/95/30/25")
Check("OnConfigSave recibe atajos", IsObject(cb.cfg) ? cb.cfg["atajos"]["mostrar"] "|" cb.cfg["atajos"]["ajustes"] : "", "+F5|^a")
cl := Config.Load(ini)
Check("config.ini temporal escrito", cl["general"]["opacidadPanel"] " " cl["general"]["avisos"] " " cl["atajos"]["mostrar"] " " cl["atajos"]["ajustes"] " " cl["atajos"]["menosOpaco"], "75 0 +F5 ^a ^+PgDn")
Check("config.ini ida y vuelta = cfg recibida", Ser(cl), Ser(cb.cfg))
Check("resumen actualizado", sw.rsAtajos["mostrar"].texto.Value " " sw.rsOpac.texto.Value, "Mayús+F5 75")
sw._ValoresDefecto()
Check("valores por defecto (sin guardar)", sw.ajAtajos["mostrar"].texto.Value " " sw.sliders["opacidadPanel"].txt.Value, "F2 85%")
Check("valores por defecto avisan al overlay", UltPrev(), "85/90")
sw.SetConfig(cfg)          ; deja la ventana con los ajustes de la demo para la captura final

; --- pestaña Estado
sw.SetStatus("Log:        " logDir "\Client.txt`n"
    . "Leídas:     18.432 líneas (2,1 MB) · última hace 3 s`n"
    . "Personaje:  DavidMonk · Invoker · nivel 27`n"
    . "Zona:       Deshar (G2_8) · acto 2 · nivel de área 28`n"
    . "Muertes:    3 en esta sesión`n"
    . "Consejos:   212 válidos en 8 archivos · mis_notas: 7 · 0 líneas ignoradas`n`n"
    . "Zonas desconocidas (se apuntan en zonas_desconocidas.txt):`n"
    . "  G3_14_2   visto 1 vez`n`n"
    . "Líneas del log no reconocidas (últimas 3):`n"
    . "  2026/12/09 23:41:07 [INFO Client 1] : Something new in 1.0`n")
sw.Show("Estado")
Check("Estado: texto", InStr(sw.edEstado.Value, "DavidMonk · Invoker") > 0, true)
Shot("estado", sw.g.Hwnd)

; --- vuelta a Mis notas con estado limpio (captura final)
sw.SetNotesText(notasMaqueta "`n")
sw.Show("notas")
Check("Show('notas') abre Mis notas", sw.pestana, "Mis notas")
Shot("final", sw.g.Hwnd)

sw.Show("Ajustes")
sw._SliderPaso(["opacidadPanel", -30])
Check("preview sin guardar (55)", UltPrev(), "55/90")
sw.Hide()
Check("Hide", sw.IsVisible() ? 1 : 0, 0)
Check("al ocultar sin guardar vuelve a la opacidad guardada", UltPrev(), "85/90")
Check("mis_notas.txt real intacto al final", FileRead(notasReal, "UTF-8") == realAntes ? 1 : 0, 1)

; ================================================ ventana: novedades v2 ==
Boom() {
    throw Error("fallo de prueba")
}
Clic(ctrl) {
    ControlClick(ctrl)
    Sleep(150)
}
Last(a) => a.Length ? a[a.Length] : "ninguno"
llam := Map("upd", 0, "diag", 0, "wiz", 0, "imp", 0), escalas := [], mascotas := [], cfgs := []
sw.OnScalePreview := (f) => escalas.Push(f)
sw.OnMascotSizePreview := (m, a) => mascotas.Push(m "/" a)
sw.OnConfigSave := (c) => cfgs.Push(c)

sw.Show("Ajustes")
Check("v2 Ajustes: escala Auto", sw.escalaSeg["auto"].texto.Value "|" sw.edit["general"]["escala"], "Auto|auto")
Check("v2 Ajustes: letra 100%", sw.sliders["tamanoLetra"].txt.Value, "100%")
Check("v2 Ajustes: mascota marcada y 84px", sw.checks["mascota"].texto.Value "|" sw.sliders["mascotaAlto"].txt.Value, "✓|84px")
Check("v2 Ajustes: atajo comercio", sw.ajAtajos["comercio"].texto.Value, "Ctrl+F5")
Clic(sw.escalaSeg["150"].texto)
Check("v2 clic en 150 -> OnScalePreview(1.5)", Last(escalas), 1.5)
Check("v2 escala en edición", sw.edit["general"]["escala"], 150)
sw._SliderPaso(["tamanoLetra", -5])
sw._SliderPaso(["tamanoLetra", -5])
Check("v2 letra 90%", sw.sliders["tamanoLetra"].txt.Value, "90%")
Check("v2 letra 90% -> OnScalePreview(1.35)", Last(escalas) = 1.35 ? 1 : Last(escalas), 1)
Check("v2 ayuda de escala con total", InStr(sw.ajEscalaAyuda.Value, "con la letra: 135 %") > 0, true)
sw._ToggleCasilla("mascota")
Check("v2 casilla mascota -> OnMascotPreview(0, 84)", Last(mascotas), "0/84")
sw._SliderPaso(["mascotaAlto", 4])
Check("v2 alto mascota 88px -> OnMascotPreview(0, 88)", sw.sliders["mascotaAlto"].txt.Value " " Last(mascotas), "88px 0/88")
sw.AplicarTecla("comercio", "F6", "<^")
Check("v2 captura atajo comercio", sw.ajAtajos["comercio"].texto.Value, "Ctrl+F6")
sw.AplicarTecla("comercio", "F2", "")
Check("v2 atajo comercio repetido no se guarda", sw.SaveConfig(), false)
sw.AplicarTecla("comercio", "F6", "<^")
Shot("ajustes2_ajustes", sw.g.Hwnd)

; --- pestaña Más
sw.Show("mas")
Check("v2 Show('mas') abre Más", sw.pestana, "Más")
Check("v2 Más: liga cargada", sw.edLiga.Value, "auto")
Check("v2 Más: URL por defecto", sw.edUrl.Value, "https://raw.githubusercontent.com/DavidFernandezCano/Hooded-Helper/main")
Check("v2 Más: atajo de comercio mostrado", sw.mrAtajo.Value, "Atajo en el juego: Ctrl+F6")
Check("v2 Más: casilla comprobar al arrancar", sw.checks["actualizacion.auto"].texto.Value, "✓")
Check("v2 Más: estado actualización inicial", sw.mrUpd.Value, "Sin comprobar todavía.")
Check("v2 Más: enlace a GitHub", sw.lnkGithub.Value, "Ver el proyecto en GitHub ›")
; sin callbacks asignados: los botones no fallan
Check("v2 sin OnCheckUpdates no falla", sw._BotonActualizar(), false)
Check("v2 sin OnCheckUpdates avisa", InStr(sw.mrUpd.Value, "no está disponible") > 0, true)
Clic(sw.btnDiag)
Check("v2 sin OnDiagnostico avisa", InStr(sw.mrDiag.Value, "no está disponible") > 0, true)
Clic(sw.btnAsistente)
Check("v2 sin OnWizard avisa en el pie", InStr(sw.mrStatus.Value, "asistente de inicio no está disponible") > 0, true)
; con callbacks
sw.OnCheckUpdates := () => (llam["upd"] += 1, sw.SetUpdateStatus("Hay una versión nueva: 2026.12.11-1", "ok"))
sw.OnDiagnostico := () => (llam["diag"] += 1, "C:\Users\David\Desktop\HoodedHelper_diagnostico_20261210_1200.zip")
sw.OnWizard := () => (llam["wiz"] += 1)
sw.OnImportBuild := () => (llam["imp"] += 1)
sw.edLiga.Value := "Dawn of the Hunt"
sw.edUrl.Value := "https://example.org/repo/main/"
sw._ToggleCasilla("actualizacion.auto")
Check("v2 casilla actualizacion.auto desmarcada", sw.checks["actualizacion.auto"].texto.Value "|" sw.edit["actualizacion"]["auto"], "|0")
nCfg := cfgs.Length
Clic(sw.btnUpd)
Check("v2 clic Buscar actualizaciones -> OnCheckUpdates", llam["upd"], 1)
Check("v2 SetUpdateStatus muestra el resultado", sw.mrUpd.Value, "Hay una versión nueva: 2026.12.11-1")
Check("v2 antes de buscar guarda solo [actualizacion]", (cfgs.Length = nCfg + 1) ? cfgs[cfgs.Length]["actualizacion"]["url"] "|" cfgs[cfgs.Length]["actualizacion"]["auto"] "|" cfgs[cfgs.Length]["comercio"]["liga"] "|" cfgs[cfgs.Length]["general"]["escala"] : "no", "https://example.org/repo/main|0|auto|auto")
clA := Config.Load(ini)
Check("v2 config.ini con la URL nueva y sin lo pendiente", clA["actualizacion"]["url"] "|" clA["general"]["escala"], "https://example.org/repo/main|auto")
Check("v2 lo demás sigue pendiente", SubStr(sw.mrStatus.Value, 1, 19), "Cambios sin guardar")
Clic(sw.btnUpd)
Check("v2 segunda búsqueda no vuelve a guardar", llam["upd"] "|" (cfgs.Length = nCfg + 1 ? "ok" : cfgs.Length), "2|ok")
Clic(sw.btnDiag)
Check("v2 clic Crear diagnóstico -> OnDiagnostico", llam["diag"], 1)
Check("v2 diagnóstico: muestra el archivo", sw.mrDiag.Value, "Creado en el Escritorio: HoodedHelper_diagnostico_20261210_1200.zip")
Clic(sw.btnAsistente)
Check("v2 clic Volver a abrir el asistente -> OnWizard", llam["wiz"], 1)
sw.OnWizard := Boom
Check("v2 callback que falla no rompe el botón", sw._BotonAsistente(), false)
Check("v2 error del callback en el pie", InStr(sw.mrStatus.Value, "fallo de prueba") > 0, true)
sw.OnWizard := () => (llam["wiz"] += 1)
sw.SetUpdateStatus("Estás al día (versión 2026.12.10-1).", "ok")
Shot("ajustes2_mas", sw.g.Hwnd)
sw.edUrl.Value := ""
sw._UrlCambiada()          ; (al asignar Value no salta el evento Change)
Check("v2 URL vacía: estado desactivadas", sw.mrUpd.Value, "Desactivadas: no hay dirección.")
Check("v2 URL vacía: no llama a OnCheckUpdates", (sw._BotonActualizar() ? "llamó" : "no") "|" llam["upd"], "no|2")
sw.edUrl.Value := "https://example.org/repo/main"

; --- pestaña Build: importar
sw.Show("Build")
Clic(sw.btnImportar)
Check("v2 clic Importar build… -> OnImportBuild", llam["imp"], 1)
Shot("ajustes2_build", sw.g.Hwnd)

; --- guardar todo
Check("v2 SaveConfig con todo", sw.SaveConfig(), true)
cU := cfgs[cfgs.Length]
Check("v2 OnConfigSave recibe las claves nuevas", cU["general"]["escala"] "|" cU["general"]["tamanoLetra"] "|" cU["general"]["mascota"] "|" cU["general"]["mascotaAlto"] "|" cU["atajos"]["comercio"] "|" cU["comercio"]["liga"] "|" cU["actualizacion"]["auto"], "150|90|0|88|^F6|Dawn of the Hunt|0")
Check("v2 config.ini ida y vuelta = cfg recibida", Ser(Config.Load(ini)), Ser(cU))
; vista previa sin guardar y ocultar -> se deshace
sw.Show("Ajustes")
Clic(sw.escalaSeg["200"].texto)
sw._ToggleCasilla("mascota")
Check("v2 preview 200 % × 90 = 1.8", Last(escalas) = 1.8 ? 1 : Last(escalas), 1)
Check("v2 preview mascota 1/88", Last(mascotas), "1/88")
sw._ValoresDefecto()
Check("v2 valores por defecto: tamaño y mascota; liga y URL se conservan", sw.edit["general"]["escala"] "|" sw.edit["general"]["tamanoLetra"] "|" sw.edit["general"]["mascota"] "|" sw.edit["comercio"]["liga"] "|" sw.edit["actualizacion"]["url"], "auto|100|1|Dawn of the Hunt|https://example.org/repo/main")
Clic(sw.escalaSeg["125"].texto)
sw.Hide()
Check("v2 al ocultar sin guardar vuelve la escala guardada", Last(escalas) = 1.35 ? 1 : Last(escalas), 1)
Check("v2 al ocultar sin guardar vuelve la mascota guardada", Last(mascotas), "0/88")

; ======================================== ventana: idioma, arranque y regex ==
auto := [], rxc := Map("n", 0)
sw.OnAutostart := (a) => auto.Push(a)
sw.OnRegexChanged := () => rxc["n"] += 1
sw.SetConfig(Config.Load(ini))
sw.Show("Ajustes")
Check("v3 Ajustes: idioma Auto e idioma de Windows", sw.edit["general"]["idioma"] "|" (InStr(sw.ajIdiomaAyuda.Value, "Auto = el de Windows (ahora ") ? 1 : 0), "auto|1")
Clic(sw.idiomaSeg["en"].texto)
Check("v3 clic English", sw.edit["general"]["idioma"], "en")
Clic(sw.idiomaSeg["es"].texto)
Check("v3 clic Español", sw.edit["general"]["idioma"], "es")
Check("v3 casillas de arranque por defecto", sw.checks["conWindows"].texto.Value "|" sw.checks["esperarJuego"].texto.Value "|" sw.checks["cerrarConJuego"].texto.Value, "|✓|")
sw._ToggleCasilla("conWindows")
sw._ToggleCasilla("cerrarConJuego")
Shot("ajustes2_ajustes_v3", sw.g.Hwnd)
Check("v3 SaveConfig con arranque", sw.SaveConfig(), true)
Check("v3 OnAutostart(1) al activar", Last(auto) "|" auto.Length, "1|1")
cl3 := Config.Load(ini)
Check("v3 config.ini: idioma, conWindows, cerrarConJuego", cl3["general"]["idioma"] "|" cl3["general"]["conWindows"] "|" cl3["general"]["cerrarConJuego"], "es|1|1")
Check("v3 guardar sin cambiar conWindows no llama a OnAutostart", (sw.SaveConfig(), auto.Length), 1)
sw.OnAutostart := (a) => Boom()
sw._ToggleCasilla("conWindows")
sw.SaveConfig()
Check("v3 OnAutostart que falla: conWindows vuelve a 1", Config.Load(ini)["general"]["conWindows"] "|" sw.checks["conWindows"].texto.Value, "1|✓")
Check("v3 OnAutostart que falla: aviso en el pie", InStr(sw.ajStatus.Value, "no se pudo quitar el acceso directo") > 0, true)
sw.OnAutostart := (a) => auto.Push(a)
sw._ToggleCasilla("conWindows")
sw.SaveConfig()
Check("v3 OnAutostart(0) al desactivar", Last(auto), 0)

sw.Show("Más")
Shot("ajustes2_mas_v3", sw.g.Hwnd)

; --- tarjetas de mascota
mp := []
sw.OnMascotPreview := (id) => mp.Push(id)
Check("v3 mascotas: carpetas con info.ini (encapuchado primero)", sw.mascotas.Length "|" sw.mascotas[1]["id"] "|" sw.mascotas[2]["id"] "|" sw.mascotas[2]["nombre"], "2|encapuchado|picaro|Pícaro")
Check("v3 mascotas: icono solo si existe", (sw.mascotas[1]["icono"] != "") "|" (sw.mascotas[2]["icono"] != ""), "1|0")
Check("v3 tarjetas: nombres", sw.mascotaCards["encapuchado"].texto.Value "|" sw.mascotaCards["picaro"].texto.Value, "Encapuchado|Pícaro")
Check("v3 tarjeta sin icono: inicial", sw.mascotaCards["picaro"].icono.Value, "P")
fb := SettingsWindow.ListarMascotas(TMP "\no_existe")
Check("v3 ListarMascotas sin carpetas: Encapuchado y Pícaro", fb.Length "|" fb[1]["nombre"] "|" fb[2]["nombre"], "2|Encapuchado|Pícaro")
Check("v3 Normalize mascotaPersonaje", Config.Normalize(Map("general", Map("mascotaPersonaje", " PICARO ")))["general"]["mascotaPersonaje"] "|" Config.Normalize(Map("general", Map("mascotaPersonaje", "Pí caro!")))["general"]["mascotaPersonaje"], "picaro|encapuchado")
sw.Show("Ajustes")
Clic(sw.mascotaCards["picaro"].texto)
Check("v3 clic en Pícaro -> OnMascotPreview(picaro)", Last(mp) "|" sw.edit["general"]["mascotaPersonaje"], "picaro|picaro")
Shot("ajustes2_ajustes_mascota", sw.g.Hwnd)
sw.SaveConfig()
Check("v3 mascotaPersonaje guardada", Config.Load(ini)["general"]["mascotaPersonaje"] "|" cfgs[cfgs.Length]["general"]["mascotaPersonaje"], "picaro|picaro")
Clic(sw.mascotaCards["encapuchado"].icono)
Check("v3 clic en el icono del encapuchado", Last(mp), "encapuchado")
sw.Hide()
Check("v3 ocultar sin guardar devuelve la mascota guardada", Last(mp), "picaro")

; --- pestaña Regex
sw.Show("Regex")
Check("v3 Show('Regex')", sw.pestana, "Regex")
Check("v3 Regex: 3 presets de serie", sw.rxFilas.Length, 3)
Check("v3 Regex: primera fila", sw.rxSlots[1][2].Value "|" sw.rxSlots[1][3].Value "|" sw.rxSlots[1][4].Value "|" sw.rxSlots[1][5].Value "|" sw.rxSlots[1][7].Value, 'Botas de velocidad|1-40|"movement speed"|de serie|Copiar')
A_Clipboard := ""
Clic(sw.rxSlots[2][7])
Check("v3 Copiar por fila -> portapapeles", A_Clipboard, '"rare.*ring"|"rare.*amu"')
Check("v3 Copiar: mensaje", SubStr(sw.rxMsg.Value, 1, 8), "Copiado ")
Clic(sw.rxSlots[1][2])
Check("v3 clic en fila de serie la carga en el editor", sw.rxSel "|" sw.edRxNombre.Value "|" sw.edRxExpr.Value, '1|Botas de velocidad|"movement speed"')
Check("v3 Editar una de serie no se permite", sw._RxEditar(), false)
Check("v3 Borrar una de serie no se permite", sw._RxBorrar(), false)
sw.edRxNombre.Value := "Mis botas"
sw.edRxExpr.Value := '"movement speed" "rare"'
nC := cfgs.Length
Clic(sw.btnRxAnadir)
Check("v3 Añadir -> fila tuya seleccionada", sw.rxFilas.Length "|" sw.rxFilas[sw.rxSel]["nombre"] "|" sw.rxFilas[sw.rxSel]["origen"], "4|Mis botas|tuya")
Check("v3 Añadir guarda al momento y avisa", Config.Load(ini)["regex"].Has("Mis botas") "|" rxc["n"] "|" (cfgs.Length - nC), "1|1|1")
Check("v3 Añadir: regex guardada tal cual", Config.Load(ini)["regex"]["Mis botas"], '"movement speed" "rare"')
sw.edRxNombre.Value := "mis BOTAS"
Check("v3 Añadir nombre repetido (sin mayúsculas) no", sw._RxAnadir(), false)
sw.edRxNombre.Value := "a=b"
Check("v3 Añadir nombre con = no", sw._RxAnadir(), false)
sw.edRxNombre.Value := "Anillos"
sw.edRxExpr.Value := ""
Check("v3 Añadir sin expresión no", sw._RxAnadir(), false)
sw.edRxExpr.Value := '"ring"'
sw._RxAnadir()
Loop 8 {
    sw.edRxNombre.Value := "Extra " A_Index
    sw.edRxExpr.Value := "x" A_Index
    sw._RxAnadir()
}
Check("v3 13 filas con desplazamiento", sw.rxFilas.Length "|" sw.rxPagina.Value, "13|3–12 de 13")
sw._RxDesplazar(-5)
Check("v3 desplazar arriba", sw.rxOff "|" sw.rxPagina.Value, "0|1–10 de 13")
i := 0
for k, f in sw.rxFilas
    if (f["nombre"] = "Anillos")
        i := k
sw.RxSeleccionar(i)
sw.edRxNombre.Value := "Anillos raros"
sw.edRxExpr.Value := '"rare.*ring"'
Clic(sw.btnRxEditar)
cl4 := Config.Load(ini)
Check("v3 Editar renombra y cambia la expresión", cl4["regex"].Has("Anillos") "|" cl4["regex"]["Anillos raros"], '0|"rare.*ring"')
n0 := rxc["n"]
Clic(sw.btnRxBorrar)
Check("v3 Borrar quita la seleccionada", Config.Load(ini)["regex"].Has("Anillos raros") "|" (rxc["n"] - n0) "|" sw.rxFilas.Length, "0|1|12")
sw._ToggleCasilla("botonRegex")
Check("v3 casilla botonRegex: pendiente de guardar", SubStr(sw.rxStatus.Value, 1, 19), "Cambios sin guardar")
Check("v3 SaveConfig guarda botonRegex", (sw.SaveConfig(), Config.Load(ini)["general"]["botonRegex"]), 0)
sw._ToggleCasilla("botonRegex")
sw.SaveConfig()
sw.RxSeleccionar(4)
Shot("ajustes2_regex", sw.g.Hwnd)
sw._RxDesplazar(5)
Shot("ajustes2_regex_abajo", sw.g.Hwnd)
sw.Hide()

; ================================================== idioma de la ventana ==
Check("v4 textos en español por defecto", sw.tabs["Ajustes"].Value "|" sw.lang, "Ajustes|es")
sw.SetConfig(cfg)
sw.SetNotesText(notasMaqueta "`n")
sw.Show("Ajustes")
sw.edRxNombre.Value := "texto en edición"
Check("v4 SetLang('en') reconstruye", sw.SetLang("en") "|" sw.lang "|" sw.tabs["Ajustes"].Value "|" sw.tabs["Más"].Value, "1|en|Settings|More")
Check("v4 en: sigue visible y en la misma pestaña", sw.IsVisible() "|" sw.pestana, "1|Ajustes")
Check("v4 en: conserva lo que se editaba", sw.edRxNombre.Value "|" (InStr(sw.GetNotesText(), "Tempest Bell") ? 1 : 0), "texto en edición|1")
Check("v4 en: atajos y pie", SettingsWindow.HotkeyTexto("+PgDn") "|" sw.pnStatus.Value, "Shift+PgDn|7 valid tips · 0 lines ignored")
Check("v4 en: estado del log", SubStr(sw.ajLog.Value, 1, 22), "Detected automatically")
Shot("en_ajustes", sw.g.Hwnd)
for t in ["Mis notas", "Build", "Regex", "Más", "Estado"] {
    sw.Show(t)
    Shot("en_" StrReplace(StrLower(t), " ", "_"), sw.g.Hwnd)
}
Check("v4 en: botón de la pestaña Más", sw.btnUpd.Value, "Check for updates now")
Check("v4 SetLang con el mismo idioma no reconstruye", sw.SetLang("en"), false)
sw.SetLang("es")
Check("v4 SetLang('es') vuelve", sw.tabs["Ajustes"].Value "|" sw.pnStatus.Value, "Ajustes|7 consejos válidos · 0 líneas ignoradas")
; al guardar otro idioma, la ventana se traduce sola
sw.Show("Ajustes")
Clic(sw.idiomaSeg["en"].texto)
sw.SaveConfig()
Sleep(300)
Check("v4 guardar idioma=en traduce la ventana", I18n.Lang "|" sw.lang "|" sw.tabs["Ajustes"].Value, "en|en|Settings")
Clic(sw.idiomaSeg["es"].texto)
sw.SaveConfig()
Sleep(300)
Check("v4 guardar idioma=es la devuelve al español", I18n.Lang "|" sw.tabs["Ajustes"].Value, "es|Ajustes")
; idioma cambiado con la ventana oculta: Show reconstruye
sw.Hide()
I18n.SetLang("en")
sw.Show("Estado")
Check("v4 Show reconstruye si cambió I18n.Lang", sw.lang "|" sw.tabs["Estado"].Value, "en|Status")
I18n.SetLang("es")
sw.Show("Estado")
sw.Hide()

; --- capturas finales con los datos de la demo
sw.SetConfig(cfg)
sw.SetNotesText(notasMaqueta "`n")
sw.Show("Mis notas")
Shot("ajustes2_notas", sw.g.Hwnd)
sw.Show("Ajustes")
Shot("ajustes2_ajustes_limpio", sw.g.Hwnd)
sw.Show("Estado")
Shot("ajustes2_estado", sw.g.Hwnd)
sw.SetNotesText(StrReplace(FileRead(notasCopia, "UTF-8"), "`r`n", "`n"))
sw.Hide()

Out("")
Out((gFail ? "FAIL" : "PASS") " total: " gPass " ok, " gFail " fallos")
try DirDelete(TMP, true)
ExitApp(gFail ? 1 : 0)
