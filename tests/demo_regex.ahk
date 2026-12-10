#Requires AutoHotkey v2.0
; demo_regex.ahk — prueba de PoE2Consejero/lib/RegexButton.ahk (botón ".*" de regex)
; Uso: tests\ejecutar_pruebas.ps1 -Solo demo_regex [-Capturas]
; Sin -Capturas también funciona (las capturas se saltan).
; Salida: líneas PASS/FAIL y "ALL PASS" (rc 0) o "FAILS n" (rc 1).
#SingleInstance Off
#Include ..\lib\RegexButton.ahk

FileEncoding("UTF-8")
CoordMode("Mouse", "Screen")
global fallos := 0, capDir := EnvGet("AHKCAP_DIR")
dirProg := A_ScriptDir "\.."

Out(s) => FileAppend(s "`n", "*", "UTF-8")
Check(cond, desc) {
    global fallos
    if !cond
        fallos += 1
    Out((cond ? "PASS  " : "FAIL  ") desc)
}
Cap(nombre) {
    if !DirExist(capDir) {
        Sleep 200
        return
    }
    try FileDelete(capDir "\done_" nombre)
    FileAppend("", capDir "\req_" nombre)
    t := A_TickCount
    while !FileExist(capDir "\done_" nombre) && A_TickCount - t < 2500
        Sleep 40
    Out("captura " nombre)
}
TipTexto() {
    ; el tooltip de AHK no expone su texto con WinGetText: se comprueba que la ventana
    ; tooltips_class32 existe y se lee el texto que guardó el botón
    DetectHiddenWindows(false)
    return WinExist("ahk_class tooltips_class32 ahk_pid " ProcessExist()) ? rb.ultimoTip : ""
}
; En el escritorio oculto de ejecutar_pruebas.ps1 (HH_ESCRITORIO_OCULTO=1) no hay ventana en primer plano
; (GetForegroundWindow da 0 fuera del escritorio de entrada) ni llega la entrada simulada (SendInput y
; SetCursorPos fallan con acceso denegado). Allí: la ventana activa es la de este hilo (GetActiveWindow; el
; "juego", el botón y el menú son de este mismo hilo), los clics se mandan como mensajes (WM_LBUTTONDOWN/UP,
; WM_RBUTTONDOWN/UP), que recorren el mismo código del botón, y el ayudante elige en el menú con los
; mensajes de la ventana del menú (MN_SELECTITEM, MN_BUTTONDOWN/UP) en vez de con el teclado.
global oculto := EnvGet("HH_ESCRITORIO_OCULTO") = "1"
Activa() {
    h := oculto ? DllCall("GetActiveWindow", "ptr") : WinExist("A")
    return h ? h : 0
}
EsActiva(hwnd) => oculto ? Activa() = hwnd : WinActive("ahk_id " hwnd)
Clic(x, y, boton := "Left") {
    if !oculto
        return Click(x, y, boton)
    hw := DllCall("WindowFromPoint", "Int64", (y << 32) | (x & 0xFFFFFFFF), "Ptr")
    pt := Buffer(8), NumPut("Int", x, "Int", y, pt)
    DllCall("ScreenToClient", "ptr", hw, "ptr", pt)
    lp := (NumGet(pt, 4, "Int") << 16) | (NumGet(pt, 0, "Int") & 0xFFFF)
    abajo := boton = "Right" ? 0x204 : 0x201
    PostMessage(abajo, boton = "Right" ? 2 : 1, lp, hw)
    PostMessage(abajo + 1, 0, lp, hw)
}

; ---------------------------------------------------------------- config.ini de prueba (UTF-16 y UTF-8)
tmpDir := A_Temp "\hh_demo_regex"
try DirDelete(tmpDir, true)
DirCreate(tmpDir)
ini16 := tmpDir "\config16.ini", ini8 := tmpDir "\config8.ini"
contenido := "[general]`r`nescala=auto`r`n`r`n[regex]`r`n; comentario que se ignora`r`n"
    . 'Mis botas="i.+mov" "resi"`r`n'
    . "Vida o maná sin comillas=m life|mana`r`n"
    . "Ñoño con acentos=" . '"á.+ñ"' . "`r`n"
    . "Vacío=`r`n`r`n[otra]`r`nx=1`r`n"
f := FileOpen(ini16, "w", "UTF-16"), f.Write(contenido), f.Close()
f := FileOpen(ini8, "w", "UTF-8-RAW"), f.Write(contenido), f.Close()

; fondo oscuro tipo juego + ventana normal con el foco (para ver que el botón no lo roba)
fondo := Gui("-Caption +ToolWindow -DPIScale")
fondo.BackColor := "2a2622"
fondo.Show("NA x0 y0 w1280 h1024")
foco := Gui("-DPIScale", "Juego (ventana con foco)")
foco.SetFont("s10")
foco.Add("Text", "w300", "Esta ventana hace de juego: debe seguir activa.")
foco.Show("x700 y40 w340 h80")
WinActivate("ahk_id " foco.Hwnd)
Sleep 250
focoOk := EsActiva(foco.Hwnd)

; ---------------------------------------------------------------- construcción y presets
copias := [], cambios := []
rb := RegexButton(dirProg, Map("escala", 1.0, "opacidad", 255, "nivel", 1, "config", ini16, "x", 600, "y", 300))
rb.OnCopied := (n, r) => copias.Push([n, r])
rb.OnChanged := (n) => cambios.Push(n)
ps := rb.Presets()
nTxt := 0, nIni := 0
for p in ps
    p["origen"] = "regex.txt" ? nTxt++ : (p["origen"] = "config.ini" ? nIni++ : 0)
Check(nTxt >= 30, "presets de data\regex.txt leídos: " nTxt)
Check(nIni = 3, "presets de config.ini [regex] (UTF-16) leídos: " nIni " (la vacía se ignora)")
for e in rb.errores
    Out("  aviso de lectura: " e)
Check(rb.errores.Length = 0, "sin avisos de lectura (" rb.errores.Length ")")
p1 := ps[1]
claves := true
for k in ["nombre", "regex", "nivel", "nota", "origen"]
    claves := claves && p1.Has(k)
Check(claves, "Presets() devuelve Map con nombre, regex, nivel, nota, origen")
Check(p1["nombre"] = "Botas con velocidad" && p1["regex"] = '"i.+mov"' && p1["nivel"] = "1-100",
    "primer preset: " p1["nombre"] " = " p1["regex"] " (" p1["nivel"] ")")
largoMax := 0, todosComillas := true
for p in ps
    largoMax := Max(largoMax, StrLen(p["regex"])), todosComillas := todosComillas && SubStr(p["regex"], 1, 1) = '"'
Check(largoMax <= 250, "todos los regex dentro del límite del juego (máx. " largoMax " de 250)")
Check(todosComillas, "todos los regex empiezan por comillas (se pegan tal cual)")
mapa := Map()
for p in ps
    mapa[p["nombre"]] := p
Check(mapa.Has("Mis botas") && mapa["Mis botas"]["regex"] = '"i.+mov" "resi"', "config.ini conserva las comillas internas: " (mapa.Has("Mis botas") ? mapa["Mis botas"]["regex"] : "-"))
Check(mapa.Has("Vida o maná sin comillas") && mapa["Vida o maná sin comillas"]["regex"] = '"m life|mana"', "config.ini sin comillas -> se ponen (" (mapa.Has("Vida o maná sin comillas") ? mapa["Vida o maná sin comillas"]["regex"] : "-") ")")
Check(mapa.Has("Ñoño con acentos") && mapa["Ñoño con acentos"]["regex"] = '"á.+ñ"', "acentos y eñes en config.ini UTF-16")
Check(mapa.Has("(ES) Vida máxima") && mapa["(ES) Vida máxima"]["grupo"] = "Cliente en español", "regex.txt UTF-8: acentos y grupo")
Check(mapa.Has("Botas 20%+ con resistencia") && mapa["Botas 20%+ con resistencia"]["min"] = 45 && mapa["Botas 20%+ con resistencia"]["max"] = 100, "tramo nivel=45-100 -> min 45 max 100")
pc := ps[1], pc["regex"] := "cambiado"
Check(rb.Presets()[1]["regex"] = '"i.+mov"', "Presets() devuelve copias")

rb8 := RegexButton(dirProg, Map("config", ini8))
n8 := 0
for p in rb8.Presets()
    if (p["origen"] = "config.ini")
        n8++, (p["nombre"] = "Ñoño con acentos" ? ok8 := (p["regex"] = '"á.+ñ"') : 0)
Check(n8 = 3 && IsSet(ok8) && ok8, "config.ini en UTF-8 también se lee (vía copia UTF-16): " n8)
rb8.Destroy(), rb8 := ""

; ---------------------------------------------------------------- preset automático por nivel
Check(rb.Active = "Botas con velocidad", "nivel 1 -> " rb.Active)
for par in [[5, "Botas con velocidad"], [15, "Botas con velocidad + resistencia"], [30, "Botas 15%+ con resistencia"], [60, "Botas 20%+ con resistencia"]] {
    rb.SetLevel(par[1])
    Check(rb.Active = par[2], "SetLevel(" par[1] ") -> " rb.Active)
}
rb.SetLevel(1)

; ---------------------------------------------------------------- ventana: estilos
rb.Show()
Sleep 250
h := rb.Hwnd
ex := WinGetExStyle("ahk_id " h), st := WinGetStyle("ahk_id " h)
Check(ex & 0x08000000, "WS_EX_NOACTIVATE")
Check(ex & 0x80, "WS_EX_TOOLWINDOW")
Check(ex & 0x8, "WS_EX_TOPMOST (AlwaysOnTop)")
Check(!(ex & 0x20), "sin WS_EX_TRANSPARENT: recibe clics")
Check(!(st & 0xC00000), "sin barra de título")
WinGetPos(&wx, &wy, &ww, &wh, "ahk_id " h)
Check(ww = 26 && wh = 26 && wx = 600 && wy = 300, Format("26×26 en (600,300) a escala 1: {}×{} en ({},{})", ww, wh, wx, wy))
Check(rb.IsVisible() && DllCall("IsWindowVisible", "ptr", h), "visible tras Show()")
pt := Buffer(8), NumPut("Int", 613, "Int", 313, pt)
hw := DllCall("WindowFromPoint", "Int64", NumGet(pt, 0, "Int64"), "Ptr")
Check(hw = h || DllCall("GetAncestor", "ptr", hw, "uint", 2, "ptr") = h, "WindowFromPoint en el centro devuelve el botón (es clicable)")
r := SendMessage(0x21, h, 0x02010001, rb.txt.Hwnd)      ; WM_MOUSEACTIVATE (HTCLIENT, WM_LBUTTONDOWN)
Check(r = 3, "WM_MOUSEACTIVATE -> MA_NOACTIVATE (" r ")")
if focoOk
    Check(EsActiva(foco.Hwnd), "Show() no roba el foco")
else
    Out("aviso: no se pudo activar la ventana de prueba; comprobaciones de foco omitidas")
Cap("01_boton")

; ---------------------------------------------------------------- clic izquierdo real -> copia
A_Clipboard := "antes"
Clic(613, 313)
t := A_TickCount
while (copias.Length = 0 && A_TickCount - t < 2000)
    Sleep 30
Sleep 150
Check(A_Clipboard = '"i.+mov"', "clic izquierdo copia el regex activo al portapapeles: " A_Clipboard)
Check(copias.Length = 1 && copias[1][1] = "Botas con velocidad" && copias[1][2] = '"i.+mov"', "OnCopied(nombre, regex) recibido")
tip := TipTexto()
Check(InStr(tip, "Regex copiado: " '"i.+mov"'), "tooltip: " tip)
if focoOk
    Check(EsActiva(foco.Hwnd) && Activa() != h, "el clic NO roba el foco (sigue activa la ventana del juego)")
Cap("02_tooltip")
Sleep 1600
Check(TipTexto() = "", "el tooltip se quita solo (~1,5 s)")

; ---------------------------------------------------------------- clic derecho real -> menú
; Mientras un menú está abierto AHK no ejecuta temporizadores del propio script: un
; segundo proceso AHK hace de "jugador": espera el menú, pide las capturas y elige
; con el teclado el 2º preset (Copiar, [separador], 1º, 2º).
ayudante := tmpDir "\ayudante_menu.ahk"
FileAppend('
(
#Requires AutoHotkey v2.0
#NoTrayIcon
t := A_TickCount
while !WinExist("ahk_class #32768") && A_TickCount - t < 8000
    Sleep 40
if !WinExist("ahk_class #32768") {
    FileAppend("no", A_Args[1])
    ExitApp
}
FileAppend("si", A_Args[1])
Sleep 300
Cap("03_menu")
if EnvGet("HH_ESCRITORIO_OCULTO") != "1" {
    Send("{Down}{Down}{Down}")
    Sleep 200
    Cap("04_menu_sel")
    Send("{Enter}")
    ExitApp
}
; Escritorio oculto: no llega SendInput, y el bucle modal del menú a veces tira los WM_KEYDOWN que se le
; mandan (cuando Windows ha dejado activo el programa en vez del "juego"). Se usan los mensajes propios de la
; ventana del menú, que no pasan por ese filtro: MN_SELECTITEM resalta la 4ª entrada (Copiar, separador, 1º,
; 2º) y MN_BUTTONDOWN/MN_BUTTONUP la eligen, como un clic. Se comprueba el resaltado (MF_HILITE) y se
; repite hasta que el menú se cierra.
m := WinExist("ahk_class #32768")
hm := SendMessage(0x01E1, 0, 0, , "ahk_id " m)               ; MN_GETHMENU
t := A_TickCount
while !(DllCall("GetMenuState", "ptr", hm, "uint", 3, "uint", 0x400, "uint") & 0x80) && A_TickCount - t < 3000 {
    SendMessage(0x01E5, 3, 0, , "ahk_id " m)                 ; MN_SELECTITEM
    Sleep 50
}
Sleep 200
Cap("04_menu_sel")
t := A_TickCount
while WinExist("ahk_id " m) && A_TickCount - t < 5000 {
    PostMessage(0x01ED, 3, 0, , "ahk_id " m)                 ; MN_BUTTONDOWN
    PostMessage(0x01EF, 3, 0, , "ahk_id " m)                 ; MN_BUTTONUP
    t2 := A_TickCount
    while WinExist("ahk_id " m) && A_TickCount - t2 < 500
        Sleep 20
}
ExitApp
Cap(n) {
    d := EnvGet("AHKCAP_DIR")
    if !DirExist(d)
        return
    FileAppend("", d "\req_" n)
    t := A_TickCount
    while !FileExist(d "\done_" n) && A_TickCount - t < 2500
        Sleep 40
}
)', ayudante, "UTF-8")
marca := tmpDir "\menu_visto.txt"
Run(Format('"{}" /ErrorStdOut "{}" "{}"', A_AhkPath, ayudante, marca))
Sleep 400
A_Clipboard := "antes"
copias := []
Clic(613, 313, "Right")
t := A_TickCount
while (copias.Length = 0 && A_TickCount - t < 8000)
    Sleep 50
menuVisto := FileExist(marca) && FileRead(marca) = "si"
Sleep 300
Check(menuVisto, "clic derecho abre el menú (#32768)")
Out("  menú: " rb.ultimoMenu.Length " entradas: " SubStr(Join(rb.ultimoMenu, " | "), 1, 400) " ...")
Check(rb.ultimoMenu[1] = "Copiar: Botas con velocidad", "1ª entrada: " rb.ultimoMenu[1])
hayIni := false, hayGrupo := false, hayAuto := false
for e in rb.ultimoMenu
    hayIni := hayIni || InStr(e, "Mis botas"), hayGrupo := hayGrupo || e = "Cliente en español >", hayAuto := hayAuto || InStr(e, "Automático según el nivel")
Check(hayIni && hayGrupo && hayAuto, "el menú tiene presets de config.ini, submenú 'Cliente en español' y 'Automático según el nivel'")
segundo := rb.Presets()[2]
Check(copias.Length = 1 && rb.Active = segundo["nombre"] && rb.Manual, "elegir en el menú activa el preset: " rb.Active)
Check(A_Clipboard = segundo["regex"], "y lo copia: " A_Clipboard)
; Fuera del escritorio de entrada RegexButton no ve ventana activa (WinExist("A") = 0) y no tiene a quién
; devolver el foco: la comprobación pasaría o fallaría según el estado del escritorio, no según el código
if focoOk && oculto
    Out("aviso: «al cerrar el menú se devuelve el foco» solo se comprueba con -Visible")
else if focoOk
    Check(EsActiva(foco.Hwnd), "al cerrar el menú se devuelve el foco a la ventana del juego")
Sleep 300

; elegido a mano: SetLevel no lo cambia; "Automático" (SetActive("")) vuelve al automático
rb.SetLevel(60)
Check(rb.Active = segundo["nombre"], "con elección manual, SetLevel(60) la respeta")
Check(rb.SetActive("") && rb.Active = "Botas 20%+ con resistencia" && !rb.Manual, "SetActive('') -> automático: " rb.Active)
Check(!rb.SetActive("no existe"), "SetActive de un nombre desconocido -> false")
Check(rb.SetActive("Mis botas") && rb.ActiveRegex = '"i.+mov" "resi"', "SetActive('Mis botas') (de config.ini)")
Check(rb.CopyActive() && A_Clipboard = '"i.+mov" "resi"', "CopyActive() copia: " A_Clipboard)
Out("  OnChanged: " Join(cambios, " | "))
Check(cambios.Length >= 5, "OnChanged recibe los cambios de preset (" cambios.Length ")")

; menú con el activo de config.ini: lo marca; construcción sin mostrar
m := rb._ConstruirMenu()
Check(rb.ultimoMenu[1] = "Copiar: Mis botas", "el menú se rehace con el activo nuevo")

; ---------------------------------------------------------------- Reload conserva el activo
f := FileOpen(ini16, "a", "UTF-16")
f.Write("") , f.Close()
txt := FileRead(ini16, "UTF-16")
txt := StrReplace(txt, "[otra]", "Nuevo=" '"uncut"' "`r`n`r`n[otra]")
f := FileOpen(ini16, "w", "UTF-16"), f.Write(txt), f.Close()
n := rb.Reload()
Check(n = ps.Length + 1 && rb.Active = "Mis botas", "Reload(): " n " presets (uno más) y conserva el activo")

; ---------------------------------------------------------------- escala, opacidad, posición, ocultar
rb.SetOpacity(140)
Check(WinGetTransparent("ahk_id " h) = 140, "SetOpacity(140)")
rb.SetScale(2.0)
Sleep 100
WinGetPos(&wx, &wy, &ww, &wh, "ahk_id " h)
rb.txt.GetPos(&cx, &cy, &cw, &ch)
Check(ww = 52 && wh = 52 && cx = 2 && cw = 48, Format("SetScale(2): {}×{} y borde de 2 px (texto en {},{} {}×{})", ww, wh, cx, cy, cw, ch))
rb.AnchorTo(640, 300)
WinGetPos(&wx, &wy, , , "ahk_id " h)
Check(wx = 640 && wy = 300, "AnchorTo(640,300) mueve la ventana visible")
rb.SetOpacity(255)
; segundo botón a escala 1.5 para la captura comparativa
rb2 := RegexButton(dirProg, Map("escala", 1.5, "x", 710, "y", 300))
rb2.Show()
rb3 := RegexButton(dirProg, Map("escala", 1.0, "x", 780, "y", 300))
rb3.Show()
Sleep 200
Cap("05_escalas")
rb.Hide()
Check(!rb.IsVisible() && !DllCall("IsWindowVisible", "ptr", h), "Hide()")
rb.Show()
Check(rb.IsVisible(), "Show() de nuevo")
hw2 := rb2.Hwnd
rb2 := ""
Sleep 100
Check(!WinExist("ahk_id " hw2), "al soltar la instancia se destruye su ventana (__Delete)")
rb3.Destroy()
Check(RegexButton._inst.Count = 1, "registro de instancias limpio (" RegexButton._inst.Count ")")

try DirDelete(tmpDir, true)
Out(fallos ? "FAILS " fallos : "ALL PASS")
ExitApp(fallos ? 1 : 0)

Join(a, sep := ", ") {
    s := ""
    for v in a
        s .= (A_Index > 1 ? sep : "") v
    return s
}
