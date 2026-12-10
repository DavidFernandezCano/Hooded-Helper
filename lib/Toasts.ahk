#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\I18n.ahk
; =============================================================================
; Toasts.ahk — avisos emergentes (maqueta E · Avisos.dc.html) de PoE2 Consejero
;
; Cada aviso es su propia ventana overlay: siempre encima, sin barra, sin botón
; en la barra de tareas, NOACTIVATE (nunca roba el foco al juego) y
; click-through. Se apilan hacia abajo desde (x, y), el más antiguo arriba, y
; se recolocan cuando se cierra uno. Barra de tiempo restante que se vacía.
;
; Uso:
;   ts := Toasts(Map("x", 900, "y", 120, "ancho", 340, "opacidad", 224,
;                    "maxVisibles", 3, "duracionMs", 8000, "duracionImportanteMs", 15000))
;   ts.Push(Map("tipo", "zona", "titulo", "Has entrado en Deshar",
;               "cabecera", "ZONA · ACTO 2 · NV ÁREA 28",
;               "lineas", [Map("tipo", "HAZ", "texto", "Entrega la Final Letter a Shambrin: +2 pasivas.")]))
;   ts.ReShowLast(3), ts.ClearAll(), ts.History()
;
; Aviso (Map): tipo "zona"|"nivel"|"importante"|"muerte"|"info", titulo, cabecera
;   (opcional, si falta se pone una por tipo), lineas: Array de Map(tipo, texto)
;   con tipo HAZ|COMPRA|VIGILA|INFO ("" = sin etiqueta). Opcional en cada línea:
;   "usuario" true (nota de mis_notas.txt, morado) e "importante" true (rojo).
;   Opcional en el aviso: "duracionMs" (sustituye a la de la configuración).
;   En el texto, **así** resalta un trozo (color del aviso, seminegrita). En los
;   avisos "importante" sin ** se resalta solo lo que va tras el último ": " si es
;   corto (p. ej. "...Spires of Deshar: +10% rayo.").
;   En los avisos "importante" las líneas no llevan etiqueta (la cabecera ya
;   dice el tipo, como en la maqueta). Máximo 4 líneas por aviso.
;
; cfg opcional además del contrato: "escala" (1.0, DPI × tamaño de letra) multiplica
; todas las medidas en px: fuentes, ancho, márgenes, icono, etiquetas, barra de tiempo
; y separación (ancho y separacion se dan a escala 1: 340 → 680 px a 2.0). Los
; bordes finos miden Floor(escala) px. x, y siguen en px de pantalla.
; "separacion" (8) px entre avisos.
; SetScale(f) cambia la escala al momento: rehace los avisos visibles (mismo tiempo
; restante) y los siguientes salen ya a la nueva escala.
; Extras: SetOrigin(x, y), SetOpacity(n), Count(), Hwnds(), AnchoPx(), GetScale().
; Medidas en px reales (ventanas -DPIScale y fuentes creadas por altura en px).
; Idioma: las cabeceras por tipo, las etiquetas de línea (HAZ → DO...) y el reloj ("8 s") salen de
; I18n.T("toast.*"/"etq.*") (lang\es_panel.ini, lang\en_panel.ini) al construir cada aviso; los tipos
; siguen siendo HAZ|COMPRA|VIGILA|INFO. SetLang(lang) cambia el idioma y rehace los avisos visibles.
; =============================================================================

class Toasts {
    ; Color de acento por tipo de aviso (borde izquierdo, icono, cabecera, barra)
    static COLOR := Map("zona", "e0b56a", "nivel", "9fb4c8", "importante", "ff7a6b",
        "muerte", "f0a35e", "info", "9fb4c8")
    ; Cabecera por defecto de cada tipo: clave I18n (toast.cab.<tipo>)
    static CABECERA := Map("zona", "toast.cab.zona", "nivel", "toast.cab.nivel", "importante", "toast.cab.importante",
        "muerte", "toast.cab.muerte", "info", "toast.cab.info")
    ; Etiqueta de línea -> [color del texto, color del borde]
    static ETIQUETA := Map("HAZ", ["e8e6e3", "5a5a60"], "COMPRA", ["7cc47f", "3f6641"],
        "VIGILA", ["f0a35e", "6b4a2c"], "INFO", ["9fb4c8", "4a5866"])
    static C_FONDO := "101012", C_BORDE := "2c2c30", C_TEXTO := "e8e6e3", C_TENUE := "8f8a84"
    static C_PISTA := "26262a", C_IMP := "ff7a6b", C_IMP_BORDE := "7a3a33"
    static C_NOTA := "c9a8ff", C_NOTA_BORDE := "5c4d75"
    static MAX_LINEAS := 4, MAX_HISTORIA := 20, DUP_MS := 5000, TICK_MS := 100

    static _fuentes := Map()
    static _hayFuente := Map()

    __New(cfg := Map()) {
        get := (k, d) => (cfg is Map && cfg.Has(k) && cfg[k] != "") ? cfg[k] : d
        this.escala := Toasts._Escala(get("escala", 1.0))
        this.x := Round(get("x", 900) + 0)
        this.y := Round(get("y", 120) + 0)
        this.ancho := get("ancho", 340) + 0
        this.opacidad := Max(30, Min(255, Round(get("opacidad", 224) + 0)))
        this.maxVisibles := Max(1, Round(get("maxVisibles", 3) + 0))
        this.duracionMs := Max(500, Round(get("duracionMs", 8000) + 0))
        this.duracionImportanteMs := Max(500, Round(get("duracionImportanteMs", 15000) + 0))
        this.separacion := get("separacion", 8) + 0
        this._vis := []          ; avisos visibles, del más antiguo al más nuevo
        this._hist := []         ; últimos 20 avisos recibidos (copias)
        this._ultClave := ""
        this._ultTick := 0
        this._sigId := 0
        this._timer := ObjBindMethod(this, "_Tick")
        this._timerOn := false
    }

    ; --- API pública --------------------------------------------------------

    ; Muestra un aviso. Devuelve su id (>0), o 0 si se descarta (duplicado o inválido).
    Push(t) {
        if !(t is Map)
            return 0
        clave := Toasts._Clave(t)
        if (clave = this._ultClave && A_TickCount - this._ultTick < Toasts.DUP_MS)
            return 0
        this._ultClave := clave
        this._ultTick := A_TickCount
        copia := Toasts._Copia(t)
        this._hist.Push(copia)
        while (this._hist.Length > Toasts.MAX_HISTORIA)
            this._hist.RemoveAt(1)
        return this._Mostrar(copia)
    }

    ; Vuelve a mostrar los últimos n avisos del historial (con su duración completa).
    ReShowLast(n := 3) {
        n := Min(Max(0, Round(n)), this._hist.Length, this.maxVisibles)
        this.ClearAll()
        ids := []
        Loop n
            ids.Push(this._Mostrar(this._hist[this._hist.Length - n + A_Index]))
        return ids
    }

    ClearAll() {
        for _, a in this._vis
            try a.gui.Destroy()
        this._vis := []
        this._PararTimer()
    }

    ; Últimos 20 avisos (del más antiguo al más nuevo). Cada uno es una copia del
    ; Map recibido más "hora" (A_Now).
    History() {
        r := []
        for _, h in this._hist
            r.Push(h)
        return r
    }

    Count() => this._vis.Length

    Hwnds() {
        r := []
        for _, a in this._vis
            r.Push(a.hwnd)
        return r
    }

    SetOrigin(x, y) {
        this.x := Round(x), this.y := Round(y)
        this._Recolocar()
    }

    SetOpacity(n) {
        this.opacidad := Max(30, Min(255, Round(n)))
        for _, a in this._vis
            try WinSetTransparent(this.opacidad, a.hwnd)
    }

    ; Cambia la escala (1.0 = 100 %). Los avisos visibles se rehacen a la nueva
    ; escala conservando su id, su orden y el tiempo que les queda.
    SetScale(f) {
        f := Toasts._Escala(f)
        if (f = this.escala)
            return
        this.escala := f
        prev := A_IsCritical
        Critical("On")                             ; que _Tick no cierre avisos a medio rehacer
        try this._Reescalar()
        finally Critical(prev)
    }

    _Reescalar() {
        nuevos := []
        for _, v in this._vis {
            a := this._Construir(v.t)
            this._sigId -= 1                       ; _Construir no consume id aquí
            a.id := v.id, a.dur := v.dur, a.expira := v.expira
            a.x := "", a.y := ""
            nuevos.Push([v, a])
        }
        y := this.y
        this._vis := []
        for _, par in nuevos {
            v := par[1], a := par[2]
            a.x := this.x, a.y := y
            this._vis.Push(a)
            a.gui.Show(Format("NoActivate x{} y{} w{} h{}", a.x, a.y, a.w, a.h))
            try WinSetTransparent(this.opacidad, a.hwnd)
            try WinSetExStyle("+0x20", a.hwnd)
            try v.gui.Destroy()
            y += a.h + this._S(this.separacion)
        }
        this._Tick()                               ; barra y segundos al día
    }

    GetScale() => this.escala

    ; Idioma de los textos propios ("es" | "en"; "" = el activo de I18n): rehace los avisos visibles
    ; (mismo id, orden y tiempo restante); los siguientes ya salen en ese idioma.
    SetLang(lang := "") {
        if (lang != "")
            I18n.SetLang(lang)
        if this._vis.Length {
            prev := A_IsCritical
            Critical("On")
            try this._Reescalar()
            finally Critical(prev)
        }
        return I18n.Lang
    }

    ; Ancho real de cada aviso en px de pantalla (ancho × escala).
    AnchoPx() => this._S(this.ancho)

    ; --- interno ------------------------------------------------------------

    _Mostrar(t) {
        while (this._vis.Length >= this.maxVisibles)
            this._Cerrar(this._Victima(), false)
        this._Recolocar()
        a := this._Construir(t)
        ; posición: debajo del último visible
        y := this.y
        for _, v in this._vis
            y += v.h + this._S(this.separacion)
        a.x := this.x, a.y := y
        this._vis.Push(a)
        a.gui.Show(Format("NoActivate x{} y{} w{} h{}", a.x, a.y, a.w, a.h))
        WinSetTransparent(this.opacidad, a.hwnd)
        WinSetExStyle("+0x20", a.hwnd)            ; WS_EX_TRANSPARENT: click-through
        if !this._timerOn {
            SetTimer(this._timer, Toasts.TICK_MS)
            this._timerOn := true
        }
        return a.id
    }

    ; Al superar maxVisibles se cierra el más antiguo que no sea importante.
    _Victima() {
        for _, a in this._vis
            if (a.tipo != "importante")
                return a
        return this._vis[1]
    }

    _Cerrar(a, recolocar := true) {
        for i, v in this._vis
            if (v.id = a.id) {
                this._vis.RemoveAt(i)
                break
            }
        try a.gui.Destroy()
        if recolocar
            this._Recolocar()
        if !this._vis.Length
            this._PararTimer()
    }

    _Recolocar() {
        y := this.y
        for _, a in this._vis {
            if (a.x != this.x || a.y != y) {
                a.x := this.x, a.y := y
                ; SWP_NOSIZE|SWP_NOZORDER|SWP_NOACTIVATE
                DllCall("SetWindowPos", "ptr", a.hwnd, "ptr", 0, "int", a.x, "int", a.y,
                    "int", 0, "int", 0, "uint", 0x0001 | 0x0004 | 0x0010)
            }
            y += a.h + this._S(this.separacion)
        }
    }

    ; Barra de tiempo: v = 0..1000 (fracción restante)
    _Barra(a, v) {
        fw := Round(a.barW * v / 1000)
        if (fw = a.fw)
            return
        a.fw := fw
        try {
            ; SWP_NOZORDER|SWP_NOACTIVATE (+SWP_HIDEWINDOW/SHOWWINDOW si queda vacío)
            DllCall("SetWindowPos", "ptr", a.barra.Hwnd, "ptr", 0, "int", a.barX, "int", a.barY,
                "int", Max(1, fw), "int", a.barH, "uint", 0x0004 | 0x0010 | (fw > 0 ? 0x40 : 0x80))
            DllCall("SetWindowPos", "ptr", a.pista.Hwnd, "ptr", 0, "int", a.barX + fw, "int", a.barY,
                "int", Max(1, a.barW - fw), "int", a.barH, "uint", 0x0004 | 0x0010 | (fw < a.barW ? 0x40 : 0x80))
        }
    }

    _PararTimer() {
        if this._timerOn {
            SetTimer(this._timer, 0)
            this._timerOn := false
        }
    }

    _Tick() {
        ahora := A_TickCount
        caducados := []
        for _, a in this._vis {
            resta := a.expira - ahora
            if (resta <= 0) {
                caducados.Push(a)
                continue
            }
            v := Round(resta * 1000 / a.dur)
            if (v != a.pv) {
                a.pv := v
                this._Barra(a, v)
            }
            s := Ceil(resta / 1000)
            if (s != a.ps) {
                a.ps := s
                try a.reloj.Value := I18n.T("toast.segundos", s)
            }
        }
        for _, a in caducados
            this._Cerrar(a, false)
        if caducados.Length
            this._Recolocar()
    }

    _S(px) => Round(px * this.escala)

    _B() => Max(1, Floor(this.escala))            ; grosor de los bordes finos

    ; tamaño de fuente a escala, redondeado hacia abajo (el texto nunca crece más
    ; que los anchos, así que lo que cabe a 1.0 cabe a cualquier escala)
    _F(px) => Max(1, Floor(px * this.escala + 0.01))

    ; escala válida (número entre 0.5 y 4; si no, 1.0)
    static _Escala(f) {
        if (f is String)
            f := Trim(StrReplace(f, ",", "."))
        return (IsNumber(f) && f > 0) ? Max(0.5, Min(4.0, f + 0)) : 1.0
    }

    _Construir(t) {
        tipo := StrLower(Toasts._Str(t, "tipo", "info"))
        if !Toasts.COLOR.Has(tipo)
            tipo := "info"
        imp := (tipo = "importante")
        col := Toasts.COLOR[tipo]
        lineas := (t.Has("lineas") && t["lineas"] is Array) ? t["lineas"] : []
        dur := t.Has("duracionMs") && IsNumber(t["duracionMs"]) ? Max(300, Round(t["duracionMs"]))
            : (imp ? this.duracionImportanteMs : this.duracionMs)

        S := this._S.Bind(this)
        W := S(this.ancho)
        bL := Max(1, S(3)), b := this._B()             ; borde izquierdo de color y bordes finos
        padT := S(9), padL := S(12), padR := S(12), padB := S(12)
        icoW := S(22)
        colX := bL + padL + icoW + S(10)
        colW := W - b - padR - colX

        this._sigId += 1
        a := {id: this._sigId, tipo: tipo, dur: dur, expira: A_TickCount + dur, pv: 1000, ps: 0,
              titulo: Toasts._Str(t, "titulo", ""), x: "", y: "", t: t}
        g := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000 -DPIScale", "PoE2Consejero aviso")
        g.BackColor := Toasts.C_FONDO
        g.MarginX := 0, g.MarginY := 0
        a.gui := g, a.hwnd := g.Hwnd

        fCab := Toasts._Fuente(this._F(12), imp ? 600 : 400)
        fTit := Toasts._Fuente(this._F(15), 600)
        fTxt := Toasts._Fuente(this._F(13), 400)
        fTxtB := Toasts._Fuente(this._F(13), 600)
        fEtq := Toasts._Fuente(this._F(12), 600)

        ; icono
        ico := Toasts._Icono(tipo)
        this._Txt(g, bL + padL, b + padT + S(1), icoW, icoW, ico[1], col,
            Toasts._Fuente(this._F(ico[3]), 400, ico[2]), "Center")

        ; cabecera: texto a la izquierda, segundos restantes a la derecha
        y := b + padT
        cab := Toasts._Str(t, "cabecera", "")
        if (cab = "") {
            cab := I18n.T(Toasts.CABECERA[tipo])
            if (imp && lineas.Length && lineas[1] is Map && Toasts._Str(lineas[1], "tipo", "") != "")
                cab .= " · " Toasts._TxtEtiqueta(Toasts._Str(lineas[1], "tipo", ""))
        }
        fRel := Toasts._Fuente(this._F(12), 400)
        relW := Toasts._Medir(fRel, I18n.T("toast.segundos", 88)) + 2
        a.ps := Ceil(dur / 1000)
        a.reloj := this._Txt(g, colX + colW - relW, y, relW, S(16), I18n.T("toast.segundos", a.ps), Toasts.C_TENUE, fRel, "Right")
        this._Txt(g, colX, y, colW - relW - S(6), S(16), cab, col, fCab, "+0x4000")   ; SS_ENDELLIPSIS
        y += S(16)

        ; título
        if (a.titulo != "")
            y := this._Fluir(g, [{t: a.titulo, c: imp ? Toasts.C_IMP : Toasts.C_TEXTO, f: fTit}],
                colX, colW, y, S(20), 0)

        ; líneas
        for i, ln in lineas {
            if (i > Toasts.MAX_LINEAS)
                break
            if (ln is Map) {
                lt := StrUpper(Toasts._Str(ln, "tipo", ""))
                texto := Toasts._Str(ln, "texto", "")
                usuario := ln.Has("usuario") && ln["usuario"]
                lnImp := ln.Has("importante") && ln["importante"]
            } else {
                lt := "", texto := String(ln), usuario := false, lnImp := false
            }
            y += S(3)
            lh := S(18)
            x0 := 0
            if (!imp && lt != "") {
                ec := Toasts.ETIQUETA.Has(lt) ? Toasts.ETIQUETA[lt] : Toasts.ETIQUETA["INFO"]
                if usuario
                    ec := [Toasts.C_NOTA, Toasts.C_NOTA_BORDE]
                if lnImp
                    ec := [Toasts.C_IMP, Toasts.C_IMP_BORDE]
                x0 := this._Etiqueta(g, colX, y, lh, Toasts._TxtEtiqueta(lt), ec[1], ec[2], fEtq) + S(5)
            }
            base := usuario ? Toasts.C_NOTA : Toasts.C_TEXTO
            resalte := imp ? Toasts.C_IMP : (lnImp ? Toasts.C_IMP : col)
            runs := Toasts._Trozos(texto, base, resalte, fTxt, fTxtB, imp)
            y := this._Fluir(g, runs, colX, colW, y, lh, x0)
        }

        H := Max(y, b + padT + S(1) + icoW) + padB + b
        a.w := W, a.h := H

        ; bordes (controles sin solapes)
        cb := imp ? Toasts.C_IMP : Toasts.C_BORDE
        this._Caja(g, 0, 0, W, b, cb)                  ; arriba
        this._Caja(g, 0, H - b, W, b, cb)              ; abajo
        this._Caja(g, W - b, 0, b, H, cb)              ; derecha
        this._Caja(g, 0, 0, bL, H, col)                ; izquierda (color del tipo)

        ; barra de tiempo restante (se vacía), pegada al borde inferior: dos Text
        ; contiguos (relleno de color + pista) que se redimensionan, sin solaparse,
        ; para que se vea igual con o sin temas visuales (Progress ignora los
        ; colores en algunos sistemas).
        bh := Max(2, S(3))
        a.barX := bL, a.barW := W - bL - b, a.barY := H - b - bh, a.barH := bh, a.fw := a.barW
        a.barra := this._Caja(g, a.barX, a.barY, a.barW, bh, col)
        a.pista := this._Caja(g, a.barX + a.barW, a.barY, 1, bh, Toasts.C_PISTA)
        a.pista.Visible := false
        return a
    }

    ; Etiqueta con borde de 1 px (4 tiras + texto). Devuelve su ancho.
    _Etiqueta(g, x, y, lh, txt, cTxt, cBorde, fuente) {
        S := this._S.Bind(this)
        b := this._B()
        w := Toasts._Medir(fuente, txt) + 2 * S(3) + 2 * b
        h := Min(lh, S(16))
        y := y + (lh - h) // 2
        this._Caja(g, x, y, w, b, cBorde)
        this._Caja(g, x, y + h - b, w, b, cBorde)
        this._Caja(g, x, y + b, b, h - 2 * b, cBorde)
        this._Caja(g, x + w - b, y + b, b, h - 2 * b, cBorde)
        this._Txt(g, x + b, y + b, w - 2 * b, h - 2 * b, txt, cTxt, fuente, "Center")
        return w
    }

    ; Texto con ajuste de línea y trozos de distinto color/fuente en la misma línea.
    ; runs: Array de {t, c, f}. Empieza en x0 (relativo a colX). Devuelve la y final.
    _Fluir(g, runs, colX, colW, y, lh, x0) {
        x := x0
        for _, r in runs {
            seg := "", segX := x
            pos := 1
            while RegExMatch(r.t, "\s*\S+\s*", &m, pos) {
                pos := m.Pos + m.Len
                w := m[0]
                if (seg = "" && segX = 0)
                    w := LTrim(w)                        ; sin espacios al principio de línea
                cand := seg . w
                if (segX + Toasts._Medir(r.f, RTrim(cand)) > colW && !(seg = "" && segX = 0)) {
                    if (seg != "")
                        this._Txt(g, colX + segX, y, Toasts._Medir(r.f, RTrim(seg)) + 2, lh, RTrim(seg), r.c, r.f)
                    y += lh
                    segX := 0
                    seg := LTrim(w)
                } else {
                    seg := cand
                }
            }
            if (seg != "") {
                if (RTrim(seg) != "")
                    this._Txt(g, colX + segX, y, Toasts._Medir(r.f, RTrim(seg)) + 2, lh, RTrim(seg), r.c, r.f)
                x := segX + Toasts._Medir(r.f, seg)
            } else {
                x := segX
            }
        }
        return y + lh
    }

    _Txt(g, x, y, w, h, txt, color, fuente, opts := "") {
        c := g.Add("Text", Format("x{} y{} w{} h{} c{} Background{} +0x200 +0x80 {}",
            x, y, Max(1, w), Max(1, h), color, Toasts.C_FONDO, opts), txt)
        DllCall("SendMessageW", "ptr", c.Hwnd, "uint", 0x30, "ptr", fuente, "ptr", 0)   ; WM_SETFONT
        return c
    }

    _Caja(g, x, y, w, h, color) {
        return g.Add("Text", Format("x{} y{} w{} h{} Background{}", x, y, Max(1, w), Max(1, h), color))
    }

    ; [carácter, fuente, tamaño px]. Iconos de trazo de Segoe Fluent Icons / MDL2 Assets
    ; (Windows 10/11); si no están, símbolos de Segoe UI Symbol.
    static _Icono(tipo) {
        mdl := Toasts._TieneFuente("Segoe Fluent Icons") ? "Segoe Fluent Icons"
            : Toasts._TieneFuente("Segoe MDL2 Assets") ? "Segoe MDL2 Assets" : ""
        if (mdl != "") {
            switch tipo {
                case "zona": return [Chr(0xE707), mdl, 19]           ; MapPin
                case "nivel": return [Chr(0xE74A), mdl, 19]          ; Up
                case "importante": return [Chr(0xE7BA), mdl, 19]     ; Warning
                case "info": return [Chr(0xE946), mdl, 19]           ; Info
            }
        }
        switch tipo {
            case "zona": return [Chr(0x2691), "Segoe UI Symbol", 19]     ; ⚑
            case "nivel": return [Chr(0x2B06), "Segoe UI Symbol", 19]    ; ⬆
            case "importante": return [Chr(0x26A0), "Segoe UI Symbol", 19] ; ⚠
            case "muerte": return [Chr(0x2620), "Segoe UI Symbol", 20]   ; ☠
        }
        return [Chr(0x2139), "Segoe UI Symbol", 19]                      ; ℹ
    }

    static _TieneFuente(nombre) {
        if Toasts._hayFuente.Has(nombre)
            return Toasts._hayFuente[nombre]
        ok := false
        for _, raiz in ["HKLM", "HKCU"] {
            try {
                RegRead(raiz "\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts", nombre " (TrueType)")
                ok := true
                break
            }
        }
        Toasts._hayFuente[nombre] := ok
        return ok
    }

    ; HFONT por altura en px (independiente del DPI). Se cachean y no se liberan.
    static _Fuente(px, peso := 400, cara := "Segoe UI") {
        if (cara = "Segoe UI" && peso >= 600) {
            if Toasts._TieneFuente("Segoe UI Semibold")
                cara := "Segoe UI Semibold"
            else
                peso := 700
        }
        k := px "|" peso "|" cara
        if Toasts._fuentes.Has(k)
            return Toasts._fuentes[k]
        h := DllCall("CreateFontW", "int", -px, "int", 0, "int", 0, "int", 0, "int", peso,
            "uint", 0, "uint", 0, "uint", 0, "uint", 1, "uint", 0, "uint", 0, "uint", 5, "uint", 0,
            "wstr", cara, "ptr")
        Toasts._fuentes[k] := h
        return h
    }

    static _Medir(fuente, s) {
        if (s = "")
            return 0
        hdc := DllCall("GetDC", "ptr", 0, "ptr")
        old := DllCall("SelectObject", "ptr", hdc, "ptr", fuente, "ptr")
        sz := Buffer(8, 0)
        DllCall("GetTextExtentPoint32W", "ptr", hdc, "wstr", s, "int", StrLen(s), "ptr", sz)
        DllCall("SelectObject", "ptr", hdc, "ptr", old)
        DllCall("ReleaseDC", "ptr", 0, "ptr", hdc)
        return NumGet(sz, 0, "int")
    }

    ; Parte el texto en trozos normal/resaltado (**...**, o tras ": " en importantes).
    static _Trozos(texto, base, resalte, f, fB, auto) {
        runs := []
        if InStr(texto, "**") {
            for i, p in StrSplit(texto, "**")
                if (p != "")
                    runs.Push(Mod(i, 2) ? {t: p, c: base, f: f} : {t: p, c: resalte, f: fB})
            return runs
        }
        if (auto && (p := InStr(texto, ": ", , -1))) {
            cola := SubStr(texto, p + 2)
            fin := ""
            if RegExMatch(cola, "[.!]+$", &m)
                fin := m[0], cola := SubStr(cola, 1, -StrLen(fin))
            if (cola != "" && StrLen(cola) <= 32) {
                runs.Push({t: SubStr(texto, 1, p + 1), c: base, f: f})
                runs.Push({t: cola, c: resalte, f: fB})
                if (fin != "")
                    runs.Push({t: fin, c: base, f: f})
                return runs
            }
        }
        runs.Push({t: texto, c: base, f: f})
        return runs
    }

    ; Texto visible de una etiqueta de línea (HAZ -> "HAZ" / "DO"); una etiqueta desconocida se deja tal cual.
    static _TxtEtiqueta(tipo) {
        tipo := StrUpper(tipo)
        return Toasts.ETIQUETA.Has(tipo) ? I18n.T("etq." tipo) : tipo
    }

    static _Str(m, k, d := "") => (m is Map && m.Has(k)) ? String(m[k]) : d

    static _Clave(t) {
        k := Toasts._Str(t, "tipo") "|" Toasts._Str(t, "titulo") "|" Toasts._Str(t, "cabecera")
        if (t.Has("lineas") && t["lineas"] is Array)
            for _, ln in t["lineas"]
                k .= "|" (ln is Map ? Toasts._Str(ln, "tipo") ":" Toasts._Str(ln, "texto") : String(ln))
        return k
    }

    static _Copia(t) {
        c := t.Clone()
        if (t.Has("lineas") && t["lineas"] is Array) {
            ls := []
            for _, ln in t["lineas"]
                ls.Push(ln is Map ? ln.Clone() : ln)
            c["lineas"] := ls
        }
        c["hora"] := A_Now
        return c
    }
}
