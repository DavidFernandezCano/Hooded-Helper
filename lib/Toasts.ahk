#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\I18n.ahk
; =============================================================================
; Toasts.ahk — avisos emergentes (maqueta E · Avisos.dc.html) de Hooded Helper
;
; Cada aviso es su propia ventana overlay: siempre encima, sin barra, sin botón
; en la barra de tareas, NOACTIVATE (nunca roba el foco al juego) y
; click-through. Se apilan desde el origen (x, y), el más antiguo en el origen,
; y se recolocan cuando se cierra uno. Barra de tiempo restante que se vacía.
;
; Uso:
;   ts := Toasts(Map("x", 900, "y", 120, "ancho", 340, "opacidad", 224,
;                    "maxVisibles", 3, "duracionMs", 8000, "duracionImportanteMs", 15000))
;   ts.Push(Map("tipo", "nivel", "titulo", "¡Nivel 27!",
;               "lineas", [Map("tipo", "HAZ", "texto", "Ya puedes usar **Tempest Bell**.")]))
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
; "separacion" (8) px entre avisos. "direccion" ("abajo" | "arriba").
; SetScale(f) cambia la escala al momento: rehace los avisos visibles (mismo tiempo
; restante) y los siguientes salen ya a la nueva escala.
; Extras: SetOrigin(x, y), GetOrigin() (origen efectivo {x, y}), SetOpacity(n), Count(), Hwnds(),
; AnchoPx(), GetScale().
; Medidas en px reales (ventanas -DPIScale y fuentes creadas por altura en px).
; Idioma: las cabeceras por tipo, las etiquetas de línea (HAZ → DO...) y el reloj ("8 s") salen de
; I18n.T("toast.*"/"etq.*") (lang\es_panel.ini, lang\en_panel.ini) al construir cada aviso; los tipos
; siguen siendo HAZ|COMPRA|VIGILA|INFO. SetLang(lang) cambia el idioma y rehace los avisos visibles.
;
; Posición y formato (v3):
;   Origen (x, y): con direccion "abajo" (por defecto) es la esquina superior izquierda del primer
;   aviso (el más antiguo) y los siguientes salen debajo; con "arriba" es la esquina INFERIOR
;   izquierda del primer aviso y los siguientes salen encima. El origen guardado no se toca, pero al
;   colocar los avisos se ajusta para que el primero quede entero dentro de su monitor (GetOrigin()).
;   SetDirection("abajo"|"arriba"), SetWidth(px) (260-460 a escala 1, rehace los visibles),
;   SetMaxVisibles(n) (1-6; cierra los que sobren), SetDuration(ms, msImportante := "") (los siguientes).
;   SetInteractive(bool): en modo interactivo (Ctrl+F2) los avisos visibles dejan de ser click-through,
;   llevan borde dorado, no caducan mientras dure y se pueden arrastrar: al soltar uno se recalcula el
;   origen (dentro del monitor), se recoloca la pila y se llama a OnMoved(x, y).
;   BeginPlace(): oculta los avisos y muestra un aviso fantasma arrastrable (NO click-through solo
;   mientras dura la colocación; se activa para recibir el teclado) con las coordenadas y, detrás, un
;   recuadro con el hueco de la pila de maxVisibles avisos. Intro o clic derecho = EndPlace() (acepta:
;   OnMoved(x, y)); Esc = EndPlace(true) (cancela: vuelve el origen de antes). Mientras se coloca, los
;   Set* de arriba y SetOrigin actualizan el fantasma y el recuadro. IsPlacing().
;   Callbacks (propiedades, se llaman como función): OnMoved := (x, y) => ...   (origen nuevo, ya
;   ajustado al monitor); OnPlaceEnd := (aceptado) => ...   (opcional, al terminar de colocar).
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
    static C_ORO := "e0b56a", C_ORO_TENUE := "8a6d3b", C_CLAVE := "0a0b0c"
    static MAX_LINEAS := 4, MAX_HISTORIA := 20, DUP_MS := 5000, TICK_MS := 100
    static ANCHO_MIN := 260, ANCHO_MAX := 460, MAX_VIS := 6
    static TITULO_GUI := "PoE2Consejero aviso", TITULO_FANTASMA := "Hooded Helper colocar avisos"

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
        this.direccion := Toasts._Dir(get("direccion", "abajo"))
        this.interactivo := false
        this.colocando := false
        this.OnMoved := ""
        this.OnPlaceEnd := ""
        this._vis := []          ; avisos visibles, del más antiguo al más nuevo
        this._hist := []         ; últimos 20 avisos recibidos (copias)
        this._ultClave := ""
        this._ultTick := 0
        this._sigId := 0
        this._timer := ObjBindMethod(this, "_Tick")
        this._timerOn := false
        this._tickPrev := A_TickCount
        this._fantasma := ""     ; {gui, hwnd, w, h, coords} mientras se colocan los avisos
        this._pila := ""         ; Gui del recuadro de la pila
        this._antes := ""        ; [x, y] al empezar a colocar (para cancelar)
        ; mensajes: arrastrar avisos / fantasma, teclado y clic derecho del fantasma
        for msg, metodo in Map(0x0201, "_OnLButtonDown", 0x0232, "_OnExitSizeMove", 0x0003, "_OnMove",
                0x0205, "_OnRButtonUp", 0x0100, "_OnKeyDown", 0x0020, "_OnSetCursor") {
            OnMessage(msg, ObjBindMethod(this, metodo))
        }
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
        if this.colocando
            this._ColocarRehacer()
    }

    ; Origen efectivo {x, y}: el guardado, ajustado para que el primer aviso quepa en su monitor
    GetOrigin() => this._Origen()

    SetOpacity(n) {
        this.opacidad := Max(30, Min(255, Round(n)))
        for _, a in this._vis
            try WinSetTransparent(this.opacidad, a.hwnd)
    }

    ; "abajo" (el primero arriba, los siguientes debajo) | "arriba" (el primero abajo, los siguientes encima)
    SetDirection(d) {
        d := Toasts._Dir(d)
        if (d = this.direccion)
            return d
        this.direccion := d
        this._Recolocar(true)
        if this.colocando
            this._ColocarRehacer()
        return d
    }

    GetDirection() => this.direccion

    ; Ancho de los avisos en px a escala 1 (260-460). Rehace los visibles (mismo tiempo restante).
    SetWidth(px) {
        px := IsNumber(px) ? Max(Toasts.ANCHO_MIN, Min(Toasts.ANCHO_MAX, Round(px))) : 340
        if (px = this.ancho)
            return px
        this.ancho := px
        this._Rehacer()
        if this.colocando
            this._ColocarRehacer()
        return px
    }

    ; Máximo de avisos a la vez (1-6). Si hay más visibles, se cierran los más antiguos no importantes.
    SetMaxVisibles(n) {
        n := IsNumber(n) ? Max(1, Min(Toasts.MAX_VIS, Round(n))) : 3
        this.maxVisibles := n
        cerrados := false
        while (this._vis.Length > n)
            this._Cerrar(this._Victima(), false), cerrados := true
        if cerrados
            this._Recolocar()
        if this.colocando
            this._ColocarRehacer()
        return n
    }

    ; Duración de los avisos siguientes en ms (normal e importantes; "" = sin cambiar)
    SetDuration(ms, msImportante := "") {
        if IsNumber(ms)
            this.duracionMs := Max(500, Round(ms))
        if IsNumber(msImportante)
            this.duracionImportanteMs := Max(500, Round(msImportante))
    }

    ; Modo interactivo: avisos arrastrables (sin click-through), borde dorado y sin caducar mientras dure.
    SetInteractive(on) {
        this.interactivo := on ? true : false
        for _, a in this._vis
            this._PintarInteractivo(a)
        return this.interactivo
    }

    IsInteractive() => this.interactivo
    IsPlacing() => this.colocando

    ; Cambia la escala (1.0 = 100 %). Los avisos visibles se rehacen a la nueva
    ; escala conservando su id, su orden y el tiempo que les queda.
    SetScale(f) {
        f := Toasts._Escala(f)
        if (f = this.escala)
            return
        this.escala := f
        this._Rehacer()
        if this.colocando
            this._ColocarRehacer()
    }

    GetScale() => this.escala

    ; Idioma de los textos propios ("es" | "en"; "" = el activo de I18n): rehace los avisos visibles
    ; (mismo id, orden y tiempo restante); los siguientes ya salen en ese idioma.
    SetLang(lang := "") {
        if (lang != "")
            I18n.SetLang(lang)
        if this._vis.Length
            this._Rehacer()
        if this.colocando
            this._ColocarRehacer()
        return I18n.Lang
    }

    ; Ancho real de cada aviso en px de pantalla (ancho × escala).
    AnchoPx() => this._S(this.ancho)

    ; --- colocar los avisos con un aviso fantasma ------------------------------

    ; Muestra el aviso fantasma en la posición actual (oculta los avisos de verdad hasta terminar).
    BeginPlace() {
        if this.colocando {
            try WinActivate("ahk_id " this._fantasma.hwnd)
            return false
        }
        this.colocando := true
        this._antes := [this.x, this.y]
        for _, a in this._vis
            try a.gui.Hide()
        this._ColocarRehacer()
        try WinActivate("ahk_id " this._fantasma.hwnd)
        return true
    }

    ; Termina de colocar. cancelar = true: vuelve el origen de antes y no llama a OnMoved.
    EndPlace(cancelar := false) {
        if !this.colocando
            return false
        if !cancelar
            this._FantasmaMovido(false)
        else
            this.x := this._antes[1], this.y := this._antes[2]
        this.colocando := false
        try this._fantasma.gui.Destroy()
        try this._pila.Destroy()
        this._fantasma := "", this._pila := ""
        this._Recolocar(true)
        for _, a in this._vis
            this._Aplicar(a)
        if !cancelar {
            o := this._Origen()
            this.x := o.x, this.y := o.y
            this._Llamar(this.OnMoved, this.x, this.y)
        }
        this._Llamar(this.OnPlaceEnd, !cancelar)
        return true
    }

    ; Ventanas del modo colocar (para pruebas): {fantasma, caja} (hwnd o 0)
    PlaceHwnds() => {fantasma: this.colocando ? this._fantasma.hwnd : 0, caja: this.colocando ? this._pila.Hwnd : 0}

    ; Texto de las coordenadas del fantasma (para pruebas)
    PlaceText() => this.colocando ? this._fantasma.coords.Value : ""

    ; --- interno: posición -----------------------------------------------------

    static _Dir(d) {
        d := StrLower(Trim(String(d)))
        return (d = "arriba" || d = "up" || d = "↑") ? "arriba" : "abajo"
    }

    ; Alto del primer aviso (o una estimación si no hay ninguno)
    _AltoAncla() => this._vis.Length ? this._vis[1].h : this._S(72)

    _Origen(h1 := "") => this._Ajustar(this.x, this.y, h1 = "" ? this._AltoAncla() : h1)

    ; Ajusta el origen (x, y) para que el primer aviso (alto h1) quede entero en su monitor
    _Ajustar(x, y, h1) {
        W := this.AnchoPx()
        cy := (this.direccion = "arriba") ? y - h1 // 2 : y + h1 // 2
        m := Toasts._Monitor(x + W // 2, cy)
        x := Max(m.l, Min(m.r - W, x))
        if (this.direccion = "arriba")
            y := Max(m.t + h1, Min(m.b, y))
        else
            y := Max(m.t, Min(m.b - h1, y))
        return {x: Round(x), y: Round(y)}
    }

    ; Rectángulo del monitor que contiene el punto (o el más cercano) -> {l, t, r, b}
    static _Monitor(x, y) {
        try {
            hm := DllCall("MonitorFromPoint", "int64", (Round(y) << 32) | (Round(x) & 0xFFFFFFFF), "uint", 2, "ptr")
            mi := Buffer(40, 0)
            NumPut("uint", 40, mi)
            if (hm && DllCall("GetMonitorInfoW", "ptr", hm, "ptr", mi))
                return {l: NumGet(mi, 4, "int"), t: NumGet(mi, 8, "int"), r: NumGet(mi, 12, "int"), b: NumGet(mi, 16, "int")}
        }
        try {
            MonitorGet(MonitorGetPrimary(), &l, &t, &r, &b)
            return {l: l, t: t, r: r, b: b}
        }
        return {l: 0, t: 0, r: A_ScreenWidth, b: A_ScreenHeight}
    }

    ; Calcula la posición de cada aviso visible (a.nx, a.ny) desde el origen efectivo
    _Layout() {
        o := this._Origen()
        sep := this._S(this.separacion)
        if (this.direccion = "arriba") {
            yb := o.y
            for _, a in this._vis
                a.nx := o.x, a.ny := yb - a.h, yb := a.ny - sep
        } else {
            y := o.y
            for _, a in this._vis
                a.nx := o.x, a.ny := y, y += a.h + sep
        }
    }

    _Recolocar(forzar := false) {
        this._Layout()
        for _, a in this._vis {
            if (forzar || a.x != a.nx || a.y != a.ny) {
                a.x := a.nx, a.y := a.ny
                ; SWP_NOSIZE|SWP_NOZORDER|SWP_NOACTIVATE
                DllCall("SetWindowPos", "ptr", a.hwnd, "ptr", 0, "int", a.x, "int", a.y,
                    "int", 0, "int", 0, "uint", 0x0001 | 0x0004 | 0x0010)
            }
        }
    }

    ; Muestra la ventana del aviso en a.x, a.y (salvo mientras se colocan los avisos)
    _Aplicar(a) {
        if this.colocando
            return
        a.gui.Show(Format("NoActivate x{} y{} w{} h{}", a.x, a.y, a.w, a.h))
        try WinSetTransparent(this.opacidad, a.hwnd)
        try WinSetExStyle(this.interactivo ? "-0x20" : "+0x20", a.hwnd)    ; WS_EX_TRANSPARENT: click-through
    }

    _PintarInteractivo(a) {
        try WinSetExStyle(this.interactivo ? "-0x20" : "+0x20", a.hwnd)
        c := this.interactivo ? Toasts.C_ORO : a.cBorde
        for _, b in a.bordes
            try {
                b.Opt("Background" c)
                b.Redraw()
            }
    }

    ; Rehace los visibles (escala, ancho o idioma nuevos) con su id, orden y tiempo restante
    _Rehacer() {
        if !this._vis.Length
            return
        prev := A_IsCritical
        Critical("On")                             ; que _Tick no cierre avisos a medio rehacer
        try this._Reescalar()
        finally Critical(prev)
    }

    _Reescalar() {
        viejos := this._vis, nuevos := []
        for _, v in viejos {
            a := this._Construir(v.t)
            this._sigId -= 1                       ; _Construir no consume id aquí
            a.id := v.id, a.dur := v.dur, a.expira := v.expira
            nuevos.Push(a)
        }
        this._vis := nuevos
        this._Layout()
        for i, a in nuevos {
            a.x := a.nx, a.y := a.ny
            this._Aplicar(a)
            try viejos[i].gui.Destroy()
        }
        this._Tick()                               ; barra y segundos al día
    }

    ; --- interno: mensajes (arrastrar, teclado) ---------------------------------

    _AvisoDe(hwnd) {
        for i, a in this._vis
            if (a.hwnd = hwnd)
                return i
        return 0
    }

    _EsFantasma(hwnd) {
        if !this.colocando || !IsObject(this._fantasma)
            return false
        return hwnd = this._fantasma.hwnd || DllCall("GetAncestor", "ptr", hwnd, "uint", 2, "ptr") = this._fantasma.hwnd
    }

    _OnLButtonDown(wParam, lParam, msg, hwnd) {
        if this._EsFantasma(hwnd) || (this.interactivo && this._AvisoDe(hwnd)) {
            PostMessage(0xA1, 2, 0, , "ahk_id " (this._EsFantasma(hwnd) ? this._fantasma.hwnd : hwnd))  ; WM_NCLBUTTONDOWN, HTCAPTION
            return 0
        }
    }

    _OnExitSizeMove(wParam, lParam, msg, hwnd) {
        if this._EsFantasma(hwnd) {
            this._FantasmaMovido(true)
            return
        }
        if (this.interactivo && (i := this._AvisoDe(hwnd)))
            this.AvisoMovido(i)
    }

    ; El aviso i (1 = primero) se ha arrastrado: nuevo origen a partir de su posición. Pública para pruebas.
    AvisoMovido(i) {
        if (i < 1 || i > this._vis.Length)
            return false
        a := this._vis[i]
        WinGetPos(&wx, &wy, , , "ahk_id " a.hwnd)
        sep := this._S(this.separacion), d := 0
        Loop i - 1
            d += this._vis[A_Index].h + sep
        oy := (this.direccion = "arriba") ? wy + a.h + d : wy - d
        o := this._Ajustar(wx, oy, this._vis[1].h)
        this.x := o.x, this.y := o.y
        this._Recolocar(true)
        this._Llamar(this.OnMoved, this.x, this.y)
        return true
    }

    _OnMove(wParam, lParam, msg, hwnd) {
        if (this.colocando && IsObject(this._fantasma) && hwnd = this._fantasma.hwnd)
            this._FantasmaMovido(false)
    }

    _OnRButtonUp(wParam, lParam, msg, hwnd) {
        if this._EsFantasma(hwnd) {
            SetTimer(ObjBindMethod(this, "EndPlace", false), -1)
            return 0
        }
    }

    _OnKeyDown(wParam, lParam, msg, hwnd) {
        if !this._EsFantasma(hwnd)
            return
        if (wParam = 0x0D) {                    ; Intro
            SetTimer(ObjBindMethod(this, "EndPlace", false), -1)
            return 0
        }
        if (wParam = 0x1B) {                    ; Esc
            SetTimer(ObjBindMethod(this, "EndPlace", true), -1)
            return 0
        }
    }

    _OnSetCursor(wParam, lParam, msg, hwnd) {
        if (this._EsFantasma(wParam) || (this.interactivo && this._AvisoDe(wParam))) && (lParam & 0xFFFF) = 1 {
            DllCall("SetCursor", "ptr", DllCall("LoadCursor", "ptr", 0, "ptr", 32646, "ptr"))   ; IDC_SIZEALL
            return 1
        }
    }

    _Llamar(cb, args*) {
        if HasMethod(cb)
            try cb(args*)
    }

    ; --- interno: fantasma y recuadro de la pila --------------------------------

    ; (Re)construye el fantasma y el recuadro en el origen actual
    _ColocarRehacer() {
        activo := IsObject(this._fantasma) && WinActive("ahk_id " this._fantasma.hwnd)
        viejoF := this._fantasma, viejaP := this._pila
        f := this._ConstruirFantasma()
        this._fantasma := f
        o := this._Origen(f.h)
        gx := o.x, gy := (this.direccion = "arriba") ? o.y - f.h : o.y
        this._pila := this._ConstruirPila(f.h)
        this._pila.Show(Format("NoActivate x{} y{} w{} h{}", o.x,
            (this.direccion = "arriba") ? o.y - this._pilaH : o.y, f.w, this._pilaH))
        try WinSetTransColor(Toasts.C_CLAVE " 210", this._pila.Hwnd)
        f.gui.Show(Format("x{} y{} w{} h{}", gx, gy, f.w, f.h))
        try WinSetTransparent(240, f.hwnd)
        this._PintarCoords(o)
        if IsObject(viejoF)
            try viejoF.gui.Destroy()
        if IsObject(viejaP)
            try viejaP.Destroy()
        if activo
            try WinActivate("ahk_id " f.hwnd)
    }

    ; Lee la posición del fantasma; final = true: la ajusta al monitor y lo recoloca si se salió
    _FantasmaMovido(final) {
        f := this._fantasma
        if !IsObject(f)
            return
        try WinGetPos(&gx, &gy, , &gh, "ahk_id " f.hwnd)
        catch
            return
        oy := (this.direccion = "arriba") ? gy + gh : gy
        o := this._Ajustar(gx, oy, f.h)
        this.x := o.x, this.y := o.y
        this._PosPila(o)
        this._PintarCoords(o)
        ny := (this.direccion = "arriba") ? o.y - f.h : o.y
        if (final && (gx != o.x || gy != ny))
            DllCall("SetWindowPos", "ptr", f.hwnd, "ptr", 0, "int", o.x, "int", ny, "int", 0, "int", 0,
                "uint", 0x0001 | 0x0004 | 0x0010)
    }

    _PosPila(o) {
        if !IsObject(this._pila)
            return
        y := (this.direccion = "arriba") ? o.y - this._pilaH : o.y
        DllCall("SetWindowPos", "ptr", this._pila.Hwnd, "ptr", 0, "int", o.x, "int", y, "int", this.AnchoPx(),
            "int", this._pilaH, "uint", 0x0004 | 0x0010)
    }

    _PintarCoords(o) {
        try this._fantasma.coords.Value := I18n.T("toast.colocar.pos", o.x, o.y, this.AnchoPx(),
            I18n.T(this.direccion = "arriba" ? "toast.dir.arriba" : "toast.dir.abajo"))
    }

    _ConstruirFantasma() {
        S := this._S.Bind(this)
        W := this.AnchoPx()
        bL := Max(1, S(3)), b := Max(this._B(), S(2))
        padT := S(9), padL := S(12), padR := S(12), padB := S(12)
        icoW := S(22)
        colX := bL + padL + icoW + S(10)
        colW := W - b - padR - colX
        g := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale", Toasts.TITULO_FANTASMA)
        g.BackColor := Toasts.C_FONDO
        g.MarginX := 0, g.MarginY := 0
        g.OnEvent("Escape", (*) => SetTimer(ObjBindMethod(this, "EndPlace", true), -1))
        fCab := Toasts._Fuente(this._F(12), 600)
        fTit := Toasts._Fuente(this._F(15), 600)
        fTxt := Toasts._Fuente(this._F(13), 400)
        fPos := Toasts._Fuente(this._F(13), 600)
        mdl := Toasts._TieneFuente("Segoe Fluent Icons") ? "Segoe Fluent Icons"
            : Toasts._TieneFuente("Segoe MDL2 Assets") ? "Segoe MDL2 Assets" : ""
        ico := mdl != "" ? [Chr(0xE7C2), mdl] : [Chr(0x2725), "Segoe UI Symbol"]     ; Move / ✥
        this._Txt(g, bL + padL, b + padT + S(1), icoW, icoW, ico[1], Toasts.C_ORO,
            Toasts._Fuente(this._F(19), 400, ico[2]), "Center")
        y := b + padT
        this._Txt(g, colX, y, colW, S(16), I18n.T("toast.colocar.cab"), Toasts.C_ORO, fCab, "+0x4000")
        y += S(16)
        y := this._Fluir(g, [{t: I18n.T("toast.colocar.titulo"), c: Toasts.C_TEXTO, f: fTit}], colX, colW, y, S(20), 0)
        y += S(3)
        y := this._Fluir(g, [{t: I18n.T("toast.colocar.ayuda"), c: Toasts.C_TENUE, f: fTxt}], colX, colW, y, S(18), 0)
        y += S(3)
        coords := this._Txt(g, colX, y, colW, S(18), "", Toasts.C_ORO, fPos, "+0x4000")
        y += S(18)
        H := Max(y, b + padT + S(1) + icoW) + padB + b
        this._Caja(g, 0, 0, W, b, Toasts.C_ORO)
        this._Caja(g, 0, H - b, W, b, Toasts.C_ORO)
        this._Caja(g, W - b, b, b, H - 2 * b, Toasts.C_ORO)
        this._Caja(g, 0, 0, bL, H, Toasts.C_ORO)
        return {gui: g, hwnd: g.Hwnd, w: W, h: H, coords: coords}
    }

    ; Recuadro de la pila: maxVisibles huecos del alto del fantasma, click-through y medio transparente
    _ConstruirPila(hSlot) {
        S := this._S.Bind(this)
        W := this.AnchoPx(), n := this.maxVisibles, sep := S(this.separacion)
        H := n * hSlot + (n - 1) * sep
        this._pilaH := H
        g := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale +E0x08000000 +E0x20", Toasts.TITULO_FANTASMA " pila")
        g.BackColor := Toasts.C_CLAVE
        g.MarginX := 0, g.MarginY := 0
        b := Max(1, S(2)), c := Toasts.C_ORO_TENUE
        this._Caja(g, 0, 0, W, b, c), this._Caja(g, 0, H - b, W, b, c)
        this._Caja(g, 0, b, b, H - 2 * b, c), this._Caja(g, W - b, b, b, H - 2 * b, c)
        ; huecos de cada aviso (el primero queda debajo del fantasma)
        Loop n - 1 {
            k := A_Index      ; separación k (entre el hueco k y el k+1, contando desde el origen)
            yy := (this.direccion = "arriba") ? H - k * (hSlot + sep) : k * hSlot + (k - 1) * sep
            this._Caja(g, b, yy, W - 2 * b, Max(1, sep), c)
        }
        if (n > 1) {
            ; etiqueta en el hueco más lejano
            fL := Toasts._Fuente(this._F(13), 600)
            txt := I18n.T(n = 1 ? "toast.colocar.pila1" : "toast.colocar.pila", n)
            tw := Toasts._Medir(fL, txt) + S(16)
            ly := (this.direccion = "arriba") ? (hSlot - S(24)) // 2 : H - hSlot + (hSlot - S(24)) // 2
            c2 := g.Add("Text", Format("x{} y{} w{} h{} c{} Background{} +0x200 Center", (W - tw) // 2, ly, tw, S(24),
                Toasts.C_ORO, Toasts.C_FONDO), txt)
            DllCall("SendMessageW", "ptr", c2.Hwnd, "uint", 0x30, "ptr", fL, "ptr", 0)
        }
        return g
    }

    ; --- interno: mostrar / cerrar ---------------------------------------------

    _Mostrar(t) {
        while (this._vis.Length >= this.maxVisibles)
            this._Cerrar(this._Victima(), false)
        a := this._Construir(t)
        this._vis.Push(a)
        this._Recolocar()
        a.x := a.nx, a.y := a.ny
        this._Aplicar(a)
        if !this._timerOn {
            this._tickPrev := A_TickCount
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
        dt := ahora - this._tickPrev
        this._tickPrev := ahora
        if ((this.interactivo || this.colocando) && dt > 0)    ; en pausa: no caducan
            for _, a in this._vis
                a.expira += dt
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
        g := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000 -DPIScale", Toasts.TITULO_GUI)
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
        a.cBorde := cb
        cb := this.interactivo ? Toasts.C_ORO : cb     ; modo interactivo: borde dorado
        a.bordes := [this._Caja(g, 0, 0, W, b, cb),    ; arriba
            this._Caja(g, 0, H - b, W, b, cb),         ; abajo
            this._Caja(g, W - b, 0, b, H, cb)]         ; derecha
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
