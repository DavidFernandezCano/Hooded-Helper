#Requires AutoHotkey v2.0
#SingleInstance Force
#Include ..\lib\BuildImport.ahk
; Demo/test de BuildImport.ahk (builds JSON) — imprime PASS/FAIL por stdout.
; Uso: tests\ejecutar_pruebas.ps1 -Solo demo_import [-Capturas]   (sin -Capturas, solo comprueba)
; Nunca escribe en la carpeta builds real: guarda en %TEMP%.
; Build de ejemplo: builds\Ejemplo_Monk_Invoker.json si existe; si no, una mínima de este archivo.

global gPass := 0, gFail := 0
global PROG := A_ScriptDir "\.."
global TMP := A_Temp "\hh_demo_import_" A_TickCount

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

; Escribe en el cuadro grande como si el usuario pegara con Ctrl+V (EM_REPLACESEL -> EN_CHANGE)
Teclear(bi, texto) {
    SendMessage(0xB1, 0, -1, bi.ed)        ; EM_SETSEL todo
    EditPaste(StrReplace(StrReplace(texto, "`r`n", "`n"), "`n", "`r`n"), bi.ed)
}

; Clic "real" en un Text: la notificación que manda Windows (STN_CLICKED por WM_COMMAND)
Clic(ctrl) {
    id := DllCall("GetDlgCtrlID", "ptr", ctrl.Hwnd, "int")
    SendMessage(0x111, id, ctrl.Hwnd, , "ahk_id " ctrl.Gui.Hwnd)
    Sleep(50)
}

; Selección actual del cuadro -> "ini-fin" y línea (1-based) donde empieza
Seleccion(bi, &linea := 0) {
    ini := 0, fin := 0
    DllCall("SendMessage", "ptr", bi.ed.Hwnd, "uint", 0xB0, "uint*", &ini, "uint*", &fin)
    linea := DllCall("SendMessage", "ptr", bi.ed.Hwnd, "uint", 0xC9, "ptr", ini, "ptr", 0, "ptr") + 1  ; EM_LINEFROMCHAR
    return ini "-" fin
}

; Línea (1-based) del texto que contiene aguja (primera aparición)
LineaCon(texto, aguja) {
    for i, l in StrSplit(StrReplace(texto, "`r`n", "`n"), "`n")
        if InStr(l, aguja, true)
            return i
    return 0
}

MINIMA := '
(
{
  "formato": "hooded-helper-build",
  "version": 1,
  "build": {
    "nombre": "Ice Strike Invoker (mínima)",
    "clase": "Monk",
    "ascendencia": "Invoker",
    "version_juego": "0.5",
    "autor": "demo",
    "fuente": "https://pobb.in/demo",
    "idioma": "es",
    "resumen": "Build mínima para las pruebas."
  },
  "tramos": [
    {
      "desde": 1, "hasta": 12,
      "titulo": "Arranque con Ice Strike",
      "gemas": [
        { "habilidad": "Ice Strike", "principal": true, "desde_nivel": 1,
          "soportes": ["Martial Tempo"], "nota": "Tu ataque principal" },
        { "habilidad": "Tempest Bell", "desde_nivel": 6, "soportes": [], "nota": "" }
      ],
      "bases": [
        { "hueco": "arma", "base": "Crackling Quarterstaff", "nivel_objeto": 10, "nivel_personaje": 8,
          "stats": ["vida"], "nota": "" }
      ],
      "pasivas": [ { "nombre": "Ice Breaker", "nota": "" } ],
      "consejos": [ { "tipo": "HAZ", "texto": "Usa Tempest Bell en jefes", "importante": false } ]
    },
    {
      "desde": 13, "hasta": 100,
      "titulo": "Resto de la campaña",
      "gemas": [
        { "habilidad": "Ice Strike", "principal": true, "soportes": ["Martial Tempo", "Primal Armament"], "nota": "" }
      ],
      "bases": [
        { "hueco": "botas", "base": "Hunting Boots", "nivel_objeto": 20, "nivel_personaje": 16,
          "stats": ["vida"], "nota": "" }
      ],
      "pasivas": [],
      "consejos": [ { "tipo": "VIGILA", "texto": "Resistencias al día", "importante": true } ]
    }
  ],
  "equipo_final": []
}
)'

DirCreate(TMP)
rutaEj := PROG "\builds\Ejemplo_Monk_Invoker.json"
usaEjemplo := false
ejemplo := MINIMA
if FileExist(rutaEj) {
    try {
        t := FileRead(rutaEj, "UTF-8")
        if BuildData.Validate(t)["ok"]
            ejemplo := t, usaEjemplo := true
    }
}
ejemplo := Trim(StrReplace(ejemplo, "`r`n", "`n"), " `t`n")
Out("INFO build de ejemplo: " (usaEjemplo ? "builds\Ejemplo_Monk_Invoker.json" : "mínima del test"))
objEj := Json.Load(ejemplo)
vEj := BuildData.Validate(ejemplo)
resEj := vEj["resumen"]
pegado := "¡Claro! Aquí tienes la build en JSON:`n`n``````json`n" ejemplo "`n```````n`nGuárdala con Importar build. ¿Quieres {cambios}?"

; ================================================================ estáticos ==
limpio := BuildImport.Clean(pegado, &off)
Check("Clean quita las ``````, la prosa y deja el JSON exacto", limpio, ejemplo)
Check("Clean offset = caracteres por delante", off, StrLen("¡Claro! Aquí tienes la build en JSON:`n`n``````json`n"))
Check("Clean sin vallas: prosa antes y después", BuildImport.Clean("Aquí está: {`"a`": {`"b`": 1}} ¡suerte! {x}", &o2) "|" o2, "{`"a`": {`"b`": 1}}|11")
Check("Clean prefiere el objeto de la build a un {x} de la prosa",
    BuildImport.Clean("Usa {nivel} así:`n{`"formato`": `"hooded-helper-build`", `"tramos`": []}`nfin"),
    "{`"formato`": `"hooded-helper-build`", `"tramos`": []}")
Check("Clean con dos bloques elige el de la build",
    BuildImport.Clean("``````bash`npython x.py {a}`n```````nTexto`n``````json`n{`"build`": {}, `"tramos`": [1]}`n``````"),
    "{`"build`": {}, `"tramos`": [1]}")
Check("Clean: llaves dentro de cadenas no cuentan", BuildImport.Clean("x {`"a`": `"}{`"} y"), "{`"a`": `"}{`"}")
Check("Clean: JSON cortado llega hasta el final (para que el parser diga dónde)", BuildImport.Clean("ok:`n{`"a`": [1, 2`n`n"), "{`"a`": [1, 2")
Check("Clean: sin JSON -> vacío", BuildImport.Clean("hola, sin llaves"), "")

pp := BuildImport.PathPositions("{`n `"a`": 1,`n `"b`": [ {`"c`": 2}, {`"d`": [3, 4]} ]`n}")
Check("PathPositions raíz/a/b", pp[""] "," pp["a"] "," pp["b"], "1,4,13")
Check("PathPositions b[1].d[1]", pp.Has("b[1].d[1]") ? pp["b[1].d[1]"] : 0, InStr("{`n `"a`": 1,`n `"b`": [ {`"c`": 2}, {`"d`": [3, 4]} ]`n}", "4]"))

Check("SanitizeName nombre del ejemplo", BuildImport.SanitizeName("Ice Strike Invoker (ejemplo)"), "Ice Strike Invoker ejemplo")
Check("SanitizeName tildes, ñ y caracteres prohibidos", BuildImport.SanitizeName("  Tóxica/Ñu:*?<Árbol>|`"x`" "), "Toxica Nu Arbol x")
Check("SanitizeName apóstrofos", BuildImport.SanitizeName("Hunter's Mark — Deadeye"), "Hunters Mark Deadeye")
Check("SanitizeName nombre reservado", BuildImport.SanitizeName("con"), "con_build")
Check("SanitizeName vacío", BuildImport.SanitizeName("¿?¡!"), "")

r := BuildImport.Analyze(pegado)
Check("Analyze ejemplo ok", r["ok"], true)
Check("Analyze tipo json", r["tipo"], "json")
Check("Analyze nombre/clase/asc", r["nombre"] "|" r["clase"] "|" r["ascendencia"], objEj["build"]["nombre"] "|Monk|Invoker")
Check("Analyze resumen = BuildData.Validate", r["resumen"]["tramos"] "/" r["resumen"]["gemas"] "/" r["resumen"]["bases"],
    resEj["tramos"] "/" resEj["gemas"] "/" resEj["bases"])
Check("Analyze tramos listados", r["tramos"].Length, objEj["tramos"].Length)
Check("Analyze línea del tramo 1 (en el texto pegado)", r["tramos"][1]["linea"], LineaCon(pegado, "`"tramos`"") + 1)
Check("Analyze nombre de archivo propuesto", r["nombreArchivo"], BuildImport.SanitizeName(objEj["build"]["nombre"]))
Out("INFO avisos del ejemplo: " r["avisos"].Length)

rv := BuildImport.Analyze("  `n ")
Check("Analyze vacío", rv["vacio"] "/" rv["ok"] "/" rv["tipo"], "1/0/vacio")
pob := ""
Loop 30
    pob .= "eNrtXVtz2kgW_iu"
rp := BuildImport.Analyze(pob)
Check("código PoB -> tipo pob", rp["tipo"] "/" rp["ok"], "pob/0")
Check("código PoB -> explica que hay que pasarlo por la IA", (InStr(rp["errores"][1]["msg"], "Path of Building") > 0 && InStr(rp["errores"][1]["msg"], "IA") > 0), true)
ru := BuildImport.Analyze("https://pobb.in/abc123")
Check("enlace -> tipo enlace", ru["tipo"], "enlace")
viejo := "# build: Vieja`n# clase: Monk`n[nivel 1-10]`nHAZ: algo`nCOMPRA: otra cosa"
rt := BuildImport.Analyze(viejo)
Check(".txt antiguo -> tipo txt", rt["tipo"], "txt")
Check(".txt antiguo -> explica que hay que convertirlo", InStr(rt["errores"][1]["msg"], "JSON") > 0, true)
Check("prosa sin JSON -> tipo nojson", BuildImport.Analyze("Hola, no sé qué build pegar")["tipo"], "nojson")

; JSON mal formado: línea y columna en el texto TAL COMO SE PEGÓ
roto := "Aquí va:`n``````json`n{`n  `"formato`": `"hooded-helper-build`",`n  `"version`": 1`n  `"build`": {}`n}`n``````"
rm := BuildImport.Analyze(roto)
Check("mal formado -> tipo", rm["tipo"] "/" rm["ok"], "malformado/0")
Check("mal formado -> línea del cuadro (6)", rm["errores"][1]["linea"], 6)
Check("mal formado -> columna 3", rm["errores"][1]["col"], 3)
Check("mal formado -> mensaje con línea y columna", InStr(rm["errores"][1]["msg"], "línea 6, columna 3") > 0, true)
Out("INFO mensaje: " rm["errores"][1]["msg"])

; errores de formato con su ruta JSON y su línea
sinHab := StrReplace(MINIMA, "{ `"habilidad`": `"Tempest Bell`", `"desde_nivel`": 6,", "{ `"desde_nivel`": 6,")
re := BuildImport.Analyze(sinHab)
Check("falta habilidad -> no guardable", re["ok"], false)
rutaErr := "", lineaErr := 0
for e in re["errores"]
    if InStr(e["ruta"], "habilidad")
        rutaErr := e["ruta"], lineaErr := e["linea"]
Check("falta habilidad -> ruta JSON", rutaErr, "tramos[0].gemas[1].habilidad")
Check("falta habilidad -> línea del objeto gemas[1]", lineaErr, LineaCon(sinHab, "{ `"desde_nivel`": 6,"))

; ================================================================== ventana ==
importados := []
bi := BuildImport(TMP "\builds", PROG "\lib")
bi.OnImported := (ruta, meta) => importados.Push([ruta, meta])
bi.Show(pegado)
Sleep(300)
Check("ventana visible", bi.IsVisible() ? 1 : 0, 1)
estEsp := r["avisos"].Length ? "Se puede guardar; revisa los avisos" : "Lista para guardar"
Check("ventana: estado", bi.vEstado.Value, estEsp)
Check("ventana: cuenta de tramos", bi.vCuentas["tramos"].Value, String(resEj["tramos"]))
Check("ventana: cuenta de gemas", bi.vCuentas["gemas"].Value, String(resEj["gemas"]))
Check("ventana: campo clase", bi.vCampos["clase"].Value, "Monk")
Check("ventana: nombre de archivo propuesto", bi.edArchivo.Value, r["nombreArchivo"])
Check("ventana: botón Guardar activo", bi.btnGuardar.activo, true)
if !r["avisos"].Length {
    Check("ventana: lista de tramos", bi.vListaTit.Value, "Tramos (clic para ir)")
    Check("ventana: primer tramo", InStr(bi.vFilas[1].Value, "nv " objEj["tramos"][1]["desde"] "-") > 0, true)
    Clic(bi.vFilas[2])
    Seleccion(bi, &ls)
    Check("clic en el tramo 2 lleva a su línea", ls, r["tramos"][2]["linea"])
}
Shot("01_ejemplo_pegado")

; ---- Revisar e importar -> vista previa -> Importar ----
esperada := TMP "\builds\" r["nombreArchivo"] ".json"
Clic(bi.btnGuardar.t)
Check("Revisar e importar abre la vista previa", IsObject(bi.vista) && bi.vista.IsVisible() ? 1 : 0, 1)
Check("vista previa: nombre de la build", bi.vista.tNombre.Value, objEj["build"]["nombre"])
Check("vista previa: nota con el destino", bi.vista.tNota.Value, "Se guardará como builds\" r["nombreArchivo"] ".json.")
Check("vista previa: tramos", bi.vista.tCuentas["tramos"].Value, String(resEj["tramos"]))
Shot("01b_vista_previa")
bi.vista.Cancel()
Check("cancelar la vista previa no guarda", (importados.Length = 0 && !FileExist(esperada)) ? 1 : 0, 1)
Check("cancelar la vista previa: mensaje", InStr(bi.vDetalle.Value, "sin importar") > 0, true)
Check("Preview() la vuelve a abrir", bi.Preview(), true)
bi.vista.Accept()
ruta := importados.Length ? importados[1][1] : ""
Check("Importar en la vista previa guarda (Save) la ruta .json", ruta, esperada)
Check("archivo creado", FileExist(esperada) != "", true)
Check("OnImported llamado una vez", importados.Length, 1)
m := importados.Length ? importados[1][2] : Map("archivo", "", "nombre", "", "clase", "", "tramos", 0)
Check("OnImported meta archivo/nombre/clase", m["archivo"] "|" m["nombre"] "|" m["clase"], r["nombreArchivo"] ".json|" objEj["build"]["nombre"] "|Monk")
Check("OnImported meta tramos/gemas", m["tramos"] "/" m["gemas"], resEj["tramos"] "/" resEj["gemas"])
guardado := FileRead(esperada, "UTF-8")
Check("guardado = Json.Dump del JSON pegado", StrReplace(guardado, "`r`n", "`n"), RTrim(Json.Dump(objEj, 2), "`n") "`n")
Check("guardado sin vallas ni prosa", (InStr(guardado, "``````") || InStr(guardado, "Claro")) ? 1 : 0, 0)
Check("guardado formateado (sangría 2)", InStr(guardado, "`r`n  `"formato`"") > 0, true)
raw := FileRead(esperada, "RAW")
Check("UTF-8 sin BOM", NumGet(raw, 0, "UChar") = 0xEF ? "BOM" : "sin BOM", "sin BOM")
Check("se vuelve a leer igual (Json.Load)", Json.Dump(Json.Load(guardado), 2), Json.Dump(objEj, 2))
lb := BuildData.ListBuilds(TMP "\builds")
Check("BuildData.ListBuilds la ve", lb.Length ? lb[1]["archivo"] "|" lb[1]["clase"] : "", r["nombreArchivo"] ".json|Monk")
bd := BuildData()
Check("BuildData.Load carga la build guardada", bd.Load(esperada) ? 1 : 0, 1)
Check("mensaje de guardado", InStr(bi.vDetalle.Value, "Guardada en builds\" r["nombreArchivo"] ".json") > 0, true)
Shot("02_guardada")

FileAppend(" ", esperada, "UTF-8-RAW")
Check("Save(0) con archivo existente no guarda", bi.Save(0), "")
Check("Save(0) no llama a OnImported", importados.Length, 1)
Check("Save(0) explica que ya existe", InStr(bi.vDetalle.Value, "ya existe") > 0, true)
Check("Save(1) sustituye", bi.Save(1), esperada)
Check("Save(1) llama a OnImported", importados.Length, 2)

; ------------------------------------- Abrir .json… (archivo -> validar -> vista previa) --
fAbrir := TMP "\abrir.json"
FileAppend(ejemplo, fAbrir, "UTF-8")
Check("OpenFile carga el archivo y abre la vista previa", bi.OpenFile(fAbrir), true)
Check("OpenFile: texto en el cuadro", bi.GetText(), ejemplo)
Check("OpenFile: vista previa visible", bi.vista.IsVisible() ? 1 : 0, 1)
bi.vista.Cancel()
Check("OpenFile: archivo que no existe", bi.OpenFile(TMP "\no_existe.json"), false)

; ---------------------------------------------- validación en vivo con retardo --
pegadoErr := "Aquí la tienes:`n``````json`n" sinHab "`n``````"
n0 := bi.nValidaciones
Teclear(bi, pegadoErr)
Sleep(150)
Check("en vivo: aún no valida a los 150 ms", bi.nValidaciones, n0)
Sleep(550)
Check("en vivo: valida tras 400 ms", bi.nValidaciones, n0 + 1)
Check("con errores: estado", bi.vEstado.Value, "No se puede guardar")
Check("con errores: botón atenuado", bi.btnGuardar.activo, false)
Check("con errores: título de la lista", InStr(bi.vListaTit.Value, "rror") > 0, true)
iErr := 0
for i, e in bi.lista
    if InStr(e["texto"], "tramos[0].gemas[1].habilidad")
        iErr := i
Check("con errores: la ruta sale en la lista", iErr > 0, true)
Check("con errores: fila con L<n> y ruta", iErr ? InStr(bi.vFilas[iErr].Value, "L" (LineaCon(pegadoErr, "{ `"desde_nivel`": 6,")) " · tramos[0].gemas[1].habilidad") = 1 : false, true)
if iErr
    Clic(bi.vFilas[iErr])
sel := Seleccion(bi, &ls)
Check("clic en el error selecciona la línea del objeto", ls, LineaCon(pegadoErr, "{ `"desde_nivel`": 6,"))
lns := StrSplit(bi.ed.Value, "`n", "`r"), pos := 0
Loop ls - 1
    pos += StrLen(lns[A_Index]) + 2
lt := lns[ls]
Check("selección = línea sin la sangría", sel, (pos + StrLen(lt) - StrLen(LTrim(lt))) "-" (pos + StrLen(lt)))
Check("Save con errores no guarda", bi.Save(1), "")
Check("Revisar con errores no abre la vista previa", bi.Preview() ? 1 : bi.vista.IsVisible(), 0)
Check("Save con errores no llama a OnImported", importados.Length, 2)
Shot("03_errores_ruta")

; ------------------------------------------------------- JSON mal formado --
Teclear(bi, roto)
Sleep(700)
Check("mal formado: estado", bi.vEstado.Value, "JSON mal formado")
Check("mal formado: detalle con la línea", InStr(bi.vDetalle.Value, "Corrige la línea 6") > 0, true)
Check("mal formado: fila con línea y columna", InStr(bi.vFilas[1].Value, "L6 · JSON mal formado en la línea 6, columna 3") = 1, true)
Clic(bi.vFilas[1])
sel := Seleccion(bi, &ls)
lns := StrSplit(bi.ed.Value, "`n", "`r"), pos := 0
Loop 5
    pos += StrLen(lns[A_Index]) + 2
Check("clic en el error de sintaxis: desde la columna 3 de la línea 6", sel, (pos + 2) "-" (pos + StrLen(lns[6])))
Clic(bi.vDetalle)
Check("clic en el detalle hace lo mismo", Seleccion(bi), (pos + 2) "-" (pos + StrLen(lns[6])))
Shot("04_mal_formado")

; ------------------------------------------------------------ nombre manual --
Teclear(bi, pegado)
Sleep(700)
bi.edArchivo.Value := "Mi build/rara:ñ"
bi._AlCambiarArchivo()
Check("nombre manual se conserva al revalidar", (bi.Validate(), bi.edArchivo.Value), "Mi build/rara:ñ")
Check("Save con nombre manual saneado", bi.Save(1), TMP "\builds\Mi build rara n.json")
Check("tras guardar muestra el nombre saneado", bi.edArchivo.Value, "Mi build rara n")
Check("OnImported (3ª)", importados.Length, 3)

; ------------------------------------------------------ pegar del portapapeles --
A_Clipboard := pegado
Sleep(100)
bi._Pegar()
Check("Pegar del portapapeles: tramos", bi.vCuentas["tramos"].Value, String(resEj["tramos"]))
Check("Pegar del portapapeles: texto en el cuadro", InStr(bi.GetText(), "¡Claro!") = 1, true)

; ------------------------------------------------------- PoB / .txt antiguo --
Teclear(bi, pob)
Sleep(700)
Check("código PoB: estado", bi.vEstado.Value, "Código de Path of Building")
Check("código PoB: botón atenuado", bi.btnGuardar.activo, false)
Check("código PoB: pasos para la IA en la lista", InStr(bi.vListaTit.Value, "Cómo conseguir") = 1 && InStr(bi.vFilas[1].Value, "1. ") = 1, true)
Check("código PoB: cuentas con —", bi.vCuentas["tramos"].Value, "—")
Check("código PoB: Save no guarda", bi.Save(1), "")
Shot("05_codigo_pob")

Teclear(bi, viejo)
Sleep(700)
Check(".txt antiguo: estado", bi.vEstado.Value, "Build .txt antigua")
Shot("06_txt_antiguo")

bi.SetText("")
bi.Validate()
Check("vacío: estado", bi.vEstado.Value, "Esperando la build")
Check("vacío: lista oculta", bi.vFilas[1].Visible ? 1 : 0, 0)
Shot("07_vacia")
bi.Hide()
Check("Hide oculta", bi.IsVisible() ? 1 : 0, 0)

; ---------------------------------------------------------------- en inglés --
I18n.SetLang("en")
bi2 := BuildImport(TMP "\builds", PROG "\lib")
bi2.Show(pegadoErr)
Sleep(300)
Check("inglés: estado", bi2.vEstado.Value, "Cannot be saved")
Shot("08_ingles_errores")
bi2.Show(roto)
Shot("09_ingles_mal_formado")
Check("inglés: mal formado (detalle)", InStr(bi2.vDetalle.Value, "Fix line 6") > 0, true)
Check("inglés: mal formado (fila)", InStr(bi2.vFilas[1].Value, "line 6, column 3") > 0, true)
bi2.Hide()
I18n.SetLang("es")

try DirDelete(TMP, true)
Out("RESULTADO " gPass " PASS, " gFail " FAIL")
ExitApp(gFail ? 1 : 0)
