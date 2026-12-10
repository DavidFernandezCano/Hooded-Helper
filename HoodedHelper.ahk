#Requires AutoHotkey v2.0
; Directivas de compilación de Hooded Helper (Ahk2Exe).
; Pégalas tal cual en HoodedHelper.ahk, justo debajo de "#Requires AutoHotkey v2.0".
; Para AutoHotkey son comentarios (no cambian nada al ejecutar el .ahk); Ahk2Exe y tools/compilar.sh las leen.
; Si el script no tiene ninguna, tools/compilar.sh usa las de este archivo.
; La versión de aquí es la del programa (.exe); la de los consejos va aparte en data/version.txt (actualizador).
;@Ahk2Exe-SetName Hooded Helper
;@Ahk2Exe-SetProductName Hooded Helper
;@Ahk2Exe-SetDescription Hooded Helper - consejero de leveling para Path of Exile 2
;@Ahk2Exe-SetVersion 1.0.0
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
;   - checklist de recompensas permanentes del acto (se marca sola)
;   - avisos emergentes al entrar en zona, subir de nivel, morir o conseguir algo
;   - consejos de qué hacer / comprar / vigilar (consejos\*.txt + mis_notas.txt)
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
#Include lib\Rewards.ahk
#Include lib\ChecklistPanel.ahk
#Include lib\Toasts.ahk
#Include lib\SettingsWindow.ahk
#Include lib\Diagnostico.ahk
#Include lib\Mascot.ahk
#Include lib\TradeLinks.ahk
#Include lib\Updater.ahk
#Include lib\Wizard.ahk
#Include lib\BuildImport.ahk
#Include lib\GameWatch.ahk
#Include lib\Autostart.ahk
#Include lib\RegexButton.ahk

App.Start()

class App {
    static dir := A_ScriptDir
    static cfgPath := A_ScriptDir "\config.ini"
    static cfg := ""
    static logPath := ""
    static parser := ""
    static gs := ""
    static tips := ""
    static rw := ""
    static panel := ""
    static toasts := ""
    static mascot := ""
    static wizard := ""
    static importer := ""
    static gw := ""
    static rb := ""
    static trade := ""
    static settings := ""
    static tail := ""
    static replaying := false
    static actoVista := ""          ; "" = seguir el acto actual
    static interactive := false
    static userHidden := false
    static linesRead := 0
    static lastAreaToast := ""
    static zoneToasted := Map()
    static lastTownLevel := 0      ; nivel del personaje en la última visita a una ciudad
    static lastActivity := 0       ; A_TickCount del último evento relevante (para el atenuado)
    static dimmed := false
    static boundHotkeys := []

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
        this.tips := Tips(this.TipsDir(), this.dir "\mis_notas.txt")
        this.tips.Load()
        DirCreate(this.dir "\builds")
        this.ChooseBuild()
        try {
            this.trade := TradeLinks(this.dir, this.cfg)
            this.trade.Load()
        } catch as e
            this.LogError("Comercio", e)
        this.rw := Rewards(this.dir "\estado")
        this.rw.Load(this.RewardsFile())
        try this.rw.LoadZones(this.dir "\data\zonas.txt")

        pos := this.cfg["posicion"]
        f := this.ScaleFactor()
        alpha := Config.Alpha(this.cfg, "opacidadPanel")
        alphaAv := Config.Alpha(this.cfg, "opacidadAvisos")
        this.panel := ChecklistPanel(Map(
            "x", pos["panelX"] != "" ? pos["panelX"] : 20,
            "y", pos["panelY"] != "" ? pos["panelY"] : 130,     ; deja sitio encima para la mascota
            "opacidad", alpha, "ancho", 280, "escala", f))
        this.panel.OnItemToggle := (id, hecho) => this.OnItemToggle(id, hecho)
        this.panel.OnMoved := (x, y) => (this.SavePos("panelX", x, "panelY", y), this.PlaceMascot())
        this.panel.OnHideClick := () => this.ToggleOverlay()

        this.toasts := Toasts(Map(
            "x", pos["avisosX"] != "" ? pos["avisosX"] : A_ScreenWidth - 380,
            "y", pos["avisosY"] != "" ? pos["avisosY"] : 120,
            "ancho", 340, "opacidad", alphaAv, "maxVisibles", 3,
            "duracionMs", 8000, "duracionImportanteMs", 15000, "escala", f))
        this.CreateRegexButton()
        if (pos["avisosX"] = "")
            try this.toasts.SetOrigin(A_ScreenWidth - this.toasts.AnchoPx() - 40, pos["avisosY"] != "" ? pos["avisosY"] : 120)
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

        this.BuildTray()
        this.BindHotkeys()
        this.OpenLog()
        try this.settings.OnWizard := () => this.ShowWizard()
        try this.settings.OnImportBuild := () => this.ShowImport()
        try this.settings.OnAutostart := (on) => this.SetAutostart(on)
        try this.settings.OnMascotPreview := (id) => this.MascotPreview(id)
        try this.settings.OnMascotSizePreview := (mostrar, alto) => this.MascotSizePreview(mostrar, alto)
        try this.settings.OnRegexChanged := () => (this.rb ? this.rb.Reload() : 0)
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
        OnExit((*) => this.Shutdown())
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
            if (p["avisosX"] != "" && p["avisosY"] != "")
                this.toasts.SetOrigin(p["avisosX"], p["avisosY"])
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
        if (p = "" || !FileExist(p))
            p := FindClientLog()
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
        prevAct := this.gs.act
        prevLevel := this.gs.level
        prevCls := this.gs.clsEn
        reason := this.gs.Apply(ev)
        marked := []
        try marked := this.rw.OnEvent(ev, this.gs)
        if (this.gs.clsEn != prevCls)
            this.ChooseBuild()
        if (this.gs.level != prevLevel && this.rb)
            try this.rb.SetLevel(this.gs.level)          ; al ascender o cambiar de personaje (buildAuto)
        if this.replaying
            return
        type := ev["type"]
        if (type = "area" || type = "level" || type = "death" || type = "bonus" || type = "points" || reason != "" || marked.Length) {
            this.Refresh()
            if (type != "scene")
                this.WakeUp()
        }
        if !this.cfg["general"]["avisos"]
            return
        switch type {
            case "area":
                if (this.gs.act != prevAct)
                    this.actoVista := ""
                if this.gs.isTown
                    this.ToastVendors()
                else
                    this.ToastZone()
            case "level":
                if (this.gs.level > prevLevel && this._IsOwn(ev))
                    this.ToastLevel()
            case "death":
                if this._IsOwn(ev)
                    this.ToastEvent("muerte", I18n.T("main.muerte.titulo"), I18n.T("main.muerte.cab", this.gs.deaths))
        }
        for id in marked {
            it := ""
            for x in this.rw.Items(this.rw.ActOf(id), this.gs.areaId)
                if (x["id"] = id)
                    it := x
            if (it is Map)
                this.toasts.Push(Map("tipo", "info", "titulo", I18n.T("main.conseguido", it["nombre"]),
                    "cabecera", I18n.T("main.recompensa.cab"),
                    "lineas", [Map("tipo", "INFO", "texto", it["premio"])]))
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

    static ToastZone() {
        id := this.gs.areaId
        if (id = "" || id = this.lastAreaToast)
            return
        this.lastAreaToast := id
        ; no repetir el aviso al volver a una zona en la que ya avisamos hace poco
        if this.zoneToasted.Has(id) && (A_TickCount - this.zoneToasted[id] < 15 * 60 * 1000)
            return
        this.zoneToasted[id] := A_TickCount
        ev := this.tips.Events("zona", this.TipState())
        lines := []
        done := this.DoneKeys()
        for c in ev
            if (lines.Length < 2 && !this.IsDoneTip(c["texto"], done))
                lines.Push(Map("tipo", c["tipo"], "texto", TradeLinks.Strip(c["texto"])))
        ; recompensas pendientes de esta zona
        for it in this.rw.Items(this.gs.act, id)
            if (it["aqui"] && !it["hecho"] && lines.Length < 3)
                lines.Push(Map("tipo", "VIGILA", "texto", I18n.T("main.zona.aqui", it["nombre"], it["premio"])))
        if !lines.Length
            return
        imp := false
        for c in ev
            if c["importante"]
                imp := true
        cab := I18n.T("main.zona.cab", this.gs.act) (this.gs.areaLevel ? I18n.T("main.zona.cabNivel", this.gs.areaLevel) : "")
        if (this.gs.inXpBand = false && this.gs.level)
            cab .= " · " I18n.T(this.gs.levelDiff > 0 ? "main.zona.alto" : "main.zona.bajo")
        if imp
            this.MascotState("aviso", 15000)
        this.toasts.Push(Map("tipo", imp ? "importante" : "zona", "titulo", I18n.T("main.zona.titulo", this.gs.zoneName),
            "cabecera", cab, "lineas", lines))
    }

    static ToastLevel() {
        lines := []
        for c in this.tips.Events("subida", this.TipState())
            if (lines.Length < 3)
                lines.Push(Map("tipo", c["tipo"], "texto", TradeLinks.Strip(c["texto"])))
        if (this.gs.nextGemLevel && lines.Length < 3)
            lines.Push(Map("tipo", "INFO", "texto", I18n.T("main.nivel.gema", this.gs.nextGemLevel, this.gs.nextGemAt)))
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

    ; Nombres clave de las recompensas ya conseguidas del acto actual ("Sisters of Garukhan", "Final Letter"...)
    static DoneKeys() {
        keys := []
        try {
            for it in this.rw.Items(this.gs.act, this.gs.areaId) {
                if !it["hecho"]
                    continue
                k := RegExReplace(it["nombre"], "^[!\s]+|\s*[\(\[].*$", "")
                k := Trim(RegExReplace(k, "i)^(the|el|la)\s+", ""))
                if (StrLen(k) >= 5)
                    keys.Push(k)
            }
        }
        return keys
    }

    ; ¿El consejo habla de una recompensa que ya está hecha? (para no pedir lo ya conseguido)
    static IsDoneTip(texto, keys) {
        for k in keys
            if InStr(texto, k)
                return true
        return false
    }

    ; Al volver a la ciudad tras subir de nivel: recordar mirar vendedores (armas, botas, resistencias)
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
        try {
            for c in this.tips.Get(this.TipState())["compra"]
                if (lines.Length < 3)
                    lines.Push(Map("tipo", "COMPRA", "texto", TradeLinks.Strip(c["texto"])))
        }
        a := this.cfg["atajos"]
        hk := a.Has("comercio") && a["comercio"] != "" ? a["comercio"] : "^F5"
        this.toasts.Push(Map("tipo", "zona", "titulo", I18n.T("main.ciudad.titulo"), "cabecera",
            I18n.T("main.ciudad.cab", lv, StrUpper(StrReplace(StrReplace(hk, "^", "Ctrl+"), "!", "Alt+"))),
            "lineas", lines))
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
        this.ChooseBuild()
        this.Refresh()
        bn := nombre
        try bn := meta["nombre"] != "" ? meta["nombre"] : nombre
        this.toasts.Push(Map("tipo", "info", "titulo", I18n.T("main.build.activada", bn), "cabecera", "BUILD",
            "lineas", [Map("tipo", "INFO", "texto", I18n.T("main.build.texto"))]))
    }

    ; ------------------------------------------------------------------ vista
    ; Acto que enseña la checklist: el actual si es de campaña; en hideout/mapas, el primero con
    ; recompensas pendientes (o el último si está todo hecho)
    static CampaignAct() {
        acts := this.rw.Acts()
        for a in acts
            if (a = this.gs.act)
                return a
        if !acts.Length
            return this.gs.act != "" ? this.gs.act : "1"
        for a in acts
            for it in this.rw.Items(a, "")
                if (!it["hecho"] && it["auto"])     ; las manuales no cuentan como pendientes aquí
                    return a
        return acts[acts.Length]
    }

    static BuildVM() {
        vm := this.gs.ToMap()
        acto := this.actoVista != "" ? this.actoVista : this.CampaignAct()
        vm["actoVista"] := acto
        if (I18n.Lang = "en") {      ; el texto de resistencias de GameState viene en español
            r := vm["resist"]
            for pair in [["frío", "cold"], ["fuego", "fire"], ["rayo", "lightning"], ["caos", "chaos"]]
                r := StrReplace(r, pair[1], pair[2])
            vm["resist"] := r
        }
        vm["items"] := this.rw.Items(acto, this.gs.areaId)
        t := this.rw.Totales(this.gs.act != "" ? this.gs.act : acto)
        vm["pasivas"] := t["pasivas"]
        vm["pasivasMax"] := t["pasivasMax"]
        if (vm["personaje"] = "")
            vm["personaje"] := "—"
        ; consejos "ahora": usuario e importantes primero, máximo 4 mezclando tipos
        r := this.tips.Get(this.TipState())
        ahora := []
        pool := []
        done := this.DoneKeys()
        for tipo in ["haz", "vigila", "compra", "info"]
            for c in r[tipo]
                if (c["fuente"] = "usuario" || !this.IsDoneTip(c["texto"], done))
                    pool.Push(Map("tipo", StrUpper(tipo), "texto", TradeLinks.Strip(c["texto"]), "raw", c["texto"], "importante", c["importante"],
                    "usuario", c["fuente"] = "usuario", "build", c["fuente"] = "build"))
        ; prioridad: tus notas > tu build > importantes > resto
        for pass in [1, 2, 3, 4]
            for c in pool {
                if (ahora.Length >= 4)
                    break
                plain := !c["usuario"] && !c["build"]
                ok := pass = 1 ? c["usuario"] : pass = 2 ? c["build"] : pass = 3 ? (c["importante"] && plain) : (!c["importante"] && plain)
                if ok
                    ahora.Push(c)
            }
        vm["ahora"] := ahora
        return vm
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
        st := this.tips.Stats()
        try s .= I18n.T("main.estado.consejos", st["bloques"], st["consejos"], st["ignoradas"]) "`n"
        try s .= I18n.T("main.estado.build", this.tips.BuildPath() != "" ? this.tips.BuildInfo()["nombre"] : I18n.T("main.estado.ninguna")) "`n"
        s .= I18n.T("main.estado.desconocidas")
        return s
    }

    ; Elige la build activa (la de config o, con buildAuto, la que encaje con la clase detectada)
    static ChooseBuild() {
        g := this.cfg["general"]
        try {
            f := this.tips.ChooseBuild(this.dir "\builds", g.Has("build") ? g["build"] : "",
                g.Has("buildAuto") ? g["buildAuto"] : 1, this.gs ? this.gs.clsEn : "", this.gs ? this.gs.clsBase : "")
            if this.settings
                try this.settings.SetActiveBuild(f, this.tips.buildAuto)
            return f
        } catch as e
            this.LogError("ChooseBuild", e)
        return ""
    }

    ; Abre en el navegador la búsqueda de comercio (siempre Instant Buyout) del consejo de COMPRA actual
    static OpenTrade() {
        if !this.trade
            return
        url := ""
        try {
            r := this.tips.Get(this.TipState())
            for c in r["compra"] {
                url := this.trade.UrlFor(c["texto"], this.gs)
                if (url != "")
                    break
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

    static ToggleInteractive() {
        this.interactive := !this.interactive
        this.panel.SetInteractive(this.interactive)
        this.WakeUp()
        if this.interactive && this.userHidden {
            this.userHidden := false
            this.SyncVisibility(true)
        }
    }

    static CycleAct() {
        acts := this.rw.Acts()
        if !acts.Length
            return
        cur := this.actoVista != "" ? this.actoVista : this.CampaignAct()
        idx := 0
        for i, a in acts
            if (a = cur)
                idx := i
        this.actoVista := acts[Mod(idx, acts.Length) + 1]
        if (this.actoVista = this.CampaignAct())
            this.actoVista := ""
        this.Refresh()
    }

    static OnItemToggle(id, hecho) {
        this.rw.Set(id, hecho, "manual")
        try this.rw.Save()
        this.Refresh()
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
        try Config.Save(this.cfgPath, c)
        this.BindHotkeys()
        this.dimmed := false
        try this.panel.SetOpacity(Config.Alpha(c, "opacidadPanel"))
        try this.toasts.SetOpacity(Config.Alpha(c, "opacidadAvisos"))
        this.ApplyScale(this.ScaleFactor())
        this.CreateMascot()
        this.CreateRegexButton()
        if (this.tips.carpeta != this.TipsDir()) {
            this.tips.carpeta := this.TipsDir()
            this.tips.Load()
            try this.rw.Load(this.RewardsFile())
        }
        try this.trade := TradeLinks(this.dir, c), this.trade.Load()
        this.lastActivity := A_TickCount
        this.ChooseBuild()
        if (c["general"]["rutaLog"] != oldLog)
            this.OpenLog()
        this.Refresh()
    }

    ; Mostrar el overlay solo con PoE2 (o nuestras ventanas) en primer plano
    static SyncVisibility(force := false) {
        static shown := -1
        g := this.cfg["general"]
        soloJuego := g.Has("soloConJuego") ? g["soloConJuego"] : 1
        want := !this.userHidden && (!soloJuego || this.GameActive() || this.OwnActive() || this.interactive)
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
                  [a.Has("comercio") && a["comercio"] != "" ? a["comercio"] : "^F5", (*) => App.OpenTrade()],
                  ["^F3", (*) => App.CycleAct()]]
        for p in pairs {
            if (p[1] = "")
                continue
            try {
                Hotkey(p[1], p[2], "On")
                this.boundHotkeys.Push(p[1])
            } catch as e
                this.LogError("Atajo " p[1], e)
        }
        HotIf()
    }

    static BuildTray() {
        m := A_TrayMenu
        m.Delete()
        m.Add(I18n.T("main.menu.mostrar"), (*) => App.ToggleOverlay())
        m.Add(I18n.T("main.menu.mover"), (*) => App.ToggleInteractive())
        m.Add(I18n.T("main.menu.acto"), (*) => App.CycleAct())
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
    static CheckUpdates(manual := false) {
        url := this.UpdCfg("url", Updater.UrlOficial)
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
        try this.rw.Load(this.RewardsFile())
        try this.gs.LoadZones()
        try this.trade.Load()
        this.Refresh()
        txt := I18n.T("main.upd.resumen", a["version"], a["actualizados"].Length) (r["notas"] != "" ? " · " r["notas"] : "")
        try this.settings.SetUpdateStatus(I18n.T("main.upd.hecho", txt))
        this.toasts.Push(Map("tipo", "info", "titulo", I18n.T("main.upd.titulo"), "cabecera", I18n.T("main.upd.cab"),
            "lineas", [Map("tipo", "INFO", "texto", txt)]))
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

    static TipsDir() {
        return (this.Lang() = "en" && DirExist(this.dir "\consejos_en")) ? this.dir "\consejos_en" : this.dir "\consejos"
    }

    static RewardsFile() {
        f := this.dir "\data\recompensas_en.txt"
        return (this.Lang() = "en" && FileExist(f)) ? f : this.dir "\data\recompensas.txt"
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
        try this.rw.Save()
    }
}
