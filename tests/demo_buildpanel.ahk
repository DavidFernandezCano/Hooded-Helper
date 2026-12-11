#Requires AutoHotkey v2.0
#Include ..\lib\BuildPanel.ahk
; Demo de BuildPanel (SPEC_V3.md): vm de ejemplo del contrato, sin build, gema NUEVA, 2 bases (una "ya"),
; modo interactivo con botones "Comercio" (clic simulado con la notificación STN_CLICKED por WM_COMMAND,
; como demo_wizard.ahk) que llama a OnTradeClick, escala 1.5 e inglés.
;   tests\ejecutar_pruebas.ps1 -Solo demo_buildpanel [-Capturas]
; Sin -Capturas (AHKCAP_DIR sin definir) solo comprueba.

Out(s) => FileAppend(s "`n", "*", "UTF-8")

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

; Clic "real": la notificación que manda Windows al pulsar un Text con SS_NOTIFY (STN_CLICKED por WM_COMMAND)
Clic(ctrl) {
    id := DllCall("GetDlgCtrlID", "ptr", ctrl.Hwnd, "int")
    SendMessage(0x111, id, ctrl.Hwnd, , "ahk_id " ctrl.Gui.Hwnd)
    Sleep(50)
}

fallos := 0
Check(nombre, ok, detalle := "") {
    global fallos
    Out((ok ? "PASS " : "FAIL ") nombre (!ok && detalle != "" ? "  -> " detalle : ""))
    if !ok
        fallos++
}

; Textos que no caben en su control (los que llevan SS_ENDELLIPSIS 0x4000 se informan aparte)
Cortados(hwndWin) {
    r := {cortes: [], elipsis: []}
    hdc := DllCall("GetDC", "ptr", 0, "ptr")
    for _, c in WinGetControlsHwnd(hwndWin) {
        if !(ControlGetStyle(c) & 0x10000000)
            continue
        txt := ControlGetText(c)
        if (txt = "" || StrLen(txt) = 1)
            continue
        hf := SendMessage(0x31, 0, 0, c)
        old := DllCall("SelectObject", "ptr", hdc, "ptr", hf, "ptr")
        ControlGetPos(, , &cw, &ch, c)
        rc := Buffer(16, 0), NumPut("int", cw, rc, 8)
        hTxt := DllCall("DrawTextW", "ptr", hdc, "str", txt, "int", -1, "ptr", rc, "uint", 0x400 | 0x10 | 0x800 | 0x40)
        sz := Buffer(8, 0)
        DllCall("GetTextExtentPoint32W", "ptr", hdc, "str", txt, "int", StrLen(txt), "ptr", sz)
        DllCall("SelectObject", "ptr", hdc, "ptr", old)
        multi := !(ControlGetStyle(c) & 0x200)
        corta := multi ? (hTxt > ch + 1) : (NumGet(sz, 0, "int") > cw)
        if corta
            ((ControlGetStyle(c) & 0x4000) ? r.elipsis : r.cortes).Push(txt)
    }
    DllCall("ReleaseDC", "ptr", 0, "ptr", hdc)
    return r
}
JoinA(a) {
    s := ""
    for v in a
        s .= (s = "" ? "" : " | ") v
    return s
}
; controles visibles que se salen del panel
Fuera(p) {
    n := 0
    WinGetClientPos(, , &W, &H, p.gui)
    for _, c in WinGetControlsHwnd(p.gui.Hwnd) {
        if !(ControlGetStyle(c) & 0x10000000)
            continue
        ControlGetPos(&cx, &cy, &cw, &ch, c)
        if (cx < 0 || cy < 0 || cx + cw > W || cy + ch > H)
            n++
    }
    return n
}
Revisa(p, nombre) {
    WinGetPos(&wx, &wy, &ww, &wh, p.gui)
    Out(nombre ": x" wx " y" wy " w" ww " h" wh)
    cc := Cortados(p.gui.Hwnd)
    Check(nombre ": ningún texto cortado", !cc.cortes.Length, JoinA(cc.cortes))
    if cc.elipsis.Length
        Out("   con elipsis: " JoinA(cc.elipsis))
    Check(nombre ": nada se sale del panel", Fuera(p) = 0)
    Check(nombre ": alto <= " Round(520 * p.GetScale()), wh <= Round(520 * p.GetScale()))
    return wh
}

Backdrop() {
    g := Gui("-Caption +ToolWindow -DPIScale +E0x08000000")
    g.BackColor := "1b1712"
    g.SetFont("s10 c5c5246", "Segoe UI")
    g.Add("Text", "x20 y14 w300 h20 Background1b1712", "Path of Exile 2 · Deshar")
    g.Show("NoActivate x0 y0 w1280 h1024")
    return g
}

G(hab, sop, pri := false, nuevo := false, nota := "") => Map("habilidad", hab, "soportes", sop, "principal", pri, "nuevo", nuevo, "nota", nota)
B(hueco, base, il, np, stats, ya, nota := "") => Map("hueco", hueco, "base", base, "nivel_objeto", il, "nivel_personaje", np, "stats", stats, "ya", ya, "nota", nota)
N(tipo, texto, imp := false, usuario := false) => Map("tipo", tipo, "texto", texto, "importante", imp, "usuario", usuario)

; mecánica de liga (icono de prueba: /tmp/mec_test.png, 32×32 hecho con PIL; si no existe, sin icono)
Mec(texto, valor, etiqueta := "Mecánica de liga", ruta := A_ScriptDir "\..\assets\iconos\amuleto.png") => Map("texto", texto, "icono", ruta, "valor", valor, "etiqueta", etiqueta)

; --- 1) vm de ejemplo del contrato (SPEC_V3.md), tal cual
vmEj := Map("personaje", "DavidMonk", "clase", "Invoker", "nivel", 27, "zona", "Deshar", "enCiudad", false,
    "muertes", 3, "enBanda", true, "difNivel", -1, "atajoComercio", "Ctrl+F5",
    "build", Map("nombre", "Ice Strike Invoker", "tramo", "Acto 2: Ice Strike + Tempest Bell", "desde", 13, "hasta", 30),
    "gemas", [G("Ice Strike", ["Martial Tempo", "Primal Armament"], true)],
    "bases", [B("arma", "Crackling Quarterstaff", 10, 8, ["daño físico", "vel. ataque"], true)],
    "pasivas", [Map("nombre", "Ice Breaker", "nota", "")],
    "notas", [N("HAZ", "Usa Tempest Bell en los jefes y quédate dentro de la campana.")],
    "sinBuild", "Importa una build en Ajustes → Build (Ctrl+F4)")

; --- 2) sin build (con una nota del usuario)
vmSin := Map("personaje", "DavidMonk", "clase", "Invoker", "nivel", 27, "zona", "Deshar", "enCiudad", false,
    "muertes", 0, "enBanda", true, "difNivel", 0, "atajoComercio", "Ctrl+F5",
    "build", "", "gemas", [], "bases", [], "pasivas", [],
    "notas", [N("VIGILA", "Resistencias al 75% antes del acto 3.", false, true)],
    "sinBuild", "Importa una build en Ajustes → Build (Ctrl+F4)")

; --- 3) gema NUEVA + 4) dos bases (una ya disponible) — vm completo como lo arma el main (alias del JSON)
vmFull := Map("personaje", "DavidMonk", "clase", "Invoker", "nivel", 31, "zona", "The Spires of Deshar", "enCiudad", true,
    "muertes", 4, "enBanda", false, "difNivel", -5, "atajoComercio", "Ctrl+F5",
    "build", Map("nombre", "Ice Strike Invoker", "tramo", "Acto 2–3: Ice Strike + Tempest Bell + Falling Thunder", "desde", 13, "hasta", 40),
    "gemas", [
        G("Ice Strike", ["Martial Tempo", "Primal Armament", "Concentrated Area", "Elemental Focus"], true, false, "Tu ataque principal"),
        G("Falling Thunder", ["Lightning Infusion", "Inspiration"], false, true, "Contra grupos"),
        G("Tempest Bell", [], false, false, "En jefes"),
        G("Herald of Ice", ["Persistence"])],
    "bases", [
        B("arma", "Crackling Quarterstaff", 30, 29, ["dano_fisico", "vel_ataque"], true),
        B("botas", "Hunting Boots", 33, 33, ["vel", "vida", "res_ele"], false, "Velocidad de movimiento ante todo")],
    "pasivas", [Map("nombre", "Ice Breaker", "nota", "Primer notable"), Map("nombre", "Falling Rain", "nota", ""),
        Map("nombre", "Whirling Assault", "nota", "Si sobra punto")],
    "notas", [N("HAZ", "Probar Tempest Bell + Falling Thunder con soporte de área.", false, true),
        N("VIGILA", "Tras el acto 2 la penalización sube a −20%: apunta a 75% de frío y rayo antes de seguir.", true),
        N("COMPRA", "Hunting Boots con velocidad de movimiento en cuanto llegues al nivel 33.")],
    "sinBuild", "Importa una build en Ajustes → Build (Ctrl+F4)")

vmNueva := vmFull.Clone()
vmNueva["bases"] := [vmFull["bases"][1]]
vmNueva["pasivas"] := [vmFull["pasivas"][1]]
vmNueva["notas"] := [vmFull["notas"][1]]
vmDos := vmFull.Clone()
vmDos["gemas"] := [vmFull["gemas"][1], vmFull["gemas"][2]]
vmDos["pasivas"] := []
vmDos["notas"] := [vmFull["notas"][3]]

vmEn := Map("personaje", "DavidMonk", "clase", "Invoker", "nivel", 31, "zona", "The Spires of Deshar", "enCiudad", false,
    "muertes", 4, "enBanda", true, "difNivel", 1, "atajoComercio", "Ctrl+F5",
    "build", Map("nombre", "Ice Strike Invoker", "tramo", "Act 2–3: Ice Strike + Tempest Bell", "desde", 13, "hasta", 40),
    "gemas", vmFull["gemas"], "bases", vmFull["bases"], "pasivas", vmFull["pasivas"],
    "notas", [N("HAZ", "Try Tempest Bell + Falling Thunder with an area support.", false, true),
        N("VIGILA", "After act 2 the penalty goes up to −20%: aim for 75% cold and lightning res.", true)],
    "sinBuild", "Import a build in Settings → Build (Ctrl+F4)",
    "mecanica", Mec("Exalted Orb", 3, "League mechanic"))

vmMec := vmEj.Clone()
vmMec["mecanica"] := Mec("Orbe exaltado", 3)

I18n.SetLang("es")
bd := Backdrop()
p := BuildPanel(Map("x", 20, "y", 60, "opacidad", 235))
trade := [], movido := []
p.OnTradeClick := (i) => trade.Push(i)
p.OnMoved := (x, y) => movido.Push(x "," y)
p.OnHideClick := () => p.Hide()

; 1) ejemplo del contrato
p.Update(vmEj)
p.Show()
Check("visible tras Show", p.IsVisible())
Check("ancho 280 a escala 1", p.AnchoPx() = 280)
Check("título HOODED HELPER · build", p.cTitle.Text = "HOODED HELPER" && p.cBuild.Text = " · Ice Strike Invoker")
Check("nv 27 · tramo", p.cLvl.Text = "nv 27" && InStr(p.cTramo.Text, "Acto 2"))
Check("click-through activo", WinGetExStyle(p.gui) & 0x20)
h1 := Revisa(p, "1 ejemplo")
Snap("1_ejemplo")

; 1b) mecánica de liga (valor 3, con icono)
p.Update(vmMec)
Check("mecánica: fila visible con icono", p.mecTxt.Visible && p.mecTxt.Text = "Orbe exaltado" && IsObject(p.mecPic) && p.mecPic.Visible)
Check("mecánica: etiqueta y flecha", p.mecLbl.Text = "Mecánica de liga" && p.mecArr.Visible)
ControlGetPos(, &my, , , p.mecTxt), ControlGetPos(, &gy, , , p.sec["gemas"].title)
Check("mecánica: arriba, antes de GEMAS", my < gy)
WinGetPos(, , , &hm, p.gui)
Check("mecánica: el panel crece (" h1 " -> " hm ")", hm > h1)
Revisa(p, "1b mecánica")
Snap("1b_mecanica")
; la app manda la etiqueta corta "Liga" (main.mecanica): antes se ocultaba por medir < 40 px
vmLiga := vmEj.Clone()
vmLiga["mecanica"] := Mec("Regal Orb", 2, "Liga")
p.Update(vmLiga)
Check("mecánica: etiqueta corta 'Liga' visible con flecha", p.mecLbl.Visible && p.mecLbl.Text = "Liga" && p.mecArr.Visible)
Snap("1c_mecanica_liga")
; soportes con fondo teñido por atributo (gemas[i]["colores"]; "" = desconocido -> gris de siempre)
vmCol := vmEj.Clone()
gCol := G("Viper Strike", ["Escalating Poison", "Concentrated Area", "Brutality I", "Desconocida"], true)
gCol["colores"] := ["des", "int", "fue", ""]
vmCol["gemas"] := [gCol]
p.Update(vmCol)
ch := p.gemRows[1].chips
st := (c) => p.st[c.Hwnd]
Check("soportes: verde = destreza", st(ch[1].i)["bg"] = BuildPanel.SOP["des"][1] && st(ch[1].o)["bg"] = BuildPanel.SOP["des"][2])
Check("soportes: azul = inteligencia", st(ch[2].i)["bg"] = BuildPanel.SOP["int"][1])
Check("soportes: rojo = fuerza", st(ch[3].i)["bg"] = BuildPanel.SOP["fue"][1] && st(ch[3].i)["fg"] = BuildPanel.SOP["fue"][3])
Check("soportes: desconocida en gris", st(ch[4].i)["bg"] = BuildPanel.COL["chipBg"])
Snap("1d_soportes_color")
p.Update(vmEj)
Check("soportes: sin colores vuelven al gris", st(p.gemRows[1].chips[1].i)["bg"] = BuildPanel.COL["chipBg"])
p.Update(vmMec)

; 2) sin build (mecánica valor 1 con un icono que no existe -> sin icono)
vmSin["mecanica"] := Mec("Fragmento de reliquia", 1, , A_Temp "\hh_no_existe.png")
p.Update(vmSin)
Check("mecánica valor 1 sin icono", p.mecTxt.Visible && !p.mecPic.Visible)
Check("sin build: mensaje", InStr(p.msgTxt.Text, "Ajustes") && p.msgTxt.Visible)
Check("sin build: sin secciones de build", !p.sec["gemas"].title.Visible && !p.sec["bases"].title.Visible && !p.gemRows[1].name.Visible)
Check("sin build: nota del usuario (TU NOTA)", p.tips[1].tag.i.Text = "TU NOTA" && p.tips[1].txt.Visible)
Revisa(p, "2 sin build")
Snap("2_sinbuild")

; 3) gema NUEVA
p.Update(vmNueva)
Check("gemas: 4 filas", p.gemRows.Length >= 4 && p.gemRows[4].name.Visible)
Check("NUEVA en Falling Thunder", p.gemRows[2].nueva.i.Visible && p.gemRows[2].nueva.i.Text = "NUEVA" && !p.gemRows[1].nueva.i.Visible)
Check("chips de soportes", p.gemRows[1].chips[1].i.Visible && p.gemRows[1].chips[1].i.Text = "Martial Tempo")
Check("sin build ya no se ve el mensaje", !p.msgTxt.Visible)
Revisa(p, "3 gema nueva")
Snap("3_gema_nueva")

; 4) dos bases, una ya disponible (+ mecánica valor 2)
vmDos["mecanica"] := Mec("Orbe de caos", 2)
p.Update(vmDos)
Check("mecánica valor 2 con icono", p.mecTxt.Text = "Orbe de caos" && p.mecPic.Visible)
Check("SIGUIENTES BASES (2)", p.sec["bases"].title.Text = "SIGUIENTES BASES" && p.BasesVisibles() = 2)
Check("base 1 YA, base 2 no", p.baseRows[1].ya.i.Visible && !p.baseRows[2].ya.i.Visible)
Check("hueco y stats traducidos", p.baseRows[1].hueco.Text = " · arma" && InStr(p.baseRows[1].d3.Text, "daño físico, vel. ataque"))
Check("atajo de comercio en la cabecera", p.sec["bases"].right.Text = "Ctrl+F5 comercio")
Check("sin botones Comercio fuera del modo interactivo", !p.baseRows[1].btn.i.Visible)
Revisa(p, "4 dos bases")
Snap("4_dos_bases")

; 5) modo interactivo + botones Comercio
p.Update(vmFull)
p.SetInteractive(true)
Check("modo interactivo sin click-through", !(WinGetExStyle(p.gui) & 0x20))
Check("botón Comercio por base", p.baseRows[1].btn.i.Visible && p.baseRows[2].btn.i.Visible && p.baseRows[1].btn.i.Text = "Comercio")
Clic(p.baseRows[2].btn.i)
Clic(p.baseRows[1].btn.i)
Check("OnTradeClick(2) y luego (1)", trade.Length = 2 && trade[1] = 2 && trade[2] = 1, JoinA(trade))
hF := Revisa(p, "5 interactivo (vm completo)")
Snap("5_interactivo")
WinMove(40, 70, , , p.gui)
SendMessage(0x232, 0, 0, , p.gui)
Check("OnMoved recibe la posición", movido.Length = 1 && movido[1] = "40,70")
; pasivas clave -> minimapa del árbol (solo con vm["arbol"] y en modo interactivo)
pasClic := []
p.OnPassiveClick := (nombre, x, y) => pasClic.Push(nombre "@" (x > 0 ? "x" : "?"))
Clic(p.pasRows[1].name)
Check("sin vm[arbol] la pasiva no se puede pulsar", pasClic.Length = 0 && p.pasRows[1].name.Text = "Ice Breaker")
vmArbol := vmFull.Clone(), vmArbol["arbol"] := true
p.Update(vmArbol)
Check("con árbol: nombre de la pasiva en dorado", p.st[p.pasRows[1].name.Hwnd]["fg"] = BuildPanel.COL["oro"])
Clic(p.pasRows[2].name)
Check("clic en la 2ª pasiva -> OnPassiveClick(nombre, x, y)", pasClic.Length = 1 && pasClic[1] = "Falling Rain@x", JoinA(pasClic))
p.SetInteractive(false)
Check("vuelve el click-through y se van los botones", (WinGetExStyle(p.gui) & 0x20) && !p.baseRows[1].btn.i.Visible)
Check("sin modo interactivo la pasiva vuelve al color normal", p.st[p.pasRows[1].name.Hwnd]["fg"] = BuildPanel.COL["texto"])
Clic(p.baseRows[1].btn.i)
Clic(p.pasRows[1].name)
Check("sin modo interactivo no llama a OnTradeClick", trade.Length = 2)
Check("sin modo interactivo no llama a OnPassiveClick", pasClic.Length = 1)

; pasivas hechas (asignadas según el log): ✓ verde, nombre atenuado, sin nota, misma altura.
; El orden (no hechas primero) lo decide GameState.MarkPassives (probado en test_motor); aquí llega ya ordenado.
WinGetPos(, , , &hAntes, p.gui)
vmHecha := vmFull.Clone()
vmHecha["pasivas"] := [Map("nombre", "Ice Breaker", "nota", "Primer notable", "hecha", false),
    Map("nombre", "Falling Rain", "nota", "Nota que no se ve", "hecha", true),
    Map("nombre", "Whirling Assault", "nota", "Si sobra punto", "hecha", true)]
p.Update(vmHecha)
pr := p.pasRows
Check("pasiva no hecha: ◆ y nombre normal", pr[1].mark.Text = Chr(0x25C6) && p.st[pr[1].name.Hwnd]["fg"] = BuildPanel.COL["texto"]
    && pr[1].nota.Visible && pr[1].nota.Text = "Primer notable")
Check("pasiva hecha: ✓ verde visible", pr[2].mark.Visible && pr[2].mark.Text = Chr(0x2713) && p.st[pr[2].mark.Hwnd]["fg"] = BuildPanel.COL["verde"]
    && pr[3].mark.Text = Chr(0x2713))
Check("pasiva hecha: nombre atenuado", p.st[pr[2].name.Hwnd]["fg"] = BuildPanel.COL["sub"] && pr[2].name.Text = "Falling Rain")
Check("pasiva hecha: sin nota", !pr[2].nota.Visible && !pr[3].nota.Visible)
WinGetPos(, , , &hHecha, p.gui)
Check("pasivas hechas: misma altura (" hAntes " / " hHecha ")", hHecha = hAntes)
ControlGetPos(, &y1p, , &h1p, pr[1].name), ControlGetPos(, &y2p, , &h2p, pr[2].name)
Check("pasivas hechas: filas de igual alto", h1p = h2p && y2p = y1p + h1p)
Revisa(p, "5b pasivas hechas")
Snap("5b_pasivas_hechas")
; en modo interactivo con árbol la fila hecha sigue pudiéndose pulsar (nombre en dorado)
vmHechaA := vmHecha.Clone(), vmHechaA["arbol"] := true
p.Update(vmHechaA)
p.SetInteractive(true)
Check("hecha + interactivo: nombre en dorado, ✓ se mantiene", p.st[pr[2].name.Hwnd]["fg"] = BuildPanel.COL["oro"] && pr[2].mark.Text = Chr(0x2713))
Clic(pr[3].name)
Check("hecha: el clic sigue abriendo el árbol", pasClic.Length = 2 && pasClic[2] = "Whirling Assault@x", JoinA(pasClic))
p.SetInteractive(false)
Check("hecha sin interactivo: vuelve a atenuado", p.st[pr[2].name.Hwnd]["fg"] = BuildPanel.COL["sub"])
p.Update(vmFull)
Check("sin 'hecha': vuelve el ◆ y la nota", pr[2].mark.Text = Chr(0x25C6) && p.st[pr[2].name.Hwnd]["fg"] = BuildPanel.COL["texto"]
    && pr[1].nota.Visible)

; PassiveAt (minimapa al pasar el ratón): rectángulo del NOMBRE en pantalla, también en modo normal
Fuera0(v) => !IsObject(v)
WinGetClientPos(&pwx, &pwy, , , p.gui)
pr[2].name.GetPos(&nx, &ny, &nw, &nh)
hitP := p.PassiveAt(pwx + nx + nw // 2, pwy + ny + nh // 2)
Check("PassiveAt: dentro del nombre de la 2ª", IsObject(hitP) && hitP["indice"] = 2 && hitP["nombre"] = "Falling Rain"
    && hitP["x"] = pwx + p.w + 6 && hitP["y"] = pwy + ny, IsObject(hitP) ? hitP["indice"] "/" hitP["x"] "," hitP["y"] : "''")
hitE := p.PassiveAt(pwx + nx, pwy + ny)
Check("PassiveAt: esquina superior izquierda del nombre (dentro)", IsObject(hitE) && hitE["indice"] = 2)
Check("PassiveAt: justo a la derecha del nombre (nota) -> ''", Fuera0(p.PassiveAt(pwx + nx + nw, pwy + ny + nh // 2)))
Check("PassiveAt: sobre el ◆ -> ''", Fuera0(p.PassiveAt(pwx + nx - 4, pwy + ny + nh // 2)))
Check("PassiveAt: fuera del panel -> ''", Fuera0(p.PassiveAt(pwx - 50, pwy + ny + nh // 2)))
pr[1].name.GetPos(&n1x, &n1y, &n1w, &n1h)
hit1 := p.PassiveAt(pwx + n1x + 2, pwy + n1y + n1h - 1)
Check("PassiveAt: última fila de píxeles de la 1ª", IsObject(hit1) && hit1["indice"] = 1 && hit1["nombre"] = "Ice Breaker")
p.Update(vmHecha)
pr[2].name.GetPos(&hx, &hy, &hw, &hh)
hitH := p.PassiveAt(pwx + hx + hw // 2, pwy + hy + hh // 2)
Check("PassiveAt: fila hecha (✓) también", IsObject(hitH) && hitH["indice"] = 2 && hitH["nombre"] = "Falling Rain")
vmSinPas := vmFull.Clone(), vmSinPas["pasivas"] := []
p.Update(vmSinPas)
Check("PassiveAt: sin pasivas -> ''", Fuera0(p.PassiveAt(pwx + hx + hw // 2, pwy + hy + hh // 2)) && !pr[1].name.Visible)
p.Update(vmFull)
WinMove(pwx + 30, pwy + 20, , , p.gui)
pr[2].name.GetPos(&nx, &ny, &nw, &nh)
hitM := p.PassiveAt(pwx + 30 + nx + nw // 2, pwy + 20 + ny + nh // 2)
Check("PassiveAt: sigue al panel movido", IsObject(hitM) && hitM["indice"] = 2)
p.Hide()
Check("PassiveAt: panel oculto -> ''", Fuera0(p.PassiveAt(pwx + 30 + nx + nw // 2, pwy + 20 + ny + nh // 2)))
WinMove(pwx, pwy, , , p.gui)
p.Show()

; altura máxima: muchas notas largas -> recorta por orden
vmMax := vmFull.Clone()
vmMax["notas"] := [vmFull["notas"][2], vmFull["notas"][2], vmFull["notas"][2]]
p2 := BuildPanel(Map("x", 340, "y", 60, "altoMax", 400))
p2.Update(vmMax)
WinGetPos(, , , &h2, p2.gui)
Check("altoMax 400 respetado (h " h2 ")", h2 <= 400)
p2.Destroy()

; opacidad, fade, toggle, update oculto
p.SetOpacity(90)
Check("SetOpacity(90)", WinGetTransparent(p.gui) = 90)
p.Fade(230, 300)
Sleep(500)
Check("Fade(230) termina en 230", WinGetTransparent(p.gui) = 230 && !p.IsFading())
p.Toggle()
Check("Toggle oculta", !p.IsVisible() && !DllCall("IsWindowVisible", "ptr", p.gui.Hwnd))
p.Update(vmEj)
Check("Update oculto no muestra", !DllCall("IsWindowVisible", "ptr", p.gui.Hwnd))
p.Toggle()
Check("Toggle muestra con la opacidad", p.IsVisible() && WinGetTransparent(p.gui) = 230)
p.SetInteractive(true)
Clic(p.btnHide)
Check("botón ocultar llama a OnHideClick", !p.IsVisible())
p.SetInteractive(false)

; 6) escala 1.5
p.Update(vmFull)
p.Show()
WinGetPos(&x1, &y1, &w1, &hh1, p.gui)
p.SetScale(1.5)
WinGetPos(&x2, &y2, &w2, &hh2, p.gui)
Check("SetScale(1.5): ancho 420 y alto ~×1.5 (" hh1 " -> " hh2 ")", w2 = 420 && w2 = p.AnchoPx() && Abs(hh2 / (hh1 * 1.5) - 1) <= 0.06)
Check("SetScale conserva posición", x2 = x1 && y2 = y1 && p.IsVisible())
Revisa(p, "6 escala 1.5")
Snap("6_escala15")
p.Update(vmMec)
ControlGetPos(, , &pw, &ph, p.mecPic)
Check("mecánica a escala 1.5: icono 30 px (" pw "×" ph ")", pw = 30 && ph = 30)
Revisa(p, "6b escala 1.5 mecánica")
Snap("6b_escala15_mecanica")
p.Update(vmFull)
p.SetScale(1)
WinGetPos(, , &w3, &h3, p.gui)
Check("SetScale(1): vuelve al tamaño original", w3 = w1 && h3 = hh1)

; 7) inglés
p.SetLang("en")
p.Update(vmEn)
Check("inglés: textos propios", p.sec["gemas"].title.Text = "GEMS" && p.sec["bases"].title.Text = "NEXT BASES"
    && p.baseRows[1].hueco.Text = " · weapon" && p.gemRows[2].nueva.i.Text = "NEW" && p.cLvl.Text = "lv 31")
Check("inglés: mecánica", p.mecLbl.Text = "League mechanic" && p.mecTxt.Text = "Exalted Orb")
Check("inglés: stats", InStr(p.baseRows[2].d3.Text, "move speed, life, ele. res"))
Check("inglés: pie", InStr(p.ftA.Text p.ftB.Text, "Deaths 4") && InStr(p.ftB.Text, "in the XP range"))
Revisa(p, "7 inglés")
Snap("7_ingles")
p.SetInteractive(true)
Snap("8_ingles_interactivo")
p.SetInteractive(false)
vmSin["sinBuild"] := "Import a build in Settings → Build (Ctrl+F4)"
p.Update(vmSin)
Check("inglés sin build", p.sec["sinBuild"].title.Text = "NO BUILD")
Snap("9_ingles_sinbuild")
p.SetLang("es")
Check("SetLang('es') de vuelta", p.sec["sinBuild"].title.Text = "SIN BUILD")

Out(fallos ? "FALLOS: " fallos : "ALL OK")
p.Destroy()
ExitApp(fallos ? 1 : 0)
