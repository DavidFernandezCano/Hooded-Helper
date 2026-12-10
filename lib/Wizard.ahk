#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\Config.ahk
#Include %A_LineFile%\..\GamePaths.ahk
#Include %A_LineFile%\..\I18n.ahk
#Include %A_LineFile%\..\BuildData.ahk
#Include %A_LineFile%\..\BuildPreview.ahk
; =============================================================================
; Wizard.ahk — asistente de primer arranque de Hooded Helper
;
;   wiz := Wizard(dir, cfg)                    ; dir = carpeta del programa, cfg = Config.Load(...)
;   wiz.OnFinish := (cfgNueva) => ...          ; al pulsar Terminar o Saltar (o cerrar la ventana)
;   wiz.OnTestToast := () => ...               ; botón "Lanzar aviso de prueba" (paso 4)
;   wiz.OnImport := () => ...                  ; opcional: enlace "Importar una build…" del paso 5
;                                              ;   (tras importar, llamar a wiz.RefreshBuilds(archivo))
;   wiz.Show()
;
; Pasos: 1 bienvenida (qué lee y qué no; sustituye al MsgBox del primer arranque),
;        2 Client.txt (FindClientLog, Buscar…, estado ✓/✗), 3 posición del panel y de los
;        avisos + tamaño, 4 aviso de prueba, 5 build, 6 resumen y atajos.
; cfgNueva = el Map cfg completo (copia) con: general.rutaLog, general.escala ("auto" | 100 |
; 125 | 150 | 200), general.build, general.buildAuto, posicion.panelX/panelY y avisos.x/avisos.y
; (con avisos.direccion = "arriba", avisos.y es el borde de abajo del primer aviso; también se rellenan
; las claves antiguas posicion.avisosX/avisosY con la esquina de arriba, que Config.Normalize pasa a [avisos])
; (px de pantalla del monitor principal, calculados con el tamaño elegido). El resto de claves
; se conservan tal cual. El asistente NO escribe config.ini: lo guarda quien recibe OnFinish.
;
; Más API (también la usa tests/demo_wizard.ahk):
;   wiz.GetConfig()            cfg tal y como quedaría ahora (para el aviso de prueba, p. ej.)
;   wiz.Next(), wiz.Back(), wiz.GoTo(n), wiz.Skip(), wiz.Finish(), wiz.Hide(), wiz.IsVisible()
;   wiz.Paso                   paso actual (1-6);  wiz.Saltado = true si se terminó con Saltar/cerrar
;   wiz.SetLogPath(ruta), wiz.Detect()          ruta de Client.txt a mano / volver a detectar
;   wiz.Detector := () => FindClientLog()       función de detección (sustituible en pruebas)
;   wiz.SetPanelPos("izquierda" | "derecha" | "arribaDerecha")
;   wiz.SetToastPos("arribaDerecha" | "arribaCentro" | "izquierda")
;   wiz.SetScale("auto" | 100 | 125 | 150 | 200)
;   wiz.SelectBuild("" | "auto" | "Archivo.json")  "" = ninguna, "auto" = elegir sola (con o sin .json)
;   wiz.RefreshBuilds(selec := "")  vuelve a leer builds\ (y elige selec si se da)
;   wiz.PreviewBuild()         vista previa (BuildPreview, solo ver) de la build elegida; wiz.vista
;   wiz.TestToast()            igual que el botón de prueba
;   Wizard.ListBuilds(carpeta) = BuildData.ListBuilds(carpeta) (builds\*.json) ordenada por archivo:
;                              Array de Map(archivo, ruta, nombre, clase, ascendencia, version, autor, fuente,
;                              valido, error); las no válidas salen marcadas "con errores" en el paso 5
;
; Textos: I18n.T("wizard.*") (lang\es.ini / lang\en.ini); el idioma se fija con I18n.SetLang antes de crear
; el asistente. Pasos, PosPanel y PosAvisos guardan el texto en español; se muestra traducido por id.
; Ventana normal (no overlay), tema oscuro como SettingsWindow: botones planos (Text con borde),
; indicador de pasos dibujado con Text. Intro = Siguiente. Los callbacks se llaman como función.
; =============================================================================

class Wizard {
    static C := {bg: "101012", barra: "16161a", campo: "0b0b0d", borde: "2c2c30", btn: "1c1c20",
        btnBorde: "3a3a40", txt: "e8e6e3", txt2: "b8b4ad", txt3: "a9a59e", tenue: "8f8a83",
        oro: "e0b56a", verde: "7cc47f", naranja: "f0a35e", rojo: "ff7a6b", azul: "9fb4c8", lila: "c9a8ff",
        sel: "3a2f1a", selTxt: "f2d9a8", juego: "1b1d22", panelPv: "5a4626", avisosPv: "2b4258"}
    static W := 760
    static H := 520
    static Pasos := ["Bienvenida", "Client.txt", "Posición", "Prueba", "Build", "Listo"]
    static PosPanel := [["izquierda", "Izquierda"], ["derecha", "Derecha"], ["arribaDerecha", "Arriba dcha."]]
    static PosAvisos := [["arribaDerecha", "Arriba dcha."], ["arribaCentro", "Arriba centro"], ["izquierda", "Izquierda"]]
    static Escalas := ["auto", 100, 125, 150, 200]
    ; tamaño aproximado (px a escala 1) para calcular posiciones y la vista previa
    static PanelW := 350
    static PanelH := 520
    static AvisosW := 340
    static AvisosH := 230
    static Filas := 5            ; filas visibles de la lista de builds

    __New(dir, cfg) {
        this.dir := RTrim(String(dir), "\/")
        this.cfgOriginal := Config.Normalize(Config.Clone(cfg))
        this.OnFinish := (*) => 0
        this.OnTestToast := ""
        this.OnImport := ""
        this.Detector := () => FindClientLog()
        this.Paso := 1
        this.Saltado := false
        this.terminado := false
        this.mostrada := false
        this.detectado := false
        this.avisosLanzados := 0
        this.iconos := Wizard._FuenteIconos()
        this.grupos := Map()
        Loop Wizard.Pasos.Length
            this.grupos[A_Index] := []

        ; ---- estado inicial a partir de cfg ----
        g := this.cfgOriginal["general"]
        this.rutaLog := g["rutaLog"]
        this.origenLog := (this.rutaLog != "" && FileExist(this.rutaLog)) ? "config" : ""
        Wizard._Monitor(&mx, &my, &mw, &mh)
        this.mon := {x: mx, y: my, w: mw, h: mh}
        esc := g.Has("escala") ? Trim(String(g["escala"]), " `t%") : "auto"
        this.selEscala := "auto"
        for e in Wizard.Escalas
            if (String(e) = esc)
                this.selEscala := e
        this.selPanel := this._LadoPanelDeCfg()
        this.selAvisos := this._LadoAvisosDeCfg()
        this.carpetaBuilds := this.dir "\builds"
        this.builds := Wizard.ListBuilds(this.carpetaBuilds)
        this.selBuild := g["buildAuto"] ? "auto" : ""
        if (g["build"] != "") {
            a := this._BuscarBuild(g["build"])
            if (a != "")
                this.selBuild := a
        }
        this.scroll := 0

        this._Construir()
        this._PintarTodo()
    }

    ; ============================================================ API pública ==
    Show() {
        if !this.detectado {
            this.detectado := true
            if (this.origenLog = "")
                this.Detect()
        }
        this._MostrarPaso(this.Paso)
        if !this.mostrada {
            this.g.Show("w" Wizard.W " h" Wizard.H " Center")
            this.mostrada := true
        } else
            this.g.Show()
        this._Redibujar()
    }

    Hide() => this.g.Hide()
    IsVisible() => DllCall("IsWindowVisible", "ptr", this.g.Hwnd)

    Next() {
        if (this.Paso >= Wizard.Pasos.Length)
            return this.Finish()
        this.GoTo(this.Paso + 1)
    }

    Back() {
        if (this.Paso > 1)
            this.GoTo(this.Paso - 1)
    }

    GoTo(n) {
        n := Max(1, Min(Wizard.Pasos.Length, Integer(n)))
        if (n = 6)
            this._PintarResumen()
        this._MostrarPaso(n)
    }

    ; Terminar ahora con lo elegido hasta el momento (el resto, como estaba en cfg)
    Skip() {
        this.Saltado := true
        this._Terminar()
    }

    Finish() {
        this.Saltado := false
        this._Terminar()
    }

    GetConfig() {
        cfg := Config.Clone(this.cfgOriginal)
        g := cfg["general"]
        g["rutaLog"] := this.rutaLog
        g["escala"] := this.selEscala
        g["build"] := (this.selBuild = "" || this.selBuild = "auto") ? "" : this.selBuild
        if (this.selBuild = "")
            g["buildAuto"] := 0
        else if (this.selBuild = "auto")
            g["buildAuto"] := 1
        r := this._Rects()
        pos := cfg["posicion"]
        pos["panelX"] := r.panel[1], pos["panelY"] := r.panel[2]
        pos["avisosX"] := r.avisos[1], pos["avisosY"] := r.avisos[2]
        if (cfg.Has("avisos") && cfg["avisos"] is Map) {
            av := cfg["avisos"]
            av["x"] := r.avisos[1]
            av["y"] := this._AvisosArriba() ? r.avisos[2] + r.avisos[4] : r.avisos[2]
            pos["avisosX"] := "", pos["avisosY"] := ""     ; ya van en [avisos]
        }
        return cfg
    }

    SetLogPath(ruta) {
        this.rutaLog := Trim(String(ruta), " `t`"")
        this.origenLog := (this.rutaLog = "") ? "" : "manual"
        this._PintarLog()
    }

    Detect() {
        p := ""
        try {
            fn := this.Detector
            p := fn()
        }
        this.rutaLog := Trim(String(p))
        this.origenLog := (this.rutaLog = "") ? "" : "auto"
        this._PintarLog()
        return this.rutaLog
    }

    SetPanelPos(lado) {
        for o in Wizard.PosPanel
            if (o[1] = lado)
                this.selPanel := o[1]
        this._PintarPosicion()
    }

    SetToastPos(lado) {
        for o in Wizard.PosAvisos
            if (o[1] = lado)
                this.selAvisos := o[1]
        this._PintarPosicion()
    }

    SetScale(e) {
        for v in Wizard.Escalas
            if (String(v) = Trim(String(e), " %"))
                this.selEscala := v
        this._PintarPosicion()
    }

    SelectBuild(archivo) {
        archivo := Trim(String(archivo))
        if (archivo = "" || archivo = "auto") {
            this.selBuild := archivo
        } else {
            a := this._BuscarBuild(archivo)
            if (a != "")
                this.selBuild := a
        }
        ; que la fila elegida quede visible
        filas := this._FilasBuild()
        for i, f in filas
            if (f.id = this.selBuild) {
                if (i - 1 < this.scroll)
                    this.scroll := i - 1
                else if (i > this.scroll + Wizard.Filas)
                    this.scroll := i - Wizard.Filas
            }
        this._PintarBuilds()
    }

    TestToast() {
        cb := this.OnTestToast
        if !IsObject(cb) {
            this._MsgPrueba(I18n.T("wizard.p4.noConectado"), Wizard.C.naranja)
            return false
        }
        try cb()
        catch as e {
            this._MsgPrueba(I18n.T("wizard.p4.error", e.Message), Wizard.C.rojo)
            return false
        }
        this.avisosLanzados += 1
        this._MsgPrueba(I18n.T("wizard.p4.lanzado", this.avisosLanzados, this._NombreAvisosLargo()), Wizard.C.verde)
        return true
    }

    ; Vuelve a leer la carpeta de builds (p. ej. tras importar una) y elige selec si se da
    RefreshBuilds(selec := "") {
        this.builds := Wizard.ListBuilds(this.carpetaBuilds)
        if (this.selBuild != "" && this.selBuild != "auto" && this._BuscarBuild(this.selBuild) = "")
            this.selBuild := ""
        if (selec != "")
            this.SelectBuild(selec)
        else
            this._PintarBuilds()
        return this.builds.Length
    }

    ; archivo de la lista que corresponde a nombre (con o sin extensión, sin carpeta) o ""
    _BuscarBuild(nombre) {
        nombre := Trim(String(nombre), " `t`"")
        SplitPath(StrReplace(nombre, "/", "\"), &nombre)
        base := RegExReplace(nombre, "i)\.(json|txt)$")
        for b in this.builds
            if (StrLower(b["archivo"]) = StrLower(nombre))
                return b["archivo"]
        for b in this.builds
            if (StrLower(RegExReplace(b["archivo"], "i)\.json$")) = StrLower(base))
                return b["archivo"]
        return ""
    }

    ; Builds de la carpeta (builds\*.json, con BuildData.ListBuilds), ordenadas por nombre de archivo
    static ListBuilds(carpeta) {
        out := []
        carpeta := RTrim(String(carpeta), "\/")
        if (carpeta = "" || !DirExist(carpeta))
            return out
        lista := []
        try lista := BuildData.ListBuilds(carpeta)
        if !(lista is Array)
            return out
        orden := Map()
        orden.CaseSense := false
        for b in lista {
            if !(b is Map) || !b.Has("archivo")
                continue
            for k in ["ruta", "nombre", "clase", "ascendencia", "version", "autor", "fuente", "error"]
                if !b.Has(k)
                    b[k] := ""
            if (b["nombre"] = "")
                b["nombre"] := RegExReplace(b["archivo"], "i)\.json$")
            orden[b["archivo"]] := b
        }
        for k, b in orden            ; un Map se recorre en orden alfabético de clave
            out.Push(b)
        return out
    }

    ; ============================================================= construcción ==
    _Construir() {
        Pal := Wizard.C, W := Wizard.W, H := Wizard.H
        g := Gui("-DPIScale +MinimizeBox -MaximizeBox +OwnDialogs", I18n.T("wizard.titulo"))
        this.g := g
        g.BackColor := Pal.bg
        g.MarginX := 0, g.MarginY := 0
        g.OnEvent("Close", (*) => (this.Skip(), true))
        Wizard._BarraOscura(g.Hwnd)
        if FileExist(this.dir "\assets\icono.ico")
            try {
                hIco := LoadPicture(this.dir "\assets\icono.ico", "w32 h32 Icon1", &tipo)
                SendMessage(0x80, 1, hIco, g)     ; WM_SETICON (grande)
                SendMessage(0x80, 0, hIco, g)     ; WM_SETICON (pequeño)
            }

        ; ---- cabecera con el indicador de pasos (64 px) ----
        this._Rect("", 0, 0, W, 64, Pal.barra)
        this._Rect("", 0, 64, W, 1, Pal.borde)
        this.progreso := this._Rect("", 0, 63, 1, 2, Pal.oro)
        this.indic := []
        slot := (W - 32) // Wizard.Pasos.Length
        for i, nombre in Wizard.Pasos {
            x := 16 + (i - 1) * slot
            marco := this._Marco("", x, 20, 24, 24, Pal.borde)
            num := this._Txt("", Format("x{} y{} w22 h22 0x200 Center", x + 1, 21), i, 12, Pal.tenue, Pal.barra, 600)
            lab := this._Txt("", Format("x{} y20 w{} h24 0x200", x + 32, slot - 36), I18n.T("wizard.paso" i), 12, Pal.tenue, Pal.barra)
            num.OnEvent("Click", this._Cb("_ClicIndicador", i))
            lab.OnEvent("Click", this._Cb("_ClicIndicador", i))
            this.indic.Push({marco: marco, num: num, lab: lab, x: x})
        }
        this.slot := slot

        ; ---- pie (52 px) ----
        this._Rect("", 0, H - 52, W, 1, Pal.borde)
        this._Rect("", 0, H - 51, W, 51, Pal.barra)
        this.btSaltar := this._Boton("", 16, H - 41, 150, 32, I18n.T("wizard.saltar"), false, "Skip")
        this.txPaso := this._Txt("", Format("x180 y{} w200 h51 0x200", H - 51), "", 12, Pal.tenue, Pal.barra)
        this.btAtras := this._Boton("", W - 16 - 150 - 10 - 110, H - 41, 110, 32, I18n.T("wizard.atras"), false, "Back", 0xE72B)
        this.btSig := this._Boton("", W - 16 - 150, H - 41, 150, 32, I18n.T("wizard.siguiente"), true, "Next", 0xE72A)
        this.btFin := this._Boton("", W - 16 - 150, H - 41, 150, 32, I18n.T("wizard.terminar"), true, "Finish", 0xE73E)

        this._Paso1()
        this._Paso2()
        this._Paso3()
        this._Paso4()
        this._Paso5()
        this._Paso6()

        HotIfWinActive("ahk_id " g.Hwnd)
        Hotkey("Enter", (*) => this.Next(), "On")
        Hotkey("NumpadEnter", (*) => this.Next(), "On")
        HotIfWinActive()
        this._ruedaFn := ObjBindMethod(this, "_Rueda")
        OnMessage(0x020A, this._ruedaFn)
    }

    _Titulo(n, titulo, sub, w := 712) {
        Pal := Wizard.C
        this._Txt(n, "x24 y82 w" w " h32", titulo, 21, Pal.txt, Pal.bg, 600)
        this._Txt(n, "x24 y118 w" w " h40", sub, 13, Pal.txt2)
    }

    _Tarjeta(n, x, y, w, h) {
        this._Marco(n, x, y, w, h, Wizard.C.borde)
        this._Rect(n, x + 1, y + 1, w - 2, h - 2, Wizard.C.campo)
    }

    ; ---- 1 · bienvenida ----
    _Paso1() {
        Pal := Wizard.C, n := 1
        this._Titulo(n, I18n.T("wizard.p1.titulo"), I18n.T("wizard.p1.sub"), 620)
        if FileExist(this.dir "\assets\icono.ico")
            try {
                pic := this.g.Add("Picture", "x672 y78 w64 h64 BackgroundTrans Icon1", this.dir "\assets\icono.ico")
                this.grupos[n].Push(pic)
            }
        cols := [[I18n.T("wizard.p1.hace"), Pal.verde, "✓", [
                I18n.T("wizard.p1.hace1"), I18n.T("wizard.p1.hace2"), I18n.T("wizard.p1.hace3")]],
            [I18n.T("wizard.p1.nohace"), Pal.rojo, "✗", [
                I18n.T("wizard.p1.nohace1"), I18n.T("wizard.p1.nohace2"), I18n.T("wizard.p1.nohace3")]]]
        for i, col in cols {
            x := 24 + (i - 1) * 366, y := 172, w := 346
            this._Tarjeta(n, x, y, w, 204)
            this._Txt(n, Format("x{} y{} w{} h20", x + 16, y + 14, w - 32), col[1], 13, Pal.oro, Pal.campo, 600)
            yy := y + 46
            for linea in col[4] {
                this._Txt(n, Format("x{} y{} w18 h20", x + 16, yy), col[3], 13, col[2], Pal.campo, 700, "Segoe UI Symbol")
                this._Txt(n, Format("x{} y{} w{} h40", x + 40, yy, w - 56), linea, 13, Pal.txt, Pal.campo)
                yy += 50
            }
        }
        this._Txt(n, "x24 y392 w712 h20", I18n.T("wizard.p1.empezar"), 13, Pal.txt3)
        this._Txt(n, "x24 y420 w712 h20", I18n.T("wizard.p1.aficionados"), 12, Pal.tenue)
    }

    ; ---- 2 · Client.txt ----
    _Paso2() {
        Pal := Wizard.C, n := 2
        this._Titulo(n, I18n.T("wizard.p2.titulo"), I18n.T("wizard.p2.sub"))
        x := 24, y := 168, w := 712, h := 112
        this._Tarjeta(n, x, y, w, h)
        this.lgIcono := this._Txt(n, Format("x{} y{} w32 h32 0x200 Center", x + 16, y + 16), "✓", 20, Pal.verde, Pal.campo, 700, "Segoe UI Symbol")
        this.lgEstado := this._Txt(n, Format("x{} y{} w{} h24 0x200", x + 58, y + 18, w - 74), "", 15, Pal.verde, Pal.campo, 600)
        this.lgRuta := this._Txt(n, Format("x{} y{} w{} h36", x + 58, y + 46, w - 74), "", 12, Pal.txt2, Pal.campo, 400, "Consolas")
        this.lgMeta := this._Txt(n, Format("x{} y{} w{} h18", x + 58, y + 84, w - 74), "", 12, Pal.tenue, Pal.campo)
        this._Boton(n, x, y + h + 12, 120, 32, I18n.T("wizard.p2.buscar"), false, "_BuscarLog", 0xE8B7)
        this._Boton(n, x + 130, y + h + 12, 170, 32, I18n.T("wizard.p2.detectar"), false, "Detect", 0xE72C)

        y := 340
        this._Txt(n, Format("x{} y{} w{} h20", x, y, w), I18n.T("wizard.p2.dondeSuele"), 13, Pal.oro, Pal.bg, 600)
        y += 26
        for fila in [[I18n.T("wizard.p2.steam"), "…\steamapps\common\Path of Exile 2\logs\Client.txt"],
                [I18n.T("wizard.p2.independiente"), "C:\Program Files (x86)\Grinding Gear Games\Path of Exile 2\logs\Client.txt"]] {
            this._Txt(n, Format("x{} y{} w110 h20", x, y), fila[1], 12, Pal.txt3)
            this._Txt(n, Format("x{} y{} w{} h20", x + 112, y, w - 112), fila[2], 12, Pal.txt2, Pal.bg, 400, "Consolas")
            y += 22
        }
        y += 6
        this._Txt(n, Format("x{} y{} w{} h20", x, y, w),
            I18n.T("wizard.p2.ayudaSteam"), 12, Pal.txt3)
        y += 24
        this._Txt(n, Format("x{} y{} w{} h20", x, y, w),
            I18n.T("wizard.p2.sinEncontrar"), 12, Pal.tenue)
    }

    ; ---- 3 · posición y tamaño ----
    _Paso3() {
        Pal := Wizard.C, n := 3
        this._Titulo(n, I18n.T("wizard.p3.titulo"), I18n.T("wizard.p3.sub"))
        x := 24, y := 168
        this.chips := Map()
        grupos := [[I18n.T("wizard.p3.panel"), "panel", Wizard.PosPanel, 118],
            [I18n.T("wizard.p3.avisos"), "avisos", Wizard.PosAvisos, 118]]
        for gr in grupos {
            this._Txt(n, Format("x{} y{} w380 h20", x, y), gr[1], 13, Pal.oro, Pal.bg, 600)
            y += 26
            cx := x
            for o in gr[3] {
                this.chips[gr[2] "." o[1]] := this._Chip(n, cx, y, gr[4], 32, I18n.T("wizard.pos." o[1]), gr[2], o[1])
                cx += gr[4] + 8
            }
            y += 50
        }
        this._Txt(n, Format("x{} y{} w380 h20", x, y), I18n.T("wizard.p3.tamano"), 13, Pal.oro, Pal.bg, 600)
        y += 26
        cx := x
        for e in Wizard.Escalas {
            this.chips["escala." e] := this._Chip(n, cx, y, (e = "auto") ? 76 : 68, 32,
                (e = "auto") ? I18n.T("wizard.p3.auto") : e " %", "escala", e)
            cx += ((e = "auto") ? 76 : 68) + 6
        }
        y += 40
        this.psEscalaInfo := this._Txt(n, Format("x{} y{} w390 h36", x, y), "", 12, Pal.tenue)

        ; ---- vista previa ----
        vx := 430, vw := 306
        this._Txt(n, Format("x{} y168 w{} h20", vx, vw), I18n.T("wizard.p3.vista"), 13, Pal.oro, Pal.bg, 600)
        vh := Round(vw * this.mon.h / this.mon.w)
        if (vh > 180)
            vh := 180, vw := Round(vh * this.mon.w / this.mon.h), vx := 430 + (306 - vw) // 2
        vy := 196
        this.pv := {x: vx + 3, y: vy + 3, w: vw - 6, h: vh - 6}
        this._Marco(n, vx, vy, vw, vh, Pal.btnBorde)
        this._Rect(n, vx + 1, vy + 1, vw - 2, vh - 2, Pal.campo)
        this._Rect(n, vx + 2, vy + 2, vw - 4, vh - 4, Pal.juego)
        ; peana del monitor
        this._Rect(n, vx + vw // 2 - 4, vy + vh, 8, 10, Pal.btnBorde)
        this._Rect(n, vx + vw // 2 - 34, vy + vh + 10, 68, 3, Pal.btnBorde)
        ; los avisos se crean antes que el panel: en un solape queda visible el borde de ambos
        this.pvAvisos := this._Txt(n, "x0 y0 w10 h10 0x200 Center", I18n.T("wizard.p3.pvAvisos"), 12, Pal.txt, Pal.avisosPv)
        this.pvPanel := this._Txt(n, "x0 y0 w10 h10 0x200 Center", I18n.T("wizard.p3.pvPanel"), 12, Pal.txt, Pal.panelPv)
        ly := vy + vh + 22
        this._Rect(n, vx, ly + 5, 10, 10, Pal.panelPv)
        this._Txt(n, Format("x{} y{} w70 h20", vx + 16, ly), I18n.T("wizard.p3.pvPanel"), 12, Pal.txt3)
        this._Rect(n, vx + 80, ly + 5, 10, 10, Pal.avisosPv)
        this._Txt(n, Format("x{} y{} w70 h20", vx + 96, ly), I18n.T("wizard.p3.pvAvisos"), 12, Pal.txt3)
        this.pvMon := this._Txt(n, Format("x{} y{} w{} h20 Right", vx + 150, ly, vw - 150),
            this.mon.w "×" this.mon.h, 12, Pal.tenue)
        this.pvAviso := this._Txt(n, Format("x430 y{} w306 h34", ly + 24), "", 12, Pal.naranja)
    }

    ; ---- 4 · aviso de prueba ----
    _Paso4() {
        Pal := Wizard.C, n := 4
        this._Titulo(n, I18n.T("wizard.p4.titulo"), I18n.T("wizard.p4.sub"))
        this.btPrueba := this._Boton(n, 24, 172, 270, 40, I18n.T("wizard.p4.lanzar"), true, "TestToast", 0xEA8F)
        this.prMsg := this._Txt(n, "x24 y222 w390 h36", "", 12, Pal.verde)

        ; maqueta de un aviso
        x := 24, y := 270, w := 340, h := 132
        this._Txt(n, Format("x{} y{} w{} h18", x, y - 4, w), I18n.T("wizard.p4.asi"), 12, Pal.tenue)
        y += 20
        this._Marco(n, x, y, w, h, Pal.borde)
        this._Rect(n, x + 1, y + 1, w - 2, h - 2, Pal.bg)
        this._Rect(n, x + 1, y + 1, 3, h - 2, Pal.azul)
        this._Txt(n, Format("x{} y{} w{} h16", x + 16, y + 10, w - 30), I18n.T("wizard.p4.mqCab"), 12, Pal.tenue)
        this._Txt(n, Format("x{} y{} w{} h22", x + 16, y + 28, w - 30), I18n.T("wizard.p4.mqTitulo"), 15, Pal.txt, Pal.bg, 600)
        this._Txt(n, Format("x{} y{} w70 h18", x + 16, y + 58), I18n.T("wizard.p4.mqHaz"), 12, Pal.txt, Pal.bg, 700)
        this._Txt(n, Format("x{} y{} w{} h18", x + 76, y + 58, w - 92), I18n.T("wizard.p4.mqHazTxt"), 12, Pal.txt2)
        this._Txt(n, Format("x{} y{} w70 h18", x + 16, y + 80), I18n.T("wizard.p4.mqCompra"), 12, Pal.verde, Pal.bg, 700)
        this._Txt(n, Format("x{} y{} w{} h18", x + 76, y + 80, w - 92), I18n.T("wizard.p4.mqCompraTxt"), 12, Pal.txt2)
        this._Rect(n, x + 16, y + h - 14, w - 32, 3, Pal.borde)
        this._Rect(n, x + 16, y + h - 14, (w - 32) * 2 // 3, 3, Pal.azul)

        ; consejos a la derecha
        x := 424, w := 312, y := 172
        this._Txt(n, Format("x{} y{} w{} h20", x, y, w), I18n.T("wizard.p4.como"), 13, Pal.oro, Pal.bg, 600)
        y += 30
        this.prDonde := ""
        for i, linea in ["", I18n.T("wizard.p4.cierre"), I18n.T("wizard.p4.f3"), I18n.T("wizard.p4.clics")] {
            this._Txt(n, Format("x{} y{} w14 h20", x, y), "•", 13, Pal.oro)
            t := this._Txt(n, Format("x{} y{} w{} h38", x + 16, y, w - 16), linea, 12, Pal.txt)
            if (i = 1)
                this.prDonde := t
            y += 36
        }
        y += 8
        this._Tarjeta(n, x, y, w, 96)
        this._Txt(n, Format("x{} y{} w{} h18", x + 14, y + 10, w - 28), I18n.T("wizard.p4.noLoVes"), 12, Pal.naranja, Pal.campo, 600)
        this._Txt(n, Format("x{} y{} w{} h56", x + 14, y + 30, w - 28),
            I18n.T("wizard.p4.noLoVesTxt"), 12, Pal.txt2, Pal.campo)
    }

    ; ---- 5 · build ----
    _Paso5() {
        Pal := Wizard.C, n := 5
        this._Titulo(n, I18n.T("wizard.p5.titulo"), I18n.T("wizard.p5.sub"))
        x := 24, y := 168, w := 470, rh := 46
        this.filas := []
        Loop Wizard.Filas {
            fila := A_Index                 ; (dentro del for de abajo A_Index sería el del for)
            fy := y + (fila - 1) * (rh + 6)
            marco := this._Marco(n, x, fy, w, rh, Pal.borde)
            fondo := this._Rect(n, x + 1, fy + 1, w - 2, rh - 2, Pal.campo)
            radio := this._Txt(n, Format("x{} y{} w22 h{} 0x200 Center", x + 10, fy + 1, rh - 2), "○", 14, Pal.tenue, Pal.campo, 400, "Segoe UI Symbol")
            nom := this._Txt(n, Format("x{} y{} w{} h22 0x200", x + 40, fy + 4, w - 52), "", 13, Pal.txt, Pal.campo, 600)
            det := this._Txt(n, Format("x{} y{} w{} h18", x + 40, fy + 25, w - 52), "", 12, Pal.txt3, Pal.campo)
            for ctrl in [fondo, radio, nom, det]
                ctrl.OnEvent("Click", this._Cb("_ClicFila", fila))
            this.filas.Push({marco: marco, fondo: fondo, radio: radio, nom: nom, det: det, id: ""})
        }
        ; desplazamiento (solo si hay más filas que huecos)
        this.btArriba := this._Txt(n, Format("x{} y{} w26 h26 0x200 Center", x + w + 6, y), "▲", 11, Pal.txt3, Pal.btn, 400, "Segoe UI Symbol")
        this.btAbajo := this._Txt(n, Format("x{} y{} w26 h26 0x200 Center", x + w + 6, y + Wizard.Filas * (rh + 6) - 6 - 26), "▼", 11, Pal.txt3, Pal.btn, 400, "Segoe UI Symbol")
        this.btArriba.OnEvent("Click", (*) => this._Desplazar(-1))
        this.btAbajo.OnEvent("Click", (*) => this._Desplazar(1))
        this.bdPos := this._Txt(n, Format("x{} y{} w26 h40 Center", x + w + 6, y + 108), "", 12, Pal.tenue)

        x := 534, w := 202, y := 168
        this._Txt(n, Format("x{} y{} w{} h20", x, y, w), I18n.T("wizard.p5.queEs"), 13, Pal.oro, Pal.bg, 600)
        this._Txt(n, Format("x{} y{} w{} h96", x, y + 26, w),
            I18n.T("wizard.p5.queEsTxt"), 12, Pal.txt2)
        this._Txt(n, Format("x{} y{} w{} h56", x, y + 122, w),
            I18n.T("wizard.p5.sola"), 12, Pal.tenue)
        ; "Importar una build…" solo si el programa conecta OnImport (se enseña en _MostrarPaso)
        this.lnkImportar := this._Txt("", Format("x{} y{} w{} h20", x, y + 190, w), I18n.T("wizard.p5.importar"), 12, Pal.oro, Pal.bg, 600)
        this.lnkImportar.OnEvent("Click", (*) => this._Importar())
        this.lnkImportar.Visible := false
        this.lnkAbrir := this._Txt(n, Format("x{} y{} w{} h20", x, y + 190, w), I18n.T("wizard.p5.abrir"), 12, Pal.oro, Pal.bg, 600)
        this.lnkAbrir.OnEvent("Click", (*) => this._AbrirCarpetaBuilds())
        this.txLuego := this._Txt(n, Format("x{} y{} w{} h40", x, y + 218, w), I18n.T("wizard.p5.luego"), 12, Pal.tenue)
        this.yLinks := y + 190
        this.bdVacia := this._Txt(n, "x24 y440 w470 h20", "", 12, Pal.tenue)
        ; "Vista previa de la elegida": solo con una build concreta elegida (se enseña en _PintarBuilds)
        this.lnkVista := this._Txt("", "x24 y440 w470 h20", I18n.T("wizard.p5.vista"), 12, Pal.oro, Pal.bg, 600)
        this.lnkVista.OnEvent("Click", (*) => this.PreviewBuild())
        this.lnkVista.Visible := false
        this.vista := ""
    }

    ; ---- 6 · resumen ----
    _Paso6() {
        Pal := Wizard.C, n := 6
        this._Titulo(n, I18n.T("wizard.p6.titulo"), I18n.T("wizard.p6.sub"))
        x := 24, y := 168, w := 346, h := 236
        this._Tarjeta(n, x, y, w, h)
        this._Txt(n, Format("x{} y{} w{} h20", x + 16, y + 12, w - 32), I18n.T("wizard.p6.resumen"), 13, Pal.oro, Pal.campo, 600)
        this.rs := Map()
        yy := y + 44
        for fila in [["log", I18n.T("wizard.p6.fLog")], ["panel", I18n.T("wizard.p6.fPanel")],
                ["avisos", I18n.T("wizard.p6.fAvisos")], ["escala", I18n.T("wizard.p6.fEscala")],
                ["build", I18n.T("wizard.p6.fBuild")]] {
            this._Txt(n, Format("x{} y{} w80 h20", x + 16, yy), fila[2], 12, Pal.txt3, Pal.campo)
            ic := this._Txt(n, Format("x{} y{} w16 h20", x + 98, yy), "", 12, Pal.verde, Pal.campo, 700, "Segoe UI Symbol")
            v := this._Txt(n, Format("x{} y{} w{} h20", x + 118, yy, w - 134), "", 12, Pal.txt, Pal.campo)
            this.rs[fila[1]] := {ic: ic, v: v}
            yy += (fila[1] = "log") ? 50 : 34
        }
        this.rsRuta := this._Txt(n, Format("x{} y{} w{} h18", x + 118, y + 66, w - 134), "", 12, Pal.tenue, Pal.campo, 400, "Consolas")

        x := 390
        this._Tarjeta(n, x, y, w, h)
        this._Txt(n, Format("x{} y{} w{} h20", x + 16, y + 12, w - 32), I18n.T("wizard.p6.atajos"), 13, Pal.oro, Pal.campo, 600)
        this.rsAtajos := []
        yy := y + 44
        for info in [["mostrar", I18n.T("wizard.p6.aMostrar")], ["interactivo", I18n.T("wizard.p6.aInteractivo")],
                ["avisos", I18n.T("wizard.p6.aAvisos")], ["ajustes", I18n.T("wizard.p6.aAjustes")],
                ["opacidad", I18n.T("wizard.p6.aOpacidad")]] {
            caja := this._Caja(n, x + 16, yy, 170, 26, "")
            this._Txt(n, Format("x{} y{} w{} h26 0x200", x + 198, yy, w - 210), info[2], 12, Pal.txt, Pal.campo)
            this.rsAtajos.Push([info[1], caja])
            yy += 34
        }
        this._Txt(n, "x24 y418 w712 h20",
            I18n.T("wizard.p6.pie", this._Tecla(this.cfgOriginal["atajos"]["ajustes"])),
            12, Pal.tenue)
    }

    ; =================================================================== pintar ==
    _PintarTodo() {
        this._PintarLog()
        this._PintarPosicion()
        this._PintarBuilds()
        this._PintarResumen()
    }

    _MostrarPaso(n) {
        this.Paso := n
        for i, ctrls in this.grupos
            for ctrl in ctrls
                ctrl.Visible := (i = n)
        Pal := Wizard.C
        for i, it in this.indic {
            if (i < n)
                fondo := Pal.barra, borde := Pal.verde, colNum := Pal.verde, txt := "✓", colLab := Pal.txt3
            else if (i = n)
                fondo := Pal.oro, borde := Pal.oro, colNum := Pal.bg, txt := i, colLab := Pal.txt
            else
                fondo := Pal.barra, borde := Pal.borde, colNum := Pal.tenue, txt := i, colLab := Pal.tenue
            for r in it.marco
                this._Recolorear(r, , borde)
            it.num.Value := txt
            it.num.SetFont((i < n) ? "w700" : "w600", (i < n) ? "Segoe UI Symbol" : "Segoe UI")
            this._Recolorear(it.num, colNum, fondo)
            it.lab.SetFont((i = n) ? "w600" : "w400")
            this._Recolorear(it.lab, colLab)
        }
        this.progreso.Move(0, , Round(this.indic[n].x + 12 + (n = Wizard.Pasos.Length ? this.slot : 0)))
        this.txPaso.Value := I18n.T("wizard.pasoDe", n, Wizard.Pasos.Length)
        this._BotonVisible(this.btAtras, n > 1)
        this._BotonVisible(this.btSig, n < Wizard.Pasos.Length)
        this._BotonVisible(this.btFin, n = Wizard.Pasos.Length)
        this._BotonVisible(this.btSaltar, n < Wizard.Pasos.Length)
        if (n = 4)
            this.prDonde.Value := I18n.T("wizard.p4.salen", this._NombreAvisosLargo())
        if (n = 5) {
            imp := IsObject(this.OnImport)
            this.lnkImportar.Visible := imp
            this.lnkAbrir.Move(, this.yLinks + (imp ? 26 : 0))
            this.txLuego.Move(, this.yLinks + (imp ? 54 : 28))
            this._PintarBuilds()
        } else
            this.lnkImportar.Visible := false, this.lnkVista.Visible := false
        this._Redibujar()
    }

    _PintarLog() {
        Pal := Wizard.C
        ruta := this.rutaLog
        existe := (ruta != "" && FileExist(ruta) && !InStr(FileExist(ruta), "D"))
        if existe {
            SplitPath(ruta, &nombre)
            raro := !RegExMatch(nombre, "i)^(Latest|Kakao)?Client\.txt$")
            est := raro ? I18n.T("wizard.log.raro")
                : (this.origenLog = "auto") ? I18n.T("wizard.log.auto")
                : (this.origenLog = "config") ? I18n.T("wizard.log.config") : I18n.T("wizard.log.manual")
            col := raro ? Pal.naranja : Pal.verde
            this.lgIcono.Value := raro ? "!" : "✓"
            this.lgEstado.Value := est
            this.lgRuta.Value := ruta
            this.lgMeta.Value := this._MetaLog(ruta)
        } else {
            col := Pal.rojo
            this.lgIcono.Value := "✗"
            this.lgEstado.Value := (ruta = "") ? I18n.T("wizard.log.noEncontrado") : I18n.T("wizard.log.noExiste")
            this.lgRuta.Value := (ruta = "") ? I18n.T("wizard.log.ayuda") : ruta
            this.lgMeta.Value := (ruta = "") ? "" : I18n.T("wizard.log.revisa")
        }
        this._Recolorear(this.lgIcono, col)
        this._Recolorear(this.lgEstado, col)
        this._Recolorear(this.lgRuta, existe || ruta != "" ? Wizard.C.txt2 : Wizard.C.txt3)
        this._Recolorear(this.lgMeta)
    }

    _MetaLog(ruta) {
        t := "", tam := 0
        try t := FileGetTime(ruta, "M")
        try tam := FileGetSize(ruta)
        cuando := ""
        if (t != "")
            cuando := (SubStr(t, 1, 8) = SubStr(A_Now, 1, 8)) ? I18n.T("wizard.log.hoy", FormatTime(t, "HH:mm"))
                : FormatTime(t, "dd/MM/yyyy HH:mm")
        return I18n.T("wizard.log.meta", cuando != "" ? cuando : "—", Wizard._Tamano(tam))
    }

    _PintarPosicion() {
        Pal := Wizard.C
        for k, chip in this.chips {
            partes := StrSplit(k, ".")
            sel := (partes[1] = "panel" && partes[2] = this.selPanel)
                || (partes[1] = "avisos" && partes[2] = this.selAvisos)
                || (partes[1] = "escala" && partes[2] = String(this.selEscala))
            this._PintarChip(chip, sel)
        }
        f := this._Factor()
        this.psEscalaInfo.Value := (this.selEscala = "auto")
            ? I18n.T("wizard.p3.autoInfo", Round(A_ScreenDPI / 96 * 100))
            : I18n.T("wizard.p3.escalaInfo", this.selEscala)
        r := this._Rects()
        pv := this.pv
        sx := pv.w / this.mon.w, sy := pv.h / this.mon.h
        for par in [[this.pvPanel, r.panel], [this.pvAvisos, r.avisos]] {
            rc := par[2]
            px := pv.x + Round((rc[1] - this.mon.x) * sx), py := pv.y + Round((rc[2] - this.mon.y) * sy)
            pw := Max(8, Round(rc[3] * sx)), ph := Max(8, Round(rc[4] * sy))
            px := Max(pv.x, Min(pv.x + pv.w - pw, px)), py := Max(pv.y, Min(pv.y + pv.h - ph, py))
            par[1].Move(px, py, pw, ph)
        }
        solape := !(r.panel[1] + r.panel[3] <= r.avisos[1] || r.avisos[1] + r.avisos[3] <= r.panel[1]
            || r.panel[2] + r.panel[4] <= r.avisos[2] || r.avisos[2] + r.avisos[4] <= r.panel[2])
        this.pvAviso.Value := solape ? I18n.T("wizard.p3.solape") : ""
        this.pvPanel.Redraw(), this.pvAvisos.Redraw()
        if (this.Paso = 3)
            this._Redibujar()
    }

    _PintarBuilds() {
        Pal := Wizard.C
        filas := this._FilasBuild()
        this.scroll := Max(0, Min(this.scroll, filas.Length - Wizard.Filas))
        for i, slot in this.filas {
            idx := this.scroll + i
            if (idx > filas.Length) {
                slot.id := Chr(1)           ; hueco vacío: no seleccionable
                for ctrl in [slot.fondo, slot.radio, slot.nom, slot.det]
                    ctrl.Visible := false
                for ctrl in slot.marco
                    ctrl.Visible := false
                continue
            }
            if (this.Paso = 5) {
                for ctrl in [slot.fondo, slot.radio, slot.nom, slot.det]
                    ctrl.Visible := true
                for ctrl in slot.marco
                    ctrl.Visible := true
            }
            f := filas[idx]
            slot.id := f.id
            sel := (f.id = this.selBuild)
            fondo := sel ? Pal.sel : Pal.campo
            slot.radio.Value := sel ? "◉" : "○"
            slot.nom.Value := f.nombre
            slot.det.Value := f.detalle
            for r in slot.marco
                this._Recolorear(r, , sel ? Pal.oro : Pal.borde)
            this._Recolorear(slot.fondo, , fondo)
            this._Recolorear(slot.radio, sel ? Pal.oro : Pal.tenue, fondo)
            this._Recolorear(slot.nom, sel ? Pal.selTxt : Pal.txt, fondo)
            this._Recolorear(slot.det, sel ? Pal.txt2 : Pal.txt3, fondo)
        }
        hay := filas.Length > Wizard.Filas
        vis := hay && this.Paso = 5
        this.btArriba.Visible := vis, this.btAbajo.Visible := vis, this.bdPos.Visible := vis
        if hay {
            this._Recolorear(this.btArriba, this.scroll > 0 ? Pal.txt : Pal.borde)
            this._Recolorear(this.btAbajo, this.scroll < filas.Length - Wizard.Filas ? Pal.txt : Pal.borde)
            this.bdPos.Value := I18n.T("wizard.p5.rango", this.scroll + 1, Min(filas.Length, this.scroll + Wizard.Filas), filas.Length)
        }
        this.bdVacia.Value := (this.builds.Length = 0)
            ? I18n.T("wizard.p5.vacia") : ""
        this.lnkVista.Visible := (this.Paso = 5 && this.selBuild != "" && this.selBuild != "auto")
    }

    ; Filas de la lista: ninguna, automática y una por build
    _FilasBuild() {
        filas := [{id: "", nombre: I18n.T("wizard.p5.ninguna"), detalle: I18n.T("wizard.p5.ningunaDet")},
            {id: "auto", nombre: I18n.T("wizard.p5.auto"),
                detalle: this.builds.Length ? I18n.T("wizard.p5.autoDet") : I18n.T("wizard.p5.autoDetVacia")}]
        for b in this.builds {
            cl := b["clase"], asc := b["ascendencia"]
            det := (cl != "" && asc != "") ? cl " · " asc : ((cl asc) != "") ? cl asc : I18n.T("wizard.p5.sinClase")
            if (b["version"] != "")
                det .= " · " I18n.T("wizard.p5.version", b["version"])
            if (b.Has("valido") && !b["valido"])
                det := I18n.T("wizard.p5.invalida") " · " det
            filas.Push({id: b["archivo"], nombre: b["nombre"], detalle: det " · " b["archivo"]})
        }
        return filas
    }

    _PintarResumen() {
        Pal := Wizard.C
        ruta := this.rutaLog
        ok := (ruta != "" && FileExist(ruta))
        this._Fila("log", ok ? "✓" : "✗", ok ? Pal.verde : Pal.rojo,
            ok ? I18n.T("wizard.p6.encontrado") : I18n.T("wizard.p6.sinEncontrar"))
        this.rsRuta.Value := ok ? this._Recortar(this.rsRuta, ruta, 212) : ""
        this._Fila("panel", "", Pal.txt, this._Nombre(Wizard.PosPanel, this.selPanel, true))
        this._Fila("avisos", "", Pal.txt, this._Nombre(Wizard.PosAvisos, this.selAvisos, true))
        this._Fila("escala", "", Pal.txt, (this.selEscala = "auto")
            ? I18n.T("wizard.p6.automatico", Round(A_ScreenDPI / 96 * 100)) : this.selEscala " %")
        b := I18n.T("wizard.p5.ninguna")
        if (this.selBuild = "auto")
            b := I18n.T("wizard.p5.auto")
        else if (this.selBuild != "")
            for it in this.builds
                if (it["archivo"] = this.selBuild)
                    b := it["nombre"]
        this._Fila("build", "", Pal.txt, b)
        at := this.cfgOriginal["atajos"]
        for par in this.rsAtajos {
            if (par[1] = "opacidad")
                v := Wizard._TeclaCorta(at["masOpaco"], at["menosOpaco"])
            else
                v := this._Tecla(at[par[1]])
            par[2].texto.Value := v
        }
    }

    _Fila(k, icono, col, texto) {
        f := this.rs[k]
        f.ic.Value := icono
        this._Recolorear(f.ic, col)
        f.v.Value := this._Recortar(f.v, texto, 212)
        if (k = "log")
            this._Recolorear(f.v, col)
    }

    _MsgPrueba(texto, col) {
        this.prMsg.Value := texto
        this._Recolorear(this.prMsg, col)
    }

    ; ==================================================================== lógica ==
    _Factor() => (this.selEscala = "auto") ? A_ScreenDPI / 96 : this.selEscala / 100

    ; Rectángulos [x, y, w, h] del panel y de los avisos en px de pantalla
    _Rects() {
        f := this._Factor(), m := this.mon
        pw := Round(Wizard.PanelW * f), ph := Min(Round(Wizard.PanelH * f), m.h - 100)
        aw := Round(this._AnchoAvisos() * f), ah := Round(Wizard.AvisosH * f)
        switch this.selPanel {
            case "derecha": px := m.x + m.w - 20 - pw, py := m.y + Round(m.h * 0.28)
            case "arribaDerecha": px := m.x + m.w - 20 - pw, py := m.y + 20
            default: px := m.x + 20, py := m.y + 80
        }
        switch this.selAvisos {
            case "arribaCentro": ax := m.x + (m.w - aw) // 2, ay := m.y + 80
            case "izquierda": ax := m.x + 20, ay := m.y + 80
            default: ax := m.x + m.w - 40 - aw, ay := m.y + 120
        }
        py := Max(m.y, Min(py, m.y + m.h - ph))
        return {panel: [px, py, pw, ph], avisos: [ax, ay, aw, ah]}
    }

    _LadoPanelDeCfg() {
        p := this.cfgOriginal["posicion"], m := this.mon
        if (p["panelX"] = "" || p["panelX"] < m.x + m.w // 2)
            return "izquierda"
        return (p["panelY"] != "" && p["panelY"] < m.y + 60) ? "arribaDerecha" : "derecha"
    }

    _LadoAvisosDeCfg() {
        p := this.cfgOriginal["posicion"], m := this.mon
        x := p.Has("avisosX") ? p["avisosX"] : ""
        if (this.cfgOriginal.Has("avisos") && this.cfgOriginal["avisos"] is Map && this.cfgOriginal["avisos"].Has("x")
                && this.cfgOriginal["avisos"]["x"] != "")
            x := this.cfgOriginal["avisos"]["x"]
        if (x = "")
            return "arribaDerecha"
        cx := x + this._AnchoAvisos() // 2
        if (cx < m.x + m.w // 3)
            return "izquierda"
        return (cx < m.x + m.w * 2 // 3) ? "arribaCentro" : "arribaDerecha"
    }

    ; ancho de los avisos (px a escala 1): [avisos] ancho de config.ini o el de serie
    _AnchoAvisos() {
        try {
            a := this.cfgOriginal["avisos"]["ancho"]
            if (IsNumber(a) && a >= 200 && a <= 600)
                return Integer(a)
        }
        return Wizard.AvisosW
    }

    _AvisosArriba() {
        try return (this.cfgOriginal["avisos"]["direccion"] = "arriba")
        return false
    }

    _Nombre(lista, id, largo := false) {
        for o in lista
            if (o[1] = id)
                return I18n.T((largo ? "wizard.poslargo." : "wizard.pos.") o[1])
        return id
    }

    _NombreAvisosLargo() {
        switch this.selAvisos {
            case "arribaCentro": return I18n.T("wizard.donde.arribaCentro")
            case "izquierda": return I18n.T("wizard.donde.izquierda")
            default: return I18n.T("wizard.donde.arribaDerecha")
        }
    }

    _Terminar() {
        if this.terminado
            return
        this.terminado := true
        cfg := this.GetConfig()
        try OnMessage(0x020A, this._ruedaFn, 0)
        try {
            HotIfWinActive("ahk_id " this.g.Hwnd)
            Hotkey("Enter", "Off"), Hotkey("NumpadEnter", "Off")
            HotIfWinActive()
        }
        try this.g.Hide()
        cb := this.OnFinish
        cb(cfg)
    }

    _ClicIndicador(i) {
        if (i < this.Paso)
            this.GoTo(i)
    }

    _ClicChip(grupo, valor) {
        switch grupo {
            case "panel": this.SetPanelPos(valor)
            case "avisos": this.SetToastPos(valor)
            case "escala": this.SetScale(valor)
        }
    }

    _ClicFila(i) {
        id := this.filas[i].id
        if (id != Chr(1))
            this.SelectBuild(id)
    }

    _Desplazar(d) {
        this.scroll += d
        this._PintarBuilds()
    }

    _Rueda(wParam, lParam, msg, hwnd) {
        if (this.Paso != 5 || this.terminado)
            return
        try {
            if (DllCall("GetAncestor", "ptr", hwnd, "uint", 2, "ptr") != this.g.Hwnd)
                return
        } catch
            return
        d := (wParam >> 16) & 0xFFFF
        this._Desplazar(d > 0x7FFF ? 1 : -1)
        return 0
    }

    _BuscarLog() {
        ini := this.rutaLog
        if (ini = "" || !FileExist(ini)) {
            pf86 := EnvGet("ProgramFiles(x86)")
            ini := (pf86 != "" ? pf86 : "C:\Program Files (x86)") "\Steam\steamapps\common\Path of Exile 2\logs"
            if !DirExist(ini)
                ini := ""
        }
        sel := FileSelect(1, ini, I18n.T("wizard.fs.titulo"), I18n.T("wizard.fs.filtro"))
        if (sel != "")
            this.SetLogPath(sel)
    }

    ; Vista previa (solo ver) de la build elegida en el paso 5
    PreviewBuild() {
        if (this.selBuild = "" || this.selBuild = "auto")
            return false
        if !IsObject(this.vista)
            this.vista := BuildPreview()
        return this.vista.Show(this.carpetaBuilds "\" this.selBuild, Map("soloVer", true, "owner", this.g.Hwnd))
    }

    _Importar() {
        cb := this.OnImport
        if IsObject(cb)
            try cb()
    }

    _AbrirCarpetaBuilds() {
        try {
            if !DirExist(this.carpetaBuilds)
                DirCreate(this.carpetaBuilds)
            Run('explorer.exe "' this.carpetaBuilds '"')
        }
    }

    _Tecla(hk) => Wizard.HotkeyTexto(hk)

    static _TeclaCorta(a, b) {
        ta := Wizard.HotkeyTexto(a), tb := Wizard.HotkeyTexto(b)
        if RegExMatch(ta, "^(.*\+)([^+]+)$", &ma) && RegExMatch(tb, "^(.*\+)([^+]+)$", &mb) && ma[1] = mb[1]
            return ma[1] ma[2] "/" mb[2]
        return ta " / " tb
    }

    ; "F2" -> "F2", "^F2" -> "Ctrl+F2", "^!PgUp" -> "Ctrl+Alt+RePág", "" -> "—"
    static HotkeyTexto(hk) {
        hk := Trim(String(hk))
        if (hk = "")
            return "—"
        mods := ""
        while (StrLen(hk) > 1 && InStr("#^!+<>*~$", SubStr(hk, 1, 1))) {
            ch := SubStr(hk, 1, 1), hk := SubStr(hk, 2)
            switch ch {
                case "^": mods .= "Ctrl+"
                case "!": mods .= "Alt+"
                case "+": mods .= I18n.T("wizard.tecla.mayus") "+"
                case "#": mods .= "Win+"
            }
        }
        nombres := Map("space", I18n.T("wizard.tecla.space"), "delete", I18n.T("wizard.tecla.delete"),
            "del", I18n.T("wizard.tecla.delete"), "home", I18n.T("wizard.tecla.home"), "end", I18n.T("wizard.tecla.end"),
            "pgup", I18n.T("wizard.tecla.pgup"), "pgdn", I18n.T("wizard.tecla.pgdn"), "escape", "Esc",
            "enter", I18n.T("wizard.tecla.enter"), "tab", "Tab", "up", "↑", "down", "↓", "left", "←", "right", "→",
            "xbutton1", I18n.T("wizard.tecla.xbutton1"), "xbutton2", I18n.T("wizard.tecla.xbutton2"))
        k := StrLower(hk)
        if nombres.Has(k)
            hk := nombres[k]
        else if (StrLen(hk) = 1)
            hk := StrUpper(hk)
        else if RegExMatch(hk, "i)^numpad(.+)$", &m)
            hk := "Num " m[1]
        return mods hk
    }

    static _Tamano(b) {
        if (b < 1024)
            return b " B"
        if (b < 1048576)
            return Round(b / 1024) " KB"
        if (b < 1073741824)
            return StrReplace(Format("{:.1f}", b / 1048576), ".", I18n.T("wizard.decimal")) " MB"
        return StrReplace(Format("{:.2f}", b / 1073741824), ".", I18n.T("wizard.decimal")) " GB"
    }

    static _Monitor(&x, &y, &w, &h) {
        try {
            MonitorGet(MonitorGetPrimary(), &l, &t, &r, &b)
            x := l, y := t, w := r - l, h := b - t
            if (w > 0 && h > 0)
                return
        }
        x := 0, y := 0, w := A_ScreenWidth, h := A_ScreenHeight
    }

    ; ================================================================ helpers UI ==
    _Pt(px) => Round(px * 72 / A_ScreenDPI)

    _Fuente(px, color, peso := 400, cara := "Segoe UI") {
        this.g.SetFont("norm s" this._Pt(px) " w" peso " c" color, cara)
    }

    _Txt(grp, opts, texto, px := 12, color := "e8e6e3", bg := "101012", peso := 400, cara := "Segoe UI") {
        this._Fuente(px, color, peso, cara)
        ctrl := this.g.Add("Text", opts (bg != "" ? " Background" bg : ""), texto)
        if (grp != "")
            this.grupos[grp].Push(ctrl)
        return ctrl
    }

    _Rect(grp, x, y, w, h, color) {
        ctrl := this.g.Add("Text", Format("x{} y{} w{} h{} Background{}", x, y, w, h, color))
        if (grp != "")
            this.grupos[grp].Push(ctrl)
        return ctrl
    }

    _Marco(grp, x, y, w, h, color) {
        return [this._Rect(grp, x, y, w, 1, color), this._Rect(grp, x, y + h - 1, w, 1, color),
            this._Rect(grp, x, y + 1, 1, h - 2, color), this._Rect(grp, x + w - 1, y + 1, 1, h - 2, color)]
    }

    _Caja(grp, x, y, w, h, texto) {
        Pal := Wizard.C
        marco := this._Marco(grp, x, y, w, h, Pal.borde)
        t := this._Txt(grp, Format("x{} y{} w{} h{} 0x200 Center", x + 1, y + 1, w - 2, h - 2),
            texto, 12, Pal.txt, Pal.bg, 400, "Consolas")
        return {texto: t, marco: marco}
    }

    ; Botón plano -> {ctrls: [...]}; icono = código de Segoe Fluent/MDL2 (si existe la fuente)
    _Boton(grp, x, y, w, h, texto, primario, metodo, icono := 0) {
        Pal := Wizard.C
        fondo := primario ? Pal.oro : Pal.btn
        color := primario ? Pal.bg : Pal.txt
        ctrls := this._Marco(grp, x, y, w, h, primario ? Pal.oro : Pal.btnBorde)
        cb := this._Cb(metodo)
        if (icono && this.iconos != "") {
            t := this._Txt(grp, Format("x{} y{} h{} 0x200", x + 1, y + 1, h - 2), texto, 13, color, fondo, 600)
            tw := this._AnchoTexto(t, texto)
            ix := x + (w - (tw + 21)) // 2
            ctrls.Push(this._Rect(grp, x + 1, y + 1, ix - x - 1, h - 2, fondo))
            ic := this._Txt(grp, Format("x{} y{} w21 h{} 0x200", ix, y + 1, h - 2), Chr(icono), 12, color, fondo, 400, this.iconos)
            t.Move(ix + 21, , x + w - 1 - (ix + 21))
            ic.OnEvent("Click", cb)
            ctrls.Push(ic)
        } else
            t := this._Txt(grp, Format("x{} y{} w{} h{} 0x200 Center", x + 1, y + 1, w - 2, h - 2), texto, 13, color, fondo, 600)
        t.OnEvent("Click", cb)
        ctrls.Push(t)
        return {ctrls: ctrls}
    }

    _BotonVisible(bt, v) {
        for ctrl in bt.ctrls
            ctrl.Visible := v
    }

    ; Opción seleccionable (chip) -> {marco, t}
    _Chip(grp, x, y, w, h, texto, grupo, valor) {
        Pal := Wizard.C
        marco := this._Marco(grp, x, y, w, h, Pal.btnBorde)
        t := this._Txt(grp, Format("x{} y{} w{} h{} 0x200 Center", x + 1, y + 1, w - 2, h - 2), texto, 12, Pal.txt, Pal.btn, 600)
        t.OnEvent("Click", this._Cb("_ClicChip", grupo, valor))
        return {marco: marco, t: t}
    }

    _PintarChip(chip, sel) {
        Pal := Wizard.C
        for r in chip.marco
            this._Recolorear(r, , sel ? Pal.oro : Pal.btnBorde)
        this._Recolorear(chip.t, sel ? Pal.selTxt : Pal.txt3, sel ? Pal.sel : Pal.btn)
    }

    _Cb(metodo, args*) => (*) => this.%metodo%(args*)

    _AnchoTexto(ctrl, texto) {
        hdc := DllCall("GetDC", "ptr", ctrl.Hwnd, "ptr")
        hf := SendMessage(0x31, 0, 0, ctrl)               ; WM_GETFONT
        old := DllCall("SelectObject", "ptr", hdc, "ptr", hf, "ptr")
        sz := Buffer(8, 0)
        DllCall("GetTextExtentPoint32W", "ptr", hdc, "str", texto, "int", StrLen(texto), "ptr", sz)
        DllCall("SelectObject", "ptr", hdc, "ptr", old)
        DllCall("ReleaseDC", "ptr", ctrl.Hwnd, "ptr", hdc)
        return NumGet(sz, 0, "int")
    }

    ; Recorta por el centro con "…" hasta que quepa en w px
    _Recortar(ctrl, texto, w) {
        if (this._AnchoTexto(ctrl, texto) <= w)
            return texto
        n := StrLen(texto)
        izq := n // 3
        der := n - izq - 1
        while (der > 4) {
            t := SubStr(texto, 1, izq) "…" SubStr(texto, -der)
            if (this._AnchoTexto(ctrl, t) <= w)
                return t
            der -= 1
            if (Mod(der, 3) = 0 && izq > 4)
                izq -= 1
        }
        return SubStr(texto, 1, izq) "…"
    }

    _Recolorear(ctrl, colorTexto := "", fondo := "") {
        if (colorTexto != "")
            ctrl.Opt("c" colorTexto)
        if (fondo != "")
            ctrl.Opt("Background" fondo)
        ctrl.Redraw()
    }

    _Redibujar() {
        DllCall("RedrawWindow", "ptr", this.g.Hwnd, "ptr", 0, "ptr", 0, "uint", 0x185)
    }

    static _BarraOscura(hwnd) {
        try {
            if DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "int", 20, "int*", 1, "int", 4)
                DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "int", 19, "int*", 1, "int", 4)
            DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "int", 35, "int*", 0x0D0B0B, "int", 4)
            DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "int", 34, "int*", 0x302C2C, "int", 4)
        }
    }

    static _FuenteIconos() {
        for nombre in ["Segoe Fluent Icons", "Segoe MDL2 Assets"]
            for clave in ["HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts",
                    "HKCU\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts"]
                try {
                    if (RegRead(clave, nombre " (TrueType)") != "")
                        return nombre
                }
        return ""
    }
}
