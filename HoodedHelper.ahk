#Requires AutoHotkey v2.0
; Directivas de compilación de Hooded Helper (Ahk2Exe).
; Pégalas tal cual en HoodedHelper.ahk, justo debajo de "#Requires AutoHotkey v2.0".
; Para AutoHotkey son comentarios (no cambian nada al ejecutar el .ahk); Ahk2Exe y tools/compilar.sh las leen.
; Si el script no tiene ninguna, tools/compilar.sh usa las de este archivo.
; La versión de aquí es la del programa (.exe); la de los consejos va aparte en data/version.txt (actualizador).
;@Ahk2Exe-SetName Hooded Helper
;@Ahk2Exe-SetProductName Hooded Helper
;@Ahk2Exe-SetDescription Hooded Helper - ayudante de build para Path of Exile 2
;@Ahk2Exe-SetVersion 1.2.1
;@Ahk2Exe-SetCompanyName Hooded Helper
;@Ahk2Exe-SetCopyright Uso personal. No afiliado a Grinding Gear Games.
;@Ahk2Exe-SetOrigFilename HoodedHelper.exe
;@Ahk2Exe-SetMainIcon assets\icono.ico
#SingleInstance Force
Persistent
; =============================================================================
; Hooded Helper — overlay de leveling para Path of Exile 2
;
; Lee Client.txt (SOLO lectura) y muestra:
;   - la BUILD que importes (builds\*.json): gemas y soportes del tramo, siguiente base
;     de objeto a buscar (comercio Instant Buyout) y pasivas clave
;   - avisos al subir de nivel, morir y volver a la ciudad, y tus notas (mis_notas.txt)
;   - la recompensa garantizada de la mecánica de liga de la zona (data\mecanica_liga.txt)
; La guía de actos se sigue con Exile-UI: aquí no hay consejos por zona (solo tus [evento zona]).
; Al abrir la tienda (M, configurable) el overlay se oculta: solo se escucha la tecla, no se envía nada.
; Nunca envía teclas, clics ni comandos al juego, no lee memoria ni pantalla.
; Los atajos solo controlan las ventanas de este programa.
; =============================================================================

#Include lib\Config.ahk
#Include lib\I18n.ahk
#Include lib\GamePaths.ahk
#Include lib\LogTail.ahk
#Include lib\LogParser.ahk
#Include lib\GameState.ahk
#Include lib\Tips.ahk
#Include lib\Json.ahk
#Include lib\BuildData.ahk
#Include lib\BuildPanel.ahk
#Include lib\LeagueRewards.ahk
#Include lib\GemColors.ahk
#Include lib\TreeMap.ahk
#Include lib\TreeMapPopup.ahk
#Include lib\PassiveHover.ahk
#Include lib\Toasts.ahk
#Include lib\SettingsWindow.ahk
#Include lib\Diagnostico.ahk
#Include lib\Mascot.ahk
#Include lib\TradeLinks.ahk
#Include lib\Updater.ahk
#Include lib\VersionPrograma.ahk
#Include lib\FirmaRelease.ahk
#Include lib\AutoUpdate.ahk
#Include lib\Wizard.ahk
#Include lib\BuildPreview.ahk
#Include lib\BuildImport.ahk
#Include lib\GameWatch.ahk
#Include lib\Autostart.ahk
#Include lib\RegexButton.ahk

; Instalador de la actualización del programa: una copia del exe en %TEMP% lanzada con
; /aplicar-actualizacion sustituye los archivos y vuelve a abrir HoodedHelper.exe (lib\AutoUpdate.ahk)
if AutoUpdate.EsModoAplicar()
    ExitApp(AutoUpdate.ModoAplicar())
App.Start()

class App {
    static dir := A_ScriptDir
    static cfgPath := A_ScriptDir "\config.ini"
    static cfg := ""
    static logPath := ""
    static parser := ""
    static gs := ""
    static tips := ""
    static bd := ""                 ; BuildData de la build activa ("" = ninguna)
    static buildFile := ""
    static buildMtime := ""
    static buildAutoChosen := false
    static panel := ""
    static toasts := ""
    static mascot := ""
    static wizard := ""
    static arbol := ""       ; TreeMapPopup (minimapa del árbol) o ""
    static arbolPorClic := false    ; minimapa abierto con clic (modo interactivo): el hover no lo cierra
    static hover := ""              ; PassiveHover (minimapa al dejar el ratón sobre una pasiva clave)
    static hoverFn := ""            ; App.HoverTick (SetTimer de 100 ms solo con el panel visible)
    static hoverOn := false
    static hoverX := "", hoverY := "", hoverInfo := ""   ; última posición del cursor y pasiva bajo ella
    static importer := ""
    static gw := ""
    static rb := ""
    static trade := ""
    static settings := ""
    static tail := ""
    static replaying := false
    static interactive := false
    static userHidden := false
    static linesRead := 0
    static lastTownLevel := 0      ; nivel del personaje en la última visita a una ciudad
    static lastActivity := 0       ; A_TickCount del último evento relevante (para el atenuado)
    static dimmed := false
    static lr := ""
    static lastAreaToast := ""
    static zoneToasted := Map()
    static passiveToasted := Map()      ; "personaje|pasiva" -> true (aviso de pasiva clave, una vez)
    static vista := ""
    static gamePanelOpen := false   ; tienda (M) u otro panel del juego a pantalla completa abierto
    static chatOpen := false        ; escribiendo en el chat (Intro): no interpretar teclas
    static boundHotkeys := []
    static autoUpd := ""            ; AutoUpdate en curso (descarga/descompresión del programa nuevo) o ""
    static progEsperas := 0         ; reintentos en esta sesión con una ventana a medias (máx. 10)
    static progLanzado := false     ; instalador lanzado: el programa está a punto de cerrarse
    static actualizandoDatos := false   ; CheckUpdates (datos) en marcha: no cerrar para instalar el programa
    static progReintentosDatos := 0     ; esperas en ProgramUpdateReady por el actualizador de datos

    ; ------------------------------------------------------------------ arranque
    static Start() {
        A_IconTip := "Hooded Helper"
        if !A_IsCompiled && FileExist(this.dir "\assets\icono.ico")
            try TraySetIcon(this.dir "\assets\icono.ico")
        this.cfg := Config.Load(this.cfgPath)
        I18n.Load(this.dir "\lang"), I18n.SetLang(this.Lang())     ; textos de la interfaz (lang\*.ini)
        if Autostart.IsPlayArg()          ; acceso directo «Jugar PoE2 + Hooded Helper»
            try Autostart.LaunchGame()

        this.parser := LogParser()
        this.gs := GameState(this.dir)
        this.tips := Tips(this.dir "\_sin_consejos", this.dir "\mis_notas.txt")   ; solo tus notas
        try {
            this.lr := LeagueRewards(this.dir)
            this.lr.Load()
        } catch as e
            this.LogError("LeagueRewards", e)
        try GemColors.Load(this.dir)
        this.tips.Load()
        DirCreate(this.dir "\builds")
        this.ChooseBuild()
        try {
            this.trade := TradeLinks(this.dir, this.cfg)
            this.trade.Load()
        } catch as e
            this.LogError("Comercio", e)

        pos := this.cfg["posicion"]
        f := this.ScaleFactor()
        alpha := Config.Alpha(this.cfg, "opacidadPanel")
        alphaAv := Config.Alpha(this.cfg, "opacidadAvisos")
        this.panel := BuildPanel(Map(
            "x", pos["panelX"] != "" ? pos["panelX"] : 20,
            "y", pos["panelY"] != "" ? pos["panelY"] : 130,     ; deja sitio encima para la mascota
            "opacidad", alpha, "ancho", 280, "escala", f))
        try this.panel.OnTradeClick := (i) => this.OpenTrade(i)
        this.panel.OnMoved := (x, y) => (this.SavePos("panelX", x, "panelY", y), this.PlaceMascot())
        this.panel.OnHideClick := () => this.ToggleOverlay()
        ; minimapa del árbol: clic en una pasiva clave (modo interactivo) -> ventanita con el nodo y el camino
        this.arbol := ""
        if FileExist(this.dir "\data\arbol_pasivas.json") {
            try {
                this.arbol := TreeMapPopup(this.dir "\data\arbol_pasivas.json")
                this.panel.OnPassiveClick := (nombre, x, y) => this.ShowTreeMap(nombre, x, y)
                this.hover := PassiveHover()
                this.hoverFn := ObjBindMethod(this, "HoverTick")
            } catch as e
                this.LogError("TreeMap", e)
        }

        av := this.AvCfg()
        this.toasts := Toasts(Map(
            "x", av["x"] != "" ? av["x"] : A_ScreenWidth - 380,
            "y", av["y"] != "" ? av["y"] : 120,
            "ancho", av["ancho"], "opacidad", alphaAv, "maxVisibles", av["maxVisibles"],
            "duracionMs", av["duracion"] * 1000, "duracionImportanteMs", av["duracionImportante"] * 1000, "escala", f))
        try this.toasts.SetDirection(av["direccion"])
        try this.toasts.OnMoved := (x, y) => this.SaveToastPos(x, y)
        this.CreateRegexButton()
        if (av["x"] = "")
            try this.toasts.SetOrigin(A_ScreenWidth - this.toasts.AnchoPx() - 40, av["y"] != "" ? av["y"] : 120)
        this.CreateMascot()

        this.settings := SettingsWindow(Map(
            "misNotas", this.dir "\mis_notas.txt", "carpetaConsejos", this.dir "\consejos",
            "configIni", this.cfgPath, "clientLog", "", "carpetaBuilds", this.dir "\builds"), this.cfg)
        this.settings.OnSave := () => this.ReloadTips(true)
        this.settings.OnConfigSave := (c) => this.ApplyConfig(c)
        try this.settings.OnOpacityPreview := (pp, ap) => this.PreviewOpacity(pp, ap)
        try this.settings.OnDiagnostico := () => this.CrearDiagnostico()
        try this.settings.OnScalePreview := (sf) => this.ApplyScale(sf)
        try this.settings.OnCheckUpdates := () => this.CheckUpdates(true)
        try this.settings.OnCheckProgram := () => this.CheckProgramVersion(true)
        this.PaintProgramVersion()

        this.BuildTray()
        this.BindHotkeys()
        this.OpenLog()
        try this.settings.OnWizard := () => this.ShowWizard()
        try this.settings.OnImportBuild := () => this.ShowImport()
        try this.settings.OnAutostart := (on) => this.SetAutostart(on)
        try this.settings.OnMascotPreview := (id) => this.MascotPreview(id)
        try this.settings.OnMascotSizePreview := (mostrar, alto) => this.MascotSizePreview(mostrar, alto)
        try this.settings.OnRegexChanged := () => (this.rb ? this.rb.Reload() : 0)
        try this.settings.OnPlaceToasts := () => this.PlaceToasts()
        try this.settings.OnPreviewBuild := (ruta) => this.PreviewBuild(ruta)
        try this.settings.OnToastPreset := (n) => this.ToastPreset(n)
        try this.settings.OnToastPreview := (c) => this.ApplyToastCfg(c)
        ; vigilar si PoE2 se abre o se cierra
        this.gw := GameWatch(2000)
        this.gw.OnStart := (exe) => this.OnGameStart(exe)
        this.gw.OnExit := () => this.OnGameExit()
        this.gw.Start(false)
        g := this.cfg["general"]
        if !(g.Has("asistenteHecho") && g["asistenteHecho"]) && !FileExist(this.dir "\estado\aviso_aceptado.txt")
            this.ShowWizard()

        SetTimer(() => this.CheckTipsReload(), 2000)
        SetTimer(() => this.SyncVisibility(), 400)
        SetTimer(() => this.CheckDim(), 1000)
        if this.UpdCfg("auto", 1)
            SetTimer(() => this.CheckUpdates(false), -10000)   ; tras arrancar, sin bloquear
        ; versión nueva del programa (avisa o, con programa=auto, se instala sola: lib\AutoUpdate.ahk): con la
        ; casilla de arrancar, la URL de datos no vacía y [actualizacion] programa distinto de "no"
        if this.ProgramChecksEnabled()
            SetTimer(() => this.CheckProgramVersion(false), VersionPrograma.UrlPruebas() != "" ? -3000 : -20000)
        SetTimer(() => this.ProgramUpdateNotices(), -2500)   ; «actualizado a la X» / «no se pudo»
        OnExit((*) => this.Shutdown())
        ; abierta por el instalador tras actualizar: señal de que esta versión ha cargado bien (si no llega
        ; en AutoUpdate.EsperaArranqueMs, el instalador la cierra y vuelve a la anterior)
        if AutoUpdate.TieneArg(AutoUpdate.ArgActualizado)
            AutoUpdate.MarcarArrancada(this.dir)
    }

    static FirstRunNotice() {
        flag := this.dir "\estado\aviso_aceptado.txt"
        if FileExist(flag)
            return
        DirCreate(this.dir "\estado")
        MsgBox(I18n.T("main.avisoInicial"), "Hooded Helper", "Iconi")
        try FileAppend(FormatTime(, "yyyy-MM-dd HH:mm"), flag, "UTF-8")
    }

    ; ------------------------------------------------------------------ asistente de inicio
    static ShowWizard() {
        try {
            wiz := Wizard(this.dir, this.cfg)
            wiz.OnTestToast := () => this.WizardTestToast(wiz)
            wiz.OnFinish := (c) => this.WizardDone(c)
            try wiz.OnImport := () => this.ShowImport()
            wiz.Show()
            this.wizard := wiz
        } catch as e {
            this.LogError("Asistente", e)
            this.FirstRunNotice()
        }
    }

    static WizardTestToast(wiz) {
        try {
            c := wiz.GetConfig()
            p := c["posicion"]
            if (p["avisosX"] != "" && p["avisosY"] != "")
                try this.toasts.SetOrigin(p["avisosX"], p["avisosY"])
        }
        this.toasts.Push(Map("tipo", "importante", "titulo", I18n.T("main.prueba.titulo"), "cabecera", I18n.T("main.prueba.cab"),
            "lineas", [Map("tipo", "VIGILA", "texto", I18n.T("main.prueba.texto"))]))
        this.MascotState("aviso", 6000)
    }

    static WizardDone(c) {
        c["general"]["asistenteHecho"] := 1
        DirCreate(this.dir "\estado")
        if !FileExist(this.dir "\estado\aviso_aceptado.txt")
            try FileAppend(FormatTime(, "yyyy-MM-dd HH:mm"), this.dir "\estado\aviso_aceptado.txt", "UTF-8")
        p := c["posicion"]
        try {
            if (p["panelX"] != "" && p["panelY"] != "") {
                this.panel.x := p["panelX"], this.panel.y := p["panelY"]
                this.panel.gui.Move(p["panelX"], p["panelY"])
            }
        }
        try c := Config.Normalize(c)      ; pasa posicion.avisosX/Y a [avisos] x/y
        try {
            av := c.Has("avisos") ? c["avisos"] : Map()
            if (av.Has("x") && av["x"] != "" && av.Has("y") && av["y"] != "")
                this.toasts.SetOrigin(av["x"], av["y"])
        }
        try this.settings.SetConfig(c)
        this.ApplyConfig(c)
        this.PlaceMascot()
    }

    ; ------------------------------------------------------------------ log
    static OpenLog(silent := false) {
        if this.tail {
            try this.tail.Stop()
            this.tail := ""
        }
        p := Trim(this.cfg["general"]["rutaLog"])
        if (p = "" || !FileExist(p))   ; HH_PRUEBAS_SIN_LOG=1: pruebas sin buscar el Client.txt real del PC
            p := EnvGet("HH_PRUEBAS_SIN_LOG") = "1" ? "" : FindClientLog()
        this.logPath := p
        if (p = "") {
            this.Refresh()
            SetTimer(() => this.RetryFindLog(), -15000)
            if silent
                return
            this.toasts.Push(Map("tipo", "importante", "titulo", I18n.T("main.sinLog.titulo"),
                "cabecera", I18n.T("main.sinLog.cab"),
                "lineas", [Map("tipo", "HAZ", "texto", I18n.T("main.sinLog.texto"))]))
            this.settings.Show("Ajustes")
            return
        }
        ; recuperar el estado leyendo el final del log
        endPos := 0
        lines := LogTail.ReadLastLines(p, 3 * 1024 * 1024, &endPos)
        this.replaying := true
        this.gs.BeginReplay()
        for line in lines
            this.ProcessLine(line)
        this.gs.EndReplay()
        this.replaying := false
        this.Refresh()
        this.tail := LogTail(p, (line) => this.ProcessLine(line), 250)
        this.tail.SetPos(endPos)
        this.tail.Start()
        this.lastActivity := A_TickCount
        try this.settings.SetClientLog(p)
        this.UpdateStatus()
    }

    static RetryFindLog() {
        if (this.logPath = "")
            this.OpenLog(true)     ; reintento silencioso (p. ej. el juego aún no estaba abierto)
    }

    static ProcessLine(line) {
        this.linesRead += 1
        ev := this.parser.Parse(line)
        if !(ev is Map) {
            try this.gs.NoteUnmatched(this.parser.lastUnmatched)
            return
        }
        prevLevel := this.gs.level
        prevCls := this.gs.clsEn
        reason := this.gs.Apply(ev)
        if (this.gs.clsEn != prevCls)
            this.ChooseBuild()          ; al ascender o cambiar de personaje (buildAuto)
        if (this.gs.level != prevLevel && this.rb)
            try this.rb.SetLevel(this.gs.level)
        if this.replaying
            return
        type := ev["type"]
        if (type = "area" || type = "level" || type = "death" || type = "passive") {
            this.Refresh()
            if (type != "area")
                this.WakeUp()
        }
        if !this.cfg["general"]["avisos"]
            return
        if (type = "area" && this.gamePanelOpen) {
            this.gamePanelOpen := false, this.chatOpen := false
            this.SyncVisibility(true)
        }
        switch type {
            case "area":
                if this.gs.isTown
                    this.ToastVendors()
                else
                    this.ToastZone()
            case "level":
                if (this.gs.level > prevLevel && this._IsOwn(ev))
                    this.ToastLevel(prevLevel)
            case "death":
                if this._IsOwn(ev)
                    this.ToastEvent("muerte", I18n.T("main.muerte.titulo"), I18n.T("main.muerte.cab", this.gs.deaths))
            case "passive":
                this.ToastPassive()
        }
    }

    ; Pasiva clave de la build recién asignada en el juego: aviso corto, una vez por pasiva y personaje
    static ToastPassive() {
        lp := this.gs.lastPassive
        if (!this.bd || !(lp is Map) || lp["dir"] != "allocated" || !lp["nueva"])
            return
        for p in this.bd.PasivasTodas() {
            if !(GameState.PassiveKey(p["nombre"]) = GameState.PassiveKey(lp["name"])
                || (p["id"] != "" && GameState.PassiveKey(p["id"]) = GameState.PassiveKey(lp["id"])))
                continue
            k := this.gs.character "|" GameState.PassiveKey(p["nombre"])
            if this.passiveToasted.Has(k)
                return
            this.passiveToasted[k] := true
            this.toasts.Push(Map("tipo", "info", "titulo", I18n.T("main.pasiva.titulo", p["nombre"]),
                "cabecera", I18n.T("main.pasiva.cab"), "duracionMs", 5000,
                "lineas", p["nota"] != "" ? [Map("tipo", "INFO", "texto", p["nota"])] : []))
            return
        }
    }

    static _IsOwn(ev) {
        return !ev.Has("name") || this.gs.character = "" || ev["name"] = this.gs.character
    }

    ; ------------------------------------------------------------------ avisos
    static TipState() {
        return Map("nivel", this.gs.level, "clase", this.gs.clsEn != "" ? this.gs.clsEn : this.gs.cls,
            "claseBase", this.gs.clsBase, "areaId", this.gs.areaId, "acto", this.gs.act)
    }
    static ToastLevel(prevLevel) {
        lines := []
        if this.bd {
            for e in this.bd.EventosSubida(prevLevel, this.gs.level)
                if (lines.Length < 3)
                    lines.Push(Map("tipo", e["tipo"] = "base" ? "COMPRA" : e["tipo"] = "tramo" ? "VIGILA" : "HAZ",
                        "texto", e["titulo"] (e["texto"] != "" ? ": " e["texto"] : "")))
        }
        for c in this.tips.Events("subida", this.TipState())
            if (lines.Length < 3)
                lines.Push(Map("tipo", c["tipo"], "texto", TradeLinks.Strip(c["texto"])))
        this.MascotState("nivel")
        this.toasts.Push(Map("tipo", "nivel", "titulo", I18n.T("main.nivel.titulo", this.gs.level),
            "cabecera", I18n.T("main.nivel.cab"), "lineas", lines))
    }

    static ToastEvent(tipo, titulo, cab) {
        lines := []
        for c in this.tips.Events(tipo, this.TipState())
            if (lines.Length < 3)
                lines.Push(Map("tipo", c["tipo"], "texto", TradeLinks.Strip(c["texto"])))
        if lines.Length
            this.toasts.Push(Map("tipo", tipo, "titulo", titulo, "cabecera", cab, "lineas", lines))
    }

    ; Al volver a la ciudad tras subir de nivel: recordar mirar vendedores (armas, botas, resistencias)
    ; [evento zona ...] de mis_notas.txt al entrar en una zona (no repite la misma zona en 15 min)
    static ToastZone() {
        id := this.gs.areaId
        if (id = "" || id = this.lastAreaToast)
            return
        this.lastAreaToast := id
        if this.zoneToasted.Has(id) && (A_TickCount - this.zoneToasted[id] < 15 * 60 * 1000)
            return
        lines := [], imp := false
        try {
            for c in this.tips.Events("zona", this.TipState()) {
                if (lines.Length < 3)
                    lines.Push(Map("tipo", c["tipo"], "texto", TradeLinks.Strip(c["texto"])))
                if c["importante"]
                    imp := true
            }
        }
        if !lines.Length
            return
        this.zoneToasted[id] := A_TickCount
        if imp
            this.MascotState("aviso", 15000)
        this.toasts.Push(Map("tipo", imp ? "importante" : "zona", "titulo", I18n.T("main.zona.titulo", this.gs.zoneName),
            "cabecera", I18n.T("main.zona.cabNotas"), "lineas", lines))
    }

    static ToastVendors() {
        lv := this.gs.level
        if (lv <= 0)
            return
        if (this.lastTownLevel = 0 || lv < this.lastTownLevel) {   ; primera visita o personaje distinto
            this.lastTownLevel := lv
            return
        }
        subidos := lv - this.lastTownLevel
        if (subidos < 1)
            return
        this.lastTownLevel := lv
        lines := [Map("tipo", "COMPRA", "texto", I18n.T(subidos = 1 ? "main.ciudad.subido1" : "main.ciudad.subidoN", subidos))]
        if this.bd {
            try {
                for b in this.bd.SiguientesBases(lv, 2)
                    if (lines.Length < 3)
                        lines.Push(Map("tipo", "COMPRA", "texto", I18n.T("main.ciudad.base", b["base"], this.HuecoTxt(b["hueco"]), b["nivel_objeto"])))
            }
        }
        a := this.cfg["atajos"]
        hk := a.Has("comercio") && a["comercio"] != "" ? a["comercio"] : "^F5"
        this.toasts.Push(Map("tipo", "zona", "titulo", I18n.T("main.ciudad.titulo"), "cabecera",
            I18n.T("main.ciudad.cab", lv, this.HotkeyText(hk)),
            "lineas", lines))
    }

    ; ------------------------------------------------------------------ avisos: posición y formato
    static AvCfg() {
        d := Map("x", "", "y", "", "ancho", 340, "maxVisibles", 3, "direccion", "abajo", "duracion", 8, "duracionImportante", 15)
        av := this.cfg.Has("avisos") ? this.cfg["avisos"] : Map()
        for k, v in d
            if av.Has(k) && av[k] != ""
                d[k] := av[k]
        if (d["x"] = "" && this.cfg.Has("posicion")) {          ; configuración antigua
            p := this.cfg["posicion"]
            if p.Has("avisosX") && p["avisosX"] != ""
                d["x"] := p["avisosX"], d["y"] := p["avisosY"]
        }
        return d
    }

    static SaveToastPos(x, y) {
        if !this.cfg.Has("avisos")
            this.cfg["avisos"] := Map()
        this.cfg["avisos"]["x"] := x, this.cfg["avisos"]["y"] := y
        try Config.Save(this.cfgPath, this.cfg)
        if this.settings.HasMethod("SetToastPos") {
            try this.settings.SetToastPos(x, y)       ; sin perder cambios sin guardar en Ajustes
        } else {
            try this.settings.SetConfig(this.cfg)
        }
    }

    ; Muestra un aviso fantasma para arrastrarlo donde quieras (Intro / clic derecho para terminar)
    static PlaceToasts() {
        if this.userHidden {
            this.userHidden := false
            this.SyncVisibility(true)
        }
        try this.toasts.BeginPlace()
        catch as e
            this.LogError("Colocar avisos", e)
    }

    static ToastPreset(nombre) {
        av := this.AvCfg()
        w := 340
        try w := this.toasts.AnchoPx()
        MonitorGetWorkArea(MonitorGetPrimary(), &l, &t, &r, &b)
        switch nombre {
            case "arriba-centro":  x := l + (r - l - w) // 2, y := t + 60
            case "derecha-centro": x := r - w - 40, y := t + (b - t) // 2 - 160
            case "abajo-derecha":  x := r - w - 40, y := b - 120
            case "izquierda":      x := l + 40, y := t + (b - t) // 2 - 160
            default:               x := r - w - 40, y := t + 120          ; arriba-derecha
        }
        if (nombre = "abajo-derecha")
            try this.toasts.SetDirection("arriba")
        try this.toasts.SetOrigin(x, y)
        this.SaveToastPos(x, y)
        this.toasts.Push(Map("tipo", "info", "titulo", I18n.T("main.avisos.aqui"), "cabecera", I18n.T("main.avisos.cab"),
            "lineas", [Map("tipo", "INFO", "texto", I18n.T("main.avisos.texto"))]))
    }

    ; Aplica ancho / máximo / dirección / duración (vista previa desde Ajustes o al guardar)
    static ApplyToastCfg(c) {
        try {
            if c.Has("ancho") && c["ancho"] != ""
                this.toasts.SetWidth(c["ancho"])
            if c.Has("maxVisibles") && c["maxVisibles"] != ""
                this.toasts.SetMaxVisibles(c["maxVisibles"])
            if c.Has("direccion") && c["direccion"] != ""
                this.toasts.SetDirection(c["direccion"])
            if c.Has("duracion") && c["duracion"] != ""
                this.toasts.SetDuration(c["duracion"] * 1000, (c.Has("duracionImportante") && c["duracionImportante"] != "" ? c["duracionImportante"] : 15) * 1000)
            if c.Has("x") && c["x"] != "" && c.Has("y") && c["y"] != ""
                this.toasts.SetOrigin(c["x"], c["y"])
        }
    }

    ; ------------------------------------------------------------------ botón de regex
    static CreateRegexButton() {
        if this.rb {
            try this.rb.Destroy()
            this.rb := ""
        }
        if !this.GCfg("botonRegex", 1)
            return
        try {
            this.rb := RegexButton(this.dir, Map("escala", this.ScaleFactor(), "opacidad", Config.Alpha(this.cfg, "opacidadPanel"),
                "nivel", this.gs ? this.gs.level : 1, "config", this.cfgPath))
            act := this.GCfg("regexActivo", "")
            if (act != "")
                try this.rb.SetActive(act)
            this.rb.OnChanged := (n) => this.SaveRegexActive(n)
            this.rb.OnCopied := (n, r) => this.MascotState("idle")
            this.PlaceRegex()
        } catch as e
            this.LogError("Regex", e)
    }

    static SaveRegexActive(n) {
        this.cfg["general"]["regexActivo"] := this.rb.Manual ? n : ""
        try Config.Save(this.cfgPath, this.cfg)
    }

    ; El botón va pegado a la esquina superior izquierda del panel, por fuera
    static PlaceRegex() {
        if !this.rb || !this.panel
            return
        try {
            this.panel.gui.GetPos(&x, &y)
            f := this.ScaleFactor()
            this.rb.AnchorTo(x, Round(y - 30 * f))
        }
    }

    ; ------------------------------------------------------------------ juego abierto / cerrado
    static GCfg(k, def) {
        g := this.cfg["general"]
        return g.Has(k) && g[k] != "" ? g[k] : def
    }

    static OnGameStart(exe) {
        if (this.logPath = "")
            this.OpenLog(true)        ; ahora sí sabemos dónde está el juego
        this.SyncVisibility(true)
    }

    static OnGameExit() {
        if this.GCfg("cerrarConJuego", 0) {
            this.Shutdown()
            ExitApp()
        }
        this.SyncVisibility(true)
    }

    static SetAutostart(on) {
        try {
            if on
                Autostart.Enable(A_ScriptFullPath)
            else
                Autostart.Disable()
        } catch as e
            this.LogError("Autoarranque", e)
    }

    static CreatePlayShortcut() {
        try {
            if Autostart.CreatePlayShortcut(A_ScriptFullPath) != ""
                this.toasts.Push(Map("tipo", "info", "titulo", I18n.T("main.acceso.titulo"), "cabecera", I18n.T("main.acceso.cab"),
                    "lineas", [Map("tipo", "INFO", "texto", I18n.T("main.acceso.texto"))]))
        } catch as e
            this.LogError("Acceso directo", e)
    }

    static MascotPreview(id) {
        if !this.mascot
            return this.CreateMascot()
        try this.mascot.SetCharacter(id)
        this.PlaceMascot()
        this.MascotState("nivel")
    }

    ; Vista previa desde Ajustes: mostrar/ocultar la mascota y su tamaño (sin guardar)
    static MascotSizePreview(mostrar, alto) {
        if !mostrar {
            if this.mascot
                try this.mascot.Hide()
            return
        }
        g := this.cfg["general"]
        old := g.Has("mascotaAlto") ? g["mascotaAlto"] : 84
        oldOn := g.Has("mascota") ? g["mascota"] : 1
        g["mascotaAlto"] := alto, g["mascota"] := 1
        this.CreateMascot()
        g["mascotaAlto"] := old, g["mascota"] := oldOn
        if this.mascot
            try this.mascot.Show()
    }

    ; ------------------------------------------------------------------ importar build
    static ShowImport() {
        try {
            if !this.HasOwnProp("importer") || !this.importer {
                this.importer := BuildImport(this.dir "\builds", this.dir "\lib")
                this.importer.OnImported := (ruta, meta) => this.BuildImported(ruta, meta)
            }
            this.importer.Show()
        } catch as e
            this.LogError("Importar build", e)
    }

    ; Vista previa (solo ver) de una build de la carpeta builds\ (Ajustes → Build → Vista previa)
    static PreviewBuild(ruta) {
        try {
            if !InStr(ruta, "\")
                ruta := this.dir "\builds\" ruta
            owner := 0
            try owner := this.settings.g.Hwnd
            this.vista := BuildPreview()
            this.vista.Show(ruta, Map("soloVer", true, "owner", owner))
        } catch as e
            this.LogError("Vista previa", e)
    }

    static BuildImported(ruta, meta) {
        nombre := ""
        try nombre := meta["archivo"]
        if (nombre = "")
            SplitPath(ruta, &nombre)
        this.cfg["general"]["build"] := nombre
        try Config.Save(this.cfgPath, this.cfg)
        try this.settings.SetConfig(this.cfg)
        try this.settings.RefreshBuilds()
        try this.settings.SelectBuild(nombre)
        if this.wizard
            try this.wizard.RefreshBuilds(nombre)
        this.ChooseBuild()
        this.Refresh()
        bn := nombre
        try bn := meta["nombre"] != "" ? meta["nombre"] : nombre
        this.toasts.Push(Map("tipo", "info", "titulo", I18n.T("main.build.activada", bn), "cabecera", "BUILD",
            "lineas", [Map("tipo", "INFO", "texto", I18n.T("main.build.texto"))]))
    }

    static BuildVM() {
        st := this.gs.ToMap()
        lv := this.gs.level
        a := this.cfg["atajos"]
        hk := a.Has("comercio") && a["comercio"] != "" ? a["comercio"] : "^F5"
        vm := Map("personaje", st["personaje"] != "" ? st["personaje"] : "—", "clase", st["clase"], "nivel", lv,
            "zona", st["zona"], "enCiudad", this.gs.isTown, "muertes", st["muertes"], "enBanda", st["enBanda"],
            "difNivel", st["difNivel"], "atajoComercio", this.HotkeyText(hk),
            "build", "", "gemas", [], "bases", [], "pasivas", [], "notas", [],
            "sinBuild", I18n.T("main.panel.sinBuild"))
        notas := []
        try {
            r := this.tips.Get(this.TipState())          ; mis_notas.txt
            for tipo in ["haz", "vigila", "compra", "info"]
                for c in r[tipo]
                    notas.Push(Map("tipo", StrUpper(tipo), "texto", TradeLinks.Strip(c["texto"]), "importante", c["importante"], "usuario", true))
        }
        if this.bd {
            try {
                n := lv > 0 ? lv : 1
                t := this.bd.Tramo(n)
                info := this.bd.info
                vm["build"] := Map("nombre", info["nombre"], "tramo", IsObject(t) ? t["titulo"] : "",
                    "desde", IsObject(t) ? t["desde"] : "", "hasta", IsObject(t) ? t["hasta"] : "")
                vm["gemas"] := this.bd.Gemas(n)
                for gm in vm["gemas"]          ; color de cada soporte (fondo teñido en el panel)
                    gm["colores"] := GemColors.ForList(gm.Get("soportes", []))
                vm["bases"] := this.bd.SiguientesBases(n, 2)
                ; pasivas clave del tramo con "hecha" (asignada según el log): primero las que faltan; si ya
                ; están todas, se ven las hechas con ✓ (no se mezclan con las del tramo siguiente)
                vm["pasivas"] := this.gs.MarkPassives(this.bd.Pasivas(n))
                for c in this.bd.Consejos(n)
                    notas.Push(Map("tipo", c["tipo"], "texto", c["texto"], "importante", c["importante"], "usuario", false))
            } catch as e
                this.LogError("BuildVM", e)
        }
        ; tus notas primero, luego los importantes de la build, luego el resto (máx. 3)
        out := []
        for pass in [1, 2, 3]
            for c in notas {
                ok := pass = 1 ? c["usuario"] : pass = 2 ? (!c["usuario"] && c["importante"]) : (!c["usuario"] && !c["importante"])
                if (ok && out.Length < 3)
                    out.Push(c)
            }
        vm["notas"] := out
        ; mecánica de liga de la zona actual (recompensa garantizada), fija en el panel
        vm["arbol"] := IsObject(this.arbol)     ; con árbol, las pasivas clave se pueden pulsar (modo interactivo)
        vm["mecanica"] := ""
        if (this.lr && !this.gs.isTown && this.gs.areaId != "") {
            try {
                m := this.lr.For(this.gs.areaId, this.Lang())
                if IsObject(m)
                    ; la recompensa siempre en inglés (como gemas y bases: así sale en el juego y en el trade)
                    vm["mecanica"] := Map("texto", m["en"], "icono", m["icono"], "valor", m["valor"],
                        "etiqueta", I18n.T("main.mecanica"))
            }
        }
        return vm
    }

    static HotkeyText(hk) {
        t := StrReplace(hk, "+", "Shift+")
        t := StrReplace(StrReplace(StrReplace(t, "^", "Ctrl+"), "!", "Alt+"), "#", "Win+")
        return StrUpper(SubStr(t, 1, 1)) SubStr(t, 2)
    }

    static HuecoTxt(h) {
        k := "main.hueco." h
        return I18n.Has(k) ? I18n.T(k) : h
    }

    static Refresh() {
        try this.panel.Update(this.BuildVM())
        catch as e
            this.LogError("Refresh", e)
        this.UpdateStatus()
    }

    static UpdateStatus() {
        if !this.settings
            return
        try this.settings.SetStatus(this.StatusText())
    }

    static StatusText() {
        s := "Client.txt: " (this.logPath != "" ? this.logPath : I18n.T("main.estado.noEncontrado")) "`n"
        s .= I18n.T("main.estado.lineas", this.linesRead) "`n"
        s .= I18n.T("main.estado.personaje", this.gs.character != "" ? I18n.T("main.estado.pj", this.gs.character, this.gs.cls, this.gs.level) : I18n.T("main.estado.sinPj")) "`n"
        s .= I18n.T("main.estado.zona", this.gs.zoneName, this.gs.areaId, this.gs.act, this.gs.areaLevel) "`n"
        try s .= I18n.T("main.estado.build", this.bd ? this.bd.info["nombre"] " (" this.buildFile ")" : I18n.T("main.estado.ninguna")) "`n"
        s .= I18n.T("main.estado.desconocidas")
        return s
    }

    ; Elige la build activa (la de config o, con buildAuto, la que encaje con la clase detectada)
    static ChooseBuild() {
        g := this.cfg["general"]
        try {
            lista := BuildData.ListBuilds(this.dir "\builds")
            want := g.Has("build") ? g["build"] : ""
            sel := ""
            if (want != "")
                for b in lista
                    if (b["archivo"] = want)
                        sel := b
            auto := false
            if !IsObject(sel) && (g.Has("buildAuto") ? g["buildAuto"] : 1) && this.gs && this.gs.clsEn != "" {
                sel := BuildData.FindBuildFor(lista, this.gs.clsEn, this.gs.clsBase)
                auto := IsObject(sel)
            }
            this.LoadBuild(IsObject(sel) ? sel["ruta"] : "")
            this.buildAutoChosen := auto
            if this.settings
                try this.settings.SetActiveBuild(IsObject(sel) ? sel["archivo"] : "", auto)
            return this.buildFile
        } catch as e
            this.LogError("ChooseBuild", e)
        return ""
    }

    static LoadBuild(ruta, force := false) {
        if (!force && ruta = this.buildFile)
            return
        this.buildFile := ruta
        this.bd := ""
        this.buildMtime := ""
        if (ruta = "")
            return
        b := BuildData()
        if b.Load(ruta) {
            this.bd := b
            try this.buildMtime := FileGetTime(ruta, "M")
        } else
            this.LogError("Build", Error(b.error))
    }

    ; Abre en el navegador la búsqueda de comercio (siempre Instant Buyout) del consejo de COMPRA actual
    static OpenTrade(idx := 1) {
        if !this.trade
            return
        url := ""
        try {
            if this.bd {
                bs := this.bd.SiguientesBases(this.gs.level > 0 ? this.gs.level : 1, 2)
                if (bs.Length >= idx)
                    url := this.trade.UrlForBase(bs[idx], this.gs.level > 0 ? this.gs.level : 1)
            }
            if (url = "")
                url := this.trade.Generic(this.gs)
            if (url != "") {
                this.trade.Open(url)
                ToolTip(I18n.T("main.comercio.abriendo")), SetTimer(() => ToolTip(), -1500)
            }
        } catch as e
            this.LogError("Comercio", e)
    }

    ; Zip en el Escritorio con lo necesario para depurar (sin chat), para mandárselo a quien lo mantiene
    static CrearDiagnostico() {
        this.UpdateStatus()
        estado := ""
        try estado := this.StatusText()
        z := ""
        try z := Diagnostico.Crear(this.dir, this.logPath, estado)
        catch as e
            this.LogError("Diagnostico", e)
        if (z != "")
            this.toasts.Push(Map("tipo", "info", "titulo", I18n.T("main.diag.titulo"), "cabecera", I18n.T("main.diag.cab"),
                "lineas", [Map("tipo", "INFO", "texto", I18n.T("main.diag.texto"))]))
        else
            this.toasts.Push(Map("tipo", "importante", "titulo", I18n.T("main.diag.error"), "cabecera", I18n.T("main.diag.cab"),
                "lineas", [Map("tipo", "INFO", "texto", I18n.T("main.diag.errorTexto"))]))
        return z
    }

    ; ------------------------------------------------------------------ acciones
    static ToggleOverlay() {
        this.userHidden := !this.userHidden
        this.SyncVisibility(true)
    }

    ; minimapa del árbol con el nodo de la pasiva clave (se alterna con otro clic en la misma pasiva)
    static ShowTreeMap(nombre, x, y) {
        if !IsObject(this.arbol)
            return
        clase := this.TreeMapClase(&nota)
        try {
            ; ya abierto por el hover con esta pasiva: el clic lo deja fijo (ya no se cierra al apartar el ratón)
            if (IsObject(this.hover) && this.hover.abierto = nombre && this.arbol.IsVisible())
                this.arbolPorClic := true
            else
                this.arbolPorClic := this.arbol.Toggle(nombre, clase, x, y, , , , nota) ? true : false
        } catch as e
            this.LogError("TreeMap", e)
        if IsObject(this.hover) {
            this.hover.Reset()
            this.hover.Bloquear(nombre)       ; si el clic lo cierra, no reabrirlo mientras siga encima
        }
    }

    ; clase para el camino del minimapa: la de la BUILD (sus pasivas clave son para esa clase); solo sin
    ; build se usa la del personaje del log. Si no coinciden, nota = aviso que se pinta en el minimapa.
    static TreeMapClase(&nota) {
        clase := "", clasePj := this.gs.clsBase
        if IsObject(this.bd)
            try clase := GameState.BaseClass(this.bd.info["clase"])
        if (clase = "")
            clase := clasePj
        nota := (clasePj != "" && clase != "" && clasePj != clase) ? I18n.T("treemap.otraClase", clase, clasePj) : ""
        return clase
    }

    ; ---- minimapa al dejar el ratón sobre una pasiva clave (también en modo normal) ----
    ; El panel es click-through (no recibe WM_MOUSEMOVE): se sondea la posición del cursor (GetCursorPos,
    ; nada del juego) cada 100 ms, solo con árbol, [general] arbolAlPasar=1 y el panel visible.
    ; Las reglas de tiempos están en lib\PassiveHover.ahk.
    static HoverSync() {
        g := this.cfg["general"]
        want := IsObject(this.arbol) && IsObject(this.hover) && (g.Has("arbolAlPasar") ? g["arbolAlPasar"] : 1)
            && IsObject(this.panel) && this.panel.IsVisible()
        if (want && !this.hoverOn) {
            this.hoverOn := true, this.hoverX := ""
            SetTimer(this.hoverFn, 100)
        } else if (!want && this.hoverOn) {
            this.hoverOn := false
            SetTimer(this.hoverFn, 0)
            this.HoverCerrar()
        }
    }

    ; cierra el minimapa si lo abrió el hover (el abierto con clic se queda) y olvida el estado
    static HoverCerrar() {
        if !IsObject(this.hover)
            return
        if (this.hover.abierto != "" && !this.arbolPorClic)
            try this.arbol.Hide()
        this.hover.Reset()
        this.hoverX := "", this.hoverInfo := ""
    }

    static HoverTick() {
        if (!IsObject(this.arbol) || !IsObject(this.hover))
            return
        ; oculto: nada. Atenuado sí (jugando casi siempre lo está): al abrir el minimapa se despierta.
        if !this.panel.IsVisible() {
            if (this.hover.abierto != "" || this.hover.cand != "")
                this.HoverCerrar()
            return
        }
        pt := Buffer(8, 0)
        if !DllCall("GetCursorPos", "ptr", pt)
            return
        x := NumGet(pt, 0, "int"), y := NumGet(pt, 4, "int")
        vis := this.arbol.IsVisible()
        if this.arbolPorClic {                    ; abierto con clic: el hover no hace nada hasta que se cierre
            if vis
                return
            this.arbolPorClic := false
            this.hoverX := ""
        }
        if (this.hover.abierto != "" && !vis) {     ; cerrado por otra vía (Esc, clic en él, fin del modo interactivo)
            ab := this.hover.abierto
            this.hover.Reset(), this.hover.Bloquear(ab)
            this.hoverX := ""
        }
        if (x = this.hoverX && y = this.hoverY && !this.hover.Pendiente())
            return                                  ; cursor quieto y nada a la espera: no se recalcula nada
        if (x != this.hoverX || y != this.hoverY) {
            this.hoverX := x, this.hoverY := y
            this.hoverInfo := this.panel.PassiveAt(x, y)
        }
        info := this.hoverInfo
        hit := IsObject(info) ? info["nombre"] : ""
        sobreMapa := vis && x >= this.arbol.x && x < this.arbol.x + this.arbol.w
            && y >= this.arbol.y && y < this.arbol.y + this.arbol.h
        botones := GetKeyState("LButton") || GetKeyState("RButton") || GetKeyState("MButton")
        acc := PassiveHover.Decidir(this.hover, x, y, hit, sobreMapa, A_TickCount, botones)
        if (acc = "mostrar" && IsObject(info)) {
            clase := this.TreeMapClase(&nota)
            ok := false
            try ok := this.arbol.Show(info["nombre"], clase, info["x"], info["y"], , , , nota)
            catch as e
                this.LogError("TreeMap", e)
            if ok
                this.WakeUp()                       ; el panel vuelve a su opacidad mientras se mira el árbol
            if !ok {                                ; sin nodo o error: no reintentar en cada vuelta
                if vis
                    try this.arbol.Hide()
                this.hover.Reset(), this.hover.Bloquear(hit)
            }
        } else if (acc = "ocultar")
            try this.arbol.Hide()
    }

    static ToggleInteractive() {
        this.interactive := !this.interactive
        if !this.interactive && IsObject(this.arbol)
            try this.arbol.Hide()
        this.panel.SetInteractive(this.interactive)
        try this.toasts.SetInteractive(this.interactive)
        this.WakeUp()
        if this.interactive && this.userHidden {
            this.userHidden := false
            this.SyncVisibility(true)
        }
    }

    static SavePos(kx, x, ky, y) {
        this.cfg["posicion"][kx] := x
        this.cfg["posicion"][ky] := y
        try Config.Save(this.cfgPath, this.cfg)
    }

    static ReloadTips(force := false) {
        this.tips.Load()
        this.Refresh()
        if force
            this.toasts.Push(Map("tipo", "info", "titulo", I18n.T("main.recarga.titulo"), "cabecera", I18n.T("main.recarga.cab"),
                "lineas", [Map("tipo", "INFO", "texto", I18n.T("main.recarga.texto", this.tips.Stats()["consejos"]))]))
    }

    static CheckTipsReload() {
        if this.tips.NeedsReload()
            this.ReloadTips()
        if (this.buildFile != "") {
            m := ""
            try m := FileGetTime(this.buildFile, "M")
            if (m != this.buildMtime) {
                this.LoadBuild(this.buildFile, true)
                this.Refresh()
            }
        }
    }

    static ApplyConfig(c) {
        oldLog := this.cfg["general"]["rutaLog"]
        lang0 := I18n.Lang
        this.cfg := c
        if (I18n.SetLang(this.Lang()) != lang0) {      ; idioma cambiado en Ajustes
            this.BuildTray()
            this.importer := ""                      ; la ventana de importar se crea de nuevo en el idioma nuevo
            try this.panel.SetLang(I18n.Lang)
            try this.toasts.SetLang(I18n.Lang)
            try this.settings.SetLang(I18n.Lang)
            try this.rb.Reload()
        }
        try this.PaintProgramVersion()   ; textos de la versión del programa en el idioma actual
        try Config.Save(this.cfgPath, c)
        this.BindHotkeys()
        this.dimmed := false
        try this.panel.SetOpacity(Config.Alpha(c, "opacidadPanel"))
        try this.toasts.SetOpacity(Config.Alpha(c, "opacidadAvisos"))
        this.ApplyScale(this.ScaleFactor())
        this.CreateMascot()
        this.CreateRegexButton()
        this.ApplyToastCfg(this.AvCfg())
        try this.trade := TradeLinks(this.dir, c), this.trade.Load()
        this.lastActivity := A_TickCount
        this.ChooseBuild()
        if (c["general"]["rutaLog"] != oldLog)
            this.OpenLog()
        this.Refresh()
        this.HoverSync()      ; [general] arbolAlPasar
    }

    ; Mostrar el overlay solo con PoE2 (o nuestras ventanas) en primer plano
    static SyncVisibility(force := false) {
        static shown := -1
        g := this.cfg["general"]
        soloJuego := g.Has("soloConJuego") ? g["soloConJuego"] : 1
        want := !this.userHidden && !this.gamePanelOpen && (!soloJuego || this.GameActive() || this.OwnActive() || this.interactive)
        if (!force && want = shown)
            return
        shown := want
        if want {
            this.panel.Show()
            if this.mascot {
                this.PlaceMascot()
                try this.mascot.Show()
            }
            if this.rb {
                this.PlaceRegex()
                try this.rb.Show()
            }
        } else {
            this.panel.Hide()
            if this.mascot
                try this.mascot.Hide()
            if this.rb
                try this.rb.Hide()
        }
        this.HoverSync()      ; el sondeo del ratón para el minimapa solo corre con el panel visible
    }

    static GameActive() {
        try {
            hwnd := WinActive("ahk_class POEWindowClass")
            if !hwnd
                return false
            p := WinGetProcessPath(hwnd)
            return InStr(p, "Path of Exile 2") || !InStr(p, "Path of Exile")   ; PoE1 queda fuera
        }
        return false
    }

    static OwnActive() {
        try return WinActive("ahk_pid " ProcessExist()) != 0
        return false
    }

    ; ------------------------------------------------------------------ atajos y bandeja
    static hotIfFn := (*) => App.GameActive() || App.OwnActive()

    static BindHotkeys() {
        HotIf(this.hotIfFn)
        for hk in this.boundHotkeys
            try Hotkey(hk, "Off")
        this.boundHotkeys := []
        a := this.cfg["atajos"]
        pairs := [[a["mostrar"], (*) => App.ToggleOverlay()],
                  [a["interactivo"], (*) => App.ToggleInteractive()],
                  [a["avisos"], (*) => App.toasts.ReShowLast(3)],
                  [a["ajustes"], (*) => App.settings.Show("Mis notas")],
                  [a.Has("masOpaco") ? a["masOpaco"] : "^!PgUp", (*) => App.StepOpacity(+5)],
                  [a.Has("menosOpaco") ? a["menosOpaco"] : "^!PgDn", (*) => App.StepOpacity(-5)],
                  [a.Has("comercio") && a["comercio"] != "" ? a["comercio"] : "^F5", (*) => App.OpenTrade()]]
        for p in pairs {
            if (p[1] = "")
                continue
            try {
                Hotkey(p[1], p[2], "On")
                this.boundHotkeys.Push(p[1])
            } catch as e
                this.LogError("Atajo " p[1], e)
        }
        ; Teclas del juego que abren paneles a pantalla completa (tienda M...): se escuchan sin
        ; bloquearlas (~) y solo con PoE2 delante; el juego las recibe igual. No se envía nada al juego.
        HotIf(this.hotIfGameFn)
        ocultar := a.Has("ocultarCon") ? a["ocultarCon"] : "M"      ; vacío = no ocultar
        for k in StrSplit(ocultar, ",", " `t") {
            if (k = "")
                continue
            try {
                Hotkey("~" k, (*) => App.GamePanelKey(), "On")
                this.boundHotkeys.Push("~" k)
            } catch as e
                this.LogError("Atajo ~" k, e)
        }
        for k, fn in Map("~Enter", (*) => App.ChatKey(), "~NumpadEnter", (*) => App.ChatKey(), "~Esc", (*) => App.EscKey()) {
            try {
                Hotkey(k, fn, "On")
                this.boundHotkeys.Push(k)
            }
        }
        HotIf()
    }

    static hotIfGameFn := (*) => App.GameActive()

    static GamePanelKey() {
        if this.chatOpen
            return
        this.gamePanelOpen := !this.gamePanelOpen
        if this.gamePanelOpen
            try this.toasts.ClearAll()
        this.SyncVisibility(true)
    }

    static ChatKey() {
        this.chatOpen := !this.chatOpen
    }

    static EscKey() {
        this.chatOpen := false
        if this.gamePanelOpen {
            this.gamePanelOpen := false
            this.SyncVisibility(true)
        }
    }

    static BuildTray() {
        m := A_TrayMenu
        m.Delete()
        m.Add(I18n.T("main.menu.mostrar"), (*) => App.ToggleOverlay())
        m.Add(I18n.T("main.menu.mover"), (*) => App.ToggleInteractive())
        m.Add(I18n.T("main.menu.colocarAvisos"), (*) => App.PlaceToasts())
        m.Add(I18n.T("main.menu.avisos"), (*) => App.toasts.ReShowLast(3))
        m.Add(I18n.T("main.menu.comercio"), (*) => App.OpenTrade())
        m.Add()
        m.Add(I18n.T("main.menu.ajustes"), (*) => App.settings.Show("Mis notas"))
        m.Add(I18n.T("main.menu.importar"), (*) => App.ShowImport())
        m.Add(I18n.T("main.menu.acceso"), (*) => App.CreatePlayShortcut())
        m.Add(I18n.T("main.menu.recargar"), (*) => App.ReloadTips(true))
        m.Add(I18n.T("main.menu.carpeta"), (*) => Run('explorer.exe "' App.dir '"'))
        m.Add(I18n.T("main.menu.diag"), (*) => App.CrearDiagnostico())
        m.Add()
        m.Add(I18n.T("main.menu.salir"), (*) => ExitApp())
        m.Default := I18n.T("main.menu.ajustes")
    }

    ; ------------------------------------------------------------------ actualizaciones
    static UpdCfg(k, def) {
        try {
            u := this.cfg.Has("actualizacion") ? this.cfg["actualizacion"] : Map()
            return u.Has(k) && u[k] != "" ? u[k] : def
        }
        return def
    }

    ; Busca consejos/datos nuevos en el repo y los aplica (solo archivos de datos, verificados con SHA-256)
    ; Síncrono: mientras corre, actualizandoDatos = true (la instalación del programa espera: no se cierra
    ; el programa a mitad de Updater.Apply)
    static CheckUpdates(manual := false) {
        this.actualizandoDatos := true
        try
            this._CheckUpdates(manual)
        finally
            this.actualizandoDatos := false
    }

    static _CheckUpdates(manual) {
        if manual
            this.CheckProgramVersion(true)   ; asíncrono: el botón de Ajustes mira también el programa
        ; url vacía a propósito = actualizaciones desactivadas (UpdCfg trata "" como "falta" y daría la oficial)
        url := Updater.UrlOficial
        try {
            if (this.cfg.Has("actualizacion") && this.cfg["actualizacion"].Has("url"))
                url := Trim(String(this.cfg["actualizacion"]["url"]))
        }
        if (url = "") {
            if manual
                try this.settings.SetUpdateStatus(I18n.T("main.upd.desactivadas"))
            return
        }
        up := Updater(this.dir, url)
        r := up.Check()
        if !r["ok"] {
            msg := I18n.T("main.upd.noComprobar", r["error"])
            if manual
                try this.settings.SetUpdateStatus(msg)
            return this.LogError("Actualizar", Error(msg))
        }
        if !r["disponible"] {
            if manual
                try this.settings.SetUpdateStatus(I18n.T("main.upd.alDia", r["versionLocal"]))
            return
        }
        a := up.Apply()
        if !a["ok"] {
            msg := I18n.T("main.upd.error", a["error"])
            try this.settings.SetUpdateStatus(msg)
            return this.LogError("Actualizar", Error(msg))
        }
        this.tips.Load()
        try this.gs.LoadZones()
        this.LoadBuild(this.buildFile, true)
        try this.trade.Load()
        this.Refresh()
        txt := I18n.T("main.upd.resumen", a["version"], a["actualizados"].Length) (r["notas"] != "" ? " · " r["notas"] : "")
        try this.settings.SetUpdateStatus(I18n.T("main.upd.hecho", txt))
        this.toasts.Push(Map("tipo", "info", "titulo", I18n.T("main.upd.titulo"), "cabecera", I18n.T("main.upd.cab"),
            "lineas", [Map("tipo", "INFO", "texto", txt)]))
    }

    ; ------------------------------------------------------------------ versión nueva del programa
    ; Solo AVISA (nunca descarga): consulta la última release en api.github.com (asíncrono, VersionPrograma).
    ; Al arrancar solo si [actualizacion] auto=1 y url no está vacía (url vacía = el usuario no quiere
    ; conexiones); desde Ajustes (enlace o "Buscar actualizaciones ahora") siempre, porque lo pide él.
    ; Aviso emergente una vez por versión (estado\version_programa.txt: avisada). Fallos de red, tiempo
    ; agotado o límite de la API: silencio; otros fallos al arrancar van a errores.txt.
    static CheckProgramVersion(manual := false) {
        if (VersionPrograma.Local(this.dir) = "") {
            if manual
                try this.settings.SetProgramStatus(I18n.T("main.ver.sinLocal"), "aviso")
            return
        }
        if manual
            try this.settings.SetProgramStatus(I18n.T("main.ver.buscando"))
        VersionPrograma.Comprobar((r) => this.ProgramVersionResult(r, manual))
    }

    static ProgramVersionResult(r, manual) {
        if !r["ok"] {
            if manual {
                try this.settings.SetProgramStatus(I18n.T("main.ver.error", r["error"]), "error")
            } else if !r["silencioso"] {
                this.LogError("VersionPrograma", Error(r["error"]))
            }
            return
        }
        est := VersionPrograma.LeerEstado(this.dir)
        ev := VersionPrograma.Evaluar(r["version"], VersionPrograma.Local(this.dir), est["avisada"])
        est["remota"] := r["version"], est["url"] := r["url"]
        est["comprobado"] := FormatTime(, "yyyy-MM-dd HH:mm")
        ; arranque con [actualizacion] programa=auto: instalar sola (o esperar) en vez de avisar
        dec := manual ? "" : this.ProgramUpdateDecision(ev["nueva"], r["version"], r)
        if !manual
            AutoUpdate.AnotarDecision(this.dir, dec)
        if (dec = "instalar" || dec = "posponer" || dec = "esperar") {
            try VersionPrograma.GuardarEstado(this.dir, est)
            this.PaintProgramVersion(est)
            if (dec = "instalar")
                this.StartProgramUpdate(r)
            else if (dec = "esperar" && ++this.progEsperas <= 10)
                SetTimer(() => this.CheckProgramVersion(false), -60000)
            return
        }
        if ev["avisar"]
            est["avisada"] := r["version"]
        try VersionPrograma.GuardarEstado(this.dir, est)
        catch as e
            this.LogError("VersionPrograma", e)
        this.PaintProgramVersion(est)
        if ev["avisar"] {
            atajo := this.cfg["atajos"].Has("ajustes") ? Trim(this.cfg["atajos"]["ajustes"]) : ""
            donde := atajo != "" ? SettingsWindow.HotkeyTexto(atajo) : I18n.T("main.ver.bandeja")
            txt := I18n.T("main.ver.aviso", VersionPrograma.Corta(r["version"]),
                VersionPrograma.Corta(VersionPrograma.Local(this.dir)), donde)
            try this.toasts.Push(Map("tipo", "info", "titulo", I18n.T("main.ver.titulo"),
                "cabecera", I18n.T("main.ver.cab"), "lineas", [Map("tipo", "INFO", "texto", txt)]))
        }
    }

    ; Estado de la versión del programa en Ajustes → Más (con lo último guardado, sin red)
    static PaintProgramVersion(est := "") {
        if !IsObject(est)
            est := VersionPrograma.LeerEstado(this.dir)
        loc := VersionPrograma.Local(this.dir)
        if (loc = "")
            return
        corta := VersionPrograma.Corta(loc)
        if (VersionPrograma.Comparar(est["remota"], loc) > 0) {
            auto := A_IsCompiled && this.ProgramChecksEnabled() && Config.NormProgramaUpd(this.UpdCfg("programa", "auto")) = "auto"
                && AutoUpdate.Intentos(AutoUpdate.LeerEstado(this.dir), est["remota"]) < AutoUpdate.MaxIntentos
            try this.settings.SetProgramStatus(I18n.T(auto ? "main.auto.pendiente" : "main.ver.nueva",
                VersionPrograma.Corta(est["remota"]), corta), "aviso", est["url"] != "" ? est["url"] : VersionPrograma.UrlReleases)
        } else if (est["comprobado"] != "") {
            try this.settings.SetProgramStatus(I18n.T("main.ver.alDia", corta, est["comprobado"]), "ok")
        } else {
            try this.settings.SetProgramStatus(I18n.T("main.ver.sinComprobar", corta))
        }
    }

    ; ------------------------------------------------------------------ actualización automática del programa
    ; Conexiones automáticas: [actualizacion] auto=1, url no vacía (vacía = el usuario no quiere conexiones)
    ; y programa distinto de "no"
    static ProgramChecksEnabled() {
        try {
            u := this.cfg["actualizacion"]
            return u["auto"] && Trim(u["url"]) != "" && Config.NormProgramaUpd(u.Has("programa") ? u["programa"] : "") != "no"
        }
        return false
    }

    static ProgramUpdateDecision(nueva, version, rel := "") {
        juego := false
        try juego := this.gw.Check()
        juego := juego || Autostart.IsPlayArg()
        ocupado := (IsObject(this.autoUpd)) || this.actualizandoDatos
        try ocupado := ocupado || (IsObject(this.wizard) && this.wizard.IsVisible())
        try ocupado := ocupado || (this.settings.IsVisible() && this.settings._AjustesSucios())
        p := Map("modo", this.UpdCfg("programa", "auto"), "conexiones", this.ProgramChecksEnabled(),
            "compilado", A_IsCompiled, "nueva", nueva, "juegoAbierto", juego,
            "intentos", AutoUpdate.Intentos(AutoUpdate.LeerEstado(this.dir), version),
            "sinActualizar", AutoUpdate.TieneArg(AutoUpdate.ArgSinActualizar), "ocupado", ocupado)
        dec := AutoUpdate.Decidir(p)
        if (dec = "instalar") {
            ; lo que impide instalar sola (y nunca cambia solo): solo avisar, sin cerrar, y anotarlo una vez
            m := AutoUpdate.MotivoSinFirma()
            if (m = "" && IsObject(rel)) {
                el := AutoUpdate.ElegirAssets(rel)
                m := el["ok"] ? "" : el["error"]
            }
            if (m = "")
                m := AutoUpdate.MotivoNoInstalar(this.dir)
            if (m != "") {
                AutoUpdate.AnotarUnaVez(this.dir, version, m)
                p["bloqueo"] := m
                dec := AutoUpdate.Decidir(p)
            }
        }
        return dec
    }

    ; Descarga y prepara (asíncrono); al acabar, ProgramUpdateReady cierra el programa y lanza el instalador
    static StartProgramUpdate(r) {
        if IsObject(this.autoUpd)
            return
        AutoUpdate.AnotarIntento(this.dir, r["version"])     ; antes de empezar: un cierre a medias también cuenta
        this.autoUpd := AutoUpdate(this.dir)
        this.autoUpd.Iniciar(r, (res) => this.ProgramUpdateReady(res))
    }

    static ProgramUpdateReady(res) {
        this.autoUpd := ""
        if !res["ok"] {
            AutoUpdate.AnotarFallo(this.dir, res["version"], res["error"])
            try this.settings.SetProgramStatus(I18n.T("main.auto.error", res["error"]), "error")
            if (res.Has("firma") && res["firma"]) {
                ; firma mala: no se reintenta (no gastar los intentos en bucle); esa versión pasa a solo avisar
                AutoUpdate.AnotarIntento(this.dir, res["version"], AutoUpdate.MaxIntentos)
                SetTimer(() => this.CheckProgramVersion(false), -2000)
            }
            return
        }
        ; el actualizador de datos está a mitad de Apply(): esperar a que acabe (sin cerrar nada)
        if (this.actualizandoDatos && ++this.progReintentosDatos <= 40) {
            this.autoUpd := res        ; ocupado (y que la limpieza de %TEMP% no borre lo descargado)
            SetTimer(() => App.ProgramUpdateReady(res), -3000)
            return
        }
        ; último control: con el juego abierto (o una ventana a medias) no se cierra nada; al próximo arranque
        juego := false
        try juego := this.gw.Check()
        ocupado := this.actualizandoDatos
        try ocupado := (IsObject(this.wizard) && this.wizard.IsVisible())
        try ocupado := ocupado || (this.settings.IsVisible() && this.settings._AjustesSucios())
        if (juego || ocupado) {
            AutoUpdate.AnotarIntento(this.dir, res["version"], -1)
            try AutoUpdate.Limpiar()
            return
        }
        try {
            this.progLanzado := true
            AutoUpdate.Lanzar(this.dir, res)
        } catch as e {
            ; no se ha cerrado nada (exe renombrado, carpeta sin permisos...): se queda abierto
            this.progLanzado := false
            AutoUpdate.AnotarUnaVez(this.dir, res["version"], "No se pudo lanzar el instalador: " e.Message)
            try AutoUpdate.Limpiar()
            return
        }
        try this.toasts.Push(Map("tipo", "info", "titulo", I18n.T("main.auto.titulo"), "cabecera", I18n.T("main.ver.cab"),
            "lineas", [Map("tipo", "INFO", "texto", I18n.T("main.auto.instalando", VersionPrograma.Corta(res["version"])))]))
        SetTimer(() => ExitApp(), -1500)      ; el instalador espera a que este proceso termine
    }

    ; Al arrancar: aviso de «actualizado a la X» o de «no se pudo» (una vez) y limpieza de %TEMP%
    static ProgramUpdateNotices() {
        est := AutoUpdate.LeerEstado(this.dir)
        cambio := false
        if (est["instalada"] != "") {
            txt := I18n.T("main.auto.hecho", VersionPrograma.Corta(est["instalada"]))
            try this.toasts.Push(Map("tipo", "importante", "titulo", I18n.T("main.auto.titulo"), "cabecera", I18n.T("main.ver.cab"),
                "lineas", [Map("tipo", "INFO", "texto", txt)]))
            est["instalada"] := "", cambio := true
        }
        if (est["fallida"] != "") {
            txt := I18n.T("main.auto.fallo", VersionPrograma.Corta(est["fallida"]), VersionPrograma.Corta(VersionPrograma.Local(this.dir)))
            try this.toasts.Push(Map("tipo", "info", "titulo", I18n.T("main.auto.titulo"), "cabecera", I18n.T("main.ver.cab"),
                "lineas", [Map("tipo", "VIGILA", "texto", txt)]))
            est["fallida"] := "", cambio := true
        }
        if cambio
            try AutoUpdate.GuardarEstado(this.dir, est)
        if !IsObject(this.autoUpd)
            SetTimer(() => (IsObject(App.autoUpd) || App.progLanzado ? 0 : AutoUpdate.Limpiar()), -30000)
    }

    ; ------------------------------------------------------------------ idioma
    ; "es" o "en" según [general] idioma (auto = idioma de Windows)
    static Lang() {
        g := this.cfg["general"]
        l := g.Has("idioma") ? g["idioma"] : "auto"
        if (l = "auto" || l = "")
            l := SubStr(A_Language, -2) = "0A" ? "es" : "en"
        return l = "en" ? "en" : "es"
    }

    ; ------------------------------------------------------------------ escala y mascota
    ; Factor de escala: DPI de Windows (o el % elegido) × tamaño de letra del usuario
    static ScaleFactor() {
        g := this.cfg["general"]
        e := g.Has("escala") ? g["escala"] : "auto"
        base := (e = "auto" || !IsNumber(e)) ? A_ScreenDPI / 96 : e / 100
        t := g.Has("tamanoLetra") && IsNumber(g["tamanoLetra"]) ? g["tamanoLetra"] / 100 : 1
        return Round(Max(0.75, Min(3, base * t)), 3)
    }

    static ApplyScale(f) {
        try this.panel.SetScale(f)
        try this.toasts.SetScale(f)
        try this.mascot.SetScale(f)
        try this.rb.SetScale(f)
        this.PlaceMascot()
    }

    static CreateMascot() {
        g := this.cfg["general"]
        want := g.Has("mascota") ? g["mascota"] : 1
        if !want {
            if this.mascot {
                try this.mascot.Destroy()
                this.mascot := ""
            }
            return
        }
        alto := g.Has("mascotaAlto") && IsNumber(g["mascotaAlto"]) ? g["mascotaAlto"] : 84
        if this.mascot {
            try this.mascot.Destroy()
            this.mascot := ""
        }
        try {
            pj := g.Has("mascotaPersonaje") && g["mascotaPersonaje"] != "" ? g["mascotaPersonaje"] : "encapuchado"
            m := Mascot(this.dir, Map("personaje", pj, "escala", this.ScaleFactor(), "alto", alto,
                "opacidad", Config.Alpha(this.cfg, "opacidadPanel")))
            if !m.ok
                return this.LogError("Mascota", Error(m.error))
            this.mascot := m
            this.mascot.SetState(this.dimmed ? "dormido" : "idle")
            this.PlaceMascot()
        } catch as e
            this.LogError("Mascota", e)
    }

    ; La mascota se sienta sobre la esquina superior derecha del panel
    static PlaceMascot() {
        this.PlaceRegex()
        if !this.mascot || !this.panel
            return
        try {
            this.panel.gui.GetPos(&x, &y, &w, &h)
            f := this.ScaleFactor()
            this.mascot.AnchorTo(Round(x + w - 56 * f), Round(y + 1))   ; de pie sobre el borde superior del panel
        }
    }

    static MascotState(st, ms := 0) {
        if this.mascot
            try this.mascot.SetState(st, ms)
    }

    ; ------------------------------------------------------------------ transparencia
    static GetPct(key, def) {
        g := this.cfg["general"]
        v := g.Has(key) ? g[key] : def
        return IsNumber(v) ? Integer(v) : def
    }

    ; Atajo: sube/baja la opacidad del panel y de los avisos en pasos de 5 %
    static StepOpacity(delta) {
        g := this.cfg["general"]
        pp := Max(20, Min(100, this.GetPct("opacidadPanel", 85) + delta))
        ap := Max(20, Min(100, this.GetPct("opacidadAvisos", 90) + delta))
        g["opacidadPanel"] := pp, g["opacidadAvisos"] := ap
        this.dimmed := false
        this.lastActivity := A_TickCount
        try this.panel.SetOpacity(Round(pp * 255 / 100))
        try this.toasts.SetOpacity(Round(ap * 255 / 100))
        try this.mascot.SetOpacity(Round(pp * 255 / 100))
        try Config.Save(this.cfgPath, this.cfg)
        ToolTip(I18n.T("main.opacidad", pp)), SetTimer(() => ToolTip(), -900)
    }

    ; Vista previa en vivo desde los deslizadores de Ajustes
    static PreviewOpacity(pp, ap) {
        this.dimmed := false
        this.lastActivity := A_TickCount
        try this.panel.SetOpacity(Round(pp * 255 / 100))
        try this.toasts.SetOpacity(Round(ap * 255 / 100))
        try this.mascot.SetOpacity(Round(pp * 255 / 100))
    }

    ; Pasa algo relevante: el panel vuelve a su opacidad normal
    static WakeUp() {
        this.lastActivity := A_TickCount
        if this.dimmed {
            this.dimmed := false
            try this.panel.Fade(Round(this.GetPct("opacidadPanel", 85) * 255 / 100), 250)
            this.MascotState("idle")
        }
    }

    ; Atenuado automático tras N segundos sin novedades (no en modo mover)
    static CheckDim() {
        g := this.cfg["general"]
        if (!(g.Has("atenuar") ? g["atenuar"] : 1) || this.interactive || this.dimmed)
            return
        if IsObject(this.arbol) && this.arbol.IsVisible() {     ; mirando el minimapa: no atenuar
            this.lastActivity := A_TickCount
            return
        }
        secs := this.GetPct("atenuarSeg", 20)
        if (A_TickCount - this.lastActivity < secs * 1000)
            return
        target := Min(this.GetPct("opacidadAtenuada", 35), this.GetPct("opacidadPanel", 85))
        this.dimmed := true
        try this.panel.Fade(Round(target * 255 / 100), 800)
        this.MascotState("dormido")
    }

    static LogError(where, e) {
        try FileAppend(FormatTime(, "yyyy-MM-dd HH:mm:ss") " " where ": " e.Message " (" e.What " línea " e.Line ")`n",
            this.dir "\errores.txt", "UTF-8")
    }

    static Shutdown() {
        try this.tail.Stop()
        try this.gw.Stop()
        try this.mascot.Destroy()
        try this.rb.Destroy()
        try this.gs.Flush()
    }
}
