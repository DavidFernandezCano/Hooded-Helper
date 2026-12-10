#Requires AutoHotkey v2.0
#SingleInstance Force
#Include ..\lib\Wizard.ahk
; Demo/test de lib/Wizard.ahk: recorre los 6 pasos programáticamente, simula selecciones,
; comprueba el cfg que llega a OnFinish e imprime PASS/FAIL por stdout.
; Capturas (una por paso):
;   tests\ejecutar_pruebas.ps1 -Solo demo_wizard -Capturas
; Sin el vigilante de capturas, Shot() espera 3 s y sigue. No toca el config.ini real.

global gPass := 0, gFail := 0
global PROG := A_ScriptDir "\.."
global TMP := A_Temp "\hh_demo_wizard"
global gFin := "", gNFin := 0, gNToast := 0
global CAPDIR := EnvGet("AHKCAP_DIR") != "" ? EnvGet("AHKCAP_DIR") : EnvGet("AHKCAP_DIR")
global gHayCaptura := DirExist(CAPDIR)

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
    Sleep(400)
    if !gHayCaptura
        return
    dir := CAPDIR
    FileAppend("", dir "\req_" nombre)
    t0 := A_TickCount
    while (!FileExist(dir "\done_" nombre) && A_TickCount - t0 < 8000)
        Sleep(100)
    Out("INFO captura " nombre (FileExist(dir "\done_" nombre) ? " ok" : " SIN RESPUESTA"))
}

; Clic "real": la misma notificación que manda Windows al pulsar un Text (STN_CLICKED por WM_COMMAND)
Clic(ctrl) {
    id := DllCall("GetDlgCtrlID", "ptr", ctrl.Hwnd, "int")
    SendMessage(0x111, id, ctrl.Hwnd, , "ahk_id " ctrl.Gui.Hwnd)
    Sleep(50)
}

AlTerminar(cfg) {
    global gFin, gNFin
    gFin := cfg, gNFin += 1
}

DetectorContado() {
    global gDetectadas
    gDetectadas += 1
    return ""
}

AlImportar() {
    global gNImport
    gNImport += 1
    Escribir(TMP "\builds\Nueva.json", BuildJson("Recién importada", "Ranger", "Deadeye"))
}

AlProbar() {
    global gNToast
    gNToast += 1
}

Escribir(ruta, texto) {
    f := FileOpen(ruta, "w", "UTF-8")
    f.Write(texto)
    f.Close()
}

; Build JSON mínima válida (formato v1) con ese nombre, clase y ascendencia
BuildJson(nombre, clase, asc, version := "0.5") {
    t := '
    (
    {
      "formato": "hooded-helper-build", "version": 1,
      "build": { "nombre": "@N", "clase": "@C", "ascendencia": "@A", "version_juego": "@V", "idioma": "es" },
      "tramos": [
        { "desde": 1, "hasta": 100, "titulo": "Todo",
          "gemas": [ { "habilidad": "Ice Strike", "principal": true, "soportes": [] } ],
          "bases": [], "pasivas": [], "consejos": [ { "tipo": "HAZ", "texto": "Algo" } ] }
      ],
      "equipo_final": []
    }
    )'
    return StrReplace(StrReplace(StrReplace(StrReplace(t, "@N", nombre), "@C", clase), "@A", asc), "@V", version)
}

; ------------------------------------------------------------------ preparar --
try DirDelete(TMP, true)
DirCreate(TMP "\builds")
DirCreate(TMP "\assets")
DirCreate(TMP "\logs")
try FileCopy(PROG "\assets\icono.ico", TMP "\assets\icono.ico")
Escribir(TMP "\builds\Ejemplo_Monk_Invoker.json", BuildJson("Ice Strike Invoker (ejemplo)", "Monk", "Invoker"))
Escribir(TMP "\builds\Bruja_Infernalista.json", BuildJson("Fuego infernal (Infernalist)", "Witch", "Infernalist", "0.4"))
Escribir(TMP "\builds\Mercenario.json", BuildJson("Mercenario de ballesta", "Mercenary", ""))
Escribir(TMP "\builds\Roto.json", "{ `"formato`": `"hooded-helper-build`", `"build`": ")
Escribir(TMP "\builds\Vieja.txt", "# build: Vieja`n# clase: Monk`n[siempre]`nHAZ: formato antiguo`n")
Escribir(TMP "\builds\COMO_CREAR_UNA_BUILD.md", "# no es una build`n")
logFalso := TMP "\logs\Client.txt"
Escribir(logFalso, "2026/12/10 21:14:01 1234 abc [INFO Client 1] : DavidMonk (Monk) is now level 27`n")

; ------------------------------------------------------------ ListBuilds --
lb := Wizard.ListBuilds(TMP "\builds")
Check("ListBuilds: 4 .json (ignora .txt y .md)", lb.Length, 4)
nombres := ""
for b in lb
    nombres .= b["archivo"] "=" b["nombre"] "/" b["clase"] "/" b["ascendencia"] "/" b["version"] ";"
Check("ListBuilds: orden y cabeceras (BuildData.ListBuilds)", nombres,
    "Bruja_Infernalista.json=Fuego infernal (Infernalist)/Witch/Infernalist/0.4;"
    . "Ejemplo_Monk_Invoker.json=Ice Strike Invoker (ejemplo)/Monk/Invoker/0.5;"
    . "Mercenario.json=Mercenario de ballesta/Mercenary//0.5;"
    . "Roto.json=Roto///;")
Check("ListBuilds: la rota marcada no válida", lb[4]["valido"] ? 1 : 0, 0)
Check("ListBuilds: carpeta inexistente", Wizard.ListBuilds(TMP "\no_hay").Length, 0)
Check("HotkeyTexto", Wizard.HotkeyTexto("^!PgUp") " " Wizard.HotkeyTexto("F2") " " Wizard.HotkeyTexto(""), "Ctrl+Alt+RePág F2 —")

; ------------------------------------------------- recorrido completo (1-6) --
cfg := Config.Defaults()
wiz := Wizard(TMP, cfg)
wiz.Detector := () => ""             ; primero: el juego no aparece
wiz.OnFinish := AlTerminar
wiz.OnTestToast := AlProbar
MonitorGet(MonitorGetPrimary(), &mL, &mT, &mR, &mB)
mw := mR - mL, mh := mB - mT
Out("INFO monitor " mw "x" mh " DPI " A_ScreenDPI)

wiz.Show()
Check("paso 1 al abrir", wiz.Paso, 1)
Check("ventana visible", wiz.IsVisible() ? 1 : 0, 1)
WinGetClientPos(, , &cw, &ch, "ahk_id " wiz.g.Hwnd)
Check("tamaño de cliente 760x520", cw "x" ch, "760x520")
Check("Atrás oculto en el paso 1", wiz.btAtras.ctrls[1].Visible ? 1 : 0, 0)
Shot("paso1_bienvenida")

wiz.Back()
Check("Atrás en el paso 1 no hace nada", wiz.Paso, 1)
wiz.Next()
Check("paso 2", wiz.Paso, 2)
Check("Client.txt no encontrado", wiz.lgEstado.Value, "No encontrado")
Check("icono ✗", wiz.lgIcono.Value, "✗")
Shot("paso2_no_encontrado")

wiz.Detector := () => logFalso
wiz.Detect()
Check("Detectar otra vez -> ruta", wiz.rutaLog, logFalso)
Check("estado encontrado", wiz.lgEstado.Value, "Encontrado automáticamente")
Check("meta con fecha de hoy", InStr(wiz.lgMeta.Value, "hoy a las") > 0, true)
Shot("paso2_encontrado")

wiz.Next()
Check("paso 3", wiz.Paso, 3)
Check("defecto: panel izquierda / avisos arriba dcha. / auto", wiz.selPanel "/" wiz.selAvisos "/" wiz.selEscala,
    "izquierda/arribaDerecha/auto")
Check("defecto sin solape", wiz.pvAviso.Value, "")
Shot("paso3_defecto")

Clic(wiz.chips["panel.derecha"].t)            ; clic en el chip "Derecha" del panel
Check("clic en chip: panel a la derecha", wiz.selPanel, "derecha")
r := wiz._Rects()   ; el solape depende del alto de la pantalla (en 1024 px se pisan; en 1440 no)
seTapan := !(r.panel[1] + r.panel[3] <= r.avisos[1] || r.avisos[1] + r.avisos[3] <= r.panel[1]
    || r.panel[2] + r.panel[4] <= r.avisos[2] || r.avisos[2] + r.avisos[4] <= r.panel[2])
Check("aviso de solape panel/avisos " (seTapan ? "(se tapan)" : "(no se tapan en esta pantalla)"),
    InStr(wiz.pvAviso.Value, "se tapan") > 0, seTapan)
Shot("paso3_solape")

wiz.SetToastPos("izquierda")
Clic(wiz.chips["escala.150"].t)
Check("clic en chip: tamaño 150 %", wiz.selEscala, 150)
Check("sin solape tras mover los avisos", wiz.pvAviso.Value, "")
Check("info de tamaño", wiz.psEscalaInfo.Value, "Panel y avisos al 150 % de su tamaño normal.")
wiz.SetPanelPos("no_existe")
Check("posición inválida se ignora", wiz.selPanel, "derecha")
Shot("paso3_elegido")

wiz.Back()
Check("Atrás -> paso 2", wiz.Paso, 2)
wiz.Next()
Check("vuelta al 3 conserva lo elegido", wiz.selPanel "/" wiz.selAvisos "/" wiz.selEscala, "derecha/izquierda/150")

Clic(wiz.btSig.ctrls[wiz.btSig.ctrls.Length])     ; clic en "Siguiente"
Check("clic en Siguiente -> paso 4", wiz.Paso, 4)
Check("texto de dónde salen los avisos", wiz.prDonde.Value, "Salen a la izquierda (paso 3).")
Clic(wiz.btPrueba.ctrls[wiz.btPrueba.ctrls.Length])
Check("OnTestToast llamado 1 vez", gNToast, 1)
Check("mensaje tras la prueba", InStr(wiz.prMsg.Value, "Aviso lanzado (1)") = 1, true)
cfgPrueba := wiz.GetConfig()
Check("GetConfig durante la prueba (escala)", cfgPrueba["general"]["escala"], 150)
Shot("paso4_prueba")

wiz.Next()
Check("paso 5", wiz.Paso, 5)
Check("build por defecto = elegir sola", wiz.selBuild, "auto")
Check("6 filas (ninguna, auto, 4 builds) -> flechas visibles", wiz.btAbajo.Visible ? 1 : 0, 1)
Check("sin OnImport no sale el enlace de importar", wiz.lnkImportar.Visible ? 1 : 0, 0)
Check("textos de la build en JSON (sin guía de actos)", InStr(wiz.filas[1].det.Value, "notas") > 0, true)
Shot("paso5_build")

wiz.SelectBuild("Roto")
Check("build elegida sin extensión", wiz.selBuild, "Roto.json")
Check("la lista se desplaza para enseñarla", wiz.scroll, 1)
slotRoto := 0
for i, s in wiz.filas
    if (s.id = "Roto.json")
        slotRoto := i
Check("la rota sale marcada con errores", slotRoto ? InStr(wiz.filas[slotRoto].det.Value, "con errores") = 3 : false, true)
Shot("paso5_rota")
Clic(wiz.btArriba)
Check("flecha arriba", wiz.scroll, 0)
slotMonk := 0
for i, s in wiz.filas
    if (s.id = "Ejemplo_Monk_Invoker.json")
        slotMonk := i
Check("detalle de la fila: clase · ascendencia · versión · archivo", slotMonk ? wiz.filas[slotMonk].det.Value : "",
    "Monk · Invoker · v0.5 · Ejemplo_Monk_Invoker.json")
Clic(wiz.filas[slotMonk].det)
Check("clic en la fila del Monk", wiz.selBuild, "Ejemplo_Monk_Invoker.json")
Clic(wiz.filas[slotMonk + 1].nom)
Check("clic en la fila del Mercenario", wiz.selBuild, "Mercenario.json")
Check("con build elegida sale «Vista previa»", wiz.lnkVista.Visible ? 1 : 0, 1)
Check("PreviewBuild abre la vista previa", wiz.PreviewBuild(), true)
Check("vista previa: solo ver (Cerrar)", (wiz.vista.IsVisible() ? 1 : 0) "" (wiz.vista.btCerrar.t.Visible ? 1 : 0) "" (wiz.vista.btAceptar.t.Visible ? 1 : 0), "110")
Check("vista previa: nombre", wiz.vista.tNombre.Value, "Mercenario de ballesta")
Shot("paso5_vista_previa")
wiz.vista.Cancel()
wiz.SelectBuild("auto")
Check("con «elegir sola» no sale «Vista previa»", wiz.lnkVista.Visible ? 1 : 0, 0)
wiz.SelectBuild("Mercenario.json")

; importar desde el asistente: enlace visible con OnImport; RefreshBuilds ve la nueva
global gNImport := 0
wiz.OnImport := AlImportar
wiz.GoTo(4), wiz.GoTo(5)
Check("con OnImport sale el enlace de importar", wiz.lnkImportar.Visible ? 1 : 0, 1)
Clic(wiz.lnkImportar)
Check("clic en Importar llama a OnImport", gNImport, 1)
Check("RefreshBuilds ve la nueva", wiz.RefreshBuilds("Nueva.json"), 5)
Check("RefreshBuilds la elige", wiz.selBuild, "Nueva.json")
Shot("paso5_importar")
wiz.SelectBuild("Mercenario.json")
Shot("paso5_elegida")

wiz.Next()
Check("paso 6", wiz.Paso, 6)
Check("resumen: build", wiz.rs["build"].v.Value, "Mercenario de ballesta")
Check("resumen: panel", wiz.rs["panel"].v.Value, "Derecha")
Check("resumen: avisos", wiz.rs["avisos"].v.Value, "Izquierda")
Check("resumen: tamaño", wiz.rs["escala"].v.Value, "150 %")
Check("resumen: atajo opacidad", wiz.rsAtajos[5][2].texto.Value, "Ctrl+Alt+RePág/AvPág")
Check("Terminar visible, Siguiente oculto", (wiz.btFin.ctrls[1].Visible ? 1 : 0) "" (wiz.btSig.ctrls[1].Visible ? 1 : 0), "10")
Shot("paso6_resumen")

wiz.Next()          ; en el último paso = Terminar
Check("OnFinish llamado 1 vez", gNFin, 1)
Check("no saltado", wiz.Saltado, false)
Check("ventana oculta al terminar", wiz.IsVisible() ? 1 : 0, 0)
g := gFin["general"], p := gFin["posicion"]
Check("cfg general.rutaLog", g["rutaLog"], logFalso)
Check("cfg general.escala", g["escala"], 150)
Check("cfg general.build", g["build"], "Mercenario.json")
Check("cfg general.buildAuto (se conserva)", g["buildAuto"], 1)
altoPanel := Min(780, mh - 100)
Check("cfg posicion.panelX/Y (derecha, 150 %)", p["panelX"] "," p["panelY"], (mL + mw - 20 - 525) "," (mT + Min(Round(mh * 0.28), mh - altoPanel)))
Check("cfg avisos.x/y (izquierda)", gFin["avisos"]["x"] "," gFin["avisos"]["y"], (mL + 20) "," (mT + 80))
Check("cfg claves antiguas posicion.avisosX/Y vacías", p["avisosX"] p["avisosY"], "")
Check("cfg conserva atajos y opacidad", gFin["atajos"]["mostrar"] " " gFin["atajos"]["ajustes"] " " g["opacidadPanel"], "F2 ^F4 85")
Check("cfg se puede normalizar sin perder escala", Config.Normalize(gFin)["general"]["escala"], 150)
wiz.Finish()
Check("Terminar dos veces no repite OnFinish", gNFin, 1)

; ------------------------------------- cfg previo + Saltar en el paso 2 --
cfg2 := Config.Defaults()
cfg2["general"]["rutaLog"] := logFalso
cfg2["general"]["build"] := "Ejemplo_Monk_Invoker"
cfg2["general"]["escala"] := "125"
cfg2["posicion"]["panelX"] := mL + mw - 400
cfg2["posicion"]["panelY"] := mT + 10
cfg2["avisos"]["x"] := mL + 20
cfg2["avisos"]["y"] := mT + 80
global gDetectadas := 0
wiz2 := Wizard(TMP, cfg2)
wiz2.Detector := DetectorContado
wiz2.OnFinish := AlTerminar
Check("cfg previo: build (sin .json en cfg)", wiz2.selBuild, "Ejemplo_Monk_Invoker.json")
Check("cfg previo: escala 125", wiz2.selEscala, 125)
Check("cfg previo: panel arriba dcha. / avisos izquierda", wiz2.selPanel "/" wiz2.selAvisos, "arribaDerecha/izquierda")
wiz2.Show()
Check("ruta de config.ini: no se detecta de nuevo", gDetectadas, 0)
Check("ruta de config.ini: estado", wiz2.lgEstado.Value, "Encontrado (ruta de config.ini)")
wiz2.Next()
wiz2.SelectBuild("")
wiz2.Skip()
Check("Saltar llama a OnFinish", gNFin, 2)
Check("Saltar marca Saltado", wiz2.Saltado, true)
Check("Saltar: build ninguna -> build vacío y buildAuto 0", gFin["general"]["build"] "|" gFin["general"]["buildAuto"], "|0")
Check("Saltar: conserva ruta y escala", gFin["general"]["rutaLog"] "|" gFin["general"]["escala"], logFalso "|125")

; ------------------------------------------------- cerrar con la X = Saltar --
wiz3 := Wizard(TMP "\no_existe", Config.Defaults())
wiz3.Detector := () => ""
wiz3.OnFinish := AlTerminar
Check("sin carpeta de builds: solo ninguna/auto", wiz3._FilasBuild().Length, 2)
wiz3.Show()
wiz3.GoTo(5)
Check("sin builds: aviso de carpeta vacía", InStr(wiz3.bdVacia.Value, "No hay builds") > 0, true)
Check("sin builds: sin flechas", wiz3.btAbajo.Visible ? 1 : 0, 0)
Shot("paso5_sin_builds")
wiz3.GoTo(6)
Check("resumen sin log", wiz3.rs["log"].v.Value, "Sin encontrar: se buscará al arrancar")
Shot("paso6_sin_log")
WinClose("ahk_id " wiz3.g.Hwnd)
Sleep(400)
Check("cerrar la ventana termina como Saltar", gNFin "|" (wiz3.Saltado ? 1 : 0), "3|1")
Check("cerrar: rutaLog vacía", gFin["general"]["rutaLog"], "")

Out("`nRESULTADO: " gPass " PASS, " gFail " FAIL")
try DirDelete(TMP, true)
ExitApp(gFail ? 1 : 0)
