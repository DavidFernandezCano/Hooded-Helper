#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\I18n.ahk
; =============================================================================
; BuildPanel.ahk — panel principal del overlay centrado en la BUILD (fase 4, SPEC_V3.md)
;
; Misma API pública que ChecklistPanel + OnTradeClick:
;   p := BuildPanel(Map("x", 20, "y", 130, "opacidad", 224, "ancho", 280, "escala", 1.0))
;   p.OnMoved      := (x, y) => ...          ; panel arrastrado (modo interactivo)
;   p.OnHideClick  := () => ...              ; botón "ocultar" de la cabecera
;   p.OnTradeClick := (indiceBase) => ...    ; botón "Comercio" de la base n.º indiceBase (1 o 2) de vm["bases"]
;   p.OnPassiveClick := (nombre, x, y) => ... ; clic en una pasiva clave (modo interactivo, vm["arbol"] = true):
;                                            ; x, y = punto de pantalla junto al panel para abrir el minimapa del árbol
;   p.PassiveAt(xPant, yPant) → Map("indice", i, "nombre", ..., "x", xMapa, "y", yMapa) o ""  ; pasiva clave
;                                            ; cuyo NOMBRE (rectángulo del control) contiene el punto de pantalla;
;                                            ; x, y como en OnPassiveClick. "" si el panel está oculto o no hay ninguna
;   p.Update(vm)                             ; vm = Map descrito en SPEC_V3.md (abajo)
;   p.Show(), p.Hide(), p.Toggle(), p.IsVisible()
;   p.SetInteractive(true)                   ; sin click-through, borde dorado, arrastrable, botones "Comercio"
;   p.SetOpacity(alpha), p.Fade(alpha, ms := 300), p.IsFading()
;   p.SetScale(f), p.GetScale(), p.AnchoPx()
;   p.SetLang("en")                          ; "es" | "en" (I18n) y redibuja
;   p.x, p.y, p.gui
;
; cfg (Map, todo opcional): x, y, opacidad (0-255, 224), ancho (280), escala (1.0), altoMax (520), fuente.
;
; vm := Map("personaje","DavidMonk","clase","Invoker","nivel",27,"zona","Deshar","enCiudad",false,
;   "muertes",3,"enBanda",true,"difNivel",-1,"atajoComercio","Ctrl+F5",
;   "build", Map("nombre",...,"tramo",...,"desde",13,"hasta",30)        ; "" si no hay build
;   "gemas", [Map("habilidad",...,"soportes",[...],"principal",true,"nuevo",false,"nota","")],   ; máx. 4
;   "bases", [Map("hueco","arma","base",...,"nivel_objeto",10,"nivel_personaje",8,"stats",[...],"ya",true,"nota","")],  ; máx. 2
;   "pasivas", [Map("nombre",...,"nota","","hecha",false)],               ; máx. 3 (las no hechas primero)
;   "notas", [Map("tipo","HAZ","texto",...,"importante",false[,"usuario",true])],   ; máx. 3
;   "sinBuild", "Importa una build en Ajustes → Build (Ctrl+F4)",
;   "mecanica", Map("texto","Orbe exaltado","icono","C:\...\assets\iconos\exaltado.png","valor",3,
;                   "etiqueta","Mecánica de liga"))                    ; "" si la zona no da recompensa garantizada
;
; Fila FIJA de mecánica de liga (justo bajo la cabecera, antes de las secciones; también sin build):
; icono (Picture 20 px a escala 1, +BackgroundTrans; el PNG se funde con GDI+ sobre el fondo de la fila
; para que el alfa no deje ver el de la ventana; sin icono si el archivo no existe) + etiqueta pequeña
; + "→" + recompensa en negrita. Borde/fondo según "valor": 3 dorado intenso, 2 dorado suave, 1 gris.
; La etiqueta llega ya traducida en el vm (si falta: bpanel.mecanica).
;
; Pasivas clave: "hecha" (opcional, false si falta) = el personaje ya la tiene asignada (log del juego).
; Fila hecha: ✓ (U+2713) en verde en lugar de ◆, nombre en color atenuado (sub; en modo interactivo con
; árbol sigue en dorado para indicar que se puede pulsar) y sin nota. Misma altura que las demás filas.
;
; "hueco" y "stats" pueden venir como códigos del JSON (arma, arma2..., dano_fisico, vel_ataque...): se
; muestran con las claves bpanel.hueco.* / bpanel.stat.* si existen; si no, tal cual (los "_" como espacios).
;
; Técnica (igual que ChecklistPanel): todo son controles Text creados una vez y reutilizados (los de filas,
; chips y consejos se crean la primera vez que hacen falta). Update() coloca, recolorea y oculta lo que sobra
; con WM_SETREDRAW desactivado: sin parpadeo y sin reconstruir la Gui. Overlay NOACTIVATE y click-through;
; en modo interactivo se arrastra desde cualquier punto que no sea un botón.
; Si el contenido supera altoMax se quitan, por orden: notas (hasta 1), pasivas (hasta 1), gemas (hasta 2),
; la 2.ª base, la última nota, la última pasiva y gemas hasta dejar la principal.
; Textos propios con I18n.T("bpanel.*"), claves en lang\es_buildpanel.ini y lang\en_buildpanel.ini.
; =============================================================================

class BuildPanel {
    static COL := Map(
        "bg", "101012", "borde", "2c2c30", "texto", "e8e6e3", "oro", "e0b56a", "sub", "a8a39b",
        "caja", "18181b", "pista", "232327", "sep", "24242a", "stats", "9fd0ff", "verde", "7cc47f",
        "vigila", "f0a35e", "chipBg", "1c1c21", "chipBorde", "38383f", "chipTxt", "cfcac2",
        "nuevaBg", "3a2f1a", "nuevaFg", "f2d9a8", "yaBg", "1d3322", "yaBorde", "3d6b40",
        "btnBg", "2a2316", "btnBorde", "7a6236", "btnTxt", "f2d9a8", "msgBg", "16161a")

    ; tipo -> [clave del texto (I18n), color texto, color borde]
    static TAGS := Map(
        "HAZ",    ["bpanel.etq.HAZ",    "e8e6e3", "5a5a60"],
        "COMPRA", ["bpanel.etq.COMPRA", "7cc47f", "3d6b40"],
        "VIGILA", ["bpanel.etq.VIGILA", "f0a35e", "7a5230"],
        "INFO",   ["bpanel.etq.INFO",   "9fb4c8", "46586a"])
    static TAG_IMP  := ["ff7a6b", "7a3a33"]
    static TAG_NOTA := ["bpanel.etq.nota", "c9a8ff", "5c4a7a"]
    ; valor -> [borde, fondo, etiqueta, recompensa]
    static MEC := Map(3, ["e0b56a", "2a2214", "c9b48a", "f2d9a8"],
                      2, ["8a7448", "1e1a14", "a89a7e", "e6cf9f"],
                      1, ["3a3a40", "17171a", "8f8a83", "e8e6e3"])
    ; color de los soportes (gemas[i]["colores"][j]) -> [fondo, borde, texto]: fondo teñido por atributo
    static SOP := Map("fue", ["3a1c1a", "6a312c", "f6dad7"],
                      "des", ["1b3320", "2f5a36", "d6f0d7"],
                      "int", ["18263d", "2c4670", "d9e6fa"])
    static MAX_GEMAS := 4, MAX_BASES := 2, MAX_PASIVAS := 3, MAX_NOTAS := 3

    __New(cfg := Map()) {
        this.x := cfg.Get("x", 20)
        this.y := cfg.Get("y", 80)
        this.opacidad := Max(0, Min(255, cfg.Get("opacidad", 224)))
        this.ancho := cfg.Get("ancho", 280)
        this.k := BuildPanel._Escala(cfg.Get("escala", 1.0))
        this.bt := Max(1, Floor(this.k))
        this.altoMax := cfg.Get("altoMax", 520)
        this.OnMoved := ""
        this.OnHideClick := ""
        this.OnTradeClick := ""
        this.OnPassiveClick := ""
        this.visible := false
        this.interactive := false
        this.vm := Map()
        this.gemRows := [], this.baseRows := [], this.pasRows := [], this.tips := []
        this.nBasesVis := 0
        this.st := Map()
        this.used := Map()
        this.met := Map()
        this.w := this._S(this.ancho)
        this.h := 120
        this._fade := ""
        this._fadeFn := ""

        this.dc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
        pref := cfg.Get("fuente", "")
        reg := ["Segoe UI", "Open Sans", "Noto Sans", "Tahoma", "Arial"]
        semi := ["Segoe UI Semibold", "Segoe UI", "Open Sans", "Noto Sans", "Tahoma", "Arial"]
        if (pref != "") {
            reg.InsertAt(1, pref)
            semi.InsertAt(2, pref)
        }
        sym := ["Segoe UI Symbol", "DejaVu Sans", "Arial Unicode MS", "Segoe UI"]
        this.caras := Map("reg", reg, "semi", semi, "sym", sym)
        this.fonts := this._MkFonts()

        g := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000 -DPIScale +0x02000000")
        g.BackColor := BuildPanel.COL["bg"]
        g.MarginX := 0, g.MarginY := 0
        this.gui := g
        this._Build()

        this._msgLB := ObjBindMethod(this, "_OnLButtonDown")
        this._msgMv := ObjBindMethod(this, "_OnExitSizeMove")
        OnMessage(0x0201, this._msgLB)   ; WM_LBUTTONDOWN
        OnMessage(0x0232, this._msgMv)   ; WM_EXITSIZEMOVE
    }

    ; ============================================================ API pública
    Update(vm) {
        this.vm := vm
        this._Render()
    }

    Show() {
        this.gui.Show("NoActivate x" this.x " y" this.y " w" this.w " h" this.h)
        WinSetTransparent(this.opacidad, this.gui)
        WinSetExStyle(this.interactive ? "-0x20" : "+0x20", this.gui)
        this.visible := true
    }

    Hide() {
        this.gui.Hide()
        this.visible := false
    }

    Toggle() {
        if this.visible
            this.Hide()
        else
            this.Show()
    }

    IsVisible() => this.visible

    ; Pasiva clave cuyo nombre está bajo el punto de pantalla (xs, ys), con las posiciones reales de los
    ; controles. Para el minimapa al pasar el ratón (el panel es click-through: App sondea el cursor).
    PassiveAt(xs, ys) {
        if (!this.visible || !this.gui)
            return ""
        pas := this.vm.Get("pasivas", [])
        if !(pas is Array) || !pas.Length
            return ""
        try WinGetClientPos(&wx, &wy, , , this.gui)
        catch
            return ""
        loop Min(pas.Length, this.pasRows.Length) {
            r := this.pasRows[A_Index]
            if !this.st[r.name.Hwnd]["vis"]
                continue
            r.name.GetPos(&cx, &cy, &cw, &ch)
            if (xs >= wx + cx && xs < wx + cx + cw && ys >= wy + cy && ys < wy + cy + ch)
                return Map("indice", A_Index, "nombre", pas[A_Index].Get("nombre", ""),
                    "x", wx + this.w + this._S(6), "y", wy + cy)
        }
        return ""
    }

    SetOpacity(alpha) {
        this._StopFade()
        this._ApplyAlpha(alpha)
    }

    Fade(alphaObjetivo, ms := 300) {
        this._StopFade()
        dest := Max(0, Min(255, Round(alphaObjetivo)))
        pasos := Max(1, Round(ms / 30))
        if (pasos <= 1 || dest = this.opacidad) {
            this._ApplyAlpha(dest)
            return
        }
        this._fade := {desde: this.opacidad, hasta: dest, pasos: pasos, i: 0}
        this._fadeFn := ObjBindMethod(this, "_FadeTick")
        SetTimer(this._fadeFn, 30)
    }

    IsFading() => this._fadeFn != ""

    SetScale(f) {
        f := BuildPanel._Escala(f)
        if (f = this.k)
            return
        this.k := f
        this.bt := Max(1, Floor(f))
        viejas := this.fonts
        this.fonts := this._MkFonts()
        this.met := Map()
        red := this.visible
        if red
            SendMessage(0x0B, 0, 0, this.gui)      ; WM_SETREDRAW off
        try {
            for hwnd, s in this.st
                SendMessage(0x30, this.fonts[s["fk"]], 0, hwnd)   ; WM_SETFONT
        } finally {
            if red
                SendMessage(0x0B, 1, 0, this.gui)
        }
        for k, hf in viejas
            DllCall("DeleteObject", "ptr", hf)
        if this.vm.Count {
            this._Render()
        } else {
            this.w := this._S(this.ancho), this.h := this._S(120)
            if red
                this.gui.Move(, , this.w, this.h)
        }
    }

    GetScale() => this.k

    SetLang(lang := "") {
        if (lang != "")
            I18n.SetLang(lang)
        if this.vm.Count
            this._Render()
        return I18n.Lang
    }

    AnchoPx() => this._S(this.ancho)

    ; true = sin click-through, borde dorado, arrastrable y con un botón "Comercio" por base
    SetInteractive(on) {
        this.interactive := !!on
        try WinSetExStyle(this.interactive ? "-0x20" : "+0x20", this.gui)
        if this.vm.Count {
            this._Render()
            return
        }
        K := BuildPanel.COL
        for c in this.frame
            this._Col(c, this.interactive ? K["oro"] : K["borde"])
        for c in this.frame2
            this._Col(c, this.interactive ? K["oro"] : K["bg"])
        if this.visible
            DllCall("RedrawWindow", "ptr", this.gui.Hwnd, "ptr", 0, "ptr", 0, "uint", 0x185)
    }

    ; número de bases dibujadas (las que tienen botón "Comercio" en modo interactivo)
    BasesVisibles() => this.nBasesVis

    Destroy() {
        this._StopFade()
        OnMessage(0x0201, this._msgLB, 0)
        OnMessage(0x0232, this._msgMv, 0)
        try this.gui.Destroy()
        for k, hf in this.fonts
            DllCall("DeleteObject", "ptr", hf)
        this.fonts := Map()
        if this.dc
            DllCall("DeleteDC", "ptr", this.dc), this.dc := 0
        this.st := Map(), this.gemRows := [], this.baseRows := [], this.pasRows := [], this.tips := []
        this.OnMoved := "", this.OnHideClick := "", this.OnTradeClick := "", this.OnPassiveClick := ""
    }

    ; ======================================================= construcción
    _Build() {
        K := BuildPanel.COL
        this.frame := this._Frame(K["borde"])
        this.frame2 := this._Frame(K["bg"])

        this.cTitle := this._T("smB", K["oro"], K["bg"], "+0x200", I18n.T("bpanel.titulo"))
        this.cBuild := this._T("smB", K["texto"], K["bg"], "+0x200 +0x4000")
        this.btnMoveF := this._Frame(K["borde"])
        this.btnMove := this._T("ico", K["sub"], K["caja"], "Center +0x200", Chr(0x2725))   ; ✥
        this.btnHideF := this._Frame(K["borde"])
        this.btnHide := this._T("sm", K["sub"], K["caja"], "Center +0x200 +0x100", Chr(0x2014))   ; —
        this.btnHide.OnEvent("Click", ObjBindMethod(this, "_OnHide"))

        this.cLvl := this._T("lvl", K["texto"], K["bg"])
        this.cTramo := this._T("sm", K["sub"], K["bg"], "+0x4000")
        this.barFill := this._T("sm", K["oro"], K["oro"])
        this.barRest := this._T("sm", K["pista"], K["pista"])

        this.sec := Map()
        for nombre in ["gemas", "bases", "pasivas", "notas", "sinBuild"]
            this.sec[nombre] := {sep: this._T("sm", K["sep"], K["sep"]),
                title: this._T("sec", K["oro"], K["bg"], "+0x200"),
                right: this._T("sm", K["sub"], K["bg"], "Right +0x200 +0x4000")}

        ; fila de mecánica de liga (el Picture del icono se crea la primera vez que hace falta)
        this.mecBox := this._Box(K["oro"], "2a2214")
        this.mecLbl := this._T("sm", K["sub"], "2a2214", "+0x200 +0x4000")
        this.mecArr := this._T("sm", K["sub"], "2a2214", "Center +0x200", Chr(0x2192))   ; →
        this.mecTxt := this._T("mec", K["texto"], "2a2214", "+0x200 +0x4000")
        this.mecPic := "", this._mecPicKey := ""

        this.msgBox := this._Box(K["borde"], K["msgBg"])
        this.msgTxt := this._T("tip", K["texto"], K["msgBg"])

        this.ftSep := this._T("sm", K["sep"], K["sep"])
        this.ftA := this._T("sm", K["sub"], K["bg"], "+0x200 +0x4000")
        this.ftB := this._T("sm", K["sub"], K["bg"], "+0x200 +0x4000")
    }

    _NewGem() {
        K := BuildPanel.COL
        r := {}
        r.mark := this._T("mark", K["oro"], K["bg"], "Center +0x200")
        r.name := this._T("smB", K["texto"], K["bg"], "+0x200 +0x4000")
        r.nota := this._T("sm", K["sub"], K["bg"], "+0x200 +0x4000")
        r.nueva := this._Box(K["oro"], K["nuevaBg"], "tag", K["nuevaFg"])
        r.chips := []
        r.more := this._T("sm", K["sub"], K["bg"], "+0x200", Chr(0x2026))
        this.gemRows.Push(r)
        return r
    }

    _NewBase() {
        K := BuildPanel.COL
        i := this.baseRows.Length + 1
        r := {}
        r.name := this._T("smB", K["texto"], K["bg"], "+0x200 +0x4000")
        r.hueco := this._T("sm", K["sub"], K["bg"], "+0x200 +0x4000")
        r.ya := this._Box(K["yaBorde"], K["yaBg"], "tag", K["verde"])
        r.d1 := this._T("sm", K["sub"], K["bg"], "+0x200")
        r.d2 := this._T("sm", K["texto"], K["bg"], "+0x200")
        r.d3 := this._T("sm", K["stats"], K["bg"], "+0x200 +0x4000")
        r.nota := this._T("sm", K["sub"], K["bg"], "+0x200 +0x4000")
        r.btn := this._Box(K["btnBorde"], K["btnBg"], "tag", K["btnTxt"], true)
        r.btn.i.OnEvent("Click", ObjBindMethod(this, "_OnTrade", i))
        this.baseRows.Push(r)
        return r
    }

    _NewPas() {
        K := BuildPanel.COL
        r := {}
        r.mark := this._T("mark", K["verde"], K["bg"], "Center +0x200", Chr(0x25C6))   ; ◆
        r.name := this._T("smB", K["texto"], K["bg"], "+0x200 +0x4000 +0x100")   ; SS_NOTIFY: clic -> árbol
        r.nota := this._T("sm", K["sub"], K["bg"], "+0x200 +0x4000")
        r.name.OnEvent("Click", ObjBindMethod(this, "_OnPassive", this.pasRows.Length + 1))
        this.pasRows.Push(r)
        return r
    }

    _NewTip() {
        K := BuildPanel.COL
        p := {}
        p.tag := this._Box(K["borde"], K["bg"], "smB", K["texto"])
        p.txt := this._T("tip", K["texto"], K["bg"])
        this.tips.Push(p)
        return p
    }

    ; caja de 2 controles: o = fondo del color del borde, i = interior (texto opcional, centrado)
    _Box(borde, fondo, fk := "sm", fg := "", notify := false) {
        o := this._T("sm", borde, borde)
        i := this._T(fk, fg = "" ? fondo : fg, fondo, "Center +0x200 +0x4000" (notify ? " +0x100" : ""))
        return {o: o, i: i}
    }

    ; Text sin prefijo &, oculto hasta colocarlo; WS_CLIPSIBLINGS; encima de los anteriores (o al fondo)
    _T(fk, fg, bg, opts := "", text := "", fondo := false) {
        if !InStr(opts, "0x100")
            opts .= " -0x100"
        c := this.gui.Add("Text", "x0 y0 w1 h1 Hidden +0x80 +0x04000000 c" fg " Background" bg " " opts, text)
        SendMessage(0x30, this.fonts[fk], 0, c)
        this.st[c.Hwnd] := Map("fg", fg, "bg", bg, "fk", fk, "c", c, "vis", false)
        DllCall("SetWindowPos", "ptr", c.Hwnd, "ptr", fondo ? 1 : 0, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x13)
        return c
    }

    _Frame(color) {
        f := []
        loop 4
            f.Push(this._T("sm", color, color))
        return f
    }

    ; ============================================================ dibujo
    _Render() {
        if !this.vm.Count
            return
        red := this.visible
        if red
            SendMessage(0x0B, 0, 0, this.gui)      ; WM_SETREDRAW off
        try {
            vm := this.vm
            hayBuild := IsObject(vm.Get("build", ""))
            n := [hayBuild ? Min(BuildPanel._Len(vm, "gemas"), BuildPanel.MAX_GEMAS) : 0,
                  hayBuild ? Min(BuildPanel._Len(vm, "bases"), BuildPanel.MAX_BASES) : 0,
                  hayBuild ? Min(BuildPanel._Len(vm, "pasivas"), BuildPanel.MAX_PASIVAS) : 0,
                  Min(BuildPanel._Len(vm, "notas"), BuildPanel.MAX_NOTAS)]
            H := this._Layout(n)
            hMax := this._S(this.altoMax)
            ; [índice, mínimo]: notas, pasivas, gemas, bases, notas, pasivas, gemas
            pasos := [[4, 1], [3, 1], [1, 2], [2, 1], [4, 0], [3, 0], [1, 1]]
            while (H > hMax) {
                hecho := false
                for p in pasos
                    if (n[p[1]] > p[2]) {
                        n[p[1]]--, hecho := true
                        break
                    }
                if !hecho
                    break
                H := this._Layout(n)
            }
            this._HideUnused()
            this.w := this._S(this.ancho), this.h := H
            this.gui.Move(, , this.w, this.h)
        } finally {
            if red {
                SendMessage(0x0B, 1, 0, this.gui)
                DllCall("RedrawWindow", "ptr", this.gui.Hwnd, "ptr", 0, "ptr", 0, "uint", 0x185)
            }
        }
    }

    ; coloca todo para n = [gemas, bases, pasivas, notas] y devuelve el alto total
    _Layout(n) {
        K := BuildPanel.COL, vm := this.vm
        this.used := Map()
        W := this._S(this.ancho), b1 := this.bt
        pad := this._S(8)
        bx := b1 + pad, cw := W - 2 * b1 - 2 * pad
        mS := this._Met("sm"), mL := this._Met("lvl"), mT := this._Met("tip")
        lnS := Max(this._S(15), mS.h)
        bld := vm.Get("build", "")
        hayBuild := IsObject(bld)
        y := b1 + pad

        ; --- cabecera: "HOODED HELPER · <build>" + botones
        bw := this._S(18), bh := this._S(16)
        xh := bx + cw - bw, xm := xh - this._S(4) - bw
        sT := I18n.T("bpanel.titulo")
        wT := Min(this._W(sT, "smB") + 1, xm - bx - this._S(4))
        this._Put(this.cTitle, bx, y, wT, bh, sT)
        nom := hayBuild ? bld.Get("nombre", "") : ""
        if (nom != "" && xm - this._S(6) - (bx + wT) > this._S(20))
            this._Put(this.cBuild, bx + wT, y, xm - this._S(6) - (bx + wT), bh, " · " nom)
        this._Frm(this.btnMoveF, xm, y, bw, bh, K["borde"])
        this._Put(this.btnMove, xm + b1, y + b1, bw - 2 * b1, bh - 2 * b1)
        this._Frm(this.btnHideF, xh, y, bw, bh, K["borde"])
        this._Put(this.btnHide, xh + b1, y + b1, bw - 2 * b1, bh - 2 * b1)
        y += bh + this._S(4)

        ; --- "nv 27 · <tramo>" (sin build: "nv 27 · personaje · clase")
        lh := Max(this._S(20), mL.h)
        sL := I18n.T("bpanel.nv", vm.Get("nivel", "?"))
        wL := this._W(sL, "lvl") + 2
        ty := y + (lh - mL.h) // 2
        this._Put(this.cLvl, bx, ty, wL, mL.h, sL)
        if hayBuild
            resto := bld.Get("tramo", "")
        else
            resto := BuildPanel._Join([vm.Get("personaje", ""), vm.Get("clase", "")])
        if (resto != "")        ; misma línea base que "nv 27"
            this._Put(this.cTramo, bx + wL, ty + mL.asc - mS.asc, cw - wL, mS.h, " · " resto)
        y += lh + this._S(2)

        ; --- barra de progreso dentro del tramo (desde..hasta)
        if hayBuild {
            d := bld.Get("desde", ""), hs := bld.Get("hasta", ""), nv := vm.Get("nivel", "")
            if (IsNumber(d) && IsNumber(hs) && IsNumber(nv) && hs >= d) {
                frac := (nv - d + 1) / (hs - d + 1)
                this._Bar(this.barFill, this.barRest, bx, y, cw, Max(2, this._S(3)), frac, K["oro"])
            }
            y += Max(2, this._S(3)) + this._S(4)
        } else {
            y += this._S(2)
        }

        mec := vm.Get("mecanica", "")
        if (IsObject(mec) && mec.Get("texto", "") != "")
            y := this._Mecanica(y, bx, cw, mec)

        if hayBuild {
            if (n[1] > 0)
                y := this._Gemas(y, bx, cw, n[1])
            if (n[2] > 0)
                y := this._Bases(y, bx, cw, n[2], lnS)
            if (n[3] > 0)
                y := this._Pasivas(y, bx, cw, n[3])
            this.nBasesVis := n[2]
        } else {
            this.nBasesVis := 0
            ; --- sin build: caja con el mensaje de cómo importar
            y := this._Sec("sinBuild", y, bx, cw, I18n.T("bpanel.sinBuild"))
            msg := vm.Get("sinBuild", "")
            if (msg = "")
                msg := I18n.T("bpanel.sinBuildTxt")
            ip := this._S(7)
            fit := this._Fit(msg, "tip", cw - 2 * b1 - 2 * ip, 4)
            bxH := fit[2] * mT.h + 2 * this._S(5) + 2 * b1
            this._Put(this.msgBox.o, bx, y, cw, bxH)
            this._Put(this.msgBox.i, bx + b1, y + b1, cw - 2 * b1, bxH - 2 * b1, "")
            this._Put(this.msgTxt, bx + b1 + ip, y + b1 + this._S(5), cw - 2 * b1 - 2 * ip, fit[2] * mT.h, fit[1])
            y += bxH + this._S(2)
        }
        if (n[4] > 0)
            y := this._Notas(y, bx, cw, n[4])

        ; --- pie: muertes · banda de XP
        y += this._S(5)
        this._Put(this.ftSep, bx, y, cw, b1)
        y += b1 + this._S(4)
        fA := I18n.T("bpanel.muertes", vm.Get("muertes", 0))
        enB := vm.Get("enBanda", true)
        fB := ""
        if vm.Has("difNivel") && vm["difNivel"] != ""
            fB := " · " I18n.T("bpanel.difNivel", BuildPanel._Signed(vm["difNivel"]))
        fB .= " · " I18n.T(enB ? "bpanel.enBanda" : "bpanel.fueraBanda")
        wFA := Min(this._W(fA, "sm") + 1, cw)
        this._Put(this.ftA, bx, y, wFA, lnS, fA)
        if (wFA + this._W(fB, "sm") + 1 <= cw) {
            this._Put(this.ftB, bx + wFA, y, cw - wFA, lnS, fB, enB ? K["sub"] : K["vigila"])
        } else {
            y += lnS
            this._Put(this.ftB, bx, y, cw, lnS, LTrim(fB, " ·"), enB ? K["sub"] : K["vigila"])
        }
        y += lnS
        H := y + pad + b1

        ; marco (borde + interior; dorado en modo interactivo)
        this._Frm(this.frame, 0, 0, W, H, this.interactive ? K["oro"] : K["borde"])
        this._Frm(this.frame2, b1, b1, W - 2 * b1, H - 2 * b1, this.interactive ? K["oro"] : K["bg"])
        return H
    }

    ; separador + título de sección (+ texto a la derecha) -> y siguiente
    _Sec(nombre, y, bx, cw, titulo, derecha := "") {
        s := this.sec[nombre], b1 := this.bt
        y += this._S(5)
        this._Put(s.sep, bx, y, cw, b1)
        y += b1 + this._S(4)
        lh := Max(this._S(15), this._Met("sm").h)
        wT := this._W(titulo, "sec") + 2
        this._Put(s.title, bx, y, wT, lh, titulo)
        if (derecha != "" && cw - wT - this._S(8) > this._S(30))
            this._Put(s.right, bx + wT + this._S(8), y, cw - wT - this._S(8), lh, derecha)
        return y + lh + this._S(2)
    }

    ; fila destacada "icono  Mecánica de liga → Orbe exaltado" -> y siguiente
    _Mecanica(y, bx, cw, mec) {
        b1 := this.bt
        v := mec.Get("valor", 1)
        v := IsNumber(v) ? Max(1, Min(3, Round(v))) : 1
        c := BuildPanel.MEC[v]
        rh := this._S(26)
        y += this._S(3)
        this._Put(this.mecBox.o, bx, y, cw, rh, , c[1], c[1])
        this._Put(this.mecBox.i, bx + b1, y + b1, cw - 2 * b1, rh - 2 * b1, "", c[2], c[2])
        x := bx + b1 + this._S(6), xEnd := bx + cw - b1 - this._S(6)
        ico := mec.Get("icono", "")
        if (ico != "" && FileExist(ico)) {
            isz := this._S(20)
            key := ico "|" isz "|" c[2]
            if (this.mecPic = "") {
                this.mecPic := this.gui.Add("Picture", "x0 y0 w" isz " h" isz " Hidden +BackgroundTrans +0x04000000")
                this.st[this.mecPic.Hwnd] := Map("fg", "", "bg", "", "fk", "sm", "c", this.mecPic, "vis", false)
                ; encima de la caja de la fila (WS_CLIPSIBLINGS en todos: el de abajo no pinta encima)
                DllCall("SetWindowPos", "ptr", this.mecPic.Hwnd, "ptr", 0, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x13)
            }
            if (key != this._mecPicKey) {
                ; el PNG se compone sobre el fondo de la fila (con +BackgroundTrans solo se vería el de la ventana)
                hbm := BuildPanel._IconoSobre(ico, isz, c[2])
                try {
                    this.mecPic.Value := hbm ? "HBITMAP:" hbm : "*w" isz " *h" isz " " ico
                    this._mecPicKey := key
                } catch
                    this._mecPicKey := ""
            }
            if (this._mecPicKey = key) {
                this._Put(this.mecPic, x, y + (rh - isz) // 2, isz, isz)
                x += isz + this._S(6)
            }
        }
        ih := rh - 2 * b1, iy := y + b1
        lbl := mec.Get("etiqueta", "")
        if (lbl = "")
            lbl := I18n.T("bpanel.mecanica")
        txt := mec.Get("texto", "")
        wA := this._W(Chr(0x2192), "sm") + this._S(10)
        wT := this._W(txt, "mec") + 2
        avail := xEnd - x
        ; la recompensa manda: la etiqueta se acorta (o desaparece) antes que ella
        wLbl := this._W(lbl, "sm") + 1
        wL := Min(wLbl, avail - wA - Min(wT, avail * 3 // 5))
        ; solo se quita si hay que recortarla y queda ilegible (una etiqueta corta como "Liga" mide < 40 px)
        if (wL < Min(wLbl, this._S(40)))
            wL := 0
        if wL {
            this._Put(this.mecLbl, x, iy, wL, ih, lbl, c[3], c[2])
            this._Put(this.mecArr, x + wL, iy, wA, ih, , c[3], c[2])
            x += wL + wA
        }
        this._Put(this.mecTxt, x, iy, Min(wT, xEnd - x), ih, txt, c[4], c[2])
        return y + rh + this._S(1)
    }

    _Gemas(y, bx, cw, nG) {
        K := BuildPanel.COL, b1 := this.bt
        y := this._Sec("gemas", y, bx, cw, I18n.T("bpanel.gemas"))
        mkW := this._S(13)
        sNueva := I18n.T("bpanel.nueva")
        loop nG {
            gm := this.vm["gemas"][A_Index]
            r := (A_Index <= this.gemRows.Length) ? this.gemRows[A_Index] : this._NewGem()
            pri := gm.Get("principal", false)
            nuevo := gm.Get("nuevo", false)
            rh := this._S(pri ? 19 : 17)
            fk := pri ? "gem" : "smB"
            this._SetFont(r.name, fk)
            this._Put(r.mark, bx, y, mkW, rh, Chr(pri ? 0x25C6 : 0x25C7), pri ? K["oro"] : K["sub"])   ; ◆ / ◇
            xEnd := bx + cw
            if nuevo {
                tw := this._W(sNueva, "tag") + this._S(8) + 2 * b1, th := this._S(13)
                xEnd -= tw
                this._PutBox(r.nueva, xEnd, y + (rh - th) // 2, tw, th, sNueva)
                xEnd -= this._S(5)
            }
            nm := gm.Get("habilidad", "")
            x := bx + mkW + this._S(2)
            wN := Min(this._W(nm, fk) + 2, xEnd - x)
            this._Put(r.name, x, y, wN, rh, nm, pri ? K["oro"] : nuevo ? K["nuevaFg"] : K["texto"])
            x += wN
            nota := gm.Get("nota", "")
            if (nota != "" && xEnd - x - this._S(6) >= this._S(30))
                this._Put(r.nota, x + this._S(6), y, xEnd - x - this._S(6), rh, nota)
            y += rh
            ; soportes como chips en una línea (el último que no cabe se corta con …)
            sop := gm.Get("soportes", [])
            cols := gm.Get("colores", [])
            if (IsObject(sop) && sop.Length) {
                ch := this._S(14), cx := bx + mkW + this._S(2), xMax := bx + cw
                y += this._S(1)
                for j, s in sop {
                    if (j > r.chips.Length)
                        r.chips.Push(this._Box(K["chipBorde"], K["chipBg"], "chip", K["chipTxt"]))
                    c := r.chips[j]
                    ; fondo teñido según el atributo de la gema (gris si no se conoce)
                    col := (IsObject(cols) && j <= cols.Length && BuildPanel.SOP.Has(cols[j])) ? BuildPanel.SOP[cols[j]]
                        : [K["chipBg"], K["chipBorde"], K["chipTxt"]]
                    this._Colores(c.o, col[2], col[2])
                    this._Colores(c.i, col[3], col[1])
                    need := this._W(s, "chip") + this._S(12) + 2 * b1
                    if (cx + need <= xMax) {
                        this._PutBox(c, cx, y, need, ch, s)
                        cx += need + this._S(3)
                        continue
                    }
                    if (xMax - cx >= this._S(44))
                        this._PutBox(c, cx, y, xMax - cx, ch, s)
                    else
                        this._Put(r.more, cx, y, Max(this._S(10), xMax - cx), ch)
                    break
                }
                y += ch
            }
            y += this._S(A_Index < nG ? 4 : 1)
        }
        return y
    }

    _Bases(y, bx, cw, nB, lnS) {
        K := BuildPanel.COL, b1 := this.bt, vm := this.vm
        atajo := vm.Get("atajoComercio", "")
        tit := I18n.T(nB > 1 ? "bpanel.bases2" : "bpanel.bases")
        y := this._Sec("bases", y, bx, cw, tit, atajo != "" ? I18n.T("bpanel.atajo", atajo) : "")
        sYa := I18n.T("bpanel.ya"), sBtn := I18n.T("bpanel.comercio")
        loop nB {
            b := vm["bases"][A_Index]
            r := (A_Index <= this.baseRows.Length) ? this.baseRows[A_Index] : this._NewBase()
            ya := b.Get("ya", false)
            ; línea 1: base · hueco   [YA]
            rh := this._S(17)
            xEnd := bx + cw
            if ya {
                tw := this._W(sYa, "tag") + this._S(8) + 2 * b1, th := this._S(13)
                xEnd -= tw
                this._PutBox(r.ya, xEnd, y + (rh - th) // 2, tw, th, sYa)
                xEnd -= this._S(5)
            }
            nm := b.Get("base", "")
            sH := " · " BuildPanel._Hueco(b.Get("hueco", ""))
            wH := this._W(sH, "sm") + 1
            wN := Max(this._S(30), Min(this._W(nm, "smB") + 2, xEnd - bx - Min(wH, this._S(60))))
            wN := Min(wN, xEnd - bx)
            this._Put(r.name, bx, y, wN, rh, nm, ya ? K["texto"] : K["texto"])
            if (xEnd - bx - wN >= this._S(24))
                this._Put(r.hueco, bx + wN, y, Min(wH, xEnd - bx - wN), rh, sH)
            y += rh
            ; línea 2: ilvl 36 · nv 33 · stats     [Comercio]
            lh := Max(this._S(16), lnS)
            xEnd := bx + cw
            if this.interactive {
                tw := this._W(sBtn, "tag") + this._S(12) + 2 * b1, th := this._S(15)
                xEnd -= tw
                this._PutBox(r.btn, xEnd, y + (lh - th) // 2, tw, th, sBtn)
                xEnd -= this._S(5)
            }
            x := bx
            il := b.Get("nivel_objeto", "")
            s1 := (il != "" && il != 0) ? I18n.T("bpanel.ilvl", il) " · " : ""
            if (s1 != "") {
                w1 := this._W(s1, "sm") + 1
                this._Put(r.d1, x, y, w1, lh, s1)
                x += w1
            }
            np := b.Get("nivel_personaje", "")
            if (np != "" && np != 0) {
                s2 := I18n.T("bpanel.nvReq", np)
                w2 := this._W(s2, "sm") + 1
                this._Put(r.d2, x, y, Min(w2, xEnd - x), lh, s2, ya ? K["verde"] : K["texto"])
                x += w2
            }
            st := BuildPanel._Stats(b.Get("stats", []))
            if (st != "" && xEnd - x >= this._S(30))
                this._Put(r.d3, x, y, xEnd - x, lh, (x > bx ? " · " : "") st)
            y += lh
            nota := b.Get("nota", "")
            if (nota != "") {
                this._Put(r.nota, bx, y, cw, lnS, nota)
                y += lnS
            }
            y += this._S(A_Index < nB ? 5 : 1)
        }
        return y
    }

    _Pasivas(y, bx, cw, nP) {
        K := BuildPanel.COL
        y := this._Sec("pasivas", y, bx, cw, I18n.T("bpanel.pasivas"))
        mkW := this._S(13), rh := this._S(17)
        loop nP {
            pv := this.vm["pasivas"][A_Index]
            r := (A_Index <= this.pasRows.Length) ? this.pasRows[A_Index] : this._NewPas()
            hecha := pv.Get("hecha", false) ? true : false
            this._Put(r.mark, bx, y, mkW, rh, Chr(hecha ? 0x2713 : 0x25C6), K["verde"])   ; ✓ / ◆
            x := bx + mkW + this._S(2)
            nm := pv.Get("nombre", "")
            wN := Min(this._W(nm, "smB") + 2, bx + cw - x)
            ; en modo interactivo y con árbol disponible, el nombre va en dorado: clic = minimapa del árbol
            clic := this.interactive && this.vm.Get("arbol", false) && this.OnPassiveClick
            this._Put(r.name, x, y, wN, rh, nm, clic ? K["oro"] : hecha ? K["sub"] : K["texto"])
            x += wN
            nota := hecha ? "" : pv.Get("nota", "")      ; hecha: sin nota (el control sobrante se oculta)
            if (nota != "" && bx + cw - x - this._S(6) >= this._S(30))
                this._Put(r.nota, x + this._S(6), y, bx + cw - x - this._S(6), rh, nota)
            y += rh
        }
        return y + this._S(1)
    }

    _Notas(y, bx, cw, nN) {
        b1 := this.bt, mT := this._Met("tip")
        y := this._Sec("notas", y, bx, cw, I18n.T("bpanel.notas"))
        th := this._S(15)
        loop nN {
            t := this.vm["notas"][A_Index]
            y += (A_Index = 1) ? this._S(2) : this._S(5)
            p := (A_Index <= this.tips.Length) ? this.tips[A_Index] : this._NewTip()
            spec := BuildPanel._TagSpec(t)
            tw := this._W(spec[1], "smB") + this._S(6) + 2 * b1
            this._Put(p.tag.o, bx, y, tw, th, , spec[3], spec[3])
            this._Put(p.tag.i, bx + b1, y + b1, tw - 2 * b1, th - 2 * b1, spec[1], spec[2])
            txW := cw - tw - this._S(5)
            fit := this._Fit(t.Get("texto", ""), "tip", txW, 2)
            tyy := y + (th - mT.h) // 2
            this._Put(p.txt, bx + tw + this._S(5), tyy, txW, fit[2] * mT.h, fit[1])
            y := Max(y + th, tyy + fit[2] * mT.h)
        }
        return y + this._S(1)
    }

    ; ======================================================= utilidades
    _S(v) => Round(v * this.k)

    _Put(c, x, y, w, h, text?, fg := "", bg := "") {
        s := this.st[c.Hwnd]
        if (fg != "" && fg != s["fg"])
            c.Opt("c" fg), s["fg"] := fg
        if (bg != "" && bg != s["bg"])
            c.Opt("Background" bg), s["bg"] := bg
        if (IsSet(text) && c.Text !== text)
            c.Text := text
        c.Move(x, y, Max(1, w), Max(1, h))
        if !s["vis"]
            c.Visible := true, s["vis"] := true
        this.used[c.Hwnd] := true
    }

    ; cambia solo los colores de un control (sin moverlo ni mostrarlo)
    _Colores(c, fg, bg) {
        s := this.st[c.Hwnd]
        if (fg != s["fg"])
            c.Opt("c" fg), s["fg"] := fg
        if (bg != s["bg"])
            c.Opt("Background" bg), s["bg"] := bg
    }

    _PutBox(bx, x, y, w, h, text) {
        b1 := this.bt
        this._Put(bx.o, x, y, w, h)
        this._Put(bx.i, x + b1, y + b1, w - 2 * b1, h - 2 * b1, text)
    }

    _HideUnused() {
        for hwnd, s in this.st
            if (s["vis"] && !this.used.Has(hwnd))
                s["c"].Visible := false, s["vis"] := false
    }

    _Col(c, color) {
        s := this.st[c.Hwnd]
        if (s["bg"] != color)
            c.Opt("c" color " Background" color), s["bg"] := color, s["fg"] := color
    }

    _SetFont(c, fk) {
        s := this.st[c.Hwnd]
        if (s["fk"] != fk)
            SendMessage(0x30, this.fonts[fk], 0, c), s["fk"] := fk
    }

    _Frm(f, x, y, w, h, color := "") {
        t := this.bt
        this._Put(f[1], x, y, w, t, , color, color)
        this._Put(f[2], x, y + h - t, w, t, , color, color)
        this._Put(f[3], x, y + t, t, h - 2 * t, , color, color)
        this._Put(f[4], x + w - t, y + t, t, h - 2 * t, , color, color)
    }

    _Bar(fill, rest, x, y, w, h, frac, color) {
        frac := Max(0, Min(1, frac))
        fw := Round(w * frac)
        if (fw > 0)
            this._Put(fill, x, y, fw, h, , color, color)
        if (w - fw > 0)
            this._Put(rest, x + fw, y, w - fw, h)
    }

    _MkFonts() {
        c := this.caras, f := Map()
        f["sm"]   := this._MkFont(11, 400, c["reg"])
        f["smB"]  := this._MkFont(11, 600, c["semi"])
        f["sec"]  := this._MkFont(10, 700, c["semi"])
        f["gem"]  := this._MkFont(13, 600, c["semi"])
        f["mec"]  := this._MkFont(12, 700, c["semi"])
        f["lvl"]  := this._MkFont(15, 600, c["semi"])
        f["tip"]  := this._MkFont(12, 400, c["reg"])
        f["chip"] := this._MkFont(10, 400, c["reg"])
        f["tag"]  := this._MkFont(9, 700, c["semi"])
        f["ico"]  := this._MkFont(10, 400, c["sym"])
        f["mark"] := this._MkFont(9, 400, c["sym"])
        return f
    }

    static _Escala(f) {
        if (f is String)
            f := Trim(StrReplace(f, ",", "."))
        return (IsNumber(f) && f > 0) ? Max(0.5, Min(4.0, f + 0)) : 1.0
    }

    _MkFont(px, weight, faces) {
        h := Max(1, Floor(px * this.k + 0.01))
        first := 0
        for face in faces {
            hf := DllCall("CreateFontW", "int", -h, "int", 0, "int", 0, "int", 0, "int", weight
                , "uint", 0, "uint", 0, "uint", 0, "uint", 1, "uint", 0, "uint", 0, "uint", 5, "uint", 0
                , "str", face, "ptr")
            if (this._FaceOf(hf) = face) {
                if first
                    DllCall("DeleteObject", "ptr", first)
                return hf
            }
            if !first
                first := hf
            else
                DllCall("DeleteObject", "ptr", hf)
        }
        return first
    }

    _FaceOf(hf) {
        old := DllCall("SelectObject", "ptr", this.dc, "ptr", hf, "ptr")
        buf := Buffer(128, 0)
        DllCall("GetTextFaceW", "ptr", this.dc, "int", 64, "ptr", buf)
        DllCall("SelectObject", "ptr", this.dc, "ptr", old, "ptr")
        return StrGet(buf, "UTF-16")
    }

    _Met(fk) {
        if this.met.Has(fk)
            return this.met[fk]
        old := DllCall("SelectObject", "ptr", this.dc, "ptr", this.fonts[fk], "ptr")
        tm := Buffer(64, 0)
        DllCall("GetTextMetricsW", "ptr", this.dc, "ptr", tm)
        DllCall("SelectObject", "ptr", this.dc, "ptr", old, "ptr")
        m := {h: NumGet(tm, 0, "int"), asc: NumGet(tm, 4, "int")}
        this.met[fk] := m
        return m
    }

    _W(text, fk) {
        if (text = "")
            return 0
        old := DllCall("SelectObject", "ptr", this.dc, "ptr", this.fonts[fk], "ptr")
        sz := Buffer(8, 0)
        DllCall("GetTextExtentPoint32W", "ptr", this.dc, "str", text, "int", StrLen(text), "ptr", sz)
        DllCall("SelectObject", "ptr", this.dc, "ptr", old, "ptr")
        return NumGet(sz, 0, "int")
    }

    _Lines(text, fk, w) {
        if (text = "")
            return 1
        old := DllCall("SelectObject", "ptr", this.dc, "ptr", this.fonts[fk], "ptr")
        rc := Buffer(16, 0)
        NumPut("int", w, rc, 8)
        h := DllCall("DrawTextW", "ptr", this.dc, "str", text, "int", -1, "ptr", rc, "uint", 0x400 | 0x10 | 0x40 | 0x800)
        DllCall("SelectObject", "ptr", this.dc, "ptr", old, "ptr")
        return Max(1, Round(h / this._Met(fk).h))
    }

    ; corta text con "…" para que quepa en maxL líneas -> [texto, líneas]
    _Fit(text, fk, w, maxL) {
        n := this._Lines(text, fk, w)
        if (n <= maxL)
            return [text, n]
        lo := 0, hi := StrLen(text)
        while (lo < hi) {
            mid := (lo + hi + 1) // 2
            if (this._Lines(RTrim(SubStr(text, 1, mid)) "…", fk, w) <= maxL)
                lo := mid
            else
                hi := mid - 1
        }
        return [RTrim(SubStr(text, 1, lo)) "…", maxL]
    }

    ; HBITMAP de isz×isz con la imagen (PNG con alfa) escalada y fundida sobre el color bgHex; 0 si falla
    static _IconoSobre(ruta, isz, bgHex) {
        static tok := 0
        if !tok {
            DllCall("LoadLibrary", "str", "gdiplus", "ptr")
            si := Buffer(24, 0), NumPut("uint", 1, si)
            pt := 0
            if DllCall("gdiplus\GdiplusStartup", "ptr*", &pt, "ptr", si, "ptr", 0) != 0
                return 0
            tok := pt
        }
        src := 0, bmp := 0, gr := 0, hbm := 0
        argb := 0xFF000000 | Integer("0x" bgHex)
        try {
            if DllCall("gdiplus\GdipCreateBitmapFromFile", "wstr", ruta, "ptr*", &src) != 0
                return 0
            DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", isz, "int", isz, "int", 0, "int", 0x26200A, "ptr", 0, "ptr*", &bmp)
            DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", bmp, "ptr*", &gr)
            DllCall("gdiplus\GdipGraphicsClear", "ptr", gr, "uint", argb)
            DllCall("gdiplus\GdipSetInterpolationMode", "ptr", gr, "int", 7)        ; HighQualityBicubic
            DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", gr, "int", 4)          ; HighQuality
            DllCall("gdiplus\GdipDrawImageRectI", "ptr", gr, "ptr", src, "int", 0, "int", 0, "int", isz, "int", isz)
            DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "ptr", bmp, "ptr*", &hbm, "uint", argb)
        } finally {
            if gr
                DllCall("gdiplus\GdipDeleteGraphics", "ptr", gr)
            if bmp
                DllCall("gdiplus\GdipDisposeImage", "ptr", bmp)
            if src
                DllCall("gdiplus\GdipDisposeImage", "ptr", src)
        }
        return hbm
    }

    static _Len(vm, k) {
        v := vm.Get(k, "")
        return (IsObject(v) && v is Array) ? v.Length : 0
    }

    static _Hueco(h) {
        k := "bpanel.hueco." h
        return (h != "" && I18n.Has(k)) ? I18n.T(k) : h
    }

    ; stats (alias del JSON o texto ya corto) -> "daño físico, vel. ataque"
    static _Stats(arr) {
        if !IsObject(arr)
            return String(arr)
        s := ""
        for v in arr {
            k := "bpanel.stat." v
            t := I18n.Has(k) ? I18n.T(k) : StrReplace(v, "_", " ")
            if (t != "")
                s .= (s = "" ? "" : ", ") t
        }
        return s
    }

    static _TagSpec(t) {
        tags := BuildPanel.TAGS        ; ojo: en AHK "T" y "t" son la misma variable
        tipo := StrUpper(t.Get("tipo", "INFO"))
        if !tags.Has(tipo)
            tipo := "INFO"
        s := tags[tipo]
        if t.Get("usuario", false) {
            n := BuildPanel.TAG_NOTA
            return [I18n.T(n[1]), n[2], n[3]]
        }
        if t.Get("importante", false)
            return [I18n.T(s[1]), BuildPanel.TAG_IMP[1], BuildPanel.TAG_IMP[2]]
        return [I18n.T(s[1]), s[2], s[3]]
    }

    static _Signed(n) {
        if !IsNumber(n)
            return n
        return n < 0 ? Chr(0x2212) Abs(n) : n > 0 ? "+" n : Chr(0xB1) "0"
    }

    static _Join(arr, sep := " · ") {
        s := ""
        for v in arr
            if (v != "")
                s .= (s = "" ? "" : sep) v
        return s
    }

    _ApplyAlpha(a) {
        this.opacidad := Max(0, Min(255, Round(a)))
        try WinSetTransparent(this.opacidad, this.gui)
    }

    _StopFade() {
        if (this._fadeFn != "") {
            SetTimer(this._fadeFn, 0)
            this._fadeFn := "", this._fade := ""
        }
    }

    _FadeTick() {
        f := this._fade
        if !IsObject(f) {
            this._StopFade()
            return
        }
        f.i++
        this._ApplyAlpha(f.desde + (f.hasta - f.desde) * f.i / f.pasos)
        if (f.i >= f.pasos)
            this._StopFade()
    }

    ; ============================================================ eventos
    _OnTrade(i, *) {
        if (!this.interactive || i > this.nBasesVis)
            return
        if this.OnTradeClick
            this.OnTradeClick.Call(i)
    }

    ; clic en el nombre de una pasiva clave (solo en modo interactivo): OnPassiveClick(nombre, x, y),
    ; con x, y = esquina de pantalla a la derecha del panel, a la altura de la fila
    _OnPassive(i, *) {
        if (!this.interactive || !this.OnPassiveClick || !this.vm.Get("arbol", false))
            return
        pas := this.vm.Get("pasivas", [])
        if (i > pas.Length)
            return
        this.pasRows[i].name.GetPos(, &cy)
        this.OnPassiveClick.Call(pas[i].Get("nombre", ""), this.x + this.w + this._S(6), this.y + cy)
    }

    _OnHide(*) {
        if this.OnHideClick
            this.OnHideClick.Call()
        else
            this.Hide()
    }

    _OnLButtonDown(wParam, lParam, msg, hwnd) {
        if (hwnd != this.gui.Hwnd || !this.interactive)
            return
        PostMessage(0xA1, 2, 0, , "ahk_id " hwnd)   ; WM_NCLBUTTONDOWN, HTCAPTION -> arrastrar
        return 0
    }

    _OnExitSizeMove(wParam, lParam, msg, hwnd) {
        if (hwnd != this.gui.Hwnd)
            return
        WinGetPos(&wx, &wy, , , "ahk_id " hwnd)
        this.x := wx, this.y := wy
        if this.OnMoved
            this.OnMoved.Call(wx, wy)
    }
}
