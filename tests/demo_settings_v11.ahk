#Requires AutoHotkey v2.0
#SingleInstance Force
#Include ..\lib\SettingsWindow.ahk
; Demo/test de SettingsWindow v1.1: pestañas Avisos, Atajos (ocultarCon) y Build (JSON), en es y en.
; Imprime PASS/FAIL. Con el argumento "cap" pide capturas por AHKCAP_DIR:
;   tests\ejecutar_pruebas.ps1 -Solo demo_settings_v11 [-Capturas]   (con -Capturas le pasa "cap")
; No toca el config.ini ni las builds del programa: trabaja con copias en %TEMP%.

global gPass := 0, gFail := 0
global PROG := A_ScriptDir "\.."
global TMP := A_Temp "\poe2_demo_settings_v11"
global CAP := A_Args.Length && A_Args[1] = "cap"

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

Shot(nombre) {
    if !CAP
        return
    Sleep(700)
    FileAppend("", EnvGet("AHKCAP_DIR") "\req_" nombre)
    t := A_TickCount
    while !FileExist(EnvGet("AHKCAP_DIR") "\done_" nombre) && (A_TickCount - t < 10000)
        Sleep(100)
    Out("INFO captura " nombre (FileExist(EnvGet("AHKCAP_DIR") "\done_" nombre) ? " ok" : " sin respuesta"))
}

MapTxt(m) {
    s := ""
    for k in ["x", "y", "ancho", "maxVisibles", "direccion", "duracion", "duracionImportante"]
        s .= k "=" (m.Has(k) ? m[k] : "?") ";"
    return s
}

; ------------------------------------------------------------------ preparar --
try DirDelete(TMP, true)
DirCreate(TMP "\builds")
FileCopy(PROG "\builds\Ejemplo_Monk_Invoker.json", TMP "\builds\")
FileCopy(PROG "\builds\COMO_CREAR_UNA_BUILD.md", TMP "\builds\")
FileCopy(PROG "\builds\HOW_TO_CREATE_A_BUILD.md", TMP "\builds\")
j := FileRead(PROG "\builds\Ejemplo_Monk_Invoker.json", "UTF-8")
j := RegExReplace(j, '"nombre": "Ice Strike Invoker \(ejemplo\)"', '"nombre": "Tempest Bell Invoker (enlace)"', , 1)
j := RegExReplace(j, '"fuente": "[^"]*"', '"fuente": "https://pobb.in/AbCdEf123"', , 1)
FileAppend(j, TMP "\builds\Con_Enlace.json", "UTF-8")
FileAppend('{ "formato": "hooded-helper-build", "version": 1, "build": { "nombre": "Build rota", "clase": "Witch" }, "tramos": [ { "desde": 5, "hasta": 3 } ] }',
    TMP "\builds\Rota.json", "UTF-8")
FileAppend("[siempre]`nHAZ: Recoge todo`n", TMP "\mis_notas.txt", "UTF-8")
ini := TMP "\config.ini"

I18n.Load(PROG "\lang")
I18n.SetLang("es")

cfg := Config.Defaults()
cfg["posicion"]["avisosX"] := 1500, cfg["posicion"]["avisosY"] := 120     ; claves antiguas
cfg["avisos"].Delete("x"), cfg["avisos"].Delete("y")
cfg["general"]["build"] := "Ejemplo_Monk_Invoker.json"
Config.Save(ini, Config.Clone(cfg))

; ------------------------------------------------------------------ ventana --
global previews := [], presets := [], places := 0, prevBuild := [], saves := []
sw := SettingsWindow(Map("misNotas", TMP "\mis_notas.txt", "configIni", ini, "carpetaBuilds", TMP "\builds"), cfg)
sw.OnToastPreview := (c) => previews.Push(c)
sw.OnPlaceToasts := ContarPlace
sw.OnToastPreset := PresetSimulado
sw.OnPreviewBuild := (ruta) => prevBuild.Push(ruta)
sw.OnConfigSave := (c) => saves.Push(c)

ContarPlace() {
    global places
    places += 1
}

; el programa, al recibir una posición rápida, coloca los avisos, guarda x/y y avisa con SetToastPos
PresetSimulado(nombre) {
    global presets
    presets.Push(nombre)
    sw.SetToastPos(nombre = "abajo-derecha" ? 900 : 1200, nombre = "abajo-derecha" ? 950 : 80)
}

Check("compat posicion.avisosX/Y -> avisos.x/y", sw.cfg["avisos"]["x"] "," sw.cfg["avisos"]["y"], "1500,120")
Check("ocultarCon por defecto", sw.edit["atajos"]["ocultarCon"], "M")
Check("pestañas", SettingsWindow.Pestanas.Length, 8)

; ---- todas las claves de texto que usa SettingsWindow existen en es y en ----
src := FileRead(PROG "\lib\SettingsWindow.ahk", "UTF-8")
claves := Map()
pos := 1
while (pos := RegExMatch(src, '(?:_L|\bL|I18n\.T)\("([A-Za-z0-9_.\-]+)"', &m, pos)) {
    if (SubStr(m[1], -1) != ".")          ; "atajo." info[1]: prefijos dinámicos, se añaden abajo
        claves[(m[0] ~= "I18n" ? "" : "ajustes.") m[1]] := 1
    pos += m.Len
}
pos := 1          ; también los literales en ternarios: this._L(ok ? "rs.leyendo" : "rs.noExiste")
while (pos := RegExMatch(src, '"((?:aj|bd|av|at|msg|notas|rx|mas|upd|diag|rs|est|estado|disenoChecklist|tecla|mascota)\.[A-Za-z0-9_.\-]*[A-Za-z0-9])"', &m, pos)) {
    claves["ajustes." m[1]] := 1
    pos += m.Len
}
for p, k in SettingsWindow.TabClaves
    claves["ajustes.tab." k] := 1
for info in SettingsWindow.AtajosInfo
    claves["ajustes.atajo." info[1]] := 1, claves["ajustes.atajoCorto." info[1]] := 1
for pr in SettingsWindow.PresetsAvisos
    claves["ajustes.av.p." pr[1]] := 1
for k in ["tramos", "gemas", "bases", "pasivas"]
    claves["ajustes.bd.n1." k] := 1, claves["ajustes.bd.n." k] := 1
for t in ["space", "delete", "insert", "home", "end", "pgup", "pgdn", "escape", "enter", "backspace", "tab",
        "capslock", "pause", "printscreen", "appskey", "xbutton1", "xbutton2", "mbutton", "shift"]
    claves["ajustes.tecla." t] := 1
faltan := ""
for k in claves
    for lang in ["es", "en"]
        if !I18n.Textos[lang].Has(k)
            faltan .= lang ":" k " "
Out("INFO claves de texto comprobadas: " claves.Count)
Check("todas las claves existen en es y en", faltan, "")

; =============================================================== ES: Avisos ==
sw.Show("Avisos")
Check("Show('avisos') abre Avisos", sw.pestana, "Avisos")
Check("ancho pintado", sw.sliders["avisos.ancho"].txt.Value, "340px")
Check("máximo pintado", sw.sliders["avisos.maxVisibles"].txt.Value, "3")
Check("duración pintada", sw.sliders["avisos.duracion"].txt.Value, "8 s")
Check("posición mostrada", sw.avPosTxt.Value, "Ahora: x 1500 · y 120")
r := SettingsWindow.RangoAvisos("ancho")
Check("rango ancho = Config.RangosAvisos", r[1] "-" r[2], Config.RangosAvisos["ancho"][1] "-" Config.RangosAvisos["ancho"][2])
Shot("es_avisos_inicial")

n0 := previews.Length
sw._SliderPaso(["avisos.ancho", 10])
Check("ancho +10 -> preview", previews.Length = n0 + 1 ? MapTxt(previews[-1]) : "sin llamada",
    "x=1500;y=120;ancho=350;maxVisibles=3;direccion=abajo;duracion=8;duracionImportante=15;")
sw._SliderPaso(["avisos.maxVisibles", 1])
sw._SliderPaso(["avisos.duracion", 1])
sw._SliderPaso(["avisos.duracionImportante", 5])
sw._ElegirDireccion("arriba")
Check("preview acumulada", MapTxt(previews[-1]),
    "x=1500;y=120;ancho=350;maxVisibles=4;direccion=arriba;duracion=9;duracionImportante=20;")
sw.edit["avisos"]["ancho"] := 9999
sw._SliderPaso(["avisos.ancho", 10])
Check("ancho no pasa del máximo", sw.edit["avisos"]["ancho"], Config.RangosAvisos["ancho"][2])
sw.edit["avisos"]["ancho"] := 350
sw._SliderPaso(["avisos.ancho", 0])
Check("pie: cambios sin guardar", InStr(sw.avStatus.Value, "sin guardar") > 0, true)
Shot("es_avisos_editando")

; Colocar avisos…
sw._BotonColocarAvisos()
Check("Colocar avisos -> OnPlaceToasts", places, 1)

; posición rápida "arriba-centro": dirección abajo + OnToastPreset; se conserva la edición pendiente
nS := saves.Length
sw.PresetAvisos("arriba-centro")
Check("preset llamado", presets.Length ? presets[-1] : "", "arriba-centro")
Check("preset: x/y nuevos guardados en cfg", sw.cfg["avisos"]["x"] "," sw.cfg["avisos"]["y"], "1200,80")
Check("preset: dirección en edición = abajo", sw.edit["avisos"]["direccion"], "abajo")
Check("preset: edición pendiente conservada (ancho)", sw.edit["avisos"]["ancho"], 350)
Check("preset: no guarda nada más (dirección ya era abajo)", saves.Length, nS)
Check("preset resaltado", sw.avPreset, "arriba-centro")
Check("posición mostrada tras preset", sw.avPosTxt.Value, "Ahora: x 1200 · y 80")

sw.PresetAvisos("abajo-derecha")
Check("abajo-derecha: preview con dirección arriba antes del preset", previews[-1]["direccion"], "arriba")
Check("abajo-derecha: dirección guardada al momento", Config.Load(ini)["avisos"]["direccion"], "arriba")
Check("abajo-derecha: OnConfigSave con dirección arriba", saves.Length = nS + 1 ? saves[-1]["avisos"]["direccion"] : "no", "arriba")
Check("abajo-derecha: ancho guardado sigue 340", Config.Load(ini)["avisos"]["ancho"], 340)
Check("abajo-derecha: ancho en edición sigue 350", sw.edit["avisos"]["ancho"], 350)
Check("abajo-derecha: se re-previsualiza lo que se edita", previews[-1]["ancho"], 350)
Shot("es_avisos_preset")

; arrastre: el programa llama a SetToastPos -> no se pierde nada
sw.SetToastPos(777, 333)
Check("SetToastPos: cfg", sw.cfg["avisos"]["x"] "," sw.cfg["avisos"]["y"], "777,333")
Check("SetToastPos: edición conservada", sw.edit["avisos"]["maxVisibles"] "/" sw.edit["avisos"]["ancho"], "4/350")
Check("SetToastPos: quita el resaltado del preset", sw.avPreset, "")
; SetConfig también conserva lo pendiente
c2 := Config.Clone(sw.cfg), c2["avisos"]["x"] := 600, c2["general"]["opacidadPanel"] := 55
sw.SetConfig(c2)
Check("SetConfig: x nuevo", sw.edit["avisos"]["x"], 600)
Check("SetConfig: clave no editada se toma del cfg nuevo", sw.edit["general"]["opacidadPanel"], 55)
Check("SetConfig: edición pendiente conservada", sw.edit["avisos"]["ancho"] "/" sw.edit["avisos"]["duracion"], "350/9")

; ocultar sin guardar -> vuelve al formato guardado
nP := previews.Length
sw.Hide()
Check("Hide sin guardar: preview con lo guardado", previews.Length = nP + 1 ? MapTxt(previews[-1]) : "sin llamada",
    "x=600;y=333;ancho=340;maxVisibles=3;direccion=arriba;duracion=8;duracionImportante=15;")
sw.Show("Avisos")
Check("guardar ajustes", sw.SaveConfig(), true)
cl := Config.Load(ini)
Check("config.ini [avisos]", MapTxt(cl["avisos"]), "x=600;y=333;ancho=350;maxVisibles=4;direccion=arriba;duracion=9;duracionImportante=20;")
Check("OnConfigSave con avisos", MapTxt(saves[-1]["avisos"]), MapTxt(cl["avisos"]))
nP := previews.Length
sw.Hide()
Check("Hide tras guardar: sin preview", previews.Length, nP)

; =============================================================== ES: Atajos ==
sw.Show("Atajos")
Check("ocultarCon en el campo", sw.edOcultar.Value, "M")
Check("estado ocultarCon", sw.atOcultarEstado.Value, "Se ocultará con: M")
Shot("es_atajos")
sw.edOcultar.Value := "m, Tab, Foo"
sw._PintarOcultar()
Check("tecla inválida detectada", sw.atOcultarEstado.Value, "No se reconoce: Foo")
Check("guardar con tecla inválida falla", sw.SaveConfig(), false)
Check("pie en rojo con el motivo", InStr(sw.atStatus.Value, "Foo") > 0, true)
Shot("es_atajos_error")
sw.edOcultar.Value := "m, i ,m"
Check("guardar ocultarCon", sw.SaveConfig(), true)
Check("ocultarCon normalizado en config.ini", Config.Load(ini)["atajos"]["ocultarCon"], "M,I")
Check("SettingsWindow.TeclasOcultarInvalidas('^m, F1')", SettingsWindow.TeclasOcultarInvalidas("^m, F1"), "")
; captura de un atajo en la pestaña Atajos
sw.AplicarTecla("mostrar", "F6", "^")
Check("captura de atajo", sw.ajAtajos["mostrar"].texto.Value, "Ctrl+F6")
sw.AplicarTecla("mostrar", "F2", "")

; ================================================================ ES: Build ==
sw.Show("Build")
Check("build elegida en el desplegable", sw.ddBuild.Text, "Ice Strike Invoker (ejemplo) · Monk/Invoker · v0.5")
Check("ficha: nombre", sw.bdNombre.Value, "Ice Strike Invoker (ejemplo)")
Check("ficha: clase", sw.bdClase.Value, "Clase Monk · Ascendencia Invoker")
Check("ficha: autor y versión", sw.bdAutor.Value, "Autor: Hooded Helper (ejemplo) · Versión del juego: 0.5")
Check("ficha: válida + resumen", RegExMatch(sw.bdValido.Value, "^Build válida · \d+ tramos · \d+ gemas · \d+ bases · \d+ pasivas$") > 0, true)
Check("ficha: archivo", sw.bdArchivo.Value, "builds\Ejemplo_Monk_Invoker.json")
Check("fuente sin http: no es enlace", sw.AbrirFuenteBuild(false), "")
Check("lista: 3 builds", sw.builds.Length, 3)
Shot("es_build")
sw._BotonVistaPrevia()
Check("Vista previa -> OnPreviewBuild(ruta)", prevBuild.Length ? prevBuild[-1] : "", TMP "\builds\Ejemplo_Monk_Invoker.json")
Check("guía es", sw.AbrirGuiaBuilds(false), TMP "\builds\COMO_CREAR_UNA_BUILD.md")
sw.SelectBuild("Con_Enlace.json")
Check("fuente http = enlace", sw.AbrirFuenteBuild(false), "https://pobb.in/AbCdEf123")
Check("fuente pintada", sw.bdFuente.Value, "https://pobb.in/AbCdEf123")
Shot("es_build_enlace")
sw.SelectBuild("Rota.json")
Check("no válida en el desplegable", InStr(sw.ddBuild.Text, "(no válida)") > 0, true)
Check("no válida: error en la ficha", InStr(sw.bdValido.Value, "No es válida") = 1 && StrLen(sw.bdValido.Value) > 70, true)
Out("INFO error mostrado: " StrReplace(sw.bdValido.Value, "`n", " | "))
Shot("es_build_invalida")
sw.SelectBuild("")
Check("(ninguna)", sw.bdNombre.Value, "Sin build")
nB := prevBuild.Length
sw._BotonVistaPrevia()
Check("Vista previa sin build no llama", prevBuild.Length, nB)
sw.SelectBuild("Ejemplo_Monk_Invoker.json")
Check("guardar build", sw.SaveConfig(), true)
Check("general.build en config.ini", Config.Load(ini)["general"]["build"], "Ejemplo_Monk_Invoker.json")

; =============================================================== ES: Ajustes ==
sw.Show("Ajustes")
Check("posición del panel", sw.ajPos.Value, "Ahora: automática")
Shot("es_ajustes")
sw.Show("Mis notas")
Shot("es_notas")

; =================================================================== EN ==
sw.SetLang("en")
sw.Show("Avisos")
Check("en: pestaña", sw.tabs["Avisos"].Value, "Pop-ups")
Check("en: posición", sw.avPosTxt.Value, "Now: x 600 · y 333")
Shot("en_avisos")
sw.Show("Atajos")
Check("en: ocultarCon", sw.atOcultarEstado.Value, "Hides with: M, I")
Shot("en_atajos")
sw.Show("Build")
Check("en: guía", sw.AbrirGuiaBuilds(false), TMP "\builds\HOW_TO_CREATE_A_BUILD.md")
Check("en: ficha", sw.bdClase.Value, "Class Monk · Ascendancy Invoker")
Shot("en_build")
sw.SelectBuild("Rota.json")
Shot("en_build_invalida")
sw.SelectBuild("Ejemplo_Monk_Invoker.json")
sw.Show("Ajustes")
Shot("en_ajustes")
sw.Hide()

Out("RESULTADO " gPass " PASS, " gFail " FAIL")
ExitApp(gFail ? 1 : 0)
