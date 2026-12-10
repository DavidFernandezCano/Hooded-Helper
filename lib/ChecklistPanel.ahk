#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\I18n.ahk
; =============================================================================
; ChecklistPanel.ahk — ventana principal del overlay (vista "C · Checklist del acto")
;
; Uso:
;   p := ChecklistPanel(Map("x", 20, "y", 80, "opacidad", 224, "ancho", 250))
;   p.OnItemToggle := (id, hecho) => ...     ; casilla marcada/desmarcada a mano
;   p.OnMoved      := (x, y) => ...          ; panel arrastrado (modo interactivo)
;   p.OnHideClick  := () => ...              ; botón "ocultar" de la cabecera
;   p.Update(vm)                             ; vm = Map descrito en SPEC_UI.md
;   p.Show(), p.Hide(), p.Toggle(), p.IsVisible()
;   p.SetInteractive(true)                   ; sin click-through, borde dorado
;   p.SetOpacity(alpha)                      ; opacidad 0-255 al momento (se recuerda)
;   p.Fade(alphaObjetivo, ms := 300)         ; anima la opacidad (SetTimer, pasos ~30 ms)
;   p.SetScale(f)                            ; cambia la escala al momento (redibuja todo)
;   p.AnchoPx(), p.GetScale()                ; ancho real en px (ancho × escala), escala
;   p.SetLang("en")                          ; idioma de los textos propios ("es"|"en") y redibuja
;
; cfg (Map, todo opcional): x, y, opacidad (0-255, 224), ancho (250), escala (1.0),
; altoMax (560), fuente (cara preferida).
; Diseño compacto (fase 3, ~70 % del área de la maqueta C): cabecera, "Acto N · h/t",
; barra del acto, UNA línea "Resist ... · Pasivas 6/8" con mini barra (sin cajas ni
; espíritu: vm["espiritu"] se ignora), lista con filas de 18 px (3 columnas si caben;
; si no, Recompensa con el premio detrás | Zona), "Aquí: ...", "AHORA" con máx. 3
; consejos de 2 líneas y pie de estado.
; Escala (DPI × tamaño de letra): multiplica fuentes, anchos, alturas, márgenes,
; casillas, barras e iconos; ancho y altoMax se dan a escala 1 (250 → 500 px a 2.0).
; Las fuentes se redondean hacia abajo (lo que cabe a 1.0 cabe a f). Los bordes finos
; miden Floor(escala) px (1 px hasta 1.99). x, y siguen en px de pantalla.
;
; Construido con controles Text (filas dibujadas, casillas hechas con dos Text).
; Los controles se crean una vez y se reutilizan; Update() solo mueve/recolorea
; con WM_SETREDRAW desactivado, así que no hay parpadeo ni se reconstruye la Gui.
; Item opcional "accion": texto para la línea "Aquí: ..." (si falta: nombre + premio).
; Textos propios (cabecera, columnas, etiquetas, pie...) con I18n.T("panel.*"/"etq.*"), claves en
; lang\es_panel.ini y lang\en_panel.ini; se leen en cada Update(), así que basta con I18n.SetLang()
; antes del siguiente Update() o llamar a SetLang(). Los tipos de consejo siguen siendo HAZ|COMPRA|VIGILA|INFO.
; =============================================================================

class ChecklistPanel {
    static COL := Map(
        "bg", "101012", "borde", "2c2c30", "texto", "e8e6e3", "oro", "e0b56a", "sub", "a8a39b",
        "caja", "18181b", "pista", "232327", "tabla", "0c0c0e", "sepFila", "1e1e22", "hecho", "8f8a83",
        "aquiBg", "3a2f1a", "aquiFg", "f2d9a8", "aquiTxt", "c9c4bc", "resist", "9fd0ff",
        "espiritu", "c9a8ff", "pasivas", "7cc47f", "vigila", "f0a35e",
        "chkPend", "8a8a90", "chkHechoBg", "24402a", "chkHechoBorde", "7cc47f")

    ; tipo -> [clave del texto (I18n), color texto, color borde]
    static TAGS := Map(
        "HAZ",    ["etq.HAZ",    "e8e6e3", "5a5a60"],
        "COMPRA", ["etq.COMPRA", "7cc47f", "3d6b40"],
        "VIGILA", ["etq.VIGILA", "f0a35e", "7a5230"],
        "INFO",   ["etq.INFO",   "9fb4c8", "46586a"])
    static TAG_IMP  := ["ff7a6b", "7a3a33"]
    static TAG_NOTA := ["etq.nota", "c9a8ff", "5c4a7a"]
    static MAX_CONSEJOS := 3        ; consejos "AHORA" como mucho (2 líneas cada uno)

    __New(cfg := Map()) {
        this.x := cfg.Get("x", 20)
        this.y := cfg.Get("y", 80)
        this.opacidad := Max(0, Min(255, cfg.Get("opacidad", 224)))
        this.ancho := cfg.Get("ancho", 250)
        this.k := ChecklistPanel._Escala(cfg.Get("escala", 1.0))
        this.bt := Max(1, Floor(this.k))          ; grosor de los bordes finos
        this.altoMax := cfg.Get("altoMax", 560)
        this.OnItemToggle := ""
        this.OnMoved := ""
        this.OnHideClick := ""
        this.visible := false
        this.interactive := false
        this.vm := Map()
        this.items := []
        this.rowItem := []
        this.rows := []
        this.tips := []
        this.st := Map()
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

        ; WS_CLIPCHILDREN para que el fondo de la ventana no pinte encima de los controles
        g := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000 -DPIScale +0x02000000")
        g.BackColor := ChecklistPanel.COL["bg"]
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
        this.items := []
        if vm.Has("items")
            for it in vm["items"]
                this.items.Push(it.Clone())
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

    ; Cambia la opacidad al momento (0-255) y la recuerda para Show()/Update().
    SetOpacity(alpha) {
        this._StopFade()
        this._ApplyAlpha(alpha)
    }

    ; Anima la opacidad actual hacia alphaObjetivo en ms (pasos de ~30 ms).
    ; Cancela una animación anterior; al acabar, la opacidad queda en el objetivo.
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

    ; Cambia la escala (1.0 = 100 %) y redibuja todo: fuentes, anchos, alturas,
    ; márgenes, casillas, barras e iconos. Conserva posición, visibilidad, modo y opacidad.
    SetScale(f) {
        f := ChecklistPanel._Escala(f)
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

    ; Idioma de los textos propios del panel ("es" | "en"; "" = el activo de I18n) y redibuja al momento.
    SetLang(lang := "") {
        if (lang != "")
            I18n.SetLang(lang)
        if this.vm.Count
            this._Render()
        return I18n.Lang
    }

    AnchoPx() => this._S(this.ancho)

    SetInteractive(on) {
        this.interactive := !!on
        try WinSetExStyle(this.interactive ? "-0x20" : "+0x20", this.gui)
        K := ChecklistPanel.COL
        c1 := this.interactive ? K["oro"] : K["borde"]
        c2 := this.interactive ? K["oro"] : K["bg"]
        for c in this.frame
            this._Col(c, c1)
        for c in this.frame2
            this._Col(c, c2)
        if this.visible
            DllCall("RedrawWindow", "ptr", this.gui.Hwnd, "ptr", 0, "ptr", 0, "uint", 0x185)
    }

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
        this.rows := [], this.tips := [], this.OnItemToggle := "", this.OnMoved := "", this.OnHideClick := ""
    }

    ; ======================================================= construcción
    _Build() {
        K := ChecklistPanel.COL
        this.frame := this._Frame(K["borde"])
        this.frame2 := this._Frame(K["bg"])

        this.cTitle := this._T("smB", K["oro"], K["bg"], "+0x200", I18n.T("panel.titulo"))
        this.btnMoveF := this._Frame(K["borde"])
        this.btnMove := this._T("ico", K["sub"], K["caja"], "Center +0x200", Chr(0x2725))   ; ✥ (zona de arrastre)
        this.btnHideF := this._Frame(K["borde"])
        this.btnHide := this._T("sm", K["sub"], K["caja"], "Center +0x200 +0x100", Chr(0x2014))   ; —
        this.btnHide.OnEvent("Click", ObjBindMethod(this, "_OnHide"))

        this.cActA := this._T("big", K["texto"], K["bg"])
        this.cActB := this._T("big", K["oro"], K["bg"])
        this.cWho := this._T("sm", K["sub"], K["bg"], "Right +0x4000")

        this.progF := this._Frame(K["borde"])
        this.progFill := this._T("sm", K["oro"], K["oro"])
        this.progRest := this._T("sm", K["pista"], K["pista"])

        ; línea compacta de resistencias y pasivas (sin cajas)
        this.stLbl1 := this._T("sm", K["sub"], K["bg"], "+0x200", I18n.T("panel.resist") " ")
        this.stRes := this._T("sm", K["resist"], K["bg"], "+0x200 +0x4000")
        this.stLbl2 := this._T("sm", K["sub"], K["bg"], "+0x200", " · " I18n.T("panel.pasivas") " ")
        this.stPas := this._T("smB", K["texto"], K["bg"], "+0x200")
        this.stFill := this._T("sm", K["pasivas"], K["pasivas"])
        this.stRest := this._T("sm", K["pista"], K["pista"])

        this.tabF := this._Frame(K["borde"])
        this.hdrBg := this._T("sm", K["caja"], K["caja"], "", "", true)
        this.hdrSep := [], this.hdrTxt := []
        loop 3 {
            this.hdrSep.Push(this._T("sm", K["borde"], K["borde"]))
            this.hdrTxt.Push(this._T("sm", K["sub"], K["caja"], "+0x200 +0x4000"))
        }

        this.aquiA := this._T("smB", K["oro"], K["bg"], "+0x200", I18n.T("panel.aqui"))
        this.aquiB := this._T("sm", K["aquiTxt"], K["bg"], "+0x200 +0x4000")

        this.ahSep := this._T("sm", K["borde"], K["borde"])
        this.ahTitle := this._T("smB", K["oro"], K["bg"], "+0x200", I18n.T("panel.ahora"))

        this.ftSep := this._T("sm", K["borde"], K["borde"])
        this.ftA := this._T("sm", K["sub"], K["bg"], "+0x200 +0x4000")
        this.ftB := this._T("sm", K["sub"], K["bg"], "+0x200 +0x4000")
    }

    _NewRow() {
        K := ChecklistPanel.COL
        i := this.rows.Length + 1
        r := {}
        r.sep := this._T("sm", K["sepFila"], K["sepFila"])
        r.bg := this._T("sm", K["texto"], K["tabla"], "+0x100", "", true)
        r.boxO := this._T("sm", K["chkPend"], K["chkPend"], "+0x100")
        r.boxI := this._T("chk", K["texto"], K["bg"], "+0x100 Center +0x200")
        r.name := this._T("sm", K["texto"], K["tabla"], "+0x100 +0x200 +0x4000")
        r.prem := this._T("sm", K["texto"], K["tabla"], "+0x100 +0x200 +0x4000")
        r.pin := this._T("pin", K["oro"], K["tabla"], "+0x100 +0x200 Center", Chr(0x25C9))   ; ◉
        r.zona := this._T("sm", K["texto"], K["tabla"], "+0x100 +0x200 +0x4000")
        r.aqui := this._T("sm", K["texto"], K["tabla"], "+0x100 +0x200", " · " I18n.T("panel.filaAqui"))
        fn := ObjBindMethod(this, "_OnRowClick", i)
        for c in [r.bg, r.boxO, r.boxI, r.name, r.prem, r.pin, r.zona, r.aqui]
            c.OnEvent("Click", fn)
        this.rows.Push(r)
        return r
    }

    _NewTip() {
        K := ChecklistPanel.COL
        p := {}
        p.f := this._Frame(K["borde"])
        p.tag := this._T("smB", K["texto"], K["bg"], "Center +0x200")
        p.txt := this._T("tip", K["texto"], K["bg"])
        this.tips.Push(p)
        return p
    }

    ; Text sin prefijo &, oculto hasta colocarlo. fondo=true: al fondo del orden Z.
    ; Todos llevan WS_CLIPSIBLINGS: un control nunca pinta encima de los que están por encima de él.
    _T(fk, fg, bg, opts := "", text := "", fondo := false) {
        if !InStr(opts, "0x100")
            opts .= " -0x100"
        c := this.gui.Add("Text", "x0 y0 w1 h1 Hidden +0x80 +0x04000000 c" fg " Background" bg " " opts, text)
        SendMessage(0x30, this.fonts[fk], 0, c)
        this.st[c.Hwnd] := Map("fg", fg, "bg", bg, "fk", fk)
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
            nT := Min(this.vm.Has("ahora") ? this.vm["ahora"].Length : 0, ChecklistPanel.MAX_CONSEJOS)
            nR := this.items.Length
            H := this._Layout(nR, nT)
            hMax := this._S(this.altoMax)
            while (H > hMax && (nT > 0 || nR > 1)) {
                if (nT > 0)
                    nT--
                else
                    nR--
                H := this._Layout(nR, nT)
            }
            K := ChecklistPanel.COL
            W := this._S(this.ancho), b1 := this.bt
            this._Frm(this.frame, 0, 0, W, H, this.interactive ? K["oro"] : K["borde"])
            this._Frm(this.frame2, b1, b1, W - 2 * b1, H - 2 * b1, this.interactive ? K["oro"] : K["bg"])
            this.w := W, this.h := H
            this.gui.Move(, , this.w, this.h)
        } finally {
            if red {
                SendMessage(0x0B, 1, 0, this.gui)
                DllCall("RedrawWindow", "ptr", this.gui.Hwnd, "ptr", 0, "ptr", 0, "uint", 0x185)
            }
        }
    }

    _Layout(nRows, nTips) {
        K := ChecklistPanel.COL, vm := this.vm
        W := this._S(this.ancho), b1 := this.bt     ; b1 = grosor de borde (1 px a escala < 2)
        pad := this._S(8)
        bx := b1 + pad, cw := W - 2 * b1 - 2 * pad
        mS := this._Met("sm"), mB := this._Met("big"), mT := this._Met("tip")
        lnS := Max(this._S(15), mS.h)
        y := b1 + pad

        ; --- cabecera: título + botones
        bw := this._S(18), bh := this._S(16)
        xh := bx + cw - bw, xm := xh - this._S(4) - bw
        this._Put(this.cTitle, bx, y, xm - bx - this._S(4), bh, I18n.T("panel.titulo"))
        this._Frm(this.btnMoveF, xm, y, bw, bh)
        this._Put(this.btnMove, xm + b1, y + b1, bw - 2 * b1, bh - 2 * b1)
        this._Frm(this.btnHideF, xh, y, bw, bh)
        this._Put(this.btnHide, xh + b1, y + b1, bw - 2 * b1, bh - 2 * b1)
        y += bh + this._S(4)

        ; --- "Acto N · h/t" + personaje
        tot := this.items.Length, hechos := 0
        for it in this.items
            if it.Get("hecho", false)
                hechos++
        sA := ChecklistPanel._ActoTxt(vm.Get("actoVista", vm.Get("acto", ""))) " · "
        sB := hechos "/" tot
        lh := this._S(20)
        ty := y + (lh - mB.h) // 2
        wA := this._W(sA, "big"), wB := this._W(sB, "big") + 2
        this._Put(this.cActA, bx, ty, wA, mB.h, sA)
        this._Put(this.cActB, bx + wA, ty, wB, mB.h, sB)
        who := ChecklistPanel._Join([vm.Get("personaje", ""), I18n.T("panel.nv", vm.Get("nivel", "?")), I18n.T("panel.al", vm.Get("areaNivel", "?"))])
        wW := Max(this._S(10), Min(this._W(who, "sm") + 2, cw - wA - wB - this._S(6)))
        this._Put(this.cWho, bx + cw - wW, ty + mB.asc - mS.asc, wW, mS.h, who)
        y += lh + this._S(3)

        ; --- barra de progreso del acto
        ph := this._S(6)
        this._Frm(this.progF, bx, y, cw, ph)
        this._Bar(this.progFill, this.progRest, bx + b1, y + b1, cw - 2 * b1, ph - 2 * b1, tot ? hechos / tot : 0, K["oro"])
        y += ph + this._S(6)

        ; --- línea compacta: "Resist +10% frío, +10% rayo · Pasivas 6/8" + mini barra
        res := vm.Get("resist", "")
        res := (res = "" || res = "—") ? "—" : StrReplace(res, " · ", ", ")
        pas := vm.Get("pasivas", 0), pasM := vm.Get("pasivasMax", 0)
        sP := pas "/" pasM
        lbl1 := I18n.T("panel.resist") " ", lbl2 := " · " I18n.T("panel.pasivas") " "
        w1 := this._W(lbl1, "sm"), w3 := this._W(lbl2, "sm"), w4 := this._W(sP, "smB") + 1
        wR := Max(this._S(20), Min(this._W(res, "sm") + 1, cw - w1 - w3 - w4))   ; si no cabe: elipsis
        x := bx
        this._Put(this.stLbl1, x, y, w1, lnS, lbl1)
        this._Put(this.stRes, x + w1, y, wR, lnS, res, res = "—" ? K["sub"] : K["resist"])
        x += w1 + wR
        this._Put(this.stLbl2, x, y, w3, lnS, lbl2)
        this._Put(this.stPas, x + w3, y, w4, lnS, sP)
        x += w3 + w4 + this._S(6)
        if (pasM > 0 && bx + cw - x >= this._S(20)) {
            bh3 := Max(2, this._S(3))
            this._Bar(this.stFill, this.stRest, x, y + (lnS - bh3) // 2, bx + cw - x, bh3, pas / pasM, K["pasivas"])
        } else {
            this.stFill.Visible := false, this.stRest.Visible := false
        }
        y += lnS + this._S(6)

        ; --- tabla de recompensas
        hh := this._S(18), rh := this._S(18)
        tabH := b1 + hh + nRows * (rh + b1) + b1
        this._Frm(this.tabF, bx, y, cw, tabH)
        ix := bx + b1, iw := cw - 2 * b1
        kW := this._S(18), rest := iw - kW
        p5 := this._S(4), gapP := this._S(5)
        cols := this._Cols(rest, nRows, p5, gapP)
        nW := cols[1], pW := cols[2], zW := cols[3]
        dos := (pW = 0)          ; sin sitio para 3 columnas: Recompensa (con el premio detrás) | Zona
        colX := [ix + kW, ix + kW + nW, ix + kW + nW + pW]
        colW := [nW, pW, zW]
        hy := y + b1
        this._Put(this.hdrBg, ix, hy, iw, hh)
        hdrs := [I18n.T("panel.colRecompensa"), I18n.T("panel.colPremio"), I18n.T("panel.colZona")]
        loop 3 {
            if (dos && A_Index = 2) {
                this.hdrSep[2].Visible := false, this.hdrTxt[2].Visible := false
                continue
            }
            this._Put(this.hdrSep[A_Index], colX[A_Index], hy, b1, hh)
            this._Put(this.hdrTxt[A_Index], colX[A_Index] + b1 + p5, hy, colW[A_Index] - b1 - 2 * p5, hh, hdrs[A_Index])
        }
        ry := hy + hh
        this.rowItem := []
        aquiIt := ""
        cb := this._S(11)
        sAq := " · " I18n.T("panel.filaAqui")
        loop nRows {
            it := this.items[A_Index]
            r := (A_Index <= this.rows.Length) ? this.rows[A_Index] : this._NewRow()
            this._Put(r.sep, ix, ry, iw, b1)
            ry += b1
            hecho := it.Get("hecho", false)
            aqui := it.Get("aqui", false) && !hecho
            imp := it.Get("importante", false)
            if (aqui && aquiIt = "")
                aquiIt := it
            bg := aqui ? K["aquiBg"] : K["tabla"]
            fg := hecho ? K["hecho"] : aqui ? K["aquiFg"] : K["texto"]
            this._Put(r.bg, ix, ry, iw, rh, , , bg)
            cx := ix + p5, cy := ry + (rh - cb) // 2
            this._Put(r.boxO, cx, cy, cb, cb, , , hecho ? K["chkHechoBorde"] : aqui ? K["oro"] : K["chkPend"])
            this._Put(r.boxI, cx + b1, cy + b1, cb - 2 * b1, cb - 2 * b1, hecho ? Chr(0x2713) : "", K["texto"], hecho ? K["chkHechoBg"] : K["bg"])
            pfg := hecho ? K["hecho"] : aqui ? K["aquiFg"] : imp ? K["vigila"] : K["texto"]
            nom := it.Get("nombre", ""), prem := it.Get("premio", "")
            if dos {
                ; el premio va entero justo detrás del nombre; si no cabe, se corta el nombre
                av := nW - 2 * p5
                wP := (prem = "") ? 0 : Min(this._W(prem, "sm") + 1, av * 3 // 5)
                g := (prem = "") ? 0 : gapP
                wN := Max(1, Min(this._W(nom, "sm") + 1, av - wP - g))
                this._Put(r.name, colX[1] + p5, ry, wN, rh, nom, fg, bg)
                if wP
                    this._Put(r.prem, colX[1] + p5 + wN + g, ry, wP, rh, prem, pfg, bg)
                else
                    r.prem.Visible := false
            } else {
                this._Put(r.name, colX[1] + p5, ry, nW - 2 * p5, rh, nom, fg, bg)
                this._Put(r.prem, colX[2] + p5, ry, pW - 2 * p5, rh, prem, pfg, bg)
            }
            zx := colX[3] + p5, zAnch := zW - 2 * p5, zona := it.Get("zona", "")
            if aqui {
                ; la fila ya va resaltada: primero sobra " · AQUÍ", luego el icono, luego elipsis
                pinW := this._S(13)
                wAq := this._W(sAq, "sm") + 1
                wZ := this._W(zona, "sm") + 1
                if (wZ + pinW + wAq > zAnch)
                    wAq := 0
                if (wZ + pinW > zAnch)
                    pinW := 0
                if pinW
                    this._Put(r.pin, zx, ry, this._S(10), rh, , , bg)
                else
                    r.pin.Visible := false
                wz := Max(4, Min(wZ, zAnch - pinW - wAq))
                this._Put(r.zona, zx + pinW, ry, wz, rh, zona, fg, bg)
                if wAq
                    this._Put(r.aqui, zx + pinW + wz, ry, wAq, rh, sAq, fg, bg)
                else
                    r.aqui.Visible := false
            } else {
                r.pin.Visible := false, r.aqui.Visible := false
                this._Put(r.zona, zx, ry, zAnch, rh, zona, fg, bg)
            }
            this.rowItem.Push(A_Index)
            ry += rh
        }
        loop this.rows.Length - nRows {
            r := this.rows[nRows + A_Index]
            for c in [r.sep, r.bg, r.boxO, r.boxI, r.name, r.prem, r.pin, r.zona, r.aqui]
                c.Visible := false
        }
        y += tabH

        ; --- "Aquí: ..."
        if (aquiIt != "") {
            y += this._S(5)
            sQ := I18n.T("panel.aqui")
            wQ := this._W(sQ, "smB") + this._S(4)
            acc := aquiIt.Get("accion", "")
            if (acc = "")
                acc := aquiIt.Get("nombre", "") (aquiIt.Get("premio", "") != "" ? " (" aquiIt["premio"] ")" : "")
            this._Put(this.aquiA, bx, y, wQ, lnS, sQ)
            this._Put(this.aquiB, bx + wQ, y, cw - wQ, lnS, acc)
            y += lnS
        } else {
            this.aquiA.Visible := false, this.aquiB.Visible := false
        }

        ; --- AHORA (máx. 3 consejos de 2 líneas)
        if (nTips > 0) {
            y += this._S(7)
            this._Put(this.ahSep, bx, y, cw, b1)
            y += b1 + this._S(5)
            this._Put(this.ahTitle, bx, y, cw, lnS, I18n.T("panel.ahora"))
            y += lnS
            th := this._S(15)
            loop nTips {
                t := vm["ahora"][A_Index]
                y += (A_Index = 1) ? this._S(3) : this._S(5)
                p := (A_Index <= this.tips.Length) ? this.tips[A_Index] : this._NewTip()
                spec := ChecklistPanel._TagSpec(t)
                tw := this._W(spec[1], "smB") + this._S(6) + 2 * b1
                this._Frm(p.f, bx, y, tw, th, spec[3])
                this._Put(p.tag, bx + b1, y + b1, tw - 2 * b1, th - 2 * b1, spec[1], spec[2])
                txW := cw - tw - this._S(5)
                fit := this._Fit(t.Get("texto", ""), "tip", txW, 2)
                tyy := y + (th - mT.h) // 2
                this._Put(p.txt, bx + tw + this._S(5), tyy, txW, fit[2] * mT.h, fit[1])
                y := Max(y + th, tyy + fit[2] * mT.h)
            }
        } else {
            this.ahSep.Visible := false, this.ahTitle.Visible := false
        }
        loop this.tips.Length - nTips {
            p := this.tips[nTips + A_Index]
            for c in p.f
                c.Visible := false
            p.tag.Visible := false, p.txt.Visible := false
        }

        ; --- pie de estado
        y += this._S(6)
        this._Put(this.ftSep, bx, y, cw, b1)
        y += b1 + this._S(5)
        parts := [I18n.T("panel.muertes", vm.Get("muertes", 0))]
        if vm.Has("penalizacion")
            parts.Push(I18n.T("panel.penalizacion", ChecklistPanel._Signed(vm["penalizacion"])))
        if (vm.Get("gemaSig", "") != "")
            parts.Push(I18n.T("panel.gema", vm["gemaSig"], vm.Get("gemaNivel", "?")))
        fA := ChecklistPanel._Join(parts)
        enB := vm.Get("enBanda", true)
        fB := vm.Has("difNivel") ? " · " I18n.T("panel.difNivel", ChecklistPanel._Signed(vm["difNivel"]))
            . (enB ? "" : " · " I18n.T("panel.fueraBanda")) : ""
        wFA := Min(this._W(fA, "sm") + 1, cw)
        this._Put(this.ftA, bx, y, wFA, lnS, fA)
        if (fB = "") {
            this.ftB.Visible := false
        } else if (wFA + this._W(fB, "sm") + 1 <= cw) {
            this._Put(this.ftB, bx + wFA, y, cw - wFA, lnS, fB, enB ? K["sub"] : K["vigila"])
        } else {                       ; no cabe: el aviso de nivel pasa a una segunda línea
            y += lnS
            fB := LTrim(fB, " ·")
            this._Put(this.ftB, bx, y, cw, lnS, fB, enB ? K["sub"] : K["vigila"])
        }
        y += lnS

        return y + pad + b1
    }

    ; Anchos de las columnas -> [Recompensa, Premio, Zona]. Si caben las tres (lo que
    ; necesita cada una), proporción de la maqueta (123:72:109) cediendo el sobrante.
    ; Si no, Premio = 0: dos columnas, Recompensa (nombre + premio detrás) | Zona (58:42).
    _Cols(rest, nRows, p5, gapP) {
        need := [0, 0, 0], need2 := 0
        extraAq := this._S(13)          ; icono de "aquí" (el texto " · AQUÍ" es prescindible)
        loop nRows {
            it := this.items[A_Index]
            wn := this._W(it.Get("nombre", ""), "sm"), wp := this._W(it.Get("premio", ""), "sm")
            need[1] := Max(need[1], wn)
            need[2] := Max(need[2], wp)
            need2 := Max(need2, wn + (wp ? gapP + wp : 0))
            z := this._W(it.Get("zona", ""), "sm")
            if (it.Get("aqui", false) && !it.Get("hecho", false))
                z += extraAq
            need[3] := Max(need[3], z)
        }
        loop 3
            need[A_Index] += 2 * p5 + 2
        if (need[1] + need[2] + need[3] <= rest)
            return ChecklistPanel._Repartir(rest, need, [123, 72, 109])
        w := ChecklistPanel._Repartir(rest, [need2 + 2 * p5 + 2, need[3]], [58, 42])
        return [w[1], 0, w[2]]
    }

    ; reparte rest entre columnas: cada una recibe lo que necesita hasta su parte
    ; proporcional; el sobrante de las que necesitan menos va a las que no caben,
    ; y lo que quede se reparte en proporción
    static _Repartir(rest, need, prop) {
        n := need.Length, tp := 0
        for v in prop
            tp += v
        def := [], acc := 0
        loop n {
            d := (A_Index = n) ? rest - acc : Round(rest * prop[A_Index] / tp)
            def.Push(d), acc += d
        }
        w := [], sobra := 0, falta := 0
        loop n {
            w.Push(Min(need[A_Index], def[A_Index]))
            sobra += def[A_Index] - w[A_Index]
            falta += need[A_Index] - w[A_Index]
        }
        if (falta > 0) {
            dar := Min(sobra, falta)
            loop n
                w[A_Index] += Floor(dar * (need[A_Index] - w[A_Index]) / falta)
        }
        libre := rest
        for v in w
            libre -= v
        acc := 0
        loop n {
            e := (A_Index = n) ? libre - acc : Floor(libre * prop[A_Index] / tp)
            w[A_Index] += e, acc += e
        }
        return w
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
        c.Visible := true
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
        else
            fill.Visible := false
        if (w - fw > 0)
            this._Put(rest, x + fw, y, w - fw, h)
        else
            rest.Visible := false
    }

    _MkFonts() {
        c := this.caras, f := Map()
        f["sm"]   := this._MkFont(11, 400, c["reg"])
        f["smB"]  := this._MkFont(11, 600, c["semi"])
        f["big"]  := this._MkFont(16, 600, c["semi"])
        f["tip"]  := this._MkFont(12, 400, c["reg"])
        f["chk"]  := this._MkFont(10, 700, c["sym"])
        f["ico"]  := this._MkFont(10, 400, c["sym"])
        f["pin"]  := this._MkFont(9, 400, c["sym"])
        return f
    }

    ; escala válida (número entre 0.5 y 4; si no, 1.0)
    static _Escala(f) {
        if (f is String)
            f := Trim(StrReplace(f, ",", "."))
        return (IsNumber(f) && f > 0) ? Max(0.5, Min(4.0, f + 0)) : 1.0
    }

    ; tamaño de fuente redondeado hacia abajo: a escala no entera el texto nunca crece
    ; más que los anchos (que se redondean), así que lo que cabe a 1.0 cabe a f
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

    ; líneas que ocupa text con ajuste de palabra en ancho w (mismas banderas que un Text)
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

    static _TagSpec(t) {
        tags := ChecklistPanel.TAGS        ; ojo: en AHK "T" y "t" son la misma variable
        tipo := StrUpper(t.Get("tipo", "INFO"))
        if !tags.Has(tipo)
            tipo := "INFO"
        s := tags[tipo]
        if t.Get("usuario", false) {
            n := ChecklistPanel.TAG_NOTA
            return [I18n.T(n[1]), n[2], n[3]]
        }
        if t.Get("importante", false)
            return [I18n.T(s[1]), ChecklistPanel.TAG_IMP[1], ChecklistPanel.TAG_IMP[2]]
        return [I18n.T(s[1]), s[2], s[3]]
    }

    static _ActoTxt(a) {
        a := String(a)
        if RegExMatch(a, "i)^I(\d)$", &m)
            return I18n.T("panel.interludio", m[1])
        if (a = "E")
            return I18n.T("panel.endgame")
        if (a = "H")
            return I18n.T("panel.escondite")
        return (a = "") ? I18n.T("panel.actoDesconocido") : I18n.T("panel.acto", a)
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
    _OnRowClick(i, *) {
        if (!this.interactive || i > this.rowItem.Length)
            return
        it := this.items[this.rowItem[i]]
        it["hecho"] := !it.Get("hecho", false)
        this._Render()
        if this.OnItemToggle
            this.OnItemToggle.Call(it.Get("id", ""), it["hecho"])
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
