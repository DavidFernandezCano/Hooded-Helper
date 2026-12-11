#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\TreeMap.ahk
; TreeMapPopup.ahk — ventanita con el minimapa del árbol (TreeMap) que no roba el foco.
;
;   pop := TreeMapPopup(rutaArbol, interactiva := false)
;   pop.Show(nombre, claseBase, x, y, w := 300, h := 300, escala := 1.0) → bool   ; (x, y) = esquina sup. izq.
;   pop.Hide() · pop.IsVisible() · pop.Destroy()
;   pop.Toggle(nombre, claseBase, x, y, w := 300, h := 300, escala := 1.0) → bool  ; true si queda visible
;   pop.mapa (TreeMap compartido por ruta) · pop.nombre · pop.error · pop.Hwnd · pop.Preload(ms)
;
; - Ventana layered (UpdateLayeredWindow con el HBITMAP premultiplicado de TreeMap), +AlwaysOnTop -Caption
;   +ToolWindow +E0x08000000 (NOACTIVATE): nunca se activa.
; - interactiva = false: click-through (WS_EX_TRANSPARENT). interactiva = true: se cierra con un clic
;   encima o con Esc (atajo ~Esc, no se bloquea la tecla, solo activo mientras se ve la ventana).
; - Se recoloca dentro del monitor donde cae (x, y).

class TreeMapPopup {
    static _mapas := Map()              ; ruta → TreeMap (una instancia compartida por archivo)

    __New(rutaArbol, interactiva := false) {
        clave := StrLower(rutaArbol)
        if !TreeMapPopup._mapas.Has(clave)
            TreeMapPopup._mapas[clave] := TreeMap(rutaArbol)
        this.mapa := TreeMapPopup._mapas[clave]
        this.interactiva := !!interactiva
        this.visible := false, this.nombre := "", this.clase := "", this.error := ""
        this.x := 0, this.y := 0, this.w := 0, this.h := 0
        this.gui := Gui("-Caption +ToolWindow +AlwaysOnTop -DPIScale +E0x80000 +E0x08000000" (this.interactiva ? "" : " +E0x20"))
        this.gui.MarginX := 0, this.gui.MarginY := 0
        this.hVentana := this.gui.Hwnd
        this._fnClic := "", this._fnEsc := "", this._fnSiVisible := ""
        if this.interactiva {
            this._fnClic := ObjBindMethod(this, "_Clic")
            OnMessage(0x201, this._fnClic)              ; WM_LBUTTONDOWN
            this._fnSiVisible := ObjBindMethod(this, "IsVisible")
            this._fnEsc := ObjBindMethod(this, "Hide")
            HotIf(this._fnSiVisible)
            Hotkey("~Esc", this._fnEsc, "On")
            HotIf()
        }
    }

    Hwnd => this.hVentana

    Preload(ms := 50) => this.mapa.Preload(ms)

    Show(nombre, claseBase, x, y, w := 300, h := 300, escala := 1.0, nota := "") {
        if !this.gui
            return false
        k := (IsNumber(escala) && escala > 0) ? escala + 0 : 1.0
        hbm := this.mapa.RenderBitmap(nombre, claseBase, Round(w * k), Round(h * k), k, nota)
        if !hbm {
            this.error := this.mapa.error
            return false
        }
        info := this.mapa.lastInfo
        ancho := info.w, alto := info.h
        m := TreeMapPopup._Monitor(x, y)
        px := Max(m.l, Min(m.r - ancho, Round(x)))
        py := Max(m.t, Min(m.b - alto, Round(y)))
        if !this.visible
            this.gui.Show("NA x" px " y" py " w" ancho " h" alto)
        this._Pintar(hbm, px, py, ancho, alto)
        TreeMap.FreeBitmap(hbm)
        if !this.interactiva
            WinSetExStyle("+0x20", "ahk_id " this.hVentana)
        this.visible := true, this.error := ""
        this.nombre := nombre, this.clase := claseBase
        this.x := px, this.y := py, this.w := ancho, this.h := alto
        return true
    }

    Hide(*) {
        if this.gui
            this.gui.Hide()
        this.visible := false
    }

    IsVisible(*) => this.visible

    Toggle(nombre, claseBase, x, y, w := 300, h := 300, escala := 1.0, nota := "") {
        if (this.visible && TreeMap._Clave(nombre) == TreeMap._Clave(this.nombre)) {
            this.Hide()
            return false
        }
        return this.Show(nombre, claseBase, x, y, w, h, escala, nota)
    }

    Destroy() {
        if this._fnClic
            OnMessage(0x201, this._fnClic, 0), this._fnClic := ""
        if this._fnEsc {
            HotIf(this._fnSiVisible)
            try Hotkey("~Esc", "Off")
            HotIf()
            this._fnEsc := ""
        }
        if this.gui {
            try this.gui.Destroy()
            this.gui := ""
        }
        this.visible := false
    }

    _Clic(wParam, lParam, msg, hwnd) {
        if (hwnd = this.hVentana) {
            this.Hide()
            return 0
        }
    }

    _Pintar(hbm, px, py, ancho, alto) {
        hdc := DllCall("gdi32\CreateCompatibleDC", "Ptr", 0, "Ptr")
        viejo := DllCall("gdi32\SelectObject", "Ptr", hdc, "Ptr", hbm, "Ptr")
        pt := Buffer(8), tam := Buffer(8), org := Buffer(8, 0), blend := Buffer(4, 0)
        NumPut("Int", px, "Int", py, pt), NumPut("Int", ancho, "Int", alto, tam)
        NumPut("UChar", 0, "UChar", 0, "UChar", 255, "UChar", 1, blend)      ; AC_SRC_OVER, alfa por píxel
        ok := DllCall("user32\UpdateLayeredWindow", "Ptr", this.hVentana, "Ptr", 0, "Ptr", pt, "Ptr", tam
            , "Ptr", hdc, "Ptr", org, "UInt", 0, "Ptr", blend, "UInt", 2)      ; ULW_ALPHA
        DllCall("gdi32\SelectObject", "Ptr", hdc, "Ptr", viejo, "Ptr")
        DllCall("gdi32\DeleteDC", "Ptr", hdc)
        return ok
    }

    ; Rectángulo del monitor que contiene el punto (o el más cercano) -> {l, t, r, b} (como Toasts._Monitor)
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
}
