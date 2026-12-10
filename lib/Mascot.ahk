#Requires AutoHotkey v2.0
; =============================================================================
; Mascot.ahk — mascota animada de Hooded Helper (varias mascotas seleccionables: encapuchado, pícaro...)
;
; Uso:
;   m := Mascot(A_ScriptDir, Map("escala", 1.0, "alto", 84, "opacidad", 255, "personaje", "picaro"))
;   m.AnchorTo(x, y)              ; punto de apoyo de los pies (centro abajo), px de pantalla
;   m.Show(), m.Hide(), m.IsVisible()
;   m.SetState("aviso", 4000)     ; fuego azul durante 4 s y vuelta a idle
;   m.SetState("nivel")           ; salto + cartel GOD, una vez, y vuelta a idle
;   m.SetState("dormido")         ; tenue con "z", en bucle (durMs > 0: vuelve a idle al acabar)
;   m.SetState("idle")            ; flotación suave en bucle
;   m.SetOpacity(0-255), m.SetScale(f)
;   m.State, m.Frame, m.Hwnd, m.Bounds() -> Map(x, y, w, h) de la ventana en pantalla
;   m.OnStateChange := (estado) => ...   ; opcional, se llama en cada cambio de estado
;   m.Destroy()                   ; opcional: libera ya (si no, al soltar la última referencia)
;   Mascot.List(dir)              ; -> Array de Map(id, nombre, icono, carpeta) de las mascotas instaladas
;   m.SetCharacter("picaro")      ; cambia de mascota en caliente (true/false); m.Character = id actual
;
; dir: carpeta del programa (usa dir\assets\mascota) o directamente la de los fotogramas.
; cfg (Map, todo opcional): escala (1.0, el factor DPI × letra del main), alto (84 = alto del
; personaje en px a escala 1), opacidad (0-255, 255), personaje ("encapuchado" = nombre de la
; subcarpeta de assets\mascota; si no existe se usa el encapuchado o la primera que haya).
; Mascotas: assets\mascota\<id>\<prefijo>_NN.png + info.ini ([general] nombre, altoPersonaje,
; icono; por animación frames, fps, w, h, pie, bucle, prefijo) + icono.png (128 px, para el
; selector de ajustes). Los genera tools/generar_mascota.py (personaje a 168 px). Compatibilidad:
; si hay un info.ini suelto en assets\mascota (versión vieja, una sola mascota) cuenta como
; "encapuchado" cuando no existe la subcarpeta encapuchado\.
;
; Detalles:
; - Ventana propia WS_EX_LAYERED dibujada con UpdateLayeredWindow (transparencia por píxel,
;   DIB de 32 bits premultiplicado, BLENDFUNCTION.SourceConstantAlpha = opacidad), NOACTIVATE,
;   click-through (WS_EX_TRANSPARENT), ToolWindow, AlwaysOnTop. GDI+ por DllCall, sin librerías.
; - Carga perezosa: cada fotograma se lee del PNG la primera vez que se muestra, se reescala UNA
;   vez a la escala actual (GdipDrawImageRectI con interpolación bicúbica de alta calidad) a un
;   bitmap PARGB en memoria y se guarda en caché (el PNG queda libre, el actualizador puede
;   sustituirlo). SetScale vacía la caché. "nivel" libera sus fotogramas al terminar (se usa poco).
; - Un temporizador por animación a su fps; mientras está oculta no se dibuja.
; - Mientras suena "nivel", las peticiones de otro estado se guardan y se aplican al terminar el
;   salto (la última gana); así un aviso simultáneo no corta el cartel GOD. "nivel" sí reinicia.
; - "aviso" con durMs = 0 dura Mascot.AVISO_MS_DEFECTO (4000 ms).
; - AnchorTo: la ventana crece hacia arriba desde los pies (el salto mide ~1,9× el personaje).
;   Si no cabe en el monitor del punto de apoyo, se limita a sus bordes (el personaje baja/se desplaza).
; - Si faltan info.ini o los PNG, la clase no falla: ok = false, error = motivo, y no muestra nada.
; =============================================================================

class Mascot {
    static AVISO_MS_DEFECTO := 4000
    static ESTADOS := ["idle", "aviso", "nivel", "dormido"]
    static _gdipToken := 0, _gdipModulo := 0, _instancias := 0

    __New(dir, cfg := "") {
        cfg := (cfg is Map) ? cfg : Map()
        this.dirBase := Mascot._Base(dir)
        pedido := cfg.Has("personaje") && Trim(cfg["personaje"]) != "" ? Trim(cfg["personaje"]) : "encapuchado"
        this.personaje := Mascot._Resolver(this.dirBase, pedido, &carpeta)
        this.dirAssets := carpeta
        this.escala := cfg.Has("escala") && IsNumber(cfg["escala"]) && cfg["escala"] > 0 ? cfg["escala"] + 0 : 1.0
        this.alto := cfg.Has("alto") && IsNumber(cfg["alto"]) && cfg["alto"] > 0 ? cfg["alto"] + 0 : 84
        this.opacidad := cfg.Has("opacidad") && IsNumber(cfg["opacidad"]) ? Mascot._Clamp(Round(cfg["opacidad"]), 0, 255) : 255
        this.ok := false, this.error := ""
        this.anims := Map(), this.cache := Map()
        this.altoPj := 168
        this.estado := "idle", this.fotograma := 0, this.visible := false
        this.pendiente := ""                       ; [estado, durMs] pedido durante "nivel"
        this.ax := A_ScreenWidth // 2, this.ay := A_ScreenHeight - 60
        this.winX := 0, this.winY := 0, this.winW := 0, this.winH := 0
        this.hdc := 0, this.hbm := 0, this.hbmViejo := 0, this.bits := 0, this.gWin := 0, this.dibW := 0, this.dibH := 0
        this.OnStateChange := ""
        this.timerActivo := false, this.periodo := 0
        ; los temporizadores guardan solo la dirección del objeto (sin referencia circular),
        ; así __Delete se ejecuta al soltar la última referencia y los para
        p := ObjPtr(this)
        this._fnTick := ObjBindMethod(Mascot, "_Despachar", p, "_Tick")
        this._fnFin := ObjBindMethod(Mascot, "_Despachar", p, "_FinDuracion")

        this._LeerInfo()
        Mascot._GdipIniciar()
        this.gdipPropio := true
        ; WS_EX_LAYERED 0x80000 · WS_EX_NOACTIVATE 0x08000000 · WS_EX_TRANSPARENT 0x20 (click-through)
        this.gui := Gui("-Caption +ToolWindow +AlwaysOnTop -DPIScale +E0x80000 +E0x08000000 +E0x20")
        this.gui.MarginX := 0, this.gui.MarginY := 0
        this.hVentana := this.gui.Hwnd
        this.blend := Buffer(4, 0)
        this._ActualizarBlend()
    }

    __Delete() => this.Destroy()

    ; ---------------------------------------------------------------- API pública
    State => this.estado
    Character => this.personaje
    Frame => this.fotograma
    Hwnd => this.hVentana

    Show() {
        if !this.ok || !this.HasProp("gui") || !this.gui
            return
        if !this.visible {
            this.visible := true
            this._Render()
            this.gui.Show("NA")
            WinSetExStyle("+0x20", "ahk_id " this.hVentana)          ; click-through (otra vez, por si acaso)
            this._Render()
        }
        this._ProgramarTick()
    }

    Hide() {
        if !this.HasProp("gui") || !this.gui
            return
        this.visible := false
        this._PararTick()
        this.gui.Hide()
    }

    IsVisible() => this.visible

    AnchorTo(x, y) {
        this.ax := Round(x), this.ay := Round(y)
        if this.visible
            this._Render()
    }

    SetState(estado, durMs := 0) {
        estado := StrLower(Trim(estado))
        if !this.anims.Has(estado)
            return false
        durMs := IsNumber(durMs) ? Max(0, Round(durMs)) : 0
        if (this.estado = "nivel" && estado != "nivel") {     ; no cortar el salto: se aplica al acabar
            this.pendiente := [estado, durMs]
            return true
        }
        SetTimer(this._fnFin, 0)
        if (estado = this.estado && this.anims[estado]["bucle"] && estado != "aviso") {
            if durMs                                      ; mismo bucle: no reinicia, solo programa el final
                SetTimer(this._fnFin, -durMs)
            return true
        }
        anterior := this.estado
        this.estado := estado
        this.fotograma := 0
        this.pendiente := ""
        if (estado = "aviso")
            durMs := durMs || Mascot.AVISO_MS_DEFECTO
        if (durMs && estado != "idle" && estado != "nivel")
            SetTimer(this._fnFin, -durMs)
        if (anterior = "nivel" && estado != "nivel")
            this._LiberarAnim("nivel")
        if this.visible {
            this._Render()
            this._ProgramarTick()
        }
        if (anterior != estado && this.OnStateChange)
            try (this.OnStateChange)(estado)
        return true
    }

    SetOpacity(a) {
        this.opacidad := Mascot._Clamp(Round(a), 0, 255)
        this._ActualizarBlend()
        if this.visible
            this._Render()
    }

    SetScale(f) {
        if !IsNumber(f) || f <= 0 || Abs(f - this.escala) < 0.0001
            return
        this.escala := f + 0
        for nombre in this.cache.Clone()
            this._LiberarAnim(nombre)
        if this.visible
            this._Render()
    }

    ; Mascotas instaladas en dir (carpeta del programa, o assets\mascota): Array de
    ; Map(id, nombre, icono (ruta de icono.png o ""), carpeta). El encapuchado primero, luego por nombre.
    static List(dir) {
        base := Mascot._Base(dir)
        lista := []
        loop files base "\*", "D" {
            if FileExist(A_LoopFileFullPath "\info.ini")
                lista.Push(Mascot._Ficha(A_LoopFileName, A_LoopFileFullPath))
        }
        tieneEnc := false
        for f in lista
            tieneEnc := tieneEnc || f["id"] = "encapuchado"
        if !tieneEnc && FileExist(base "\info.ini")                 ; versión vieja: una sola mascota suelta
            lista.Push(Mascot._Ficha("encapuchado", base))
        ; orden: encapuchado primero, luego alfabético por nombre (inserción, son pocas)
        loop lista.Length - 1 {
            j := A_Index + 1, x := lista[j]
            while (j > 1 && Mascot._Antes(x, lista[j - 1])) {
                lista[j] := lista[j - 1], j -= 1
            }
            lista[j] := x
        }
        return lista
    }

    ; Cambia de mascota en caliente: vacía la caché, lee su info.ini y sigue en el mismo estado si
    ; la nueva lo tiene (si no, idle). Devuelve false (y no cambia nada) si no existe o le faltan fotogramas.
    SetCharacter(id) {
        id := Trim(id)
        if (id = "")
            return false
        carpeta := Mascot._Carpeta(this.dirBase, id)
        if (carpeta = "")
            return false
        if (carpeta = this.dirAssets && this.ok) {
            this.personaje := id
            return true
        }
        info := Mascot._LeerInfoDe(carpeta)
        if !info["ok"]
            return false
        for nombre in this.cache.Clone()
            this._LiberarAnim(nombre)
        this.dirAssets := carpeta, this.personaje := id
        this.anims := info["anims"], this.altoPj := info["altoPj"]
        this.ok := true, this.error := ""
        if !this.anims.Has(this.estado) {
            this.estado := "idle", this.pendiente := ""
            SetTimer(this._fnFin, 0)
        }
        this.fotograma := 0
        if this.visible {
            this._Render()
            this.timerActivo := false                  ; el fps puede cambiar
            this._ProgramarTick()
        }
        return true
    }

    Bounds() => Map("x", this.winX, "y", this.winY, "w", this.winW, "h", this.winH)

    ; Tamaño en px de pantalla de una animación a la escala actual: Map(w, h, pie)
    SizeOf(estado := "") {
        a := this.anims[estado = "" ? this.estado : estado]
        k := this._K()
        return Map("w", Max(1, Round(a["w"] * k)), "h", Max(1, Round(a["h"] * k)), "pie", Round(a["pie"] * k))
    }

    Destroy() {
        if !this.HasProp("_fnTick")
            return
        try SetTimer(this._fnTick, 0)
        try SetTimer(this._fnFin, 0)
        this.timerActivo := false
        if this.HasProp("gui") && this.gui {
            try this.gui.Destroy()
            this.gui := ""
        }
        if this.HasProp("cache") {
            for nombre in this.cache.Clone()
                this._LiberarAnim(nombre)
        }
        this._LiberarDib()
        if this.HasProp("gdipPropio") && this.gdipPropio {
            this.gdipPropio := false
            Mascot._GdipSoltar()
        }
        this.visible := false
    }

    ; ---------------------------------------------------------------- interno
    static _Despachar(ptr, metodo) {
        try obj := ObjFromPtrAddRef(ptr)
        catch
            return
        obj.%metodo%()
    }

    static _Clamp(v, lo, hi) => v < lo ? lo : v > hi ? hi : v

    _K() => this.escala * this.alto / this.altoPj

    _LeerInfo() {
        info := Mascot._LeerInfoDe(this.dirAssets)
        this.anims := info["anims"], this.altoPj := info["altoPj"]
        this.ok := info["ok"], this.error := info["error"]
    }

    ; carpeta de assets\mascota (o dir si ya es la de los fotogramas / la de las mascotas)
    static _Base(dir) {
        dir := RTrim(dir, "\/")
        return DirExist(dir "\assets\mascota") ? dir "\assets\mascota" : dir
    }

    ; carpeta de la mascota id dentro de base, o "" si no está
    static _Carpeta(base, id) {
        if (id != "" && FileExist(base "\" id "\info.ini"))
            return base "\" id
        if (id = "encapuchado" && FileExist(base "\info.ini"))     ; versión vieja (una sola mascota)
            return base
        return ""
    }

    ; id realmente usado: el pedido, si no el encapuchado, si no la primera mascota que haya; si no
    ; hay ninguna, base (dir pasado directamente con los fotogramas, o carpeta vacía -> ok = false)
    static _Resolver(base, pedido, &carpeta) {
        for id in [pedido, "encapuchado"] {
            carpeta := Mascot._Carpeta(base, id)
            if (carpeta != "")
                return id
        }
        for f in Mascot.List(base) {
            carpeta := f["carpeta"]
            return f["id"]
        }
        carpeta := base
        SplitPath(base, &nom)
        return nom
    }

    static _Ficha(id, carpeta) {
        ini := carpeta "\info.ini"
        nombre := Trim(IniRead(ini, "general", "nombre", ""))
        if (nombre = "")
            nombre := id = "encapuchado" ? "Encapuchado" : StrUpper(SubStr(id, 1, 1)) SubStr(id, 2)
        ico := carpeta "\" IniRead(ini, "general", "icono", "icono.png")
        return Map("id", id, "nombre", nombre, "icono", FileExist(ico) ? ico : "", "carpeta", carpeta)
    }

    static _Antes(a, b) {
        if (a["id"] = "encapuchado") != (b["id"] = "encapuchado")
            return a["id"] = "encapuchado"
        return StrCompare(a["nombre"], b["nombre"]) < 0
    }

    ; Lee info.ini de una carpeta de mascota -> Map(ok, error, anims, altoPj)
    static _LeerInfoDe(carpeta) {
        r := Map("ok", false, "error", "", "anims", Map(), "altoPj", 168)
        ini := carpeta "\info.ini"
        if !FileExist(ini) {
            r["error"] := "No existe " ini
            return r
        }
        r["altoPj"] := Max(1, IniRead(ini, "general", "altoPersonaje", 168) + 0)
        for nombre in Mascot.ESTADOS {
            fr := IniRead(ini, nombre, "frames", 0) + 0
            if fr < 1
                continue
            a := Map("frames", fr,
                "fps", Mascot._Clamp(IniRead(ini, nombre, "fps", 12) + 0, 1, 60),
                "w", IniRead(ini, nombre, "w", 0) + 0, "h", IniRead(ini, nombre, "h", 0) + 0,
                "pie", IniRead(ini, nombre, "pie", 0) + 0,
                "bucle", (IniRead(ini, nombre, "bucle", 1) + 0) ? 1 : 0,
                "prefijo", IniRead(ini, nombre, "prefijo", nombre))
            if a["w"] < 1 || a["h"] < 1
                continue
            if !FileExist(Mascot._RutaEn(carpeta, a, 0))
                continue
            r["anims"][nombre] := a
        }
        if !r["anims"].Has("idle") {
            r["error"] := "Faltan los fotogramas de idle en " carpeta
            return r
        }
        r["ok"] := true
        return r
    }

    static _RutaEn(carpeta, a, i) => carpeta "\" a["prefijo"] "_" Format("{:02}", i) ".png"
    _Ruta(a, i) => Mascot._RutaEn(this.dirAssets, a, i)

    ; Fotograma i de la animación (bitmap GDI+ PARGB ya reescalado), cargado bajo demanda
    _Bitmap(nombre, i) {
        if !this.cache.Has(nombre) {
            arr := []
            arr.Length := this.anims[nombre]["frames"]
            this.cache[nombre] := arr
        }
        arr := this.cache[nombre]
        if arr.Has(i + 1) && arr[i + 1]
            return arr[i + 1]
        a := this.anims[nombre]
        k := this._K()
        w := Max(1, Round(a["w"] * k)), h := Max(1, Round(a["h"] * k))
        src := 0
        if DllCall("gdiplus\GdipCreateBitmapFromFile", "WStr", this._Ruta(a, i), "Ptr*", &src) || !src {
            arr[i + 1] := 0
            return 0
        }
        bmp := 0, g := 0
        DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", w, "Int", h, "Int", 0, "Int", 0xE200B  ; PARGB
            , "Ptr", 0, "Ptr*", &bmp)
        if bmp {
            DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &g)
            DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", g, "Int", 7)     ; HighQualityBicubic
            DllCall("gdiplus\GdipSetPixelOffsetMode", "Ptr", g, "Int", 4)       ; HighQuality
            DllCall("gdiplus\GdipSetCompositingQuality", "Ptr", g, "Int", 2)    ; HighQuality
            DllCall("gdiplus\GdipDrawImageRectI", "Ptr", g, "Ptr", src, "Int", 0, "Int", 0, "Int", w, "Int", h)
            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", g)
        }
        DllCall("gdiplus\GdipDisposeImage", "Ptr", src)      ; suelta el archivo
        arr[i + 1] := bmp
        return bmp
    }

    _LiberarAnim(nombre) {
        if !this.cache.Has(nombre)
            return
        for bmp in this.cache[nombre] {
            if IsSet(bmp) && bmp
                DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
        }
        this.cache.Delete(nombre)
    }

    _AsegurarDib(w, h) {
        if (this.hdc && w = this.dibW && h = this.dibH)
            return true
        this._LiberarDib()
        bi := Buffer(40, 0)
        NumPut("UInt", 40, "Int", w, "Int", -h, "UShort", 1, "UShort", 32, "UInt", 0, bi)   ; de arriba abajo
        this.hdc := DllCall("gdi32\CreateCompatibleDC", "Ptr", 0, "Ptr")
        bits := 0
        this.hbm := DllCall("gdi32\CreateDIBSection", "Ptr", this.hdc, "Ptr", bi, "UInt", 0, "Ptr*", &bits, "Ptr", 0, "UInt", 0, "Ptr")
        if !this.hdc || !this.hbm {
            this._LiberarDib()
            return false
        }
        this.bits := bits
        this.hbmViejo := DllCall("gdi32\SelectObject", "Ptr", this.hdc, "Ptr", this.hbm, "Ptr")
        g := 0
        DllCall("gdiplus\GdipCreateFromHDC", "Ptr", this.hdc, "Ptr*", &g)
        this.gWin := g
        DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", g, "Int", 5)         ; 1:1, vecino más próximo
        DllCall("gdiplus\GdipSetPixelOffsetMode", "Ptr", g, "Int", 4)
        this.dibW := w, this.dibH := h
        return true
    }

    _LiberarDib() {
        if this.gWin
            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", this.gWin), this.gWin := 0
        if this.hdc && this.hbmViejo
            DllCall("gdi32\SelectObject", "Ptr", this.hdc, "Ptr", this.hbmViejo, "Ptr")
        if this.hbm
            DllCall("gdi32\DeleteObject", "Ptr", this.hbm), this.hbm := 0
        if this.hdc
            DllCall("gdi32\DeleteDC", "Ptr", this.hdc), this.hdc := 0
        this.hbmViejo := 0, this.dibW := 0, this.dibH := 0, this.bits := 0
    }

    _ActualizarBlend() {
        ; BLENDFUNCTION: AC_SRC_OVER, 0, SourceConstantAlpha, AC_SRC_ALPHA
        NumPut("UChar", 0, "UChar", 0, "UChar", this.opacidad, "UChar", 1, this.blend)
    }

    _Render() {
        if !this.ok || !this.HasProp("gui") || !this.gui
            return
        a := this.anims[this.estado]
        sz := this.SizeOf()
        w := sz["w"], h := sz["h"]
        bmp := this._Bitmap(this.estado, Mascot._Clamp(this.fotograma, 0, a["frames"] - 1))
        if !bmp || !this._AsegurarDib(w, h)
            return
        ; posición: pies en (ax, ay); la ventana sube desde ahí. Limitar al monitor del punto de apoyo.
        x := this.ax - w // 2
        y := this.ay + sz["pie"] - h
        Mascot._Monitor(this.ax, this.ay, &ml, &mt, &mr, &mb)
        x := Mascot._Clamp(x, ml, Max(ml, mr - w))
        y := Mascot._Clamp(y, mt, Max(mt, mb - h))
        ; borrar a transparente escribiendo ceros en el DIB (GdipGraphicsClear sobre un HDC no
        ; siempre pone el alfa a 0 y quedarían restos de fotogramas anteriores)
        DllCall("gdiplus\GdipFlush", "Ptr", this.gWin, "Int", 1)
        DllCall("msvcrt\memset", "Ptr", this.bits, "Int", 0, "UPtr", w * h * 4, "Cdecl Ptr")
        DllCall("gdiplus\GdipDrawImageRectI", "Ptr", this.gWin, "Ptr", bmp, "Int", 0, "Int", 0, "Int", w, "Int", h)
        pt := Buffer(8), tam := Buffer(8), org := Buffer(8, 0)
        NumPut("Int", x, "Int", y, pt), NumPut("Int", w, "Int", h, tam)
        DllCall("user32\UpdateLayeredWindow", "Ptr", this.hVentana, "Ptr", 0, "Ptr", pt, "Ptr", tam
            , "Ptr", this.hdc, "Ptr", org, "UInt", 0, "Ptr", this.blend, "UInt", 2)   ; ULW_ALPHA
        this.winX := x, this.winY := y, this.winW := w, this.winH := h
    }

    static _Monitor(x, y, &l, &t, &r, &b) {
        n := MonitorGetCount()
        loop n {
            MonitorGet(A_Index, &l, &t, &r, &b)
            if (x >= l && x < r && y >= t && y <= b)
                return
        }
        MonitorGet(MonitorGetPrimary(), &l, &t, &r, &b)
    }

    _ProgramarTick() {
        if !this.visible || !this.ok
            return
        p := Max(10, Round(1000 / this.anims[this.estado]["fps"]))
        if (this.timerActivo && p = this.periodo)
            return
        SetTimer(this._fnTick, p)
        this.timerActivo := true, this.periodo := p
    }

    _PararTick() {
        SetTimer(this._fnTick, 0)
        this.timerActivo := false
    }

    _Tick() {
        if !this.visible
            return this._PararTick()
        a := this.anims[this.estado]
        this.fotograma += 1
        if (this.fotograma >= a["frames"]) {
            if a["bucle"]
                this.fotograma := 0
            else {                                     ; "nivel" terminado
                sig := this.pendiente
                this.pendiente := ""
                this.estado := "idle"                  ; salir de "nivel" antes de aplicar lo pendiente
                this.fotograma := 0
                this._LiberarAnim("nivel")
                if (sig && sig[1] != "idle") {
                    this.SetState(sig[1], sig[2])      ; desde idle: aviso/dormido pedidos durante el salto
                } else {
                    this._Render(), this._ProgramarTick()
                    if this.OnStateChange
                        try (this.OnStateChange)("idle")
                }
                return
            }
        }
        this._Render()
    }

    _FinDuracion() {
        if (this.estado != "idle" && this.estado != "nivel")
            this.SetState("idle")
    }

    static _GdipIniciar() {
        if (Mascot._instancias = 0) {
            if !Mascot._gdipModulo
                Mascot._gdipModulo := DllCall("kernel32\LoadLibrary", "Str", "gdiplus", "Ptr")
            si := Buffer(24, 0)                          ; GdiplusStartupInput (x64)
            NumPut("UInt", 1, si)
            tok := 0
            DllCall("gdiplus\GdiplusStartup", "UPtr*", &tok, "Ptr", si, "Ptr", 0)
            Mascot._gdipToken := tok
        }
        Mascot._instancias += 1
    }

    static _GdipSoltar() {
        Mascot._instancias -= 1
        if (Mascot._instancias <= 0) {
            Mascot._instancias := 0
            if Mascot._gdipToken
                DllCall("gdiplus\GdiplusShutdown", "UPtr", Mascot._gdipToken)
            Mascot._gdipToken := 0
        }
    }
}
