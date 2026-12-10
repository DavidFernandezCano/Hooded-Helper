#Requires AutoHotkey v2.0
#SingleInstance Force
#Include ..\lib\BuildPreview.ahk
; Demo/test de lib/BuildPreview.ahk — imprime PASS/FAIL por stdout.
; Uso: tests\ejecutar_pruebas.ps1 -Solo demo_buildpreview [-Capturas]
; Usa builds\Ejemplo_Monk_Invoker.json (no la modifica).

global gPass := 0, gFail := 0
global PROG := A_ScriptDir "\.."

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
    dir := EnvGet("AHKCAP_DIR") != "" ? EnvGet("AHKCAP_DIR") : EnvGet("AHKCAP_DIR")
    if !DirExist(dir)
        return
    Sleep(500)
    FileAppend("", dir "\req_" nombre)
    t0 := A_TickCount
    while !FileExist(dir "\done_" nombre) && (A_TickCount - t0 < 10000)
        Sleep(100)
    Out("INFO captura " nombre (FileExist(dir "\done_" nombre) ? " ok" : " sin respuesta"))
}

Clic(ctrl) {
    id := DllCall("GetDlgCtrlID", "ptr", ctrl.Hwnd, "int")
    SendMessage(0x111, id, ctrl.Hwnd, , "ahk_id " ctrl.Gui.Hwnd)
    Sleep(50)
}

ruta := PROG "\builds\Ejemplo_Monk_Invoker.json"
if !FileExist(ruta) {
    Out("FAIL no existe " ruta)
    ExitApp(1)
}
obj := Json.Load(FileRead(ruta, "UTF-8"))
v := BuildData.Validate(FileRead(ruta, "UTF-8"))
nTramos := obj["tramos"].Length
nEquipo := obj.Has("equipo_final") ? obj["equipo_final"].Length : 0
hayVal := (v["errores"].Length + v["avisos"].Length) > 0

global gAcept := [], gCanc := 0
pv := BuildPreview()
pv.OnAccept := (info) => gAcept.Push(info)
pv.OnCancel := Cancelado
Cancelado(*) {
    global gCanc
    gCanc += 1
}

Check("Show(ruta) lee la build", pv.Show(ruta, Map("nota", "Se guardará como builds\Ejemplo_Monk_Invoker.json")), true)
Check("ventana visible", pv.IsVisible() ? 1 : 0, 1)
WinGetClientPos(, , &cw, &ch, "ahk_id " pv.g.Hwnd)
Check("tamaño 980x660", cw "x" ch, "980x660")
Check("nombre", pv.tNombre.Value, obj["build"]["nombre"])
Check("clase · ascendencia · juego", pv.tClase.Value, "Monk · Invoker · juego " obj["build"]["version_juego"])
Check("autor y fuente", InStr(pv.tFuente.Value, "Autor: ") = 1 && InStr(pv.tFuente.Value, "Fuente: ") > 0, true)
Check("cuenta de tramos", pv.tCuentas["tramos"].Value, String(nTramos))
Check("cuenta de gemas = Validate", pv.tCuentas["gemas"].Value, String(v["resumen"]["gemas"]))
Check("secciones: (validación) + tramos + equipo final", pv.secciones.Length, (hayVal ? 1 : 0) + nTramos + (nEquipo ? 1 : 0))
i1 := hayVal ? 2 : 1
Check("1ª fila de tramo = su título", pv.filas[i1].nom.Value != "" && InStr(obj["tramos"][1]["titulo"], RTrim(pv.filas[i1].nom.Value, "…")) = 1, true)
Check("detalle de la fila", InStr(pv.filas[i1].det.Value, "nv 1-12 · ") = 1, true)
t1 := obj["tramos"][1]
Check("detalle: cabecera del tramo 1", InStr(pv.plano, "TRAMO 1 · NV 1-12") > 0, true)
Check("detalle: gema principal del tramo 1", InStr(pv.plano, t1["gemas"][1]["habilidad"]) > 0, true)
sop := ""
for g in t1["gemas"]
    if (g.Has("soportes") && g["soportes"].Length)
        sop := g["soportes"][1]
Check("detalle: un soporte", sop = "" || InStr(pv.plano, sop) > 0, true)
Check("detalle: base del tramo 1", !t1["bases"].Length || InStr(pv.plano, t1["bases"][1]["base"]) > 0, true)
Check("detalle: hueco traducido", !t1["bases"].Length || InStr(pv.plano, BuildData.NombreHueco(t1["bases"][1]["hueco"]) ": ") > 0, true)
statOk := true
for b in t1["bases"]
    for s in b["stats"] {
        k := "bpanel.stat." StrLower(s)
        if !InStr(pv.plano, " " (I18n.Has(k) ? I18n.T(k) : s) " ")
            statOk := false
    }
Check("detalle: stats traducidos con bpanel.stat.*", statOk, true)
Check("detalle: pasiva", !t1["pasivas"].Length || InStr(pv.plano, t1["pasivas"][1]["nombre"]) > 0, true)
Check("detalle: consejo", !t1["consejos"].Length || InStr(pv.plano, t1["consejos"][1]["texto"]) > 0, true)
Check("detalle: equipo final", !nEquipo || InStr(pv.plano, "Equipo final") > 0, true)
Check("botón Importar activo", pv.btAceptar.activo && pv.btAceptar.t.Visible, true)
Check("Cerrar oculto", pv.btCerrar.t.Visible ? 1 : 0, 0)
Check("pie con la nota", pv.tNota.Value, "Se guardará como builds\Ejemplo_Monk_Invoker.json")
Check("abre arriba del todo", pv.PrimeraLinea(), 0)
Shot("01_ejemplo")

; ir a un tramo con clic en su fila
iT := (hayVal ? 1 : 0) + Min(3, nTramos)
Clic(pv.filas[iT].nom)
Sleep(100)
Check("clic en el tramo 3: fila elegida", pv.selSec, iT)
Check("clic en el tramo 3: el detalle empieza en su cabecera", pv.PrimeraLinea(), pv.LineaDe(iT))
Shot("02_tramo3")
if (pv.secciones.Length > BuildPreview.FILAS) {
    pv.GoTo(pv.secciones.Length)
    Check("GoTo a la última desplaza la lista", pv.scroll, pv.secciones.Length - BuildPreview.FILAS)
}

pv.Accept()
Check("Importar llama a OnAccept", gAcept.Length, 1)
Check("OnAccept: ruta y nombre", gAcept.Length ? gAcept[1]["ruta"] "|" gAcept[1]["nombre"] : "", ruta "|" obj["build"]["nombre"])
Check("Importar oculta la vista", pv.IsVisible() ? 1 : 0, 0)

; ---------------------------------------------------- con errores (texto) --
roto := FileRead(ruta, "UTF-8")
roto := RegExReplace(roto, '"habilidad"\s*:\s*"[^"]*"\s*,', "", , 1)       ; quita la 1ª habilidad
pv.Show(roto)
Check("texto con errores: estado", InStr(pv.tEstado.Value, "no se puede importar") > 0, true)
Check("texto con errores: 1ª sección = errores y avisos", pv.secciones[1]["id"], "validacion")
Check("texto con errores: ruta del error en el detalle", InStr(pv.plano, "tramos[0].gemas[0].habilidad") > 0, true)
Check("texto con errores: Importar atenuado", pv.btAceptar.activo, false)
Check("texto con errores: Accept no hace nada", (pv.Accept(), gAcept.Length), 1)
Check("texto con errores: nota roja", InStr(pv.tNota.Value, "Corrige los errores") = 1, true)
Shot("03_errores")
pv.Cancel()
Check("Cancelar llama a OnCancel", gCanc, 1)

; ------------------------------------------------------ solo ver (Ajustes) --
bd := BuildData(ruta)
pv.Show(bd, Map("soloVer", true))
Check("solo ver con BuildData: lee su ruta", pv.info["ruta"], ruta)
Check("solo ver: Cerrar visible, Importar oculto", (pv.btCerrar.t.Visible ? 1 : 0) "" (pv.btAceptar.t.Visible ? 1 : 0), "10")
Check("solo ver: Accept no importa", (pv.Accept(), gAcept.Length), 1)
Shot("04_solo_ver")
WinClose("ahk_id " pv.g.Hwnd)
Sleep(300)
Check("cerrar con la X = Cancelar", gCanc, 2)

Check("archivo que no existe -> false", pv.Show(PROG "\builds\no_existe.json"), false)
Check("archivo que no existe -> error", InStr(pv.plano, "No existe el archivo") > 0, true)
pv.Hide()

; ---------------------------------------------------------------- inglés --
I18n.SetLang("en")
pv2 := BuildPreview()
pv2.Show(ruta)
Check("inglés: botón", pv2.btAceptar.t.Value, "Import")
Check("inglés: cabecera de tramo", InStr(pv2.plano, "STAGE 1 · LV 1-12") > 0, true)
pv2.GoTo((hayVal ? 1 : 0) + 2)
Shot("05_ingles")
pv2.Hide()
I18n.SetLang("es")

Out("RESULTADO " gPass " PASS, " gFail " FAIL")
ExitApp(gFail ? 1 : 0)
