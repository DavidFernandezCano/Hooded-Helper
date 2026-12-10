#Requires AutoHotkey v2.0
; =============================================================================
; RegexButton.ahk — botón ".*" de Hooded Helper: copia búsquedas con regex para
; los vendedores y el alijo de Path of Exile 2
;
; Ventana diminuta (26×26 px a escala 1): fondo oscuro, borde dorado fino y el
; texto ".*". Siempre encima, ToolWindow, WS_EX_NOACTIVATE y responde a
; WM_MOUSEACTIVATE con MA_NOACTIVATE: recibe clics (es lo único clicable del
; overlay) sin robar el foco al juego. Nunca envía nada al juego: solo escribe en
; el portapapeles (el jugador pega con Ctrl+V en la caja de búsqueda).
;
;   rb := RegexButton(A_ScriptDir, Map("escala", f, "opacidad", 230, "nivel", 1))
;   rb.OnCopied := (nombre, regex) => ...      ; tras cada copia
;   rb.OnChanged := (nombre) => ...            ; (opcional) cambia el preset activo
;   rb.AnchorTo(x, y)        ; esquina superior izquierda, px de pantalla
;   rb.Show(), rb.Hide(), rb.IsVisible()
;   rb.SetScale(f)           ; 1.0 = 26 px; fuente y borde a escala
;   rb.SetOpacity(a)         ; 0-255
;   rb.SetLevel(n)           ; nivel del personaje -> preset activo automático
;   rb.Reload()              ; vuelve a leer data\regex.txt y config.ini [regex]
;   rb.Presets()             ; Array de Map(nombre, regex, nivel, nota, origen,
;                            ;   grupo, defecto, min, max) — copias
;   rb.CopyActive()          ; copia el activo (= clic izquierdo) -> true/false
;   rb.SetActive(nombre)     ; elige a mano ("" = volver a automático) -> true/false
;   rb.Active, rb.ActiveRegex, rb.Hwnd, rb.Manual (true si lo eligió el usuario)
;   rb.Destroy()
;
; Clic izquierdo: copia el regex activo y muestra "Regex copiado: ..." 1,5 s.
; Clic derecho: menú con "Copiar: <activo>", los presets (elegir uno lo activa y
; lo copia), submenús por grupo, los de config.ini, "Automático según el nivel" y
; "Recargar presets". Mientras el menú está abierto Windows obliga a activar el
; programa; al cerrarlo se devuelve el foco a la ventana que lo tenía (el juego).
;
; cfg (Map, todo opcional): escala (1.0), opacidad (0-255, 255), nivel (1),
;   x, y (posición inicial), config (ruta de config.ini; por defecto
;   <dir>\config.ini), datos (ruta de regex.txt; por defecto <dir>\data\regex.txt).
;
; Preset activo automático (SetLevel): entre los presets con defecto=1 cuyo tramo
; nivel=a-b contiene el nivel, el de tramo más estrecho; si no hay, el primero que
; lo contenga; si no, el primero. Si el usuario eligió uno en el menú, se respeta
; hasta que pulse "Automático según el nivel" (o SetActive("")).
;
; data\regex.txt (UTF-8): bloques [preset Nombre] con regex= (texto exacto a pegar,
; con sus comillas), nivel=1-100 | 30+ | 15, nota=, grupo= (submenú), defecto=1.
; config.ini [regex]: Nombre=expresión (se lee con IniRead; el archivo puede estar
; en UTF-16 o UTF-8). Si la expresión no lleva comillas se le ponen ("ment sp" ->
; "\"ment sp\""), así un texto con espacios es una sola condición. Límite del juego:
; 250 caracteres; los más largos salen con "(!)" en el menú.
; =============================================================================

class RegexButton {
    static C_FONDO := "101012", C_BORDE := "b8924a", C_TEXTO := "e0b56a"
    static LADO := 26, LIMITE := 250, TIP_MS := 1500, TIP_N := 19
    static GA_ROOT := 2, MA_NOACTIVATE := 3
    static _inst := Map()          ; hwnd de la ventana -> ObjPtr(instancia) (sin referencias circulares)
    static _msgFn := 0, _tipFn := 0

    OnCopied := ""
    OnChanged := ""

    __New(dir, cfg := Map()) {
        if !(cfg is Map)
            cfg := Map()
        this.dir := RTrim(dir, "\/")
        this.rutaDatos := RegexButton._Str(cfg, "datos", this.dir "\data\regex.txt")
        this.rutaIni := RegexButton._Str(cfg, "config", this.dir "\config.ini")
        this.escala := RegexButton._Escala(cfg.Has("escala") ? cfg["escala"] : 1.0)
        op := cfg.Has("opacidad") ? cfg["opacidad"] : 255
        this.opacidad := IsNumber(op) ? RegexButton._Clamp(Round(op), 0, 255) : 255
        nv := cfg.Has("nivel") ? cfg["nivel"] : 1
        this.nivel := IsNumber(nv) ? Integer(nv) : 1
        this.x := cfg.Has("x") && IsNumber(cfg["x"]) ? Integer(cfg["x"]) : A_ScreenWidth - 60
        this.y := cfg.Has("y") && IsNumber(cfg["y"]) ? Integer(cfg["y"]) : 120
        this.visible := false
        this.lista := []           ; presets (Maps internos)
        this.activo := ""          ; nombre del preset activo
        this.elegido := ""          ; nombre elegido por el usuario ("" = automático)
        this.errores := []         ; avisos de lectura (líneas raras, regex largos)
        this.fuente := 0
        this.ultimoTip := ""       ; último texto del tooltip
        this.ultimoMenu := []      ; etiquetas del último menú (para pruebas y diagnóstico)

        g := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale +E0x08000000", "Hooded Helper regex")
        g.BackColor := RegexButton.C_BORDE
        g.MarginX := 0, g.MarginY := 0
        ; Text con evento Click -> SS_NOTIFY; 0x200 = SS_CENTERIMAGE (centrado vertical)
        this.txt := g.Add("Text", "x1 y1 w24 h24 Center +0x200 Background" RegexButton.C_FONDO
            " c" RegexButton.C_TEXTO, ".*")
        this.txt.OnEvent("Click", ObjBindMethod(RegexButton, "_EvClick"))
        this.txt.OnEvent("DoubleClick", ObjBindMethod(RegexButton, "_EvClick"))
        g.OnEvent("ContextMenu", ObjBindMethod(RegexButton, "_EvMenuCtx"))
        this.gui := g
        RegexButton._inst[g.Hwnd] := ObjPtr(this)
        if !RegexButton._msgFn {
            RegexButton._msgFn := ObjBindMethod(RegexButton, "_OnMouseActivate")
            OnMessage(0x0021, RegexButton._msgFn)          ; WM_MOUSEACTIVATE
        }
        this._Medidas()
        this.Reload()
    }

    __Delete() => this.Destroy()

    Destroy() {
        if !this.HasOwnProp("gui") || !this.gui
            return
        h := this.gui.Hwnd
        if RegexButton._inst.Has(h)
            RegexButton._inst.Delete(h)
        try this.gui.Destroy()
        this.gui := 0
        if this.fuente
            DllCall("DeleteObject", "ptr", this.fuente), this.fuente := 0
        if (RegexButton._inst.Count = 0 && RegexButton._msgFn) {
            OnMessage(0x0021, RegexButton._msgFn, 0)
            RegexButton._msgFn := 0
        }
    }

    Hwnd => this.gui ? this.gui.Hwnd : 0
    Active => this.activo
    Manual => this.elegido != ""
    ActiveRegex {
        get {
            p := this._Buscar(this.activo)
            return p ? p["regex"] : ""
        }
    }

    ; ------------------------------------------------------------------ ventana
    AnchorTo(x, y) {
        this.x := Integer(x), this.y := Integer(y)
        if this.visible
            this.gui.Move(this.x, this.y)
    }

    Show() {
        lado := this._Lado()
        this.gui.Show(Format("NA x{} y{} w{} h{}", this.x, this.y, lado, lado))
        WinSetTransparent(this.opacidad, this.gui)
        this.visible := true
    }

    Hide() {
        this.gui.Hide()
        this.visible := false
    }

    IsVisible() => this.visible

    SetScale(f) {
        this.escala := RegexButton._Escala(f)
        this._Medidas()
    }

    SetOpacity(a) {
        this.opacidad := IsNumber(a) ? RegexButton._Clamp(Round(a), 0, 255) : 255
        if this.visible
            WinSetTransparent(this.opacidad, this.gui)
    }

    ; ------------------------------------------------------------------ presets
    SetLevel(n) {
        if IsNumber(n)
            this.nivel := Integer(n)
        if (this.elegido = "")
            this._Activar(this._Auto(this.nivel))
    }

    SetActive(nombre) {
        if (nombre = "") {
            this.elegido := ""
            this._Activar(this._Auto(this.nivel))
            return true
        }
        p := this._Buscar(nombre)
        if !p
            return false
        this.elegido := p["nombre"]
        this._Activar(p["nombre"])
        return true
    }

    Presets() {
        r := []
        for p in this.lista
            r.Push(p.Clone())
        return r
    }

    Reload() {
        this.lista := [], this.errores := []
        this._LeerDatos()
        this._LeerIni()
        if (this.elegido != "" && !this._Buscar(this.elegido))
            this.elegido := ""
        this._Activar(this.elegido != "" ? this.elegido : this._Auto(this.nivel))
        return this.lista.Length
    }

    CopyActive() {
        p := this._Buscar(this.activo)
        if !p
            return false
        return this._Copiar(p)
    }

    ; ------------------------------------------------------------------ internos
    _Lado() => Max(12, Round(RegexButton.LADO * this.escala))

    _Medidas() {
        lado := this._Lado(), b := Max(1, Floor(this.escala))
        nueva := DllCall("CreateFontW", "int", -Max(8, Round(16 * this.escala)), "int", 0, "int", 0,
            "int", 0, "int", 700, "uint", 0, "uint", 0, "uint", 0, "uint", 1, "uint", 0, "uint", 0,
            "uint", 5, "uint", 0, "wstr", "Consolas", "ptr")
        this.txt.Move(b, b, lado - 2 * b, lado - 2 * b)
        DllCall("SendMessageW", "ptr", this.txt.Hwnd, "uint", 0x30, "ptr", nueva, "ptr", 1)  ; WM_SETFONT
        if this.fuente
            DllCall("DeleteObject", "ptr", this.fuente)
        this.fuente := nueva
        if this.visible
            this.gui.Show(Format("NA x{} y{} w{} h{}", this.x, this.y, lado, lado))
    }

    _Activar(nombre) {
        if (nombre = this.activo)
            return
        this.activo := nombre
        if (this.OnChanged != "")
            try this.OnChanged.Call(nombre)
    }

    _Buscar(nombre) {
        if (nombre = "")
            return 0
        for p in this.lista
            if (p["nombre"] == nombre)
                return p
        for p in this.lista
            if (p["nombre"] = nombre)
                return p
        return 0
    }

    _Existe(nombre) {
        for p in this.lista
            if (p["nombre"] == nombre)
                return true
        return false
    }

    _Auto(n) {
        mejor := 0, ancho := 1000000, primero := ""
        for p in this.lista {
            if (n < p["min"] || n > p["max"])
                continue
            if (primero = "")
                primero := p["nombre"]
            if (p["defecto"] && p["max"] - p["min"] < ancho)
                mejor := p, ancho := p["max"] - p["min"]
        }
        if mejor
            return mejor["nombre"]
        if (primero != "")
            return primero
        return this.lista.Length ? this.lista[1]["nombre"] : ""
    }

    _Copiar(p) {
        try {
            A_Clipboard := p["regex"]
        } catch as e {
            this._Tip("No se pudo copiar el regex (portapapeles ocupado)")
            return false
        }
        corto := StrLen(p["regex"]) > 70 ? SubStr(p["regex"], 1, 67) "..." : p["regex"]
        this._Tip("Regex copiado: " corto)
        if (this.OnCopied != "")
            try this.OnCopied.Call(p["nombre"], p["regex"])
        return true
    }

    ; tooltip pequeño junto al botón (a la izquierda si no cabe a la derecha)
    _Tip(texto) {
        CoordMode("ToolTip", "Screen")
        lado := this._Lado()
        tx := this.x + lado + 6, ty := this.y
        if (tx + 300 > A_ScreenWidth)
            tx := Max(0, this.x - 6 - Min(420, 7 * StrLen(texto)))
        this.ultimoTip := texto
        ToolTip(texto, tx, ty, RegexButton.TIP_N)
        if !RegexButton._tipFn
            RegexButton._tipFn := () => ToolTip(, , , RegexButton.TIP_N)
        SetTimer(RegexButton._tipFn, -RegexButton.TIP_MS)
    }

    _NuevoPreset(nombre, regex, nivel, nota, origen, grupo := "", defecto := 0) {
        RegexButton._Tramo(nivel, &a, &b)
        p := Map("nombre", nombre, "regex", regex, "nivel", Trim(nivel) = "" ? "1-100" : Trim(nivel),
            "nota", nota, "origen", origen, "grupo", grupo, "defecto", defecto ? 1 : 0, "min", a, "max", b)
        if (StrLen(regex) > RegexButton.LIMITE)
            this.errores.Push(Format("{}: '{}' mide {} caracteres (máximo {})", origen, nombre,
                StrLen(regex), RegexButton.LIMITE))
        ; nombres únicos
        i := 2
        while this._Existe(p["nombre"])
            p["nombre"] := nombre " (" i++ ")"
        this.lista.Push(p)
    }

    _LeerDatos() {
        if !FileExist(this.rutaDatos) {
            this.errores.Push("No existe " this.rutaDatos)
            return
        }
        try txt := FileRead(this.rutaDatos, "UTF-8")
        catch {
            this.errores.Push("No se pudo leer " this.rutaDatos)
            return
        }
        cur := 0
        for n, linea in StrSplit(StrReplace(txt, "`r"), "`n") {
            l := Trim(linea, " `t" Chr(0xFEFF))
            if (l = "" || SubStr(l, 1, 1) = ";" || SubStr(l, 1, 1) = "#")
                continue
            if (SubStr(l, 1, 1) = "[" && SubStr(l, -1) = "]") {
                this._Volcar(cur)
                nombre := Trim(SubStr(l, 2, -1))
                if (SubStr(nombre, 1, 7) = "preset ")
                    nombre := Trim(SubStr(nombre, 8))
                cur := Map("nombre", nombre, "regex", "", "nivel", "1-100", "nota", "", "grupo", "", "defecto", 0)
                continue
            }
            pos := InStr(l, "=")
            if (!cur || pos < 2) {
                this.errores.Push("regex.txt línea " n " ignorada: " l)
                continue
            }
            k := StrLower(Trim(SubStr(l, 1, pos - 1))), v := Trim(SubStr(l, pos + 1))
            switch k {
                case "regex": cur["regex"] := v
                case "nivel": cur["nivel"] := v
                case "nota": cur["nota"] := v
                case "grupo": cur["grupo"] := v
                case "defecto": cur["defecto"] := (v = "1" || v = "sí" || v = "si")
                default: this.errores.Push("regex.txt línea " n ": clave desconocida '" k "'")
            }
        }
        this._Volcar(cur)
    }

    _Volcar(c) {
        if !c || c["nombre"] = ""
            return
        if (c["regex"] = "") {
            this.errores.Push("regex.txt: '" c["nombre"] "' sin regex=")
            return
        }
        this._NuevoPreset(c["nombre"], c["regex"], c["nivel"], c["nota"], "regex.txt", c["grupo"], c["defecto"])
    }

    _LeerIni() {
        ruta := this.rutaIni
        if (ruta = "" || !FileExist(ruta))
            return
        leer := ruta, tmp := ""
        try {
            if !RegexButton._EsUtf16(ruta) {
                ; IniRead tomaría el UTF-8 como ANSI: leer desde una copia temporal en UTF-16
                tmp := A_Temp "\hh_regex_" A_TickCount "_" Random(1000, 9999) ".ini"
                f := FileOpen(tmp, "w", "UTF-16")
                f.Write(FileRead(ruta, "UTF-8")), f.Close()
                leer := tmp
            }
            sec := ""
            try sec := IniRead(leer, "regex")
            for linea in StrSplit(StrReplace(sec, "`r"), "`n") {
                l := Trim(linea)
                if (l = "" || SubStr(l, 1, 1) = ";" || SubStr(l, 1, 1) = "#")
                    continue
                pos := InStr(l, "=")
                if (pos < 2)
                    continue
                nombre := Trim(SubStr(l, 1, pos - 1)), v := Trim(SubStr(l, pos + 1))
                if (v = "")
                    continue
                if !InStr(v, '"')
                    v := '"' v '"'
                this._NuevoPreset(nombre, v, "1-100", "De config.ini [regex]", "config.ini", "", 0)
            }
        } catch as e {
            this.errores.Push("config.ini [regex]: " e.Message)
        }
        if (tmp != "")
            try FileDelete(tmp)
    }

    ; --------------------------------------------------------------- menú
    _ConstruirMenu() {
        m := Menu()
        this.ultimoMenu := []
        act := this._Buscar(this.activo)
        usados := Map()
        Etq(p) {
            s := StrReplace(p["nombre"], "&", "&&")
            if (StrLen(p["regex"]) > RegexButton.LIMITE)
                s .= " (!)"
            if !(p["min"] <= 1 && p["max"] >= 100)
                s .= "`tNv " (p["max"] >= 100 ? p["min"] "+" : p["min"] "-" p["max"])
            base := s, i := 2
            while usados.Has(s)
                s := base " (" i++ ")"
            usados[s] := 1
            return s
        }
        cab := act ? "Copiar: " StrReplace(act["nombre"], "&", "&&") : "Copiar (no hay presets)"
        m.Add(cab, ObjBindMethod(RegexButton, "_EvItem", this.gui.Hwnd, "copiar", 0))
        if act
            m.Default := cab
        else
            m.Disable(cab)
        this.ultimoMenu.Push(cab)
        m.Add()
        subs := Map(), ordenSubs := [], hayIni := false
        for i, p in this.lista {
            if (p["origen"] = "config.ini") {
                hayIni := true
                continue
            }
            destino := m
            if (p["grupo"] != "") {
                if !subs.Has(p["grupo"])
                    subs[p["grupo"]] := Menu(), ordenSubs.Push(p["grupo"])
                destino := subs[p["grupo"]]
            }
            e := Etq(p)
            destino.Add(e, ObjBindMethod(RegexButton, "_EvItem", this.gui.Hwnd, "elegir", i))
            if (p["nombre"] == this.activo)
                destino.Check(e)
            this.ultimoMenu.Push((p["grupo"] != "" ? p["grupo"] " > " : "") e)
        }
        for gname in ordenSubs {
            e := StrReplace(gname, "&", "&&")
            m.Add(e, subs[gname])
            this.ultimoMenu.Push(e " >")
        }
        if hayIni {
            m.Add()
            h := "Mis regex (config.ini)"
            m.Add(h, (*) => 0), m.Disable(h)
            this.ultimoMenu.Push(h)
            for i, p in this.lista {
                if (p["origen"] != "config.ini")
                    continue
                e := Etq(p)
                m.Add(e, ObjBindMethod(RegexButton, "_EvItem", this.gui.Hwnd, "elegir", i))
                if (p["nombre"] == this.activo)
                    m.Check(e)
                this.ultimoMenu.Push(e)
            }
        }
        m.Add()
        au := "Automático según el nivel (" this.nivel ")"
        m.Add(au, ObjBindMethod(RegexButton, "_EvItem", this.gui.Hwnd, "auto", 0))
        if (this.elegido = "")
            m.Check(au)
        re := "Recargar presets"
        m.Add(re, ObjBindMethod(RegexButton, "_EvItem", this.gui.Hwnd, "recargar", 0))
        this.ultimoMenu.Push(au, re)
        return m
    }

    _MostrarMenu() {
        previa := WinExist("A")
        m := this._ConstruirMenu()
        m.Show()          ; bloquea hasta que se cierra el menú
        ; Windows obliga a activar el programa para el menú: devolver el foco a quien lo tenía
        if (previa && previa != this.gui.Hwnd && WinExist("ahk_id " previa) && !WinActive("ahk_id " previa))
            try WinActivate("ahk_id " previa)
    }

    ; ---------------------------------------------------------- despachadores
    static _De(hwnd) {
        if !RegexButton._inst.Has(hwnd)
            return 0
        return ObjFromPtrAddRef(RegexButton._inst[hwnd])
    }

    static _EvClick(ctrl, *) {
        if (o := RegexButton._De(ctrl.Gui.Hwnd))
            o.CopyActive()
    }

    static _EvMenuCtx(g, *) {
        if (o := RegexButton._De(g.Hwnd))
            o._MostrarMenu()
    }

    static _EvItem(hwnd, accion, i, *) {
        if !(o := RegexButton._De(hwnd))
            return
        switch accion {
            case "copiar": o.CopyActive()
            case "elegir":
                if (i >= 1 && i <= o.lista.Length) {
                    o.elegido := o.lista[i]["nombre"]
                    o._Activar(o.elegido)
                    o._Copiar(o.lista[i])
                }
            case "auto": o.SetActive("")
            case "recargar":
                n := o.Reload()
                o._Tip(n " presets cargados" (o.errores.Length ? " (" o.errores.Length " avisos)" : ""))
        }
    }

    ; WM_MOUSEACTIVATE: el clic no activa la ventana (MA_NOACTIVATE)
    static _OnMouseActivate(wParam, lParam, msg, hwnd) {
        if RegexButton._inst.Has(wParam) || RegexButton._inst.Has(hwnd)
            return RegexButton.MA_NOACTIVATE
        raiz := DllCall("GetAncestor", "ptr", hwnd, "uint", RegexButton.GA_ROOT, "ptr")
        if RegexButton._inst.Has(raiz)
            return RegexButton.MA_NOACTIVATE
    }

    ; ---------------------------------------------------------- utilidades
    static _Str(m, k, d := "") => (m is Map && m.Has(k) && m[k] != "") ? String(m[k]) : d
    static _Clamp(v, lo, hi) => v < lo ? lo : v > hi ? hi : v

    static _Escala(f) {
        if (f is String)
            f := Trim(StrReplace(f, ",", "."))
        return (IsNumber(f) && f > 0) ? Max(0.5, Min(4.0, f + 0)) : 1.0
    }

    ; "1-100" | "30+" | "15" | "" -> min, max
    static _Tramo(s, &a, &b) {
        s := StrReplace(Trim(s), " ")
        a := 1, b := 100
        if RegExMatch(s, "^(\d+)-(\d+)$", &m)
            a := Integer(m[1]), b := Integer(m[2])
        else if RegExMatch(s, "^(\d+)\+$", &m)
            a := Integer(m[1])
        else if RegExMatch(s, "^(\d+)$", &m)
            a := b := Integer(m[1])
        if (a > b)
            t := a, a := b, b := t
    }

    static _EsUtf16(ruta) {
        try {
            f := FileOpen(ruta, "r")
            enc := f.Encoding
            f.Close()
            return (enc = "UTF-16")
        }
        return false
    }
}
