#Requires AutoHotkey v2.0
#SingleInstance Off
#Include ..\lib\Toasts.ahk
; Demo y test de Toasts.ahk — imprime PASS/FAIL por stdout (FileAppend a "*").
; Uso: AutoHotkey64.exe /ErrorStdOut demo_toasts.ahk [captura]
;      tests\ejecutar_pruebas.ps1 -Solo demo_toasts [-Capturas]   (capturas v3:
;      ancho, dirección, modo interactivo y colocar avisos con el fantasma)
;   captura: imprime READY tras mostrar los 3 avisos y espera 3 s para que un
;   proceso externo saque la captura de pantalla.

global gPass := 0, gFail := 0
captura := false, EN := false
for _, arg in A_Args
    if (arg = "captura")
        captura := true
    else if (arg = "en")
        EN := true
; "en": textos propios en inglés (cabeceras por defecto, etiquetas DO/BUY/WATCH, reloj) y avisos de ejemplo en
; inglés; con AHKCAP_DIR definido guarda capturas (Snap):
;   AutoHotkey64.exe /ErrorStdOut=UTF-8 tests\demo_toasts.ahk en
I18n.SetLang(EN ? "en" : "es")

; Ventana activa. En el escritorio oculto de ejecutar_pruebas.ps1 (HH_ESCRITORIO_OCULTO=1) no hay ventana en
; primer plano (GetForegroundWindow da 0 fuera del escritorio de entrada): se usa la ventana activa de este
; hilo (GetActiveWindow), que es el mismo hilo que crea el "juego" y los avisos, así que un aviso que se
; activase por error también se vería aquí.
Activa() => EnvGet("HH_ESCRITORIO_OCULTO") = "1" ? DllCall("GetActiveWindow", "ptr") : WinExist("A")

Snap(nombre, ms := 500) {
    Sleep(ms)
    dir := EnvGet("AHKCAP_DIR")
    if !DirExist(dir)
        return
    FileAppend("", dir "\req_" nombre)
    t0 := A_TickCount
    while (!FileExist(dir "\done_" nombre) && A_TickCount - t0 < 8000)
        Sleep(100)
    Out("captura " nombre (FileExist(dir "\done_" nombre) ? " ok" : " SIN RESPUESTA"))
}

; Textos visibles de las ventanas de aviso (para comprobar idioma)
TextosAvisos(hwnds) {
    s := "|"
    for _, h in hwnds
        for _, c in WinGetControlsHwnd(h)
            if ((t := ControlGetText(c)) != "")
                s .= t "|"
    return s
}

Out(s) => FileAppend(s "`n", "*", "UTF-8")

Check(nombre, ok, detalle := "") {
    global gPass, gFail
    if ok {
        gPass += 1
        Out("PASS " nombre)
    } else {
        gFail += 1
        Out("FAIL " nombre (detalle != "" ? "  -> " detalle : ""))
    }
}

; Ventanas de aviso visibles de este proceso (sin mirar el estado interno de la clase)
AvisosVisibles() {
    r := []
    for _, h in WinGetList("PoE2Consejero aviso ahk_class AutoHotkeyGUI ahk_pid " DllCall("GetCurrentProcessId"))
        if (WinGetStyle(h) & 0x10000000)     ; WS_VISIBLE
            r.Push(h)
    return r
}

Pos(h) {
    WinGetPos(&x, &y, &w, &h2, h)
    return {x: x, y: y, w: w, h: h2}
}
; Monitor más cercano a un punto (con varios monitores el programa ajusta a ese, no al principal)
MonDe(x, y) {
    hm := DllCall("MonitorFromPoint", "int64", (y << 32) | (x & 0xFFFFFFFF), "uint", 2, "ptr")
    mi := Buffer(40, 0), NumPut("uint", 40, mi)
    DllCall("GetMonitorInfoW", "ptr", hm, "ptr", mi)
    return {l: NumGet(mi, 4, "int"), t: NumGet(mi, 8, "int"), r: NumGet(mi, 12, "int"), b: NumGet(mi, 16, "int")}
}
; Posición esperada de una ventana w×h soltada en (x, y): dentro del monitor más cercano
Ajusta(x, y, w, h) {
    m := MonDe(x, y)
    return {x: Max(m.l, Min(m.r - w, x)), y: Max(m.t, Min(m.b - h, y))}
}

; Comprueba que las ventanas (en orden) están apiladas en x0, y0 con 8 px de separación
Apiladas(hwnds, x0, y0, sep := 8) {
    y := y0, s := ""
    ok := true
    for _, h in hwnds {
        p := Pos(h)
        s .= Format("({},{} {}x{}) ", p.x, p.y, p.w, p.h)
        if (p.x != x0 || p.y != y)
            ok := false
        y += p.h + sep
    }
    return {ok: ok, s: s}
}

; --- fondo tipo "juego" (ventana normal activa, para ver que no perdemos el foco) ---
juego := Gui("-Caption -DPIScale", "Juego falso")
juego.BackColor := "1b1712"
juego.SetFont("s10 c5c5246", "Segoe UI")
juego.Add("Text", "x18 y10 w300 h18", "Path of Exile 2 · Deshar")
juego.Add("Text", "x28 y572 w130 h130 Background5a1d1d")
juego.Add("Text", "x1122 y572 w130 h130 Background1d2a5a")
juego.Add("Text", "x380 y644 w520 h54 Background2a241c")
Loop 8
    juego.Add("Text", Format("x{} y649 w44 h44 Background3a3228", 380 + 18 + (A_Index - 1) * 61))
juego.Show("x0 y0 w1280 h720")
WinActivate(juego.Hwnd)
Sleep 300
activa0 := Activa()

X0 := 900, Y0 := 120
ts := Toasts(Map("x", X0, "y", Y0, "ancho", 340, "opacidad", 224, "maxVisibles", 3,
    "duracionMs", captura ? 15000 : 6000, "duracionImportanteMs", captura ? 20000 : 9000))

durA := captura ? 4500 : 1500
tA := EN ? "You entered Deshar" : "Has entrado en Deshar"
tB := EN ? "Level 27!" : "¡Nivel 27!"
tC := EN ? "Don't skip it" : "No te lo saltes"
tD := EN ? "You died (3 this session)" : "Has muerto (3 esta sesión)"
avA := Map("tipo", "zona", "titulo", "Has entrado en Deshar", "cabecera", "ZONA · ACTO 2 · NV ÁREA 28",
    "duracionMs", durA,
    "lineas", [Map("tipo", "HAZ", "texto", "Entrega la Final Letter a Shambrin: +2 pasivas.")])
avB := Map("tipo", "nivel", "titulo", "¡Nivel 27!", "cabecera", "SUBIDA DE NIVEL",
    "lineas", [Map("tipo", "INFO", "texto", "Próxima gema: nivel 9 al nivel 31."),
               Map("tipo", "COMPRA", "texto", "Revisa los vendedores.")])
avC := Map("tipo", "importante", "titulo", "No te lo saltes", "cabecera", "IMPORTANTE · VIGILA",
    "lineas", [Map("tipo", "VIGILA", "texto", "Santuario de las Sisters of Garukhan en Spires of Deshar: +10% rayo.")])

if EN {
    avA["titulo"] := tA, avA["cabecera"] := "ZONE · ACT 2 · AREA LV 28"
    avA["lineas"] := [Map("tipo", "HAZ", "texto", "Hand the Final Letter to Shambrin: +2 passives.")]
    avB := Map("tipo", "nivel", "titulo", tB,
        "lineas", [Map("tipo", "INFO", "texto", "Next gem: level 9 at level 31."),
                   Map("tipo", "COMPRA", "texto", "Check the vendors.")])
    avC := Map("tipo", "importante", "titulo", tC,
        "lineas", [Map("tipo", "VIGILA", "texto", "Sisters of Garukhan shrine in Spires of Deshar: +10% lightning.")])
}
idA := ts.Push(avA)
idB := ts.Push(avB)
idC := ts.Push(avC)
Check("Push devuelve ids", idA > 0 && idB > 0 && idC > 0, idA "," idB "," idC)

v := AvisosVisibles()
Check("3 ventanas visibles tras 3 Push", v.Length = 3, v.Length)
hs := ts.Hwnds()
ap := Apiladas(hs, X0, Y0)
Check("posiciones apiladas (A, B, C)", ap.ok, ap.s)
Check("C (importante) mide más que el borde mínimo", Pos(hs[3]).h >= 60, Pos(hs[3]).h)
Check("B (2 líneas) más alto que A (1 línea)", Pos(hs[2]).h > Pos(hs[1]).h, Pos(hs[1]).h " vs " Pos(hs[2]).h)

estilosOk := true, det := ""
for _, h in hs {
    ex := WinGetExStyle(h)
    det .= Format("0x{:X} ", ex)
    if !((ex & 0x08000000) && (ex & 0x20) && (ex & 0x8) && (ex & 0x80) && (ex & 0x80000))
        estilosOk := false
}
Check("estilos NOACTIVATE+TRANSPARENT+TOPMOST+TOOLWINDOW+LAYERED", estilosOk, det)
Check("opacidad 224", WinGetTransparent(hs[1]) = 224, WinGetTransparent(hs[1]))
Check("no roba el foco (ventana activa sin cambiar)", Activa() = activa0 && activa0 = juego.Hwnd,
    Format("antes 0x{:X} ahora 0x{:X} juego 0x{:X}", activa0, Activa(), juego.Hwnd))

Check("duplicado idéntico (<5 s) descartado", ts.Push(avC) = 0 && AvisosVisibles().Length = 3)
txs := TextosAvisos(hs)
if EN
    Check("textos en inglés (LEVEL UP, IMPORTANT · WATCH, DO/INFO/BUY, reloj 'N s')",
        InStr(txs, "|LEVEL UP|") && InStr(txs, "|IMPORTANT · WATCH|") && InStr(txs, "|DO|") && InStr(txs, "|BUY|")
        && InStr(txs, "|INFO|") && RegExMatch(txs, "\|\d+ s\|") && !InStr(txs, "HAZ") && !InStr(txs, "COMPRA"), txs)
else
    Check("textos en español (SUBIDA DE NIVEL, IMPORTANTE · VIGILA, HAZ/INFO/COMPRA)",
        InStr(txs, "|SUBIDA DE NIVEL|") && InStr(txs, "|IMPORTANTE · VIGILA|") && InStr(txs, "|HAZ|") && InStr(txs, "|COMPRA|"), txs)
Snap("toasts_1")

if captura {
    Sleep 900
    Out("READY")
    Sleep 3000
}

; --- esperar a que caduque A ---
Sleep 600
Check("barra de B se va vaciando", ts._vis.Length >= 2 && ts._vis[2].pv < 1000, ts._vis.Length >= 2 ? ts._vis[2].pv : "?")
espera := durA + 700 - (captura ? 4500 : 600)
if (espera > 0)
    Sleep espera
v := AvisosVisibles()
Check("A caducado: quedan 2 ventanas visibles", v.Length = 2, v.Length)
hs2 := ts.Hwnds()
Check("quedan B y C", hs2.Length = 2 && hs2[1] = hs[2] && hs2[2] = hs[3])
ap := Apiladas(hs2, X0, Y0)
Check("B y C recolocados arriba", ap.ok, ap.s)
Check("sigue sin robar el foco", Activa() = juego.Hwnd)

; --- ReShowLast ---
ts.ReShowLast(3)
v := AvisosVisibles()
Check("ReShowLast(3): 3 ventanas visibles", v.Length = 3, v.Length)
tit := ""
for _, a in ts._vis
    tit .= a.titulo "|"
Check("ReShowLast(3): orden A, B, C", tit = tA "|" tB "|" tC "|", tit)
ap := Apiladas(ts.Hwnds(), X0, Y0)
Check("ReShowLast(3): posiciones apiladas", ap.ok, ap.s)
Check("ReShowLast no roba el foco", Activa() = juego.Hwnd)

; --- maxVisibles ---
idD := ts.Push(Map("tipo", "muerte", "titulo", tD,
    "lineas", [Map("tipo", "VIGILA", "texto", EN ? "Resistance penalty −10%: raise cold and lightning." : "Penalización de resistencias −10%: sube frío y rayo.")]))
v := AvisosVisibles()
Check("4º aviso con maxVisibles=3: siguen 3 visibles", idD > 0 && v.Length = 3, v.Length)
tit := ""
for _, a in ts._vis
    tit .= a.titulo "|"
Check("se cerró el más antiguo no importante (A)", tit = tB "|" tC "|" tD "|", tit)
txs := TextosAvisos(ts.Hwnds())
Check("cabecera por defecto de muerte: " (EN ? "DEATH" : "MUERTE"), InStr(txs, EN ? "|DEATH|" : "|MUERTE|"), txs)
Snap("toasts_2_muerte")
ap := Apiladas(ts.Hwnds(), X0, Y0)
Check("posiciones tras desbordar", ap.ok, ap.s)

h := ts.History()
Check("History: 4 avisos (sin duplicado ni reaperturas)", h.Length = 4, h.Length)
Check("History: último = muerte", h.Length && h[h.Length]["tipo"] = "muerte")

; --- SetScale (contrato C): rehace los visibles a la nueva escala ---
; Instancia aparte con avisos largos: bajo Wine crear fuentes de un tamaño nuevo tarda
; varios segundos la primera vez y los avisos de 6 s caducarían a medias.
ts.ClearAll()
tsE := Toasts(Map("x", X0, "y", Y0, "ancho", 340, "duracionMs", 60000, "duracionImportanteMs", 60000))
avA2 := avA.Clone(), avA2.Delete("duracionMs")      ; avA trae su propia duración corta
tsE.Push(avA2), tsE.Push(avB), tsE.Push(avC)
ids0 := [], exp0 := []
for _, a in tsE._vis
    ids0.Push(a.id), exp0.Push(a.expira)
tsE.SetScale(1.5)
mismos := tsE._vis.Length = 3
for i, a in tsE._vis
    mismos := mismos && a.id = ids0[i] && a.expira = exp0[i]
Check("SetScale(1.5): mismos avisos, orden y tiempo restante", mismos)
Check("SetScale(1.5): ancho 510", Pos(tsE.Hwnds()[1]).w = 510 && tsE.AnchoPx() = 510, Pos(tsE.Hwnds()[1]).w)
; v3: el origen se ajusta al monitor (900 + 510 > ancho de pantalla -> se pega al borde derecho)
ap := Apiladas(tsE.Hwnds(), Min(X0, A_ScreenWidth - 510), Y0, 12)
Check("SetScale(1.5): apilados con separación 12 (dentro del monitor)", ap.ok, ap.s)
Check("SetScale(1.5): visibles", AvisosVisibles().Length = 3)
Check("SetScale no roba el foco", Activa() = juego.Hwnd)
tsE.SetScale(1)
Check("SetScale(1): ancho 340", tsE.Count() = 3 && Pos(tsE.Hwnds()[1]).w = 340)
ap := Apiladas(tsE.Hwnds(), X0, Y0)
Check("SetScale(1): apilados con separación 8", ap.ok, ap.s)

; --- idioma en caliente: SetLang() rehace los visibles en el otro idioma (mismos ids y tiempo restante)
otro := EN ? "es" : "en"
ids0 := [], exp0 := []
for _, a in tsE._vis
    ids0.Push(a.id), exp0.Push(a.expira)
tsE.SetLang(otro)
mismos := tsE._vis.Length = 3
for i, a in tsE._vis
    mismos := mismos && a.id = ids0[i] && a.expira = exp0[i]
txs := TextosAvisos(tsE.Hwnds())
Check("SetLang('" otro "'): mismos avisos y textos en " otro, mismos && AvisosVisibles().Length = 3
    && InStr(txs, otro = "en" ? "|DO|" : "|HAZ|") && InStr(txs, otro = "en" ? "|BUY|" : "|COMPRA|"), txs)
ap := Apiladas(tsE.Hwnds(), X0, Y0)
Check("SetLang: apilados", ap.ok, ap.s)
Snap("toasts_3_setlang_" otro)
tsE.SetLang(EN ? "en" : "es")
tsE.ClearAll()
ts.ReShowLast(3)

; --- ClearAll ---
viejos := ts.Hwnds()
ts.ClearAll()
v := AvisosVisibles()
Check("ClearAll: 0 ventanas visibles", v.Length = 0 && ts.Count() = 0, v.Length)
quedan := 0
for _, hw in viejos
    if WinExist(hw)
        quedan += 1
Check("ClearAll: ventanas destruidas", quedan = 0, quedan)
Check("ClearAll: temporizador parado", !ts._timerOn)


; ======================================= v3: formato, dirección, interactivo y colocar ==
Eq(nombre, got, esperado) => Check(nombre, got == esperado, "esperado [" esperado "] obtenido [" got "]")
EsperaQue(cond, ms := 1500) {
    t0 := A_TickCount
    while (!cond() && A_TickCount - t0 < ms)
        Sleep(50)
    return cond()
}
Estilo(h) => WinGetExStyle(h)
Titulos(t) {
    s := ""
    for _, a in t._vis
        s .= a.titulo "|"
    return s
}
SW := A_ScreenWidth, SH := A_ScreenHeight
tsP := Toasts(Map("x", 900, "y", 120, "ancho", 340, "duracionMs", 60000, "duracionImportanteMs", 60000))
movs := [], fins := []
tsP.OnMoved := (x, y) => movs.Push(x "," y)
tsP.OnPlaceEnd := (ok) => fins.Push(ok ? 1 : 0)
tsP.Push(avA2), tsP.Push(avB), tsP.Push(avC)
Check("v3 3 avisos en la instancia nueva", tsP.Count() = 3 && AvisosVisibles().Length = 3)

; --- origen dentro del monitor
tsP.SetOrigin(5000, -300)
o := tsP.GetOrigin()
Check("v3 origen fuera del monitor -> se ajusta (x, y)", o.x = SW - 340 && o.y = 0, o.x "," o.y)
ap := Apiladas(tsP.Hwnds(), SW - 340, 0)
Check("v3 avisos apilados en el origen ajustado", ap.ok, ap.s)
Eq("v3 el origen guardado no cambia", tsP.x "," tsP.y, "5000,-300")
tsP.SetOrigin(-50, 5000)
h1 := Pos(tsP.Hwnds()[1]).h
esp := Ajusta(-50, 5000, 340, h1)
Check("v3 abajo del todo: el primero entero en pantalla", tsP.GetOrigin().x = esp.x && tsP.GetOrigin().y = esp.y, tsP.GetOrigin().x "," tsP.GetOrigin().y " (esperado " esp.x "," esp.y ")")
tsP.SetOrigin(900, 120)

; --- ancho
tsP.SetWidth(420)
Check("v3 SetWidth(420): ancho y origen ajustado (900+420 > pantalla)", Pos(tsP.Hwnds()[1]).w = 420 && Pos(tsP.Hwnds()[1]).x = Min(900, SW - 420), Pos(tsP.Hwnds()[1]).w " x" Pos(tsP.Hwnds()[1]).x)
Check("v3 SetWidth rehace sin perder avisos", tsP.Count() = 3 && AvisosVisibles().Length = 3)
Check("v3 SetWidth(100) -> 260 (mínimo)", tsP.SetWidth(100) = 260 && Pos(tsP.Hwnds()[1]).w = 260)
Eq("v3 SetWidth(999) -> 460 (máximo)", tsP.SetWidth(999), 460)
tsP.SetWidth(340)
ap := Apiladas(tsP.Hwnds(), 900, 120)
Check("v3 SetWidth(340): vuelve a su sitio", ap.ok, ap.s)

; --- máximo visibles
tsP.SetMaxVisibles(2)
Check("v3 SetMaxVisibles(2): cierra el más antiguo no importante", tsP.Count() = 2 && AvisosVisibles().Length = 2 && Titulos(tsP) = tB "|" tC "|", Titulos(tsP))
ap := Apiladas(tsP.Hwnds(), 900, 120)
Check("v3 SetMaxVisibles(2): recolocados", ap.ok, ap.s)
Eq("v3 SetMaxVisibles(0) -> 1, (9) -> 6", tsP.SetMaxVisibles(0) "," tsP.SetMaxVisibles(9), "1,6")
Eq("v3 con 1 visible queda el importante", Titulos(tsP), tC "|")
tsP.SetMaxVisibles(3)
tsP.Push(avA2), tsP.Push(avB)
Eq("v3 de nuevo 3", tsP.Count(), 3)

; --- dirección
tsP.SetOrigin(900, 700)
tsP.SetDirection("arriba")
hs := tsP.Hwnds(), p1 := Pos(hs[1]), p2 := Pos(hs[2]), p3 := Pos(hs[3])
Check("v3 arriba: el primero acaba en y=700", p1.x = 900 && p1.y + p1.h = 700, p1.y "+" p1.h)
Check("v3 arriba: los siguientes encima (8 px)", p2.y + p2.h = p1.y - 8 && p3.y + p3.h = p2.y - 8, p2.y " " p3.y)
Eq("v3 GetDirection", tsP.GetDirection() "," tsP.SetDirection("up") "," tsP.SetDirection("xx"), "arriba,arriba,abajo")
tsP.SetDirection("arriba")
tsP.SetOrigin(900, 30)
Eq("v3 arriba muy alto: el primero entero en pantalla", Pos(tsP.Hwnds()[1]).y, 0)
Snap("toasts_4_arriba")
tsP.SetDirection("abajo")
tsP.SetOrigin(900, 120)
ap := Apiladas(tsP.Hwnds(), 900, 120)
Check("v3 vuelta a abajo", ap.ok, ap.s)

; --- duración
tsP.SetDuration(5000, 7000)
tsP.Push(Map("tipo", "info", "titulo", "dur 5", "lineas", []))
Eq("v3 SetDuration: el siguiente dura 5 s", tsP._vis[tsP._vis.Length].dur, 5000)
tsP.Push(Map("tipo", "importante", "titulo", "dur 7", "lineas", []))
Eq("v3 SetDuration: importante 7 s", tsP._vis[tsP._vis.Length].dur, 7000)
tsP.SetDuration(60000, 60000)
tsP.ClearAll()
tsP.Push(avA2), tsP.Push(avB), tsP.Push(avC)

; --- modo interactivo: arrastrar avisos visibles
tsP.SetInteractive(true)
ok := true, det := ""
for _, h in tsP.Hwnds() {
    det .= Format("0x{:X} ", Estilo(h))
    ok := ok && !(Estilo(h) & 0x20) && (Estilo(h) & 0x08000000)
}
Check("v3 interactivo: sin click-through y sin robar el foco", ok, det)
tsP.Push(Map("tipo", "info", "titulo", "nuevo interactivo", "lineas", []))
Check("v3 interactivo: el aviso nuevo también arrastrable", !(Estilo(tsP.Hwnds()[3]) & 0x20))
tsP.ReShowLast(3)
e0 := tsP._vis[1].expira
Sleep(600)
Check("v3 interactivo: no caducan (se congela el tiempo)", tsP._vis[1].expira - e0 >= 400, tsP._vis[1].expira - e0)
Snap("toasts_5_interactivo")
; simular el arrastre del 2º aviso: mover la ventana y mandar WM_EXITSIZEMOVE
hs := tsP.Hwnds(), h1 := Pos(hs[1]).h
WinMove(500, 400, , , hs[2])
SendMessage(0x0232, 0, 0, , "ahk_id " hs[2])
Eq("v3 arrastre: OnMoved con el origen nuevo", movs.Length ? movs[movs.Length] : "", "500," (400 - h1 - 8))
ap := Apiladas(tsP.Hwnds(), 500, 400 - h1 - 8)
Check("v3 arrastre: la pila sigue al aviso arrastrado", ap.ok, ap.s)
WinMove(SW - 100, -500, , , hs[1])
SendMessage(0x0232, 0, 0, , "ahk_id " hs[1])
Eq("v3 arrastre fuera de pantalla: origen dentro del monitor", movs[movs.Length], (SW - 340) ",0")
ap := Apiladas(tsP.Hwnds(), SW - 340, 0)
Check("v3 arrastre fuera: recolocados dentro", ap.ok, ap.s)
nMov := movs.Length
tsP.SetInteractive(false)
ok := true
for _, h in tsP.Hwnds()
    ok := ok && (Estilo(h) & 0x20)
Check("v3 fuera del modo interactivo: click-through otra vez", ok)
SendMessage(0x0232, 0, 0, , "ahk_id " tsP.Hwnds()[1])
Eq("v3 sin modo interactivo no se mueven", movs.Length, nMov)

; --- colocar con el aviso fantasma
tsP.SetOrigin(900, 120)
movs := [], fins := []
Eq("v3 BeginPlace", tsP.BeginPlace(), true)
Eq("v3 colocar: IsPlacing", tsP.IsPlacing(), true)
Eq("v3 colocar: avisos ocultos", AvisosVisibles().Length, 0)
ph := tsP.PlaceHwnds()
pf := Pos(ph.fantasma), pp := Pos(ph.caja)
Eq("v3 fantasma en el origen", pf.x "," pf.y "," pf.w, "900,120,340")
Check("v3 fantasma NO click-through ni NOACTIVATE", !(Estilo(ph.fantasma) & 0x20) && !(Estilo(ph.fantasma) & 0x08000000), Format("0x{:X}", Estilo(ph.fantasma)))
Eq("v3 fantasma activo (recibe el teclado)", Activa(), ph.fantasma)
Eq("v3 recuadro click-through", (Estilo(ph.caja) & 0x20) ? 1 : 0, 1)
Eq("v3 recuadro = pila de 3", pp.x "," pp.y "," pp.w "," pp.h, "900,120,340," (3 * pf.h + 16))
Eq("v3 coordenadas en el fantasma", tsP.PlaceText(), "x 900 · y 120 · 340 px · ↓ hacia abajo")
Eq("v3 BeginPlace dos veces no duplica", tsP.BeginPlace(), false)
Snap("toasts_6_colocar")
; arrastre simulado: mover la ventana del fantasma (WM_MOVE) y soltar (WM_EXITSIZEMOVE)
WinMove(300, 500, , , ph.fantasma)
Check("v3 al mover: coordenadas en vivo", EsperaQue(() => tsP.PlaceText() = "x 300 · y 500 · 340 px · ↓ hacia abajo"), tsP.PlaceText())
Eq("v3 al mover: el recuadro sigue", Pos(ph.caja).x "," Pos(ph.caja).y, "300,500")
SendMessage(0x0232, 0, 0, , "ahk_id " ph.fantasma)
Eq("v3 al soltar no se guarda todavía", movs.Length, 0)
WinMove(-200, 2000, , , ph.fantasma)
SendMessage(0x0232, 0, 0, , "ahk_id " ph.fantasma)
pf := Pos(ph.fantasma)
esp := Ajusta(-200, 2000, pf.w, pf.h)
Eq("v3 soltar fuera de pantalla: el fantasma vuelve dentro", pf.x "," pf.y, esp.x "," esp.y)
Eq("v3 coordenadas ajustadas", tsP.PlaceText(), "x " esp.x " · y " esp.y " · 340 px · ↓ hacia abajo")
WinMove(700, 300, , , ph.fantasma)
SendMessage(0x0232, 0, 0, , "ahk_id " ph.fantasma)
; cambios de formato mientras se coloca (vista previa de Ajustes)
tsP.SetMaxVisibles(4)
ph := tsP.PlaceHwnds()
Eq("v3 colocar + SetMaxVisibles(4): recuadro de 4", Pos(ph.caja).h, 4 * Pos(ph.fantasma).h + 24)
tsP.SetWidth(400)
ph := tsP.PlaceHwnds()
Eq("v3 colocar + SetWidth(400): fantasma y recuadro anchos", Pos(ph.fantasma).w "," Pos(ph.caja).w "," Pos(ph.fantasma).x "," Pos(ph.fantasma).y, "400,400,700,300")
tsP.SetDirection("arriba")
ph := tsP.PlaceHwnds(), pf := Pos(ph.fantasma), pp := Pos(ph.caja)
Check("v3 colocar + arriba: el recuadro crece hacia arriba", pp.y + pp.h = pf.y + pf.h && pp.h = 4 * pf.h + 24, pp.y "+" pp.h " / " pf.y "+" pf.h)
Check("v3 colocar + arriba: texto", InStr(tsP.PlaceText(), "↑ hacia arriba") > 0, tsP.PlaceText())
Snap("toasts_7_colocar_arriba")
tsP.SetDirection("abajo"), tsP.SetMaxVisibles(3), tsP.SetWidth(340)
ph := tsP.PlaceHwnds()
WinMove(640, 260, , , ph.fantasma)
SendMessage(0x0232, 0, 0, , "ahk_id " ph.fantasma)
; Intro termina y guarda
PostMessage(0x0100, 0x0D, 0, , "ahk_id " ph.fantasma)
Eq("v3 Intro termina", EsperaQue(() => !tsP.IsPlacing()), true)
Eq("v3 Intro: OnMoved(640, 260) y OnPlaceEnd(1)", (movs.Length ? movs[movs.Length] : "") "|" (fins.Length ? fins[fins.Length] : ""), "640,260|1")
Eq("v3 Intro: fantasma y recuadro cerrados", (WinExist("ahk_id " ph.fantasma) ? 1 : 0) (WinExist("ahk_id " ph.caja) ? 1 : 0), "00")
Check("v3 Intro: los avisos vuelven en el sitio nuevo", AvisosVisibles().Length = 3 && Apiladas(tsP.Hwnds(), 640, 260).ok, Apiladas(tsP.Hwnds(), 640, 260).s)
Snap("toasts_8_colocados")
; Esc cancela
tsP.BeginPlace()
ph := tsP.PlaceHwnds()
WinMove(100, 100, , , ph.fantasma)
PostMessage(0x0100, 0x1B, 0, , "ahk_id " ph.fantasma)
Eq("v3 Esc termina", EsperaQue(() => !tsP.IsPlacing()), true)
Eq("v3 Esc: vuelve el origen de antes sin OnMoved", tsP.x "," tsP.y "|" movs.Length "|" fins[fins.Length], "640,260|1|0")
Check("v3 Esc: avisos donde estaban", Apiladas(tsP.Hwnds(), 640, 260).ok)
; clic derecho termina y guarda
tsP.BeginPlace()
ph := tsP.PlaceHwnds()
WinMove(200, 150, , , ph.fantasma)
PostMessage(0x0205, 0, 0, , "ahk_id " ph.fantasma)
Check("v3 clic derecho termina y guarda", EsperaQue(() => !tsP.IsPlacing()) && movs[movs.Length] = "200,150" && fins[fins.Length] = 1, movs[movs.Length])
; arriba: el origen es el borde de abajo del primero
tsP.SetDirection("arriba")
tsP.BeginPlace()
ph := tsP.PlaceHwnds()
WinMove(300, 600, , , ph.fantasma)
gh := Pos(ph.fantasma).h
tsP.EndPlace()
Eq("v3 arriba: EndPlace guarda el borde de abajo", movs[movs.Length], "300," (600 + gh))
Eq("v3 EndPlace sin colocar = false", tsP.EndPlace(), false)
tsP.ClearAll()
Out(Format("RESULTADO: {} PASS, {} FAIL", gPass, gFail))
ExitApp(gFail ? 1 : 0)
