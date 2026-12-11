#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\Config.ahk
#Include %A_LineFile%\..\Tips.ahk
#Include %A_LineFile%\..\GamePaths.ahk
#Include %A_LineFile%\..\I18n.ahk
#Include %A_LineFile%\..\BuildData.ahk
; =============================================================================
; SettingsWindow.ahk — ventana "Ajustes y notas" de Hooded Helper (v1.1: centrado en la build)
;
;   sw := SettingsWindow(Map("misNotas", dir "\mis_notas.txt", "configIni", dir "\config.ini",
;                            "clientLog", rutaDetectada, "carpetaBuilds", dir "\builds"), cfg)
;   (rutas["carpetaConsejos"] se acepta por compatibilidad y no se usa)
;   sw.OnSave := () => tips.Load()                 ; tras "Guardar y recargar" (Mis notas)
;   sw.OnConfigSave := (cfg) => AplicarAjustes(cfg) ; tras "Guardar ajustes" (cfg ya escrito en config.ini)
;   sw.OnOpacityPreview := (panelPct, avisosPct) => ...   ; en vivo al mover los deslizadores de opacidad
;       (con "Atenuado" manda su valor como panelPct mientras se arrastra; al ocultar la ventana
;        sin guardar se vuelve a llamar con los valores guardados)
;   sw.OnScalePreview := (f) => ...        ; en vivo al tocar la escala o el tamaño de letra:
;       f = Config.Factor(cfg en edición) (escala × letra). Al ocultar sin guardar, otra vez con el guardado.
;   sw.OnMascotPreview := (id) => ...      ; en vivo al elegir otra mascota en su tarjeta (id = carpeta de
;       assets\mascota\, general.mascotaPersonaje); se deshace al ocultar sin guardar
;   sw.OnMascotSizePreview := (mostrar, altoPx) => ...   ; en vivo con la casilla y la barra de la mascota
;       (opcional; también se deshace al ocultar sin guardar)
;   Tarjetas de mascota: carpetas assets\mascota\<id>\ con info.ini ([general] nombre=) e icono.png;
;       sin ninguna, "Encapuchado" y "Pícaro". rutas["carpetaMascotas"] opcional (defecto <carpeta>\assets\mascota).
;   Botones (callbacks; si no están asignados el botón solo avisa en el pie, nunca falla):
;   sw.OnCheckUpdates := () => ...   ; "Buscar actualizaciones ahora" (pestaña Más). Si la URL o la casilla
;       de [actualizacion] tienen cambios sin guardar, se guardan antes (solo esa sección) y se llama
;       a OnConfigSave. Con la URL vacía no se llama: se avisa de que están desactivadas.
;       El resultado se muestra con sw.SetUpdateStatus(texto [, color]) (color: hex o "ok"/"error"/"aviso").
;   sw.OnCheckProgram := () => ...   ; enlace "Comprobar versión del programa" (Más, junto al botón anterior;
;       funciona aunque la URL de datos esté vacía: es una acción explícita del usuario). Estado y enlace con
;       sw.SetProgramStatus(texto [, color [, url]]): con url (página de la release en github.com) el enlace
;       pasa a "Ver la descarga en GitHub" y la abre en el navegador. Desde aquí nunca se descarga nada:
;       la instalación automática ([actualizacion] programa=auto, selector «Programa» junto a la casilla)
;       la hace el programa al arrancar (lib\AutoUpdate.ahk).
;   sw.OnDiagnostico := () => ...    ; "Crear diagnóstico para enviar" (Más). Si devuelve una ruta (texto),
;       se muestra "Creado: <archivo>"; o usa sw.SetDiagStatus(texto [, color]).
;   sw.OnWizard := () => ...         ; "Volver a abrir el asistente de inicio" (Más)
;   sw.OnImportBuild := () => ...    ; "Importar build…" (pestaña Build). Tras importar, llama a
;       sw.RefreshBuilds() (o sw.SelectBuild(archivo) para dejarla elegida).
;   sw.OnPreviewBuild := (ruta) => ...   ; "Vista previa" (Build): ruta completa del .json elegido en el
;       desplegable (si no hay ninguna elegida no se llama: se avisa en el pie)
;   sw.OnAutostart := (activar) => ...   ; al guardar, si general.conWindows cambió (1 = crear el acceso
;       directo en la carpeta Inicio, 0 = quitarlo). Si lanza un error, conWindows vuelve al valor anterior.
;   sw.OnRegexChanged := () => ...  ; tras Añadir/Editar/Borrar en la pestaña Regex (se guarda al momento
;       solo la sección [regex] y antes se llama a OnConfigSave(cfg))
;   --- pestaña Avisos ([avisos] de config.ini; límites de Config.RangosAvisos) ---
;   sw.OnPlaceToasts := () => ...    ; "Colocar avisos…": el programa pone los avisos en modo arrastrar
;   sw.OnToastPreset := (nombre) => ...  ; posiciones rápidas: "arriba-derecha" | "arriba-centro" |
;       "derecha-centro" | "abajo-derecha" | "izquierda". Antes se manda OnToastPreview con la dirección
;       que le toca (abajo-derecha -> "arriba"; las demás -> "abajo") y, si cambia la guardada, se guarda
;       al momento solo avisos.direccion (+ OnConfigSave), porque la posición la guarda el programa ya.
;   sw.OnToastPreview := (c) => ...  ; en vivo al tocar ancho / máximo / dirección / duraciones:
;       c = Map("x", "y", "ancho", "maxVisibles", "direccion", "duracion", "duracionImportante")
;       (x, y = los de cfg["avisos"], "" = automático). Al ocultar sin guardar, otra vez con lo guardado.
;   sw.SetToastPos(x, y)  ; el programa avisa de que los avisos se movieron (arrastre / preset): actualiza
;       avisos.x/y guardados y en edición SIN tocar el resto de cambios sin guardar
;   --- pestaña Atajos: los de [atajos] + atajos.ocultarCon (teclas del juego separadas por comas, "M") ---
;   sw.RefreshRegex()    ; vuelve a leer data\regex.txt (Show lo hace solo). rutas["regexPresets"] opcional
;       (por defecto <carpeta de mis_notas.txt>\data\regex.txt)
;   sw.Show("Ajustes")   ; "Mis notas" | "Ajustes" | "Atajos" | "Avisos" | "Build" | "Regex" | "Más" (o "mas") | "Estado"
;   sw.SetStatus(texto)  ; diagnóstico de la pestaña Estado
;   sw.SetClientLog(ruta), sw.Hide(), sw.IsVisible()
;   sw.SetConfig(cfg)    ; cfg nuevo desde el programa. Los cambios sin guardar de la ventana se conservan
;       (solo se toman del cfg nuevo las claves que no se están editando)
;   sw.SetActiveBuild(archivo, auto)  ; build que el programa tiene activa ("" = ninguna; auto = elegida sola)
;   sw.RefreshBuilds()   ; vuelve a leer la carpeta de builds (Show lo hace solo)
;   sw.SelectBuild(archivo)   ; elige en el desplegable (como el usuario; queda pendiente de guardar)
;
; Pestaña Ajustes: Client.txt, Mascota (general.mascota, mascotaAlto, tarjetas mascotaPersonaje), Idioma
; (general.idioma), transparencia, posición del panel y Tamaño (general.escala con Auto/100/125/150/200 y
; general.tamanoLetra). Atajos: [atajos] con captura de teclas + ocultarCon. Avisos: general.avisos,
; colocar / posiciones rápidas, ancho, máximo visibles, dirección y duraciones ([avisos]).
; Pestaña Build: desplegable con "(ninguna)" + BuildData.ListBuilds(rutas["carpetaBuilds"]) (builds\*.json)
; -> general.build (nombre de archivo), ficha (nombre, clase/ascendencia, autor, versión, fuente con enlace,
; error en rojo si no es válida), casilla general.buildAuto, Importar build…, Vista previa, Abrir carpeta,
; Actualizar lista y ¿Cómo crear una build? (builds\COMO_CREAR_UNA_BUILD.md o HOW_TO_CREATE_A_BUILD.md
; según el idioma). Se guarda con "Guardar ajustes" -> OnConfigSave(cfg).
; rutas["carpetaBuilds"] es opcional: por defecto, la carpeta de mis_notas.txt + "\builds".
; Regex: presets de data\regex.txt + [regex] del usuario. Más: comercio.liga, actualizaciones,
; arranque (general.conWindows, esperarJuego, cerrarConJuego), diagnóstico y asistente.
;
; Ventana normal de Windows (no overlay): tema oscuro, barra de título oscura (DWM),
; pestañas dibujadas con Text, botones planos (Text con borde). Ctrl+S guarda la
; pestaña actual, Ctrl+Tab cambia de pestaña, Esc cierra. cfg = Map de Maps de Config.ahk.
; Los callbacks se guardan como propiedades: se llaman como función, sin "this".
; Textos: lang\<idioma>_ajustes.ini y lang\<idioma>_settings2.ini (claves "ajustes.*").
; =============================================================================

class SettingsWindow {
    static C := {bg: "101012", barra: "16161a", campo: "0b0b0d", borde: "2c2c30", btn: "1c1c20",
        btnBorde: "3a3a40", txt: "e8e6e3", txt2: "b8b4ad", txt3: "a9a59e", tenue: "8f8a83",
        oro: "e0b56a", verde: "7cc47f", naranja: "f0a35e", rojo: "ff7a6b", azul: "9fb4c8", lila: "c9a8ff"}
    static Pestanas := ["Mis notas", "Ajustes", "Atajos", "Avisos", "Build", "Regex", "Más", "Estado"]
    static W := 900
    static H := 680
    static AtajosInfo := [
        ["mostrar", "Mostrar u ocultar el overlay", "Mostrar/ocultar"],
        ["interactivo", "Modo interactivo (mover y marcar)", "Mover / marcar"],
        ["avisos", "Volver a ver los últimos avisos", "Ver avisos"],
        ["ajustes", "Abrir esta ventana", "Esta ventana"],
        ["masOpaco", "Panel más opaco (+5 %)", "Más opaco"],
        ["menosOpaco", "Panel menos opaco (−5 %)", "Menos opaco"],
        ["comercio", "Comercio de la siguiente base de la build", "Comercio"]]
    static TabClaves := Map("Mis notas", "notas", "Ajustes", "ajustes", "Atajos", "atajos", "Avisos", "avisos",
        "Build", "build", "Regex", "regex", "Más", "mas", "Estado", "estado")
    ; Posiciones rápidas de los avisos (nombre que recibe OnToastPreset) y dónde se dibujan en la
    ; miniatura de la pantalla (fracciones 0-1 del hueco libre: x, y)
    static PresetsAvisos := [["arriba-derecha", 1, 0], ["arriba-centro", 0.5, 0], ["derecha-centro", 1, 0.5],
        ["abajo-derecha", 1, 1], ["izquierda", 0, 0.5]]
    static AvisosDef := Map("x", "", "y", "", "ancho", 340, "maxVisibles", 3, "direccion", "abajo",
        "duracion", 8, "duracionImportante", 15)
    ; Textos: I18n.T("ajustes.<clave>") (lang\es_ajustes.ini, lang\en_ajustes.ini)
    static L(k, args*) => I18n.T("ajustes." k, args*)
    _L(k, args*) => I18n.T("ajustes." k, args*)
    static Callbacks := ["OnCheckUpdates", "OnCheckProgram", "OnDiagnostico", "OnWizard", "OnImportBuild", "OnAutostart", "OnRegexChanged",
        "OnPreviewBuild", "OnPlaceToasts", "OnToastPreset", "OnToastPreview"]

    __New(rutas, cfg) {
        this.rutas := rutas
        for k in ["misNotas", "carpetaConsejos", "configIni", "clientLog", "carpetaBuilds", "regexPresets", "carpetaMascotas"]
            if !this.rutas.Has(k)
                this.rutas[k] := ""
        base := this.rutas["misNotas"] != "" ? this.rutas["misNotas"] : this.rutas["configIni"]
        SplitPath(base, , &dirBase)
        dirBase := (dirBase != "" ? dirBase : A_ScriptDir)
        if (this.rutas["carpetaBuilds"] = "")
            this.rutas["carpetaBuilds"] := dirBase "\builds"
        if (this.rutas["carpetaMascotas"] = "")
            this.rutas["carpetaMascotas"] := dirBase "\assets\mascota"
        this.mascotas := SettingsWindow.ListarMascotas(this.rutas["carpetaMascotas"])
        if (this.rutas["regexPresets"] = "")
            this.rutas["regexPresets"] := dirBase "\data\regex.txt"
        this.rxPresets := Config.LeerPresetsRegex(this.rutas["regexPresets"])
        this.rxFilas := [], this.rxSel := 0, this.rxOff := 0
        this.builds := []                 ; BuildData.ListBuilds de la carpeta de builds (*.json)
        this.bdResumenCache := Map()      ; ruta -> [fecha, texto del resumen]
        this.ddItems := []                ; builds en el orden del desplegable (sin "(ninguna)")
        this.buildActiva := "", this.buildActivaAuto := false
        this.cfg := SettingsWindow._Completar(Config.Normalize(Config.Clone(cfg)))
        this.edit := Config.Clone(this.cfg)          ; ajustes en edición (pestaña Ajustes)
        this.ultimoAvisos := ""                       ; última vista previa de avisos enviada
        this.avPreset := ""                           ; última posición rápida pulsada (se resalta)
        this._enPreset := false
        this.OnSave := (*) => 0
        this.OnConfigSave := (*) => 0
        this.OnOpacityPreview := (*) => 0
        this.OnScalePreview := (*) => 0
        this.OnMascotPreview := (*) => 0
        this.OnMascotSizePreview := (*) => 0
        this.ultimoPersonaje := ""
        for nombre in SettingsWindow.Callbacks     ; sin asignar: el botón avisa y no falla
            this.%nombre% := ""
        this.ultimoPreview := ""
        this.ultimoEscala := "", this.ultimoMascota := ""
        this._previewFin := ObjBindMethod(this, "_PreviewNormal")
        this.grupos := Map()
        for p in SettingsWindow.Pestanas
            this.grupos[p] := []
        this.pestana := "Mis notas"
        this.notasGuardadas := ""
        this.mostrada := false
        this.iconos := SettingsWindow._FuenteIconos()
        this.capturando := ""
        this.ih := ""
        this.msgNotas := "", this.msgNotasColor := ""
        this.msgAjustes := "", this.msgAjustesColor := ""
        this._valFn := ObjBindMethod(this, "_ValidarAhora")
        this.lang := I18n.Lang                ; idioma con el que se construyó la ventana
        OnMessage(0x020A, ObjBindMethod(this, "_RxRueda"))     ; WM_MOUSEWHEEL (lista de regex)
        this.builds := BuildData.ListBuilds(this.rutas["carpetaBuilds"])
        this._Construir()
        this._CargarNotas()
        this._CargarAjustesEnControles()
        this._RxCargar()
        this._ActualizarResumen()
        this.SetStatus("")
        this._MostrarPestana("Mis notas")
    }

    ; ============================================================ API pública ==
    Show(pestana := "Mis notas") {
        if (I18n.Lang != this.lang)
            this._Reconstruir()
        if !this.mostrada || !this._NotasSucias()
            this._CargarNotas()
        this.RefreshBuilds()
        this.RefreshRegex()
        this._ActualizarResumen()
        this._MostrarPestana(this._NombrePestana(pestana))
        if !this.mostrada {
            this.g.Show("w" SettingsWindow.W " h" SettingsWindow.H " Center")
            this.mostrada := true
        } else
            this.g.Show()
        this._Redibujar()
    }

    Hide() {
        this._CancelarCaptura()
        ; si se previsualizó una opacidad sin guardar, devolver el overlay a la guardada
        g := this.cfg["general"]
        if IsObject(this.ultimoPreview) && (this.ultimoPreview[1] != g["opacidadPanel"]
                || this.ultimoPreview[2] != g["opacidadAvisos"])
            this._Preview(g["opacidadPanel"], g["opacidadAvisos"])
        if (this.ultimoEscala != "" && this.ultimoEscala != Config.Factor(this.cfg))
            this._PreviewEscala(this.cfg)
        if IsObject(this.ultimoMascota) && (this.ultimoMascota[1] != g["mascota"]
                || this.ultimoMascota[2] != g["mascotaAlto"])
            this._PreviewMascota(this.cfg)
        if (this.ultimoPersonaje != "" && this.ultimoPersonaje != g["mascotaPersonaje"])
            this._PreviewPersonaje(g["mascotaPersonaje"])
        ; avisos: si se previsualizó un formato sin guardar, volver al guardado
        if (this.ultimoAvisos != "" && this.ultimoAvisos != SettingsWindow._ClaveAvisos(this.cfg["avisos"]))
            this._PreviewAvisos(this.cfg)
        this.g.Hide()
    }

    IsVisible() => DllCall("IsWindowVisible", "ptr", this.g.Hwnd)

    ; Cambia el idioma de los textos ("es" | "en"; vacío = el que tenga ya I18n) y, si es otro distinto
    ; del de la ventana, la reconstruye conservando lo que se está editando, la pestaña y la posición.
    ; (Show también reconstruye sola si I18n.Lang cambió mientras estaba oculta.)
    SetLang(lang := "") {
        if (lang != "")
            I18n.SetLang(lang)
        if (I18n.Lang = this.lang)
            return false
        this._Reconstruir()
        return true
    }

    _Reconstruir() {
        this._CancelarCaptura()
        visible := this.mostrada && this.IsVisible()
        if visible
            WinGetPos(&wx, &wy, , , "ahk_id " this.g.Hwnd)
        this._LeerControlesAjustes()
        edit := this.edit
        notas := this.GetNotesText(), estado := this.edEstado.Value
        rxN := this.edRxNombre.Value, rxE := this.edRxExpr.Value
        pest := this.pestana, rxOff := this.rxOff, rxSel := this.rxSel
        try this.g.Destroy()
        this.grupos := Map()
        for p in SettingsWindow.Pestanas
            this.grupos[p] := []
        this.lang := I18n.Lang
        this._Construir()
        this.edit := edit
        this._CargarAjustesEnControles()
        this.edNotas.Value := StrReplace(notas, "`n", "`r`n")
        this.msgNotas := ""
        this._ValidarAhora()
        this.edEstado.Value := estado
        this.txEstadoHora.Value := ""
        this.edRxNombre.Value := rxN, this.edRxExpr.Value := rxE
        this.rxOff := rxOff, this.rxSel := rxSel
        this._RxCargar()
        this._ActualizarResumen()
        this._PintarBuildActiva()
        if this.HasOwnProp("progEstado")
            this.SetProgramStatus(this.progEstado*)
        this._MostrarPestana(pest)
        this.mostrada := visible
        if visible
            this.g.Show("x" wx " y" wy " w" SettingsWindow.W " h" SettingsWindow.H)
    }

    SetStatus(texto) {
        if (texto = "")
            texto := this._L("estado.vacio")
        this.edEstado.Value := StrReplace(StrReplace(texto, "`r`n", "`n"), "`n", "`r`n")
        this.txEstadoHora.Value := this._L("estado.actualizado", FormatTime(, "HH:mm:ss"))
    }

    ; Resultado de la búsqueda de actualizaciones (pestaña Más). color: hex, "ok", "error" o "aviso"
    SetUpdateStatus(texto, color := "") {
        this.mrUpd.Value := texto
        this._Recolorear(this.mrUpd, SettingsWindow._Color(color, SettingsWindow.C.txt2))
    }

    ; Versión del PROGRAMA (pestaña Más, bajo el estado de las actualizaciones). url = página de la
    ; release nueva en github.com: el enlace pasa a "Ver la descarga en GitHub" y la abre en el
    ; navegador; url vacía: el enlace es "Comprobar versión del programa" (OnCheckProgram)
    SetProgramStatus(texto, color := "", url := "") {
        this.progEstado := [texto, color, url]   ; se repone si la ventana se reconstruye (idioma)
        if !this.HasOwnProp("mrProg")
            return
        this.mrProg.Value := texto
        this._Recolorear(this.mrProg, SettingsWindow._Color(color, SettingsWindow.C.txt2))
        this.urlPrograma := (InStr(url, "https://github.com/") = 1) ? url : ""
        this.lnkProg.Value := this._L(this.urlPrograma != "" ? "ver.descargar" : "ver.comprobar")
    }

    _EnlacePrograma() {
        if (this.urlPrograma != "") {
            try Run(this.urlPrograma)
            return true
        }
        r := this._Llamar("OnCheckProgram")
        if (!r["ok"] && r["error"] = "")
            this.SetProgramStatus(this._L("ver.noDisponible"), "aviso")
        else if !r["ok"]
            this.SetProgramStatus(r["error"], "error")
        return r["ok"]
    }

    ; Resultado del diagnóstico (pestaña Más)
    SetDiagStatus(texto, color := "") {
        this.mrDiag.Value := texto
        this._Recolorear(this.mrDiag, SettingsWindow._Color(color, SettingsWindow.C.txt2))
    }

    static _Color(c, def) {
        switch StrLower(c) {
            case "": return def
            case "ok": return SettingsWindow.C.verde
            case "error": return SettingsWindow.C.rojo
            case "aviso": return SettingsWindow.C.naranja
        }
        return c
    }

    SetClientLog(ruta) {
        this.rutas["clientLog"] := ruta
        this._ActualizarResumen()
        this._ActualizarEstadoLog()
    }

    ; cfg nuevo desde el programa. Lo que el usuario está cambiando en la ventana (clave distinta de la
    ; guardada) se conserva; el resto se toma del cfg nuevo. [regex] se guarda al momento: se toma entero.
    SetConfig(cfg) {
        this._CancelarCaptura()
        nuevo := SettingsWindow._Completar(Config.Normalize(Config.Clone(cfg)))
        this._LeerControlesAjustes()
        edit := Config.Clone(nuevo)
        for sec, m in this.edit {
            if (sec = "regex" || !IsObject(m) || !this.cfg.Has(sec) || !edit.Has(sec))
                continue
            for k, v in m
                if (!this.cfg[sec].Has(k) || String(this.cfg[sec][k]) !== String(v))
                    edit[sec][k] := v
        }
        if (!this._enPreset && (String(nuevo["avisos"]["x"]) != String(this.cfg["avisos"]["x"])
                || String(nuevo["avisos"]["y"]) != String(this.cfg["avisos"]["y"])))
            this.avPreset := ""                     ; movidos a mano: ya no están en una posición rápida
        this.cfg := nuevo
        this.edit := edit
        this._CargarAjustesEnControles()
        this._RxCargar()
        this._ActualizarResumen()
    }

    ; El programa movió los avisos (arrastre o posición rápida) y ya guardó x, y: se apuntan como
    ; guardados y en edición sin tocar el resto de cambios pendientes.
    SetToastPos(x, y) {
        f(v) => RegExMatch(Trim(String(v)), "^-?\d+$") ? Integer(Trim(String(v))) : ""
        x := f(x), y := f(y)
        if (!this._enPreset && (String(x) != String(this.cfg["avisos"]["x"]) || String(y) != String(this.cfg["avisos"]["y"])))
            this.avPreset := ""
        for c in [this.cfg, this.edit]
            c["avisos"]["x"] := x, c["avisos"]["y"] := y
        this._PintarAvisos()
        this._MarcarAjustes()
    }

    ; Vuelve a leer la carpeta de builds y rellena el desplegable (conserva la elección en edición)
    RefreshBuilds() {
        this.builds := BuildData.ListBuilds(this.rutas["carpetaBuilds"])
        this.bdResumenCache := Map()
        this._CargarBuilds()
    }

    ; Build que el programa tiene activa ahora (para mostrarla): archivo ("" = ninguna), auto = elegida sola
    SetActiveBuild(archivo, auto := false) {
        this.buildActiva := Trim(String(archivo)), this.buildActivaAuto := auto ? true : false
        this._PintarBuildActiva()
    }

    GetNotesText() => StrReplace(this.edNotas.Value, "`r`n", "`n")
    SetNotesText(t) {
        this.edNotas.Value := StrReplace(StrReplace(t, "`r`n", "`n"), "`n", "`r`n")
        this._ValidarAhora()
    }

    ; "Guardar y recargar": escribe mis_notas.txt (UTF-8 con BOM) y llama a OnSave
    SaveNotes() {
        ruta := this.rutas["misNotas"]
        texto := this.GetNotesText()
        try {
            if (ruta = "")
                throw Error(this._L("msg.notasSinRuta"))
            tmp := ruta ".tmp"
            f := FileOpen(tmp, "w", "UTF-8")
            f.Write(StrReplace(texto, "`n", "`r`n"))
            f.Close()
            FileMove(tmp, ruta, 1)
        } catch as e {
            this._MsgNotas(this._L("msg.notasNoGuardado", e.Message), SettingsWindow.C.rojo)
            return false
        }
        this.notasGuardadas := texto
        cb := this.OnSave
        try cb()
        catch as e {
            this._MsgNotas(this._L("msg.notasFalloRecarga", e.Message), SettingsWindow.C.naranja)
            return true
        }
        this._MsgNotas(this._L("msg.notasGuardado", FormatTime(, "HH:mm")), SettingsWindow.C.verde)
        return true
    }

    ; "Guardar ajustes": valida, escribe config.ini (si hay ruta) y llama a OnConfigSave(cfg)
    SaveConfig() {
        this._LeerControlesAjustes()
        vistos := Map()
        for info in SettingsWindow.AtajosInfo {
            hk := this.edit["atajos"][info[1]]
            if (hk = "")
                continue
            if vistos.Has(StrLower(hk)) {
                this._MsgAjustes(this._L("msg.atajoRepetido", SettingsWindow.HotkeyTexto(hk), vistos[StrLower(hk)],
                    this._L("atajoCorto." info[1])), SettingsWindow.C.rojo)
                return false
            }
            vistos[StrLower(hk)] := this._L("atajoCorto." info[1])
        }
        mal := SettingsWindow.TeclasOcultarInvalidas(this.edit["atajos"]["ocultarCon"])
        if (mal != "") {
            this._MsgAjustes(this._L("msg.ocultarMal", mal), SettingsWindow.C.rojo)
            this._PintarOcultar()
            return false
        }
        this.edit["atajos"]["ocultarCon"] := SettingsWindow.NormTeclasOcultar(this.edit["atajos"]["ocultarCon"])
        nuevo := SettingsWindow._Completar(Config.Normalize(Config.Clone(this.edit)))
        if (this.rutas["configIni"] != "" && !Config.Save(this.rutas["configIni"], nuevo)) {
            this._MsgAjustes(this._L("msg.noIni"), SettingsWindow.C.rojo)
            return false
        }
        aviso := ""
        antes := this.cfg["general"]["conWindows"], ahora := nuevo["general"]["conWindows"]
        if (ahora != antes) {
            ra := this._Llamar("OnAutostart", ahora)
            if (!ra["ok"] && ra["error"] != "") {
                ; no se pudo crear/quitar el acceso directo: se deja como estaba
                nuevo["general"]["conWindows"] := antes
                if (this.rutas["configIni"] != "")
                    Config.Save(this.rutas["configIni"], nuevo)
                aviso := this._L(ahora ? "msg.autostartNoCrear" : "msg.autostartNoQuitar", ra["error"])
            }
        }
        idiomaNuevo := Config.Idioma(nuevo)
        idiomaCambio := (nuevo["general"]["idioma"] != this.cfg["general"]["idioma"] && idiomaNuevo != I18n.Lang)
        regexCambio := SettingsWindow._Serializar(Map("r", nuevo["regex"])) != SettingsWindow._Serializar(Map("r", this.cfg["regex"]))
        this.cfg := nuevo
        this.edit := Config.Clone(nuevo)
        this._PintarCasillas()
        this._PintarAvisos()
        this._PintarOcultar()
        this.edOcultar.Value := nuevo["atajos"]["ocultarCon"]
        this.ultimoAvisos := SettingsWindow._ClaveAvisos(nuevo["avisos"])   ; el programa aplica lo guardado
        cb := this.OnConfigSave
        try cb(Config.Clone(nuevo))
        catch as e {
            this._MsgAjustes(this._L("msg.noAplicado", e.Message), SettingsWindow.C.naranja)
            return true
        }
        if regexCambio
            this._Llamar("OnRegexChanged")
        if idiomaCambio {            ; textos en el idioma nuevo (fuera del clic que está en curso)
            I18n.SetLang(idiomaNuevo)
            SetTimer(ObjBindMethod(this, "SetLang"), -30)
        }
        this._ActualizarResumen()
        if (aviso != "")
            this._MsgAjustes(aviso, SettingsWindow.C.naranja)
        else
            this._MsgAjustes(this._L("msg.guardados", FormatTime(, "HH:mm")), SettingsWindow.C.verde)
        return true
    }

    ; "F2" -> "F2", "^F2" -> "Ctrl+F2", "+!a" -> "Alt+Mayús+A", "" -> "—"
    static HotkeyTexto(hk) {
        hk := Trim(hk)
        if (hk = "")
            return "—"
        mods := ""
        while (StrLen(hk) > 1 && InStr("#^!+<>*~$", SubStr(hk, 1, 1))) {
            c := SubStr(hk, 1, 1), hk := SubStr(hk, 2)
            switch c {
                case "^": mods .= "Ctrl+"
                case "!": mods .= "Alt+"
                case "+": mods .= SettingsWindow.L("tecla.shift") "+"
                case "#": mods .= "Win+"
            }
        }
        nombres := Map("space", "space", "delete", "delete", "del", "delete", "insert", "insert",
            "home", "home", "end", "end", "pgup", "pgup", "pgdn", "pgdn", "escape", "escape",
            "enter", "enter", "backspace", "backspace", "tab", "tab", "up", "↑", "down", "↓",
            "left", "←", "right", "→", "capslock", "capslock", "pause", "pause",
            "printscreen", "printscreen", "appskey", "appskey", "xbutton1", "xbutton1", "xbutton2", "xbutton2",
            "mbutton", "mbutton")
        k := StrLower(hk)
        if nombres.Has(k)
            hk := InStr("↑↓←→", nombres[k]) ? nombres[k] : SettingsWindow.L("tecla." nombres[k])
        else if (StrLen(hk) = 1)
            hk := StrUpper(hk)
        else if RegExMatch(hk, "i)^numpad(.+)$", &m)
            hk := "Num " m[1]
        return mods hk
    }

    ; atajos.ocultarCon: "m, i ,m" -> "M,I" (como Config.Normalize; sin vacíos ni repetidas)
    static NormTeclasOcultar(t) {
        out := "", vistas := Map()
        vistas.CaseSense := false
        for k in StrSplit(String(t), ",", " `t") {
            if (k = "" || vistas.Has(k))
                continue
            vistas[k] := 1
            out .= (out = "" ? "" : ",") (StrLen(k) = 1 ? StrUpper(k) : k)
        }
        return out
    }

    ; Teclas de atajos.ocultarCon que AutoHotkey no reconoce, separadas por ", " ("" = todas bien).
    ; Se admiten modificadores delante (^ ! + # < > *), aunque lo normal es una tecla sola.
    static TeclasOcultarInvalidas(t) {
        mal := ""
        for k in StrSplit(String(t), ",", " `t") {
            if (k = "")
                continue
            base := RegExReplace(k, "^[\^!+#<>*~$]+")
            if (base = "" || GetKeyName(base) = "")
                mal .= (mal = "" ? "" : ", ") k
        }
        return mal
    }

    ; Añade lo que pueda faltar a un cfg (versiones de Config sin [avisos] u ocultarCon) y pasa las
    ; claves antiguas posicion.avisosX/avisosY a avisos.x/y si estas están vacías
    static _Completar(cfg) {
        if !cfg.Has("atajos") || !IsObject(cfg["atajos"])
            cfg["atajos"] := Map()
        if !cfg["atajos"].Has("ocultarCon")
            cfg["atajos"]["ocultarCon"] := "M"
        if !cfg.Has("avisos") || !IsObject(cfg["avisos"])
            cfg["avisos"] := Map()
        av := cfg["avisos"]
        for k, v in SettingsWindow.AvisosDef
            if !av.Has(k)
                av[k] := v
        if (cfg.Has("posicion") && IsObject(cfg["posicion"]) && av["x"] = "" && av["y"] = "") {
            p := cfg["posicion"]
            if (p.Has("avisosX") && p.Has("avisosY") && p["avisosX"] != "" && p["avisosY"] != "")
                av["x"] := p["avisosX"], av["y"] := p["avisosY"]
        }
        return cfg
    }

    ; Rango [min, max] de una clave de [avisos] (Config.RangosAvisos)
    static RangoAvisos(k) {
        def := Map("ancho", [260, 460], "maxVisibles", [1, 6], "duracion", [3, 60], "duracionImportante", [3, 120])
        try {
            if Config.RangosAvisos.Has(k)
                return Config.RangosAvisos[k]
        }
        return def[k]
    }

    ; Texto que identifica el formato de los avisos (sin la posición): para saber si hay que deshacer
    static _ClaveAvisos(av) {
        s := ""
        for k in ["ancho", "maxVisibles", "direccion", "duracion", "duracionImportante"]
            s .= k "=" (av.Has(k) ? av[k] : "") ";"
        return s
    }

    ; Valida el texto de mis_notas con el mismo criterio que Tips.ahk
    ; -> Map("validos", n, "bloques", n, "ignoradas", [números de línea])
    static ValidarNotas(texto) {
        static t := Tips("", "")
        validos := 0, bloques := 0, ign := [], blk := false
        for nl, linea in StrSplit(texto, "`n", "`r") {
            l := Trim(linea, " `t`r" Chr(0xFEFF))
            if (l = "" || SubStr(l, 1, 1) = "#")
                continue
            if RegExMatch(l, "^\[([^\]]*)\]\s*(?:#.*)?$", &m) {
                nb := ""
                try nb := t._ParseHeader(m[1])
                blk := IsObject(nb)
                if blk
                    bloques += 1
                else
                    ign.Push(nl)
                continue
            }
            if (blk && RegExMatch(l, "i)^!?\s*(HAZ|COMPRA|VIGILA|INFO)\s*:\s*\S")) {
                validos += 1
                continue
            }
            ign.Push(nl)
        }
        return Map("validos", validos, "bloques", bloques, "ignoradas", ign)
    }

    ; ============================================================= construcción ==
    _Construir() {
        C := SettingsWindow.C, W := SettingsWindow.W, H := SettingsWindow.H
        g := Gui("-DPIScale +MinimizeBox -MaximizeBox", this._L("titulo"))
        this.g := g
        g.BackColor := C.bg
        g.MarginX := 0, g.MarginY := 0
        g.OnEvent("Close", (*) => this._AlCerrar())
        g.OnEvent("Escape", (*) => this._AlCerrar())
        SettingsWindow._BarraOscura(g.Hwnd)

        ; ---- barra de pestañas (40 px) ----
        this._Rect("", 0, 0, W, 40, C.barra)
        this._Rect("", 0, 40, W, 1, C.borde)
        this.tabs := Map()
        x := 8
        for p in SettingsWindow.Pestanas {
            et := this._L("tab." SettingsWindow.TabClaves[p])
            t := this._Txt("", "x" x " y0 h38 0x200 Center", et, 13, C.txt3, C.barra, 600)
            tw := this._AnchoTexto(t, et) + 36
            t.Move(, , tw)
            t.OnEvent("Click", this._Cb("_MostrarPestana", p))
            this.tabs[p] := t
            x += tw
        }
        this.subrayado := this._Rect("", 8, 38, 10, 2, C.oro)

        ; ---- pie (52 px) ----
        this._Rect("", 0, H - 52, W, 1, C.borde)
        this._Rect("", 0, H - 51, W, 51, C.barra)

        this._ConstruirNotas()
        this._ConstruirAjustes()
        this._ConstruirAtajos()
        this._ConstruirAvisos()
        this._ConstruirBuild()
        this._ConstruirRegex()
        this._ConstruirMas()
        this._ConstruirEstado()

        ; atajos de teclado de la ventana
        HotIfWinActive("ahk_id " g.Hwnd)
        Hotkey("^s", (*) => this._GuardarPestana(), "On")
        Hotkey("^Tab", (*) => this._PestanaSiguiente(1), "On")
        Hotkey("^+Tab", (*) => this._PestanaSiguiente(-1), "On")
        HotIfWinActive()
    }

    _ConstruirNotas() {
        C := SettingsWindow.C, G := "Mis notas", H := SettingsWindow.H
        y0 := 55
        ; ---- columna 1: editor ----
        this._Txt(G, "x14 y" y0 " w200 h20", "mis_notas.txt", 13, C.oro, C.bg, 600)
        this._Txt(G, "x254 y" (y0 + 2) " w200 h18 Right", this._L("notas.utf8"), 12, C.tenue)
        this.edNotas := this._CajaEdit(G, 14, y0 + 24, 440, H - 52 - 14 - (y0 + 24),
            "Multi VScroll WantTab", 8, 10)
        this.edNotas.OnEvent("Change", (*) => SetTimer(this._valFn, -350))
        DllCall("SendMessage", "ptr", this.edNotas.Hwnd, "uint", 0xCB, "ptr", 1, "int*", 16)  ; EM_SETTABSTOPS (4 espacios)

        ; ---- columna 2: formato ----
        x := 484, w := 200
        this._Rect(G, 469, y0, 1, H - 66 - y0, C.borde)
        this._Txt(G, "x" x " y" y0 " w" w " h18", this._L("notas.formato"), 13, C.oro, C.bg, 600)
        this._Txt(G, "x" x " y" (y0 + 22) " w" w " h17", this._L("notas.cabeceras"), 12, C.tenue)
        y := y0 + 41
        for fila in [["[nivel 20-40]", this._L("notas.f.nivel")], ["[zona G2_8]", this._L("notas.f.zona")],
                ["[acto 2]", this._L("notas.f.acto")], ["[clase Monk]", this._L("notas.f.clase")],
                ["[evento muerte]", this._L("notas.f.evento")], ["[siempre]", this._L("notas.f.siempre")]] {
            this._Txt(G, "x" x " y" y " w106 h19", fila[1], 12, C.txt, C.bg, 400, "Consolas")
            this._Txt(G, "x" (x + 108) " y" (y + 1) " w" (w - 108) " h18", fila[2], 12, C.txt3)
            y += 19
        }
        y += 3
        this._Txt(G, "x" x " y" y " w" w " h32", this._L("notas.eventos"), 12, C.txt3)
        y += 32
        this._Txt(G, "x" x " y" y " w" w " h18", "[clase Monk nivel 1-20]", 12, C.txt, C.bg, 400, "Consolas")
        y += 25
        this._Txt(G, "x" x " y" y " w" w " h17", this._L("notas.prefijos"), 12, C.tenue)
        y += 19
        for fila in [["HAZ:", this._L("notas.p.haz"), C.txt], ["COMPRA:", this._L("notas.p.compra"), C.verde],
                ["VIGILA:", this._L("notas.p.vigila"), C.naranja], ["INFO:", this._L("notas.p.info"), C.azul],
                ["!", this._L("notas.p.imp"), C.rojo]] {
            this._Txt(G, "x" x " y" y " w58 h19", fila[1], 12, fila[3], C.bg, 400, "Consolas")
            this._Txt(G, "x" (x + 60) " y" (y + 1) " w" (w - 60) " h18", fila[2], 12, C.txt3)
            y += 19
        }
        y += 6
        this._Txt(G, "x" x " y" y " w" w " h48", this._L("notas.comentario"), 12, C.txt3)
        y += 50
        this._Txt(G, "x" x " y" y " w" w " h32", this._L("notas.lila"), 12, C.lila)

        ; ---- columna 3: resumen de ajustes ----
        x := 699, w := 172
        this._Rect(G, 684, y0, 1, H - 66 - y0, C.borde)
        this._Txt(G, "x" x " y" y0 " w" w " h18", this._L("notas.resumen"), 13, C.oro, C.bg, 600)
        y := y0 + 30
        this._Txt(G, "x" x " y" y " w" w " h16", "Client.txt", 12, C.txt2)
        y += 18
        this.rsIcono := this._Txt(G, "x" x " y" y " w16 h17", "✓", 12, C.verde, C.bg, 700, "Segoe UI Symbol")
        this.rsLog := this._Txt(G, "x" (x + 18) " y" y " w" (w - 18) " h17", "", 12, C.verde)
        y += 20
        this.rsRuta := this._Txt(G, "x" x " y" y " w" w " h64", "", 12, C.txt2, C.bg, 400, "Consolas")
        y += 72
        this._Txt(G, "x" x " y" y " w" w " h16", this._L("atajos"), 12, C.txt2)
        y += 20
        this.rsAtajos := Map()
        for i, info in SettingsWindow.AtajosInfo {
            if (i > 4)
                break
            this._Txt(G, "x" x " y" y " w94 h26 0x200", this._L("atajoCorto." info[1]), 12, C.txt3)
            this.rsAtajos[info[1]] := this._Caja(G, x + w - 76, y, 76, 26, "", "Consolas")
            y += 30
        }
        y += 4
        this._Txt(G, "x" x " y" y " w94 h26 0x200", this._L("notas.opacPanel"), 12, C.txt2)
        this.rsOpac := this._Caja(G, x + w - 76, y, 76, 26, "", "Consolas")
        y += 32
        this.rsBarra := this._Barra(G, x, y, w, 6, 20, 100)
        y += 16
        this._Txt(G, "x" x " y" y " w" w " h16", this._L("notas.diseno"), 12, C.txt2)
        y += 19
        this.rsDiseno := this._Caja(G, x, y, w, 26, "", "Segoe UI", "Left")
        y += 32
        l := this._Txt(G, "x" x " y" y " w" w " h17", this._L("notas.cambiar"), 12, C.oro)
        l.OnEvent("Click", this._Cb("_MostrarPestana", "Ajustes"))

        ; ---- pie ----
        this.pnStatus := this._Txt(G, "x14 y" (H - 51) " w500 h51 0x200", "", 12, C.txt3, C.barra)
        this.pnStatus2 := this._Txt(G, "x300 y" (H - 51) " w300 h51 0x200", "", 12, C.naranja, C.barra)
        bx := SettingsWindow.W - 14
        bx -= 182
        this._Boton(G, bx, H - 41, 182, 30, this._L("notas.guardar"), true, "_BotonGuardarNotas", 0xE72C)
        bx -= 10 + 146
        this._Boton(G, bx, H - 41, 146, 30, this._L("abrirCarpeta"), false, "_AbrirCarpeta", 0xE8B7)
    }

    _ConstruirAjustes() {
        C := SettingsWindow.C, G := "Ajustes", H := SettingsWindow.H
        y0 := 55
        this.sliders := Map()
        this.checks := Map()
        ; ---- columna izquierda: Client.txt, mascota e idioma ----
        x := 14, w := 520
        this._Txt(G, "x" x " y" y0 " w" w " h18", "Client.txt", 13, C.oro, C.bg, 600)
        this._Txt(G, "x" x " y" (y0 + 26) " w" w " h16",
            this._L("aj.ruta"), 12, C.txt2)
        this.edRuta := this._CajaEdit(G, x, y0 + 45, 330, 28, "-Multi", 5, 8)
        this.edRuta.OnEvent("Change", (*) => (this._ActualizarEstadoLog(), this._MarcarAjustes()))
        DllCall("SendMessage", "ptr", this.edRuta.Hwnd, "uint", 0x1501, "ptr", 1,
            "str", "C:\...\Path of Exile 2\logs\Client.txt")      ; EM_SETCUEBANNER
        this._Boton(G, x + 338, y0 + 45, 88, 28, this._L("aj.buscar"), false, "_BuscarLog")
        this._Boton(G, x + 434, y0 + 45, 86, 28, this._L("aj.detectar"), false, "_DetectarLog")
        this.ajLogIcono := this._Txt(G, "x" x " y" (y0 + 80) " w16 h18", "✓", 12, C.verde, C.bg, 700, "Segoe UI Symbol")
        this.ajLog := this._Txt(G, "x" (x + 18) " y" (y0 + 80) " w" (w - 18) " h18", "", 12, C.verde)

        ; ---- Mascota ----
        y := y0 + 118
        this._Txt(G, "x" x " y" y " w" w " h18", this._L("aj.mascota"), 13, C.oro, C.bg, 600)
        y += 23
        ; una tarjeta por mascota (icono + nombre), hasta 4 en la fila
        this.mascotaCards := Map()
        cx := x
        for i, m in this.mascotas {
            if (i > 4)
                break
            this.mascotaCards[m["id"]] := this._TarjetaMascota(G, cx, y, 112, 86, m)
            cx += 120
        }
        this.ajMascotaNombre := this._Txt(G, "x" cx " y" (y + 30) " w" (x + w - cx) " h34", "", 12, C.tenue)
        y += 94
        this._Casilla(G, x, y + 2, "mascota", this._L("aj.mostrarla"), 160)
        this._Deslizador(G, x + 200, y, "mascotaAlto", this._L("aj.tamano"), "px", 4, 60, 40)

        ; ---- Idioma ----
        y += 52
        this._Txt(G, "x" x " y" y " w" w " h18", this._L("aj.idioma"), 13, C.oro, C.bg, 600)
        y += 23
        this._Txt(G, "x" x " y" y " w70 h27 0x200", this._L("aj.textos"), 12, C.txt)
        this.idiomaSeg := Map()
        sx := x + 72, sw := (w - 72 - 2 * 3) // 3
        for i, v in [["auto", this._L("auto")], ["es", "Español"], ["en", "English"]] {
            this.idiomaSeg[v[1]] := this._Segmento(G, sx, y, (i = 3 ? x + w - sx : sw), 27, v[2], "_ElegirIdioma", v[1])
            sx += sw + 3
        }
        y += 31
        this.ajIdiomaAyuda := this._Txt(G, "x" (x + 72) " y" y " w" (w - 72) " h17", "", 12, C.tenue)

        ; ---- columna derecha: transparencia, posición del panel y tamaño ----
        this._Rect(G, 552, y0, 1, H - 66 - y0, C.borde)
        x := 567, w := 319
        this._Txt(G, "x" x " y" y0 " w" w " h18", this._L("aj.transparencia"), 13, C.oro, C.bg, 600)
        y := y0 + 25
        this._Deslizador(G, x, y, "opacidadPanel", this._L("aj.panel"))
        y += 33
        this._Deslizador(G, x, y, "opacidadAvisos", this._L("aj.avisos"))
        y += 33
        this.ajOpacAyuda := this._Txt(G, "x" x " y" y " w" w " h32", "", 12, C.tenue)
        y += 38
        this._Casilla(G, x, y, "atenuar", this._L("aj.atenuar"))
        y += 28
        this.ajSegEtq := this._Txt(G, "x" (x + 28) " y" y " w54 h26 0x200", this._L("aj.esperar"), 12, C.txt3)
        this._Boton(G, x + 84, y, 26, 26, "−", false, "_SegPaso", , -5)
        this.ajSeg := this._Caja(G, x + 114, y, 58, 26, "", "Consolas")
        this._Boton(G, x + 176, y, 26, 26, "+", false, "_SegPaso", , 5)
        this.ajSegEtq2 := this._Txt(G, "x" (x + 210) " y" y " w" (w - 210) " h26 0x200", this._L("aj.sinEventos"), 12, C.txt3)
        y += 32
        this._Deslizador(G, x, y, "opacidadAtenuada", this._L("aj.atenuado"))

        ; ---- Posición del panel (la de los avisos está en su pestaña) ----
        y += 44
        this._Txt(G, "x" x " y" y " w" w " h18", this._L("aj.posPanelTit"), 13, C.oro, C.bg, 600)
        y += 23
        this.ajPos := this._Txt(G, "x" x " y" y " w" w " h17", "", 12, C.txt3)
        y += 22
        this._Boton(G, x, y, 150, 26, this._L("aj.resetPos"), false, "_ResetPos")
        this.ajPosAyuda := this._Txt(G, "x" (x + 160) " y" (y - 3) " w" (w - 160) " h32", "", 12, C.tenue)

        ; ---- Tamaño ----
        y += 44
        this._Txt(G, "x" x " y" y " w" w " h18", this._L("aj.tamano"), 13, C.oro, C.bg, 600)
        y += 23
        this._Txt(G, "x" x " y" y " w70 h27 0x200", this._L("aj.escala"), 12, C.txt)
        this.escalaSeg := Map()
        sx := x + 72, sw := (w - 72 - 4 * 3) // 5
        for i, v in ["auto", 100, 125, 150, 200] {
            this.escalaSeg[String(v)] := this._Segmento(G, sx, y, (i = 5 ? x + w - sx : sw), 27,
                v = "auto" ? this._L("auto") : v "%", "_ElegirEscala", v)
            sx += sw + 3
        }
        y += 31
        this.ajEscalaAyuda := this._Txt(G, "x" (x + 72) " y" y " w" (w - 72) " h17", "", 12, C.tenue)
        y += 21
        this._Deslizador(G, x, y, "tamanoLetra", this._L("aj.letra"))

        ; ---- pie ----
        this.ajStatus := this._Txt(G, "x14 y" (H - 51) " w520 h51 0x200", "", 12, C.txt3, C.barra)
        bx := SettingsWindow.W - 14 - 160
        this._Boton(G, bx, H - 41, 160, 30, this._L("guardarAjustes"), true, "_BotonGuardarAjustes", 0xE74E)
        bx -= 10 + 170
        this._Boton(G, bx, H - 41, 170, 30, this._L("aj.defecto"), false, "_ValoresDefecto")
    }

    ; Pestaña Atajos: los de [atajos] (captura de teclas) y atajos.ocultarCon (teclas del juego)
    _ConstruirAtajos() {
        C := SettingsWindow.C, G := "Atajos", H := SettingsWindow.H
        y0 := 55
        x := 14, w := 520
        this._Txt(G, "x" x " y" y0 " w" w " h18", this._L("atajos"), 13, C.oro, C.bg, 600)
        y := y0 + 23
        this.ajAyuda := this._Txt(G, "x" x " y" y " w" w " h16",
            this._L("aj.atajosAyuda"), 12, C.txt3)
        y += 23
        this.ajAtajos := Map()
        d := Config.Defaults()["atajos"]
        this._Txt(G, "x" (x + 414) " y" (y - 1) " w106 h16", this._L("at.porDefecto"), 11, C.tenue)
        y += 16
        for info in SettingsWindow.AtajosInfo {
            this._Txt(G, "x" x " y" y " w250 h27 0x200", this._L("atajo." info[1]), 12, C.txt)
            caja := this._Caja(G, x + 256, y, 150, 27, "", "Consolas")
            caja.texto.OnEvent("Click", this._Cb("_CapturarAtajo", info[1]))
            this.ajAtajos[info[1]] := caja
            this._Txt(G, "x" (x + 414) " y" y " w106 h27 0x200", SettingsWindow.HotkeyTexto(d[info[1]]), 12, C.tenue)
            y += 30
        }
        this._Txt(G, "x" x " y" (y + 4) " w" w " h17",
            this._L("aj.atajosNota"), 12, C.tenue)
        y += 34
        this._Txt(G, "x" x " y" y " w" w " h50", this._L("at.donde"), 12, C.txt3)

        ; ---- columna derecha: ocultar al abrir paneles del juego ----
        this._Rect(G, 552, y0, 1, H - 66 - y0, C.borde)
        x := 567, w := 319
        this._Txt(G, "x" x " y" y0 " w" w " h18", this._L("at.ocultarTit"), 13, C.oro, C.bg, 600)
        y := y0 + 26
        this._Txt(G, "x" x " y" y " w" w " h16", this._L("at.ocultarEtq"), 12, C.txt2)
        y += 20
        this.edOcultar := this._CajaEdit(G, x, y, w, 28, "-Multi", 5, 8)
        this.edOcultar.OnEvent("Change", (*) => (this._PintarOcultar(), this._MarcarAjustes()))
        DllCall("SendMessage", "ptr", this.edOcultar.Hwnd, "uint", 0x1501, "ptr", 1, "str", "M")
        y += 32
        this.atOcultarEstado := this._Txt(G, "x" x " y" y " w" w " h34", "", 12, C.tenue)
        y += 40
        for l in [this._L("at.ocultar1"), this._L("at.ocultar2"), this._L("at.ocultar3")] {
            this._Txt(G, "x" x " y" y " w12 h17", "·", 12, C.oro, C.bg, 700)
            this._Txt(G, "x" (x + 12) " y" y " w" (w - 12) " h50", l, 12, C.txt3)
            y += 54
        }
        this._Txt(G, "x" x " y" (y + 2) " w" w " h34", this._L("at.ocultarEj"), 12, C.tenue)

        ; ---- pie ----
        this.atStatus := this._Txt(G, "x14 y" (H - 51) " w520 h51 0x200", "", 12, C.txt3, C.barra)
        bx := SettingsWindow.W - 14 - 160
        this._Boton(G, bx, H - 41, 160, 30, this._L("guardarAjustes"), true, "_BotonGuardarAjustes", 0xE74E)
    }

    ; Pestaña Avisos: mostrar, formato (ancho, máximo, dirección, duraciones) y posición
    _ConstruirAvisos() {
        C := SettingsWindow.C, G := "Avisos", H := SettingsWindow.H
        y0 := 55
        ; ---- columna izquierda: mostrar y formato ----
        x := 14, w := 520
        this._Txt(G, "x" x " y" y0 " w" w " h18", this._L("av.titulo"), 13, C.oro, C.bg, 600)
        y := y0 + 25
        this._Casilla(G, x, y, "avisos", this._L("aj.mostrarAvisos"), 480)
        y += 24
        this.ajAvisosAyuda := this._Txt(G, "x" (x + 28) " y" y " w" (w - 28) " h17", "", 12, C.tenue)

        y += 38
        this._Txt(G, "x" x " y" y " w" w " h18", this._L("av.formato"), 13, C.oro, C.bg, 600)
        y += 26
        we := 160, wv := 54
        this._Deslizador(G, x, y, "avisos.ancho", this._L("av.ancho"), "px", 10, we, wv, SettingsWindow.RangoAvisos("ancho"))
        y += 34
        this._Deslizador(G, x, y, "avisos.maxVisibles", this._L("av.max"), "", 1, we, wv, SettingsWindow.RangoAvisos("maxVisibles"))
        y += 34
        this._Txt(G, "x" x " y" y " w" we " h27 0x200", this._L("av.direccion"), 12, C.txt)
        this.dirSeg := Map()
        sx := x + we + 2, sw := (207 + wv - 2 - 3) // 2
        for i, v in [["abajo", this._L("av.abajo")], ["arriba", this._L("av.arriba")]] {
            this.dirSeg[v[1]] := this._Segmento(G, sx, y, sw, 27, v[2], "_ElegirDireccion", v[1])
            sx += sw + 3
        }
        y += 34
        this._Deslizador(G, x, y, "avisos.duracion", this._L("av.duracion"), " s", 1, we, wv, SettingsWindow.RangoAvisos("duracion"))
        y += 34
        this._Deslizador(G, x, y, "avisos.duracionImportante", this._L("av.duracionImp"), " s", 1, we, wv,
            SettingsWindow.RangoAvisos("duracionImportante"))
        y += 38
        this._Txt(G, "x" x " y" y " w" w " h34", this._L("av.vivo"), 12, C.tenue)
        y += 40
        this._Txt(G, "x" x " y" y " w" w " h17", this._L("av.opacidad"), 12, C.tenue)

        ; ---- columna derecha: posición ----
        this._Rect(G, 552, y0, 1, H - 66 - y0, C.borde)
        x := 567, w := 319
        this._Txt(G, "x" x " y" y0 " w" w " h18", this._L("av.posicion"), 13, C.oro, C.bg, 600)
        y := y0 + 26
        this.btnColocar := this._Boton(G, x, y, w, 30, this._L("av.colocar"), false, "_BotonColocarAvisos", 0xE7C2)
        y += 34
        this._Txt(G, "x" x " y" y " w" w " h32", this._L("av.colocarAyuda"), 12, C.tenue)
        y += 40
        this._Txt(G, "x" x " y" y " w" w " h17", this._L("av.rapidas"), 12, C.txt2)
        y += 21
        ; miniatura de la pantalla con las 5 posiciones rápidas (clic = OnToastPreset)
        mw := w, mh := 172
        this._Marco(G, x, y, mw, mh, C.btnBorde)
        this._Rect(G, x + 1, y + 1, mw - 2, mh - 2, C.campo)
        this.avSpots := Map()
        pw := 94, ph := 28, m := 8          ; 94 px: el de arriba-centro y el de arriba-derecha no se tocan
        for pr in SettingsWindow.PresetsAvisos {
            px := x + m + Round((mw - 2 * m - pw) * pr[2]), py := y + m + Round((mh - 2 * m - ph) * pr[3])
            marco := this._Marco(G, px, py, pw, ph, C.btnBorde)
            t := this._Txt(G, Format("x{} y{} w{} h{} 0x200 Center", px + 1, py + 1, pw - 2, ph - 2),
                this._L("av.p." pr[1]), 11, C.txt, C.btn, 600)
            t.OnEvent("Click", this._Cb("_PresetAvisos", pr[1]))
            this.avSpots[pr[1]] := {texto: t, marco: marco}
        }
        y += mh + 8
        this.avPosTxt := this._Txt(G, "x" x " y" y " w" w " h17", "", 12, C.txt3)
        y += 22
        this.avPosAyuda := this._Txt(G, "x" x " y" y " w" w " h32", "", 12, C.tenue)

        ; ---- pie ----
        this.avStatus := this._Txt(G, "x14 y" (H - 51) " w520 h51 0x200", "", 12, C.txt3, C.barra)
        bx := SettingsWindow.W - 14 - 160
        this._Boton(G, bx, H - 41, 160, 30, this._L("guardarAjustes"), true, "_BotonGuardarAjustes", 0xE74E)
    }

    ; Deslizador oscuro: etiqueta, [−], barra arrastrable, [+] y valor. clave: "x" = general.x (rango en
    ; Config.Rangos) o "seccion.x" (p. ej. "avisos.ancho", rango en el parámetro rango = [min, max]).
    ; Ancho total = we + 207 + wv (319 con los valores por defecto).
    ; (el Slider nativo de Windows no admite tema oscuro)
    _Deslizador(G, x, y, clave, etiqueta, unidad := "%", paso := 5, we := 70, wv := 29, rango := "") {
        C := SettingsWindow.C
        ref := SettingsWindow._Ref(clave)
        r := IsObject(rango) ? rango : Config.Rangos[ref[2]]
        this._Txt(G, "x" x " y" y " w" we " h27 0x200", etiqueta, 12, C.txt)
        bx := x + we + 34
        this._Boton(G, bx - 32, y, 26, 27, "−", false, "_SliderPaso", , [clave, -paso])
        ; la zona de clic se crea antes que la barra para quedar encima (orden Z)
        zona := this._Txt(G, "x" bx " y" y " w152 h27 BackgroundTrans", "", 12, C.txt, "")
        zona.OnEvent("Click", this._Cb("_SliderArrastre", clave))
        barra := this._Barra(G, bx, y + 11, 152, 6, r[1], r[2])
        this._Boton(G, bx + 158, y, 26, 27, "+", false, "_SliderPaso", , [clave, paso])
        txt := this._Txt(G, "x" (bx + 186) " y" y " w" wv " h27 0x200 Right", "", 12, C.txt, C.bg, 400, "Consolas")
        this.sliders[clave] := {barra: barra, zona: zona, txt: txt, min: r[1], max: r[2], unidad: unidad, paso: paso,
            sec: ref[1], k: ref[2]}
    }

    ; Casilla de verificación plana (caja 18x18 + etiqueta clicable). clave: "x" = general.x,
    ; o "seccion.clave" (p. ej. "actualizacion.auto")
    _Casilla(G, x, y, clave, etiqueta, we := 291) {
        C := SettingsWindow.C
        caja := this._Caja(G, x, y + 2, 18, 18, "", "Segoe UI Symbol")
        caja.texto.OnEvent("Click", this._Cb("_ToggleCasilla", clave))
        l := this._Txt(G, "x" (x + 28) " y" y " w" we " h22 0x200", etiqueta, 12, C.txt)
        l.OnEvent("Click", this._Cb("_ToggleCasilla", clave))
        this.checks[clave] := caja
    }

    ; Tarjeta de mascota: marco + icono (Picture 56x56 o inicial grande) + nombre; clic -> _ElegirPersonaje
    _TarjetaMascota(G, x, y, w, h, m) {
        C := SettingsWindow.C
        marco := this._Marco(G, x, y, w, h, C.btnBorde)
        ix := x + (w - 56) // 2
        icono := ""
        if (m["icono"] != "")
            try icono := this.g.Add("Picture", Format("x{} y{} w56 h56 BackgroundTrans", ix, y + 6), m["icono"])
        if !IsObject(icono)
            icono := this._Txt("", Format("x{} y{} w56 h56 0x200 Center", ix, y + 6),
                SubStr(m["nombre"], 1, 1), 28, C.oro, C.bg, 600)
        this.grupos[G].Push(icono)
        icono.OnEvent("Click", this._Cb("_ElegirPersonaje", m["id"]))
        t := this._Txt(G, Format("x{} y{} w{} h20 0x200 Center", x + 2, y + h - 24, w - 4), m["nombre"], 12, C.txt, C.bg, 600)
        t.OnEvent("Click", this._Cb("_ElegirPersonaje", m["id"]))
        return {marco: marco, icono: icono, texto: t}
    }

    ; Mascotas de carpeta\<id>\info.ini ([general] nombre=, opcional icono.png) ->
    ; Array de Map(id, nombre, icono, carpeta); encapuchado primero. Sin ninguna: Encapuchado y Pícaro.
    static ListarMascotas(carpeta) {
        lista := []
        if (carpeta != "" && InStr(FileExist(carpeta), "D"))
            Loop Files carpeta "\*", "D" {
                ini := A_LoopFileFullPath "\info.ini"
                if !FileExist(ini)
                    continue
                id := StrLower(A_LoopFileName)
                nombre := SettingsWindow._NombreMascota(ini)
                lista.Push(Map("id", id, "nombre", nombre != "" ? nombre : StrTitle(id),
                    "icono", FileExist(A_LoopFileFullPath "\icono.png") ? A_LoopFileFullPath "\icono.png" : "",
                    "carpeta", A_LoopFileFullPath))
            }
        if !lista.Length
            for v in [["encapuchado", SettingsWindow.L("mascota.encapuchado")], ["picaro", SettingsWindow.L("mascota.picaro")]]
                lista.Push(Map("id", v[1], "nombre", v[2], "icono", "", "carpeta", ""))
        ; encapuchado primero; el resto por nombre
        orden := []
        for m in lista
            if (m["id"] = "encapuchado")
                orden.Push(m)
        resto := []
        for m in lista
            if (m["id"] != "encapuchado")
                resto.Push(m)
        n := resto.Length
        Loop n - 1 {                       ; burbuja: son pocas
            Loop n - A_Index
                if (StrCompare(resto[A_Index]["nombre"], resto[A_Index + 1]["nombre"]) > 0) {
                    tmp := resto[A_Index], resto[A_Index] := resto[A_Index + 1], resto[A_Index + 1] := tmp
                }
        }
        for m in resto
            orden.Push(m)
        return orden
    }

    ; [general] nombre= de un info.ini (UTF-8 o UTF-16, con o sin BOM)
    static _NombreMascota(ini) {
        txt := ""
        try txt := FileRead(ini, "UTF-8")
        sec := ""
        for _, l in StrSplit(txt, "`n", "`r") {
            lt := Trim(l, " `t" Chr(0xFEFF))
            if RegExMatch(lt, "^\[(.+)\]$", &m)
                sec := StrLower(Trim(m[1]))
            else if (sec = "general" && RegExMatch(lt, "i)^nombre\s*=\s*(.*)$", &m))
                return Trim(m[1], " `t`"")
        }
        return ""
    }

    ; Botón de un selector segmentado (Text con borde); _PintarEscala lo colorea
    _Segmento(G, x, y, w, h, texto, metodo, arg) {
        C := SettingsWindow.C
        marco := this._Marco(G, x, y, w, h, C.btnBorde)
        t := this._Txt(G, Format("x{} y{} w{} h{} 0x200 Center", x + 1, y + 1, w - 2, h - 2), texto, 12, C.txt, C.btn, 600)
        t.OnEvent("Click", this._Cb(metodo, arg))
        return {texto: t, marco: marco}
    }

    _ConstruirBuild() {
        C := SettingsWindow.C, G := "Build", H := SettingsWindow.H
        y0 := 55
        ; ---- columna izquierda: elegir build ----
        x := 14, w := 520
        this._Txt(G, "x" x " y" y0 " w" w " h18", this._L("bd.activa"), 13, C.oro, C.bg, 600)
        this._Txt(G, "x" x " y" (y0 + 26) " w" w " h16",
            this._L("bd.desc"), 12, C.txt2)
        this._Fuente(13, C.txt, 400)
        dd := this.g.Add("DropDownList", "x" x " y" (y0 + 48) " w" w " R14 Background" C.campo, [this._L("bd.ninguna")])
        try DllCall("uxtheme\SetWindowTheme", "ptr", dd.Hwnd, "str", "DarkMode_CFD", "ptr", 0)
        dd.OnEvent("Change", (*) => this._ElegirBuild())
        this.grupos[G].Push(dd)
        this.ddBuild := dd

        ; ficha de la build elegida
        fy := y0 + 90, fh := 176, fx := x + 14, fw := w - 28
        this._Marco(G, x, fy, w, fh, C.borde)
        this._Rect(G, x + 1, fy + 1, w - 2, fh - 2, C.campo)
        this.bdNombre := this._Txt(G, Format("x{} y{} w{} h22", fx, fy + 10, fw), "", 14, C.txt, C.campo, 600)
        this.bdClase := this._Txt(G, Format("x{} y{} w{} h18", fx, fy + 36, fw), "", 12, C.txt2, C.campo)
        this.bdAutor := this._Txt(G, Format("x{} y{} w{} h18", fx, fy + 56, fw), "", 12, C.txt3, C.campo)
        this.bdFuenteEtq := this._Txt(G, Format("x{} y{} w60 h18", fx, fy + 76), "", 12, C.txt3, C.campo)
        this.bdFuente := this._Txt(G, Format("x{} y{} w{} h18", fx + 60, fy + 76, fw - 60), "", 12, C.oro, C.campo)
        this.bdFuente.OnEvent("Click", (*) => this.AbrirFuenteBuild())
        this.bdArchivo := this._Txt(G, Format("x{} y{} w{} h18", fx, fy + 98, fw), "", 12, C.tenue, C.campo, 400, "Consolas")
        this.bdValidoIcono := this._Txt(G, Format("x{} y{} w16 h18", fx, fy + 122), "", 12, C.verde, C.campo, 700, "Segoe UI Symbol")
        this.bdValido := this._Txt(G, Format("x{} y{} w{} h48", fx + 18, fy + 122, fw - 18), "", 12, C.verde, C.campo)

        y := fy + fh + 10
        this.bdActivaIcono := this._Txt(G, "x" x " y" y " w16 h18", "●", 12, C.verde, C.bg, 400, "Segoe UI Symbol")
        this.bdActiva := this._Txt(G, "x" (x + 18) " y" y " w" (w - 18) " h18", "", 12, C.verde)
        y += 28
        this._Casilla(G, x, y, "buildAuto", this._L("bd.auto"))
        y += 24
        this.bdAutoAyuda := this._Txt(G, "x" (x + 28) " y" y " w" (w - 28) " h32",
            this._L("bd.autoAyuda"), 12, C.tenue)
        y += 42
        bw := (w - 20) // 3
        this.btnImportar := this._Boton(G, x, y, bw, 30, this._L("bd.importar"), false, "_BotonImportar", 0xE8B5)
        this.btnVistaPrevia := this._Boton(G, x + bw + 10, y, bw, 30, this._L("bd.vistaPrevia"), false, "_BotonVistaPrevia", 0xE890)
        this._Boton(G, x + 2 * (bw + 10), y, w - 2 * (bw + 10), 30, this._L("bd.actualizar"), false, "RefreshBuilds", 0xE72C)
        y += 38
        bw := (w - 10) // 2
        this._Boton(G, x, y, bw, 30, this._L("bd.abrir"), false, "_AbrirCarpetaBuilds", 0xE8B7)
        this.btnGuia := this._Boton(G, x + bw + 10, y, w - bw - 10, 30, this._L("bd.guiaBoton"), false, "AbrirGuiaBuilds", 0xE897)
        y += 38
        this.bdImportAyuda := this._Txt(G, "x" x " y" y " w" w " h32",
            this._L("bd.importarAyuda"), 12, C.tenue)
        y += 40
        ; minimapa del árbol al dejar el ratón sobre una pasiva clave del panel ([general] arbolAlPasar)
        this._Casilla(G, x, y, "arbolAlPasar", this._L("bd.arbolAlPasar"), w - 28)

        ; ---- columna derecha: cómo es una build ----
        this._Rect(G, 552, y0, 1, H - 66 - y0, C.borde)
        x := 567, w := 319
        this._Txt(G, "x" x " y" y0 " w" w " h18", this._L("bd.como"), 13, C.oro, C.bg, 600)
        this._Txt(G, "x" x " y" (y0 + 26) " w" w " h32", this._L("bd.cabecera"), 12, C.txt3)
        y := y0 + 64
        for l in ['{', '  "formato": "hooded-helper-build",', '  "version": 1,',
                '  "build": { "nombre", "clase",', '      "ascendencia", "fuente", … },',
                '  "tramos": [ { "desde": 1, "hasta": 12,', '      "gemas", "bases", "pasivas",',
                '      "consejos" }, … ],', '  "equipo_final": [ … ]', '}'] {
            this._Txt(G, "x" x " y" y " w" w " h17", l, 12, C.tenue, C.bg, 400, "Consolas")
            y += 17
        }
        y += 10
        this._Txt(G, "x" x " y" y " w" w " h48", this._L("bd.muestra"), 12, C.txt3)
        y += 54
        this._Txt(G, "x" x " y" y " w60 h18", this._L("bd.prioridad"), 12, C.txt2)
        t1 := this._Txt(G, "x" (x + 66) " y" y " h18", this._L("bd.tusNotas"), 12, C.lila, C.bg, 600)
        t1.Move(, , this._AnchoTexto(t1, this._L("bd.tusNotas")) + 2)
        t1.GetPos(&px, , &pw)
        this._Txt(G, "x" (px + pw) " y" y " w14 h18 Center", "›", 12, C.tenue)
        t3 := this._Txt(G, "x" (px + pw + 14) " y" y " h18", this._L("bd.buildMin"), 12, C.oro, C.bg, 600)
        t3.Move(, , Min(this._AnchoTexto(t3, this._L("bd.buildMin")) + 2, x + w - (px + pw + 14)))
        y += 26
        this._Txt(G, "x" x " y" y " w" w " h17", this._L("bd.pasos"), 12, C.txt2)
        y += 20
        for i, k in ["bd.paso1", "bd.paso2", "bd.paso3"] {
            this._Txt(G, "x" x " y" y " w16 h32", i ".", 12, C.oro, C.bg, 600)
            this._Txt(G, "x" (x + 16) " y" y " w" (w - 16) " h32", this._L(k), 12, C.txt3)
            y += 34
        }

        ; ---- pie ----
        this.bdStatus := this._Txt(G, "x14 y" (H - 51) " w520 h51 0x200", "", 12, C.txt3, C.barra)
        bx := SettingsWindow.W - 14 - 160
        this._Boton(G, bx, H - 41, 160, 30, this._L("guardarAjustes"), true, "_BotonGuardarAjustes", 0xE74E)
    }

    _ConstruirRegex() {
        C := SettingsWindow.C, G := "Regex", H := SettingsWindow.H, W := SettingsWindow.W
        y0 := 55
        x := 14, w := W - 28
        this._Txt(G, "x" x " y" y0 " w420 h18", this._L("rx.titulo"), 13, C.oro, C.bg, 600)
        this._Txt(G, "x" x " y" (y0 + 24) " w" w " h17",
            this._L("rx.ayuda"),
            12, C.txt2)
        ; cabecera de la lista (celdas contiguas, sin solapes)
        y := y0 + 50
        this.rxCols := [["", 9], [this._L("rx.nombre"), 206], [this._L("rx.nivel"), 66], [this._L("rx.expresion"), 446], [this._L("rx.origen"), 62], ["", 2], ["", 72]]
        cx := x + 1
        for col in this.rxCols {
            this._Txt(G, Format("x{} y{} w{} h22 0x200", cx, y, col[2]), col[1], 12, C.tenue, C.barra, 600)
            cx += col[2]
        }
        this._Txt(G, Format("x{} y{} w{} h22", cx, y, x + w - cx), "", 12, C.tenue, C.barra)
        y += 24
        this.rxSlots := []
        this.rxNumSlots := 10
        Loop this.rxNumSlots {
            i := A_Index
            cx := x + 1
            celdas := []
            for j, col in this.rxCols {
                cara := (j = 4) ? "Consolas" : "Segoe UI"
                peso := (j = 2) ? 600 : 400
                if (j = 7) {
                    t := this._Txt(G, Format("x{} y{} w{} h28 0x200 Center", cx, y, col[2]), "", 12, C.oro, C.bg, 600)
                    t.OnEvent("Click", this._Cb("_RxCopiarSlot", i))
                } else {
                    t := this._Txt(G, Format("x{} y{} w{} h28 0x200", cx, y, col[2]), "", 12, C.txt, C.bg, peso, cara)
                    t.OnEvent("Click", this._Cb("_RxClicSlot", i))
                }
                celdas.Push(t)
                cx += col[2]
            }
            this.rxSlots.Push(celdas)
            y += 30
        }
        ; bajo la lista: casilla y desplazamiento
        y += 6
        this._Casilla(G, x, y, "botonRegex", this._L("rx.boton"), 400)
        this.rxPagina := this._Txt(G, "x" (x + w - 262) " y" y " w188 h26 0x200 Right", "", 12, C.txt3)
        this._Boton(G, x + w - 62, y, 28, 26, "▲", false, "_RxDesplazar", , -5)
        this._Boton(G, x + w - 28, y, 28, 26, "▼", false, "_RxDesplazar", , 5)

        ; editor de las del usuario
        y += 40
        this._Txt(G, "x" x " y" y " w300 h18", this._L("rx.tuyas"), 13, C.oro, C.bg, 600)
        this._Txt(G, "x" (x + 160) " y" (y + 1) " w" (w - 160) " h17",
            this._L("rx.tuyasAyuda"),
            12, C.tenue)
        y += 26
        this._Txt(G, "x" x " y" y " w62 h28 0x200", this._L("rx.nombre"), 12, C.txt)
        this.edRxNombre := this._CajaEdit(G, x + 64, y, 200, 28, "-Multi", 5, 8)
        this._Txt(G, "x" (x + 280) " y" y " w74 h28 0x200", this._L("rx.expresion"), 12, C.txt)
        this.edRxExpr := this._CajaEdit(G, x + 356, y, w - 356, 28, "-Multi", 5, 8)
        DllCall("SendMessage", "ptr", this.edRxNombre.Hwnd, "uint", 0x1501, "ptr", 1, "str", this._L("rx.ejNombre"))
        DllCall("SendMessage", "ptr", this.edRxExpr.Hwnd, "uint", 0x1501, "ptr", 1, "str", '"movement speed"')
        y += 38
        this.btnRxAnadir := this._Boton(G, x, y, 110, 30, this._L("rx.anadir"), false, "_RxAnadir", 0xE710)
        this.btnRxEditar := this._Boton(G, x + 120, y, 110, 30, this._L("rx.editar"), false, "_RxEditar", 0xE70F)
        this.btnRxBorrar := this._Boton(G, x + 240, y, 110, 30, this._L("rx.borrar"), false, "_RxBorrar", 0xE74D)
        this.rxMsg := this._Txt(G, "x" (x + 364) " y" y " w" (w - 364) " h30 0x200", "", 12, C.txt3)

        ; ---- pie ----
        this.rxStatus := this._Txt(G, "x14 y" (H - 51) " w520 h51 0x200", "", 12, C.txt3, C.barra)
        bx := SettingsWindow.W - 14 - 160
        this._Boton(G, bx, H - 41, 160, 30, this._L("guardarAjustes"), true, "_BotonGuardarAjustes", 0xE74E)
    }

    _ConstruirMas() {
        C := SettingsWindow.C, G := "Más", H := SettingsWindow.H
        y0 := 55
        ; ---- columna izquierda: comercio y actualizaciones ----
        x := 14, w := 520
        this._Txt(G, "x" x " y" y0 " w" w " h18", this._L("mas.comercio"), 13, C.oro, C.bg, 600)
        this._Txt(G, "x" x " y" (y0 + 26) " w" w " h16",
            this._L("mas.liga"), 12, C.txt2)
        this.edLiga := this._CajaEdit(G, x, y0 + 45, 330, 28, "-Multi", 5, 8)
        this.edLiga.OnEvent("Change", (*) => this._MarcarAjustes())
        DllCall("SendMessage", "ptr", this.edLiga.Hwnd, "uint", 0x1501, "ptr", 1, "str", "Standard")
        this.mrAtajo := this._Txt(G, "x" (x + 342) " y" (y0 + 45) " w" (w - 342) " h28 0x200", "", 12, C.txt3)
        this._Txt(G, "x" x " y" (y0 + 80) " w" (w - 30) " h32",
            this._L("mas.ligaNota"), 12, C.naranja)

        y := y0 + 132
        this._Txt(G, "x" x " y" y " w200 h18", this._L("mas.actualizaciones"), 13, C.oro, C.bg, 600)
        this.lnkGithub := this._Txt(G, "x" (x + w - 220) " y" (y + 1) " w220 h18 Right",
            this._L("mas.github"), 12, C.oro, C.bg, 600)
        this.lnkGithub.OnEvent("Click", (*) => this.AbrirProyecto())
        y += 26
        this._Txt(G, "x" x " y" y " w" w " h16",
            this._L("mas.url"), 12, C.txt2)
        y += 19
        this.edUrl := this._CajaEdit(G, x, y, w, 28, "-Multi", 5, 8)
        this.edUrl.OnEvent("Change", (*) => this._UrlCambiada())
        DllCall("SendMessage", "ptr", this.edUrl.Hwnd, "uint", 0x1501, "ptr", 1,
            "str", this._L("mas.urlCue"))
        y += 38
        this._Casilla(G, x, y, "actualizacion.auto", this._L("mas.auto"), 232)
        ; versión nueva del PROGRAMA: Auto (se instala sola al arrancar con el juego cerrado) | Avisar | No
        this._Txt(G, "x" (x + 266) " y" y " w74 h27 0x200 Right", this._L("mas.programa"), 12, C.txt)
        this.progSeg := Map()
        sx := x + 346, sw := (w - 346 - 2 * 3) // 3
        for i, v in [["auto", this._L("mas.progAuto")], ["avisar", this._L("mas.progAvisar")], ["no", this._L("mas.progNo")]] {
            this.progSeg[v[1]] := this._Segmento(G, sx, y, (i = 3 ? x + w - sx : sw), 27, v[2], "_ElegirProgramaUpd", v[1])
            sx += sw + 3
        }
        y += 32
        this.btnUpd := this._Boton(G, x, y, 250, 30, this._L("mas.buscar"), false, "_BotonActualizar", 0xE895)
        ; versión del programa: enlace "Comprobar…" o, si hay una nueva, "Ver la descarga en GitHub"
        this.lnkProg := this._Txt(G, "x" (x + 262) " y" y " w" (w - 262) " h30 0x200 Right",
            this._L("ver.comprobar"), 12, C.oro, C.bg, 600)
        this.lnkProg.OnEvent("Click", (*) => this._EnlacePrograma())
        this.urlPrograma := ""
        y += 38
        this.mrUpd := this._Txt(G, "x" x " y" y " w" w " h34", "", 12, C.txt2)
        y += 36
        this.mrProg := this._Txt(G, "x" x " y" y " w" w " h34", this._L("ver.sinComprobar"), 12, C.txt2)
        y += 38
        this._Txt(G, "x" x " y" y " w" (w - 40) " h32",
            this._L("mas.seguridad"), 12, C.tenue)

        ; ---- Arranque ----
        y += 46
        this._Txt(G, "x" x " y" y " w" w " h18", this._L("mas.arranque"), 13, C.oro, C.bg, 600)
        y += 23
        this._Casilla(G, x, y, "conWindows", this._L("mas.conWindows"), 492)
        y += 25
        this._Casilla(G, x, y, "esperarJuego", this._L("mas.esperar"), 492)
        y += 25
        this._Casilla(G, x, y, "cerrarConJuego", this._L("mas.cerrar"), 492)

        ; ---- columna derecha: diagnóstico y asistente ----
        this._Rect(G, 552, y0, 1, H - 66 - y0, C.borde)
        x := 567, w := 319
        this._Txt(G, "x" x " y" y0 " w" w " h18", this._L("diagnostico"), 13, C.oro, C.bg, 600)
        y := y0 + 26
        this._Txt(G, "x" x " y" y " w" w " h17",
            this._L("mas.diagIntro"), 12, C.txt2)
        y += 22
        for l in [this._L("mas.diag1"), this._L("mas.diag2"), this._L("mas.diag3"), this._L("mas.diag4")] {
            this._Txt(G, "x" x " y" y " w12 h17", "·", 12, C.oro, C.bg, 700)
            this._Txt(G, "x" (x + 12) " y" y " w" (w - 12) " h17", l, 12, C.txt3)
            y += 18
        }
        y += 4
        this._Txt(G, "x" x " y" y " w" w " h32",
            this._L("mas.sinChat"), 12, C.verde)
        y += 38
        this.btnDiag := this._Boton(G, x, y, w, 30, this._L("mas.crearDiag"), false, "_BotonDiagnostico", 0xE9D9)
        y += 36
        this.mrDiag := this._Txt(G, "x" x " y" y " w" w " h34", "", 12, C.txt2)

        y += 48
        this._Txt(G, "x" x " y" y " w" w " h18", this._L("mas.asistente"), 13, C.oro, C.bg, 600)
        y += 26
        this._Txt(G, "x" x " y" y " w" w " h32",
            this._L("mas.asistenteAyuda"), 12, C.txt3)
        y += 38
        this.btnAsistente := this._Boton(G, x, y, w, 30, this._L("mas.abrirAsistente"), false,
            "_BotonAsistente", 0xE768)

        ; ---- pie ----
        this.mrStatus := this._Txt(G, "x14 y" (H - 51) " w520 h51 0x200", "", 12, C.txt3, C.barra)
        bx := SettingsWindow.W - 14 - 160
        this._Boton(G, bx, H - 41, 160, 30, this._L("guardarAjustes"), true, "_BotonGuardarAjustes", 0xE74E)
    }

    _ConstruirEstado() {
        C := SettingsWindow.C, G := "Estado", H := SettingsWindow.H
        y0 := 55
        this._Txt(G, "x14 y" y0 " w400 h20", this._L("diagnostico"), 13, C.oro, C.bg, 600)
        this.txEstadoHora := this._Txt(G, "x486 y" (y0 + 2) " w400 h18 Right", "", 12, C.tenue)
        this.edEstado := this._CajaEdit(G, 14, y0 + 24, 872, H - 52 - 14 - (y0 + 24),
            "Multi ReadOnly VScroll HScroll -Wrap", 8, 10, C.txt2)
        this._Txt(G, "x14 y" (H - 51) " w560 h51 0x200",
            this._L("est.pie"), 12, C.txt3, C.barra)
        bx := SettingsWindow.W - 14 - 120
        this._Boton(G, bx, H - 41, 120, 30, this._L("copiar"), false, "_CopiarEstado", 0xE8C8)
        bx -= 10 + 146
        this._Boton(G, bx, H - 41, 146, 30, this._L("abrirCarpeta"), false, "_AbrirCarpeta", 0xE8B7)
    }

    ; ================================================================ helpers UI ==
    _Pt(px) => Round(px * 72 / A_ScreenDPI)

    _Fuente(px, color, peso := 400, cara := "Segoe UI") {
        this.g.SetFont("norm s" this._Pt(px) " w" peso " c" color, cara)
    }

    _Txt(grp, opts, texto, px := 12, color := "e8e6e3", bg := "101012", peso := 400, cara := "Segoe UI") {
        this._Fuente(px, color, peso, cara)
        c := this.g.Add("Text", opts (bg != "" ? " Background" bg : ""), texto)
        if (grp != "")
            this.grupos[grp].Push(c)
        return c
    }

    _Rect(grp, x, y, w, h, color) {
        c := this.g.Add("Text", Format("x{} y{} w{} h{} Background{}", x, y, w, h, color))
        if (grp != "")
            this.grupos[grp].Push(c)
        return c
    }

    ; Borde de 1 px con 4 rectángulos que no se solapan
    _Marco(grp, x, y, w, h, color) {
        return [this._Rect(grp, x, y, w, 1, color), this._Rect(grp, x, y + h - 1, w, 1, color),
            this._Rect(grp, x, y + 1, 1, h - 2, color), this._Rect(grp, x + w - 1, y + 1, 1, h - 2, color)]
    }

    ; Edit oscuro con borde y relleno interior (padding vertical pv, horizontal ph)
    _CajaEdit(grp, x, y, w, h, opts, pv, ph, color := "e8e6e3") {
        C := SettingsWindow.C
        this._Marco(grp, x, y, w, h, C.borde)
        this._Rect(grp, x + 1, y + 1, w - 2, h - 2, C.campo)
        this._Fuente(12, color, 400, "Consolas")
        ed := this.g.Add("Edit", Format("x{} y{} w{} h{} -E0x200 Background{} c{} {}",
            x + ph, y + pv, w - 2 * ph, h - 2 * pv, C.campo, color, opts))
        try DllCall("uxtheme\SetWindowTheme", "ptr", ed.Hwnd, "str", "DarkMode_Explorer", "ptr", 0)
        this.grupos[grp].Push(ed)
        return ed
    }

    ; Caja de solo lectura (borde + texto centrado) -> {texto, marco}
    _Caja(grp, x, y, w, h, texto, cara := "Consolas", alin := "Center") {
        C := SettingsWindow.C
        marco := this._Marco(grp, x, y, w, h, C.borde)
        pad := (alin = "Left") ? 8 : 1
        t := this._Txt(grp, Format("x{} y{} w{} h{} 0x200 {}", x + pad, y + 1, w - pad - 1, h - 2, alin),
            texto, 12, C.txt, C.campo, 400, cara)
        if (alin = "Left")
            this._Rect(grp, x + 1, y + 1, pad - 1, h - 2, C.campo)
        return {texto: t, marco: marco}
    }

    ; Barra de progreso plana (sin tema): fondo #2c2c30, relleno dorado
    _Barra(grp, x, y, w, h, min := 0, max := 100) {
        C := SettingsWindow.C
        relleno := this._Rect(grp, x, y, 1, h, C.oro)
        resto := this._Rect(grp, x + 1, y, w - 1, h, C.borde)
        return SettingsWindow.Barra(relleno, resto, x, w, min, max)
    }

    ; Barra plana hecha con dos Text contiguos (relleno dorado + resto #2c2c30) que no se
    ; solapan: se ve igual en cualquier tema (Progress ignora los colores con algunos temas)
    class Barra {
        __New(relleno, resto, x, w, min, max) {
            this.relleno := relleno, this.resto := resto
            this.x := x, this.w := w, this.min := min, this.max := max, this._v := min
        }
        Value {
            get => this._v
            set {
                this._v := value
                v := Max(this.min, Min(this.max, value))
                fw := Round((v - this.min) / (this.max - this.min) * this.w)
                this.relleno.Move(this.x, , fw)
                this.resto.Move(this.x + fw, , this.w - fw)
            }
        }
    }

    ; Botón plano: borde + Text clicable (+ icono de Segoe Fluent/MDL2 si existe la fuente)
    _Boton(grp, x, y, w, h, texto, primario, metodo, icono := 0, arg?) {
        C := SettingsWindow.C
        fondo := primario ? C.oro : C.btn
        color := primario ? C.bg : C.txt
        this._Marco(grp, x, y, w, h, primario ? C.oro : C.btnBorde)
        cb := IsSet(arg) ? this._Cb(metodo, arg) : this._Cb(metodo)
        if (icono && this.iconos != "") {
            t := this._Txt(grp, Format("x{} y{} h{} 0x200", x + 1, y + 1, h - 2), texto, 13, color, fondo, 600)
            tw := this._AnchoTexto(t, texto)
            ix := x + (w - (tw + 21)) // 2
            this._Rect(grp, x + 1, y + 1, ix - x - 1, h - 2, fondo)
            ic := this._Txt(grp, Format("x{} y{} w21 h{} 0x200", ix, y + 1, h - 2), Chr(icono), 12, color, fondo, 400, this.iconos)
            t.Move(ix + 21, , x + w - 1 - (ix + 21))
            ic.OnEvent("Click", cb)
        } else
            t := this._Txt(grp, Format("x{} y{} w{} h{} 0x200 Center", x + 1, y + 1, w - 2, h - 2), texto, 13, color, fondo, 600)
        t.OnEvent("Click", cb)
        return t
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

    ; Parte una ruta en líneas de ancho fijo (fuente monoespaciada), cortando tras "\"
    _PartirRuta(ctrl, ruta, w, maxLineas) {
        cw := Max(1, this._AnchoTexto(ctrl, "0000000000") / 10)
        n := Max(8, Floor(w / cw))
        lineas := []
        while (StrLen(ruta) > n) {
            corte := 0
            Loop n {
                if (SubStr(ruta, A_Index, 1) = "\" && A_Index > n // 2)
                    corte := A_Index
            }
            if !corte
                corte := n
            lineas.Push(SubStr(ruta, 1, corte))
            ruta := SubStr(ruta, corte + 1)
        }
        lineas.Push(ruta)
        if (lineas.Length > maxLineas) {
            resto := lineas.Length - maxLineas + 1
            while (resto-- > 0)
                lineas.RemoveAt(1)
            lineas.InsertAt(1, "…\")
        }
        out := ""
        for l in lineas
            out .= (out = "" ? "" : "`n") l
        return out
    }

    _Recolorear(ctrl, colorTexto := "", fondo := "") {
        if (colorTexto != "")
            ctrl.Opt("c" colorTexto)
        if (fondo != "")
            ctrl.Opt("Background" fondo)
        ctrl.Redraw()
    }

    _Redibujar() {
        ; RDW_INVALIDATE | RDW_ERASE | RDW_ALLCHILDREN | RDW_UPDATENOW
        DllCall("RedrawWindow", "ptr", this.g.Hwnd, "ptr", 0, "ptr", 0, "uint", 0x185)
    }

    static _BarraOscura(hwnd) {
        try {
            if DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "int", 20, "int*", 1, "int", 4)
                DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "int", 19, "int*", 1, "int", 4)
            ; Windows 11: color de la barra de título (#0b0b0d) y del borde (#2c2c30), en BGR
            DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "int", 35, "int*", 0x0D0B0B, "int", 4)
            DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "int", 34, "int*", 0x302C2C, "int", 4)
        }
    }

    static _FuenteIconos() {
        claves := ["HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts",
            "HKCU\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts"]
        for nombre in ["Segoe Fluent Icons", "Segoe MDL2 Assets"]
            for clave in claves
                try {
                    if (RegRead(clave, nombre " (TrueType)") != "")
                        return nombre
                }
        return ""
    }

    ; ================================================================ pestañas ==
    _NombrePestana(p) {
        for n in SettingsWindow.Pestanas
            if (StrLower(StrReplace(n, " ")) = StrLower(StrReplace(p, " ")) || (p = "notas" && n = "Mis notas")
                    || (p = "builds" && n = "Build") || (p = "mas" && n = "Más")
                    || ((p = "hotkeys" || p = "teclas") && n = "Atajos")
                    || ((p = "toasts" || p = "notificaciones") && n = "Avisos"))
                return n
        return "Mis notas"
    }

    _MostrarPestana(p) {
        C := SettingsWindow.C
        if (p != "Atajos")
            this._CancelarCaptura()
        this.pestana := p
        for n, ctrls in this.grupos
            if (n != p)
                for ctl in ctrls
                    ctl.Visible := false
        for ctl in this.grupos[p]
            ctl.Visible := true
        for n, t in this.tabs
            t.Opt("c" (n = p ? C.oro : C.txt3))
        this.tabs[p].GetPos(&tx, , &tw)
        this.subrayado.Move(tx, 38, tw, 2)
        this._Redibujar()
        if (p = "Mis notas")
            try {
                this.edNotas.Focus()
                SendMessage(0xB1, 0, 0, this.edNotas)      ; EM_SETSEL: sin texto seleccionado
            }
    }

    _PestanaSiguiente(d) {
        n := SettingsWindow.Pestanas.Length
        for i, p in SettingsWindow.Pestanas
            if (p = this.pestana) {
                this._MostrarPestana(SettingsWindow.Pestanas[Mod(i - 1 + d + n, n) + 1])
                return
            }
    }

    _GuardarPestana() {
        if (this.pestana = "Mis notas")
            this.SaveNotes()
        else if (this.pestana != "Estado")
            this.SaveConfig()
    }

    _AlCerrar() {
        if this._NotasSucias() {
            r := MsgBox(this._L("msg.cerrarNotas"),
                "Hooded Helper", "YesNoCancel Icon? Owner" this.g.Hwnd)
            if (r = "Cancel")
                return true
            if (r = "Yes" && !this.SaveNotes())
                return true
            if (r = "No")
                this._CargarNotas()
        }
        this.Hide()
        return true
    }

    ; =============================================================== mis notas ==
    _CargarNotas() {
        t := ""
        ruta := this.rutas["misNotas"]
        if (ruta != "" && FileExist(ruta))
            try t := FileRead(ruta, "UTF-8")
        t := StrReplace(t, "`r`n", "`n")
        this.notasGuardadas := t
        this.edNotas.Value := StrReplace(t, "`n", "`r`n")
        this.msgNotas := ""
        this._ValidarAhora()
    }

    _NotasSucias() => this.GetNotesText() != this.notasGuardadas

    _ValidarAhora() {
        C := SettingsWindow.C
        v := SettingsWindow.ValidarNotas(this.GetNotesText())
        n := v["validos"], ign := v["ignoradas"]
        s := this._L(n = 1 ? "notas.valido1" : "notas.validos", n) " · "
            . this._L(ign.Length = 1 ? "notas.ignorada1" : "notas.ignoradas", ign.Length)
        if ign.Length {
            lst := ""
            for i, nl in ign {
                if (i > 4) {
                    lst .= "…"
                    break
                }
                lst .= (lst = "" ? "" : ", ") nl
            }
            s .= " (" this._L(ign.Length = 1 ? "notas.linea" : "notas.lineas", lst) ")"
        }
        if this._NotasSucias()
            suf := " · " this._L("notas.sinGuardar"), col := C.naranja
        else if (this.msgNotas != "")
            suf := " · " this.msgNotas, col := this.msgNotasColor
        else
            suf := "", col := C.txt3
        this.pnStatus.Value := s
        this._Recolorear(this.pnStatus, ign.Length ? C.naranja : C.txt3)
        w := this._AnchoTexto(this.pnStatus, s)
        this.pnStatus.Move(, , w + 2)
        this.pnStatus2.Move(14 + w + 2, , Max(10, 520 - w))
        this.pnStatus2.Value := suf
        this._Recolorear(this.pnStatus2, col)
        this.ultimaValidacion := v
    }

    _MsgNotas(texto, color) {
        this.msgNotas := texto, this.msgNotasColor := color
        this._ValidarAhora()
    }

    _BotonGuardarNotas() => this.SaveNotes()

    _AbrirCarpeta() {
        ruta := this.rutas["misNotas"] != "" ? this.rutas["misNotas"] : this.rutas["configIni"]
        SplitPath(ruta, , &dir)
        if (dir = "")
            dir := A_ScriptDir
        try Run('explorer.exe "' dir '"')
    }

    ; ================================================================= ajustes ==
    _CargarAjustesEnControles() {
        e := this.edit
        this.edRuta.Value := e["general"]["rutaLog"]
        for k, caja in this.ajAtajos
            caja.texto.Value := SettingsWindow.HotkeyTexto(e["atajos"][k])
        this.edOcultar.Value := e["atajos"]["ocultarCon"]
        this._PintarOcultar()
        this._PintarAvisos()
        this._PintarOpacidad()
        this._PintarCasillas()
        this._PintarPosicion()
        this._PintarEscala()
        this._PintarIdioma()
        try this._PintarProgramaUpd()
        this._PintarPersonaje()
        this._PintarAtajoComercio()
        this.edLiga.Value := e["comercio"]["liga"]
        this.edUrl.Value := e["actualizacion"]["url"]
        this._PintarUpdDefecto(true)
        this._CargarBuilds()
        this._ActualizarEstadoLog()
        this.msgAjustes := ""
        this._MarcarAjustes()
    }

    _LeerControlesAjustes() {
        this.edit["general"]["rutaLog"] := Trim(this.edRuta.Value, " `t`"")
        this.edit["comercio"]["liga"] := Trim(this.edLiga.Value, " `t`"")
        this.edit["actualizacion"]["url"] := RTrim(Trim(this.edUrl.Value, " `t`""), "/")
        if this.HasOwnProp("edOcultar")
            this.edit["atajos"]["ocultarCon"] := Trim(this.edOcultar.Value, " `t`",")
    }

    static _NombreDiseno(d) => (StrLower(d) = "checklist") ? SettingsWindow.L("disenoChecklist") : d

    _RutaLogEfectiva(&auto) {
        r := Trim(this.edRuta.Value, " `t`"")
        auto := (r = "")
        return auto ? this.rutas["clientLog"] : r
    }

    _ActualizarEstadoLog() {
        C := SettingsWindow.C
        ruta := this._RutaLogEfectiva(&auto)
        if (ruta != "" && FileExist(ruta) && !InStr(FileExist(ruta), "D")) {
            tam := Round(FileGetSize(ruta) / 1048576, 1)
            mb := Format("{:.1f}", tam)
            mb := I18n.Lang = "en" ? mb : StrReplace(mb, ".", ",")
            txt := (auto ? this._L("aj.logAuto", ruta, mb) : this._L("aj.logExiste", mb))
            ok := true
        } else if (auto) {
            txt := this._L("aj.logNoEncontrado"), ok := false
        } else {
            txt := this._L("aj.logNoExiste"), ok := false
        }
        this.ajLogIcono.Value := ok ? "✓" : "!"
        this._Recolorear(this.ajLogIcono, ok ? C.verde : C.naranja)
        this.ajLog.Value := this._Recortar(this.ajLog, txt, 500)
        this._Recolorear(this.ajLog, ok ? C.verde : C.naranja)
    }

    _BuscarLog() {
        this.g.Opt("+OwnDialogs")
        ruta := this._RutaLogEfectiva(&auto)
        SplitPath(ruta, , &dir)
        f := FileSelect(1, dir != "" ? dir "\Client.txt" : "Client.txt", this._L("aj.selLog"),
            this._L("aj.filtroLog"))
        if (f != "") {
            this.edRuta.Value := f
            this._ActualizarEstadoLog()
            this._MarcarAjustes()
        }
    }

    _DetectarLog() {
        p := ""
        try p := FindClientLog("")
        if (p != "") {
            this.rutas["clientLog"] := p
            this.edRuta.Value := p
            this._ActualizarEstadoLog()
            this._MarcarAjustes()
        } else {
            this.ajLogIcono.Value := "!"
            this._Recolorear(this.ajLogIcono, SettingsWindow.C.naranja)
            this.ajLog.Value := this._L("aj.noDetectado")
            this._Recolorear(this.ajLog, SettingsWindow.C.naranja)
        }
    }

    _CapturarAtajo(k) {
        C := SettingsWindow.C
        this._CancelarCaptura()
        this.capturando := k
        caja := this.ajAtajos[k]
        for m in caja.marco
            this._Recolorear(m, , C.oro)
        caja.texto.Value := this._L("aj.pulsaTeclas")
        this._Recolorear(caja.texto, C.oro)
        ih := InputHook("L0 T10")
        ih.KeyOpt("{All}", "E")
        ih.KeyOpt("{LCtrl}{RCtrl}{LAlt}{RAlt}{LShift}{RShift}{LWin}{RWin}", "-E")
        ih.OnEnd := (ih) => this._FinCaptura(k, ih)
        this.ih := ih
        ih.Start()
    }

    _FinCaptura(k, ih) {
        if (this.capturando != k)
            return
        if (ih.EndReason = "EndKey")
            this.AplicarTecla(k, ih.EndKey, ih.EndMods)
        this._TerminarCaptura()
    }

    ; Traduce una tecla capturada (EndKey/EndMods de InputHook) al atajo k. Pública para pruebas.
    AplicarTecla(k, tecla, mods := "") {
        tecla := GetKeyName(tecla) != "" ? GetKeyName(tecla) : tecla
        if (tecla = "Escape" && mods = "")
            return false
        if ((tecla = "Delete" || tecla = "Backspace") && mods = "")
            hk := ""
        else {
            if (StrLen(tecla) = 1)
                tecla := StrLower(tecla)
            hk := (InStr(mods, "#") ? "#" : "") (InStr(mods, "^") ? "^" : "")
                . (InStr(mods, "!") ? "!" : "") (InStr(mods, "+") ? "+" : "") tecla
        }
        this.edit["atajos"][k] := hk
        this.ajAtajos[k].texto.Value := SettingsWindow.HotkeyTexto(hk)
        this._PintarAtajoComercio()
        this._PintarCasillas()
        this._PintarOpacidad()
        this._PintarPosicion()
        this._MarcarAjustes()
        return true
    }

    _CancelarCaptura() {
        if (this.capturando = "")
            return
        try this.ih.Stop()
        this._TerminarCaptura()
    }

    _TerminarCaptura() {
        C := SettingsWindow.C
        k := this.capturando
        this.capturando := ""
        this.ih := ""
        if (k = "")
            return
        caja := this.ajAtajos[k]
        for m in caja.marco
            this._Recolorear(m, , C.borde)
        caja.texto.Value := SettingsWindow.HotkeyTexto(this.edit["atajos"][k])
        this._Recolorear(caja.texto, C.txt)
    }

    ; ----- deslizadores de opacidad -----
    _SliderPaso(a) {
        clave := a[1], d := a[2]
        s := this.sliders[clave]
        g := this.edit[s.sec]
        v := Max(s.min, Min(s.max, Round((Config._Int(g[s.k], s.min) + d) / s.paso) * s.paso))
        if (v = g[s.k])
            return
        g[s.k] := v
        this._PintarSlider(clave)
        this._PreviewSlider(clave, false)
        this._MarcarAjustes()
    }

    _SliderArrastre(clave) {
        CoordMode("Mouse", "Client")
        s := this.sliders[clave]
        bx := s.barra.x, bw := s.barra.w
        g := this.edit[s.sec]
        Loop {
            MouseGetPos(&mx)
            st := (s.sec = "general") ? 1 : s.paso          ; avisos: a saltos (ancho de 10 en 10)
            v := s.min + Round(Max(0, Min(1, (mx - bx) / bw)) * (s.max - s.min) / st) * st
            v := Max(s.min, Min(s.max, v))
            if (v != g[s.k]) {
                g[s.k] := v
                this._PintarSlider(clave)
                this._PreviewSlider(clave, true)
            }
            if !GetKeyState("LButton", "P")
                break
            Sleep(15)
        }
        this._PreviewSlider(clave, false)
        this._MarcarAjustes()
    }

    ; Aviso en vivo: OnOpacityPreview(panelPct, avisosPct). Al tocar "Atenuado" se
    ; previsualiza el panel atenuado mientras se arrastra (o 1,5 s tras un paso).
    _PreviewSlider(clave, arrastrando) {
        g := this.edit["general"]
        if (this.sliders[clave].sec = "avisos")
            return this._PreviewAvisos(this.edit)
        if (clave = "tamanoLetra") {
            this._PreviewEscala(this.edit)
            this._PintarEscala()
            return
        }
        if (clave = "mascotaAlto")
            return this._PreviewMascota(this.edit)
        if (clave = "opacidadAtenuada") {
            this._Preview(g["opacidadAtenuada"], g["opacidadAvisos"])
            if !arrastrando
                SetTimer(this._previewFin, -1500)
        } else
            this._Preview(g["opacidadPanel"], g["opacidadAvisos"])
    }

    _Preview(panelPct, avisosPct) {
        cb := this.OnOpacityPreview
        try cb(panelPct, avisosPct)
        this.ultimoPreview := [panelPct, avisosPct]
    }

    _PreviewNormal() {
        g := this.edit["general"]
        this._Preview(g["opacidadPanel"], g["opacidadAvisos"])
    }

    _PintarSlider(clave) {
        s := this.sliders[clave]
        v := this.edit[s.sec][s.k]
        s.txt.Value := v s.unidad
        s.barra.Value := v
    }

    _PintarOpacidad() {
        for clave in this.sliders
            this._PintarSlider(clave)
        this.ajSeg.texto.Value := this.edit["general"]["atenuarSeg"] " s"
        a := this.edit["atajos"]
        mas := SettingsWindow.HotkeyTexto(a["masOpaco"]), menos := SettingsWindow.HotkeyTexto(a["menosOpaco"])
        this.ajOpacAyuda.Value := this._L("aj.opacAyuda", mas, menos)
    }

    _SegPaso(d) {
        g := this.edit["general"]
        r := Config.Rangos["atenuarSeg"]
        v := g["atenuarSeg"] + d
        v := (d > 0 && g["atenuarSeg"] < 10) ? 10 : v        ; 5 -> 10 -> 15...
        g["atenuarSeg"] := Max(r[1], Min(r[2], Round(v / 5) * 5))
        this._PintarOpacidad()
        this._MarcarAjustes()
    }

    ; ----- casillas -----
    _ToggleCasilla(clave) {
        r := SettingsWindow._Ref(clave)
        m := this.edit[r[1]]
        m[r[2]] := m[r[2]] ? 0 : 1
        this._PintarCasillas()
        if (clave = "mascota")
            this._PreviewMascota(this.edit)
        this._MarcarAjustes()
    }

    ; "x" -> ["general", "x"]; "seccion.x" -> ["seccion", "x"]
    static _Ref(clave) {
        p := InStr(clave, ".")
        return p ? [SubStr(clave, 1, p - 1), SubStr(clave, p + 1)] : ["general", clave]
    }

    _PintarCasillas() {
        C := SettingsWindow.C
        for clave, caja in this.checks {
            r := SettingsWindow._Ref(clave)
            on := this.edit[r[1]][r[2]]
            caja.texto.Value := on ? "✓" : ""
            this._Recolorear(caja.texto, C.bg, on ? C.oro : C.campo)
            for m in caja.marco
                this._Recolorear(m, , on ? C.oro : C.btnBorde)
        }
        at := this.edit["general"]["atenuar"]
        this._Recolorear(this.ajSegEtq, at ? C.txt3 : C.tenue)
        this._Recolorear(this.ajSegEtq2, at ? C.txt3 : C.tenue)
        this.ajAvisosAyuda.Value := this._L(this.edit["general"]["avisos"] ? "aj.avisosAyuda" : "aj.avisosAyudaOff",
            SettingsWindow.HotkeyTexto(this.edit["atajos"]["avisos"]))
    }

    _PintarPosicion() {
        p := this.edit["posicion"]
        f(x, y) => (x = "" || y = "") ? this._L("aj.automatica") : x ", " y
        this.ajPos.Value := this._L("aj.posPanel", f(p["panelX"], p["panelY"]))
        this.ajPosAyuda.Value := this._L("aj.posAyuda", SettingsWindow.HotkeyTexto(this.edit["atajos"]["interactivo"]))
        if this.HasOwnProp("avPosAyuda")
            this.avPosAyuda.Value := this._L("av.posAyuda", SettingsWindow.HotkeyTexto(this.edit["atajos"]["interactivo"]))
    }

    ; Restablece la posición del panel (la de los avisos se cambia en la pestaña Avisos)
    _ResetPos() {
        for k in ["panelX", "panelY"]
            this.edit["posicion"][k] := ""
        this._PintarPosicion()
        this._MarcarAjustes()
    }

    _ValoresDefecto() {
        this._CancelarCaptura()
        this._LeerControlesAjustes()
        d := SettingsWindow._Completar(Config.Defaults())
        d["posicion"] := Config.Clone(this.edit["posicion"])     ; la posición no se toca
        d["avisos"]["x"] := this.edit["avisos"]["x"], d["avisos"]["y"] := this.edit["avisos"]["y"]
        ; lo de las pestañas Build y Más (y lo interno) tampoco: se cambia allí
        for k in ["rutaLog", "build", "buildAuto", "sonido", "asistenteHecho", "botonRegex", "conWindows",
                "esperarJuego", "cerrarConJuego"]
            d["general"][k] := this.edit["general"][k]
        for sec in ["comercio", "actualizacion", "regex"]
            d[sec] := Config.Clone(this.edit[sec])
        this.edit := d
        this._CargarAjustesEnControles()
        this._PreviewNormal()
        this._PreviewEscala(this.edit)
        this._PreviewMascota(this.edit)
        if (this.ultimoPersonaje != "" && this.ultimoPersonaje != this.edit["general"]["mascotaPersonaje"])
            this._PreviewPersonaje(this.edit["general"]["mascotaPersonaje"])
        if (SettingsWindow._ClaveAvisos(this.edit["avisos"]) != SettingsWindow._ClaveAvisos(this.cfg["avisos"])
                || this.ultimoAvisos != "")
            this._PreviewAvisos(this.edit)
        this._MarcarAjustes()
    }

    ; ----- tamaño (escala) y mascota -----
    _ElegirEscala(v) {
        this.edit["general"]["escala"] := Config.NormEscala(v)
        this._PintarEscala()
        this._PreviewEscala(this.edit)
        this._MarcarAjustes()
    }

    _PintarEscala() {
        C := SettingsWindow.C
        g := this.edit["general"]
        sel := String(Config.NormEscala(g["escala"]))
        for v, seg in this.escalaSeg {
            on := (v = sel)
            this._Recolorear(seg.texto, on ? C.bg : C.txt, on ? C.oro : C.btn)
            for m in seg.marco
                this._Recolorear(m, , on ? C.oro : C.btnBorde)
        }
        this.ajEscalaAyuda.Value := this._L("aj.escalaAyuda", Round(A_ScreenDPI / 96 * 100), Round(Config.Factor(this.edit) * 100))
    }

    ; Aviso en vivo: OnScalePreview(factor) con el factor de cfg (escala × letra)
    _PreviewEscala(cfg) {
        f := Config.Factor(cfg)
        cb := this.OnScalePreview
        try cb(f)
        this.ultimoEscala := f
    }

    ; Aviso en vivo: OnMascotSizePreview(mostrar, altoPx)
    _PreviewMascota(cfg) {
        g := cfg["general"]
        cb := this.OnMascotSizePreview
        try cb(g["mascota"], g["mascotaAlto"])
        this.ultimoMascota := [g["mascota"], g["mascotaAlto"]]
    }

    ; ----- elegir mascota (tarjetas) -----
    _ElegirPersonaje(id) {
        this.edit["general"]["mascotaPersonaje"] := id
        this._PintarPersonaje()
        this._PreviewPersonaje(id)
        this._MarcarAjustes()
    }

    _PreviewPersonaje(id) {
        cb := this.OnMascotPreview
        try cb(id)
        this.ultimoPersonaje := id
    }

    _PintarPersonaje() {
        C := SettingsWindow.C
        sel := this.edit["general"]["mascotaPersonaje"]
        hay := false
        for id, card in this.mascotaCards {
            on := (id = sel), hay := hay || on
            for m in card.marco
                this._Recolorear(m, , on ? C.oro : C.btnBorde)
            this._Recolorear(card.texto, on ? C.oro : C.txt2)
        }
        nombre := sel
        for m in this.mascotas
            if (m["id"] = sel)
                nombre := m["nombre"]
        this.ajMascotaNombre.Value := hay ? "" : this._L("aj.mascotaFalta", nombre)
    }

    ; ----- pestaña Atajos: ocultarCon -----
    _PintarOcultar() {
        C := SettingsWindow.C
        if !this.HasOwnProp("atOcultarEstado")
            return
        t := Trim(this.edOcultar.Value, " `t,")
        mal := SettingsWindow.TeclasOcultarInvalidas(t)
        if (mal != "")
            txt := this._L("at.ocultarMal", mal), col := C.rojo
        else if (t = "")
            txt := this._L("at.ocultarVacio"), col := C.naranja
        else
            txt := this._L("at.ocultarOk", StrReplace(SettingsWindow.NormTeclasOcultar(t), ",", ", ")), col := C.verde
        this.atOcultarEstado.Value := txt
        this._Recolorear(this.atOcultarEstado, col)
    }

    ; ----- pestaña Avisos -----
    _PintarAvisos() {
        C := SettingsWindow.C
        if !this.HasOwnProp("dirSeg")
            return
        av := this.edit["avisos"]
        for v, seg in this.dirSeg {
            on := (v = av["direccion"])
            this._Recolorear(seg.texto, on ? C.bg : C.txt, on ? C.oro : C.btn)
            for m in seg.marco
                this._Recolorear(m, , on ? C.oro : C.btnBorde)
        }
        for clave in ["avisos.ancho", "avisos.maxVisibles", "avisos.duracion", "avisos.duracionImportante"]
            if this.sliders.Has(clave)
                this._PintarSlider(clave)
        for n, spot in this.avSpots {
            on := (n = this.avPreset)
            this._Recolorear(spot.texto, on ? C.bg : C.txt, on ? C.oro : C.btn)
            for m in spot.marco
                this._Recolorear(m, , on ? C.oro : C.btnBorde)
        }
        x := this.cfg["avisos"]["x"], y := this.cfg["avisos"]["y"]
        this.avPosTxt.Value := (x = "" || y = "") ? this._L("av.posAuto") : this._L("av.posXY", x, y)
    }

    ; Vista previa en vivo: OnToastPreview(Map(x, y, ancho, maxVisibles, direccion, duracion, duracionImportante))
    ; con el formato de cfg y la posición guardada (this.cfg)
    _PreviewAvisos(cfg) {
        av := cfg["avisos"]
        c := Map("x", this.cfg["avisos"]["x"], "y", this.cfg["avisos"]["y"])
        for k in ["ancho", "maxVisibles", "direccion", "duracion", "duracionImportante"]
            c[k] := av[k]
        this.ultimoAvisos := SettingsWindow._ClaveAvisos(av)
        this._Llamar("OnToastPreview", c)
        return c
    }

    _ElegirDireccion(v) {
        this.edit["avisos"]["direccion"] := Config.NormDireccion(v)
        this._PintarAvisos()
        this._PreviewAvisos(this.edit)
        this._MarcarAjustes()
    }

    _BotonColocarAvisos() {
        r := this._Llamar("OnPlaceToasts")
        if (!r["ok"] && r["error"] = "")
            this._MsgAjustes(this._L("msg.colocarNo"), SettingsWindow.C.naranja)
        else if !r["ok"]
            this._MsgAjustes(this._L("msg.colocarError", r["error"]), SettingsWindow.C.rojo)
        return r["ok"]
    }

    ; Posición rápida (público para pruebas): manda la dirección que le toca (abajo-derecha apila hacia
    ; arriba; las demás hacia abajo) y llama a OnToastPreset(nombre). El programa guarda x, y; si la
    ; dirección guardada era otra, se guarda al momento solo avisos.direccion.
    PresetAvisos(nombre) => this._PresetAvisos(nombre)

    _PresetAvisos(nombre) {
        dir := (nombre = "abajo-derecha") ? "arriba" : "abajo"
        this.avPreset := nombre
        if (this.edit["avisos"]["direccion"] != dir) {
            this.edit["avisos"]["direccion"] := dir
            this._PreviewAvisos(this.edit)
        }
        this._enPreset := true
        r := this._Llamar("OnToastPreset", nombre)
        this._enPreset := false
        if !r["ok"] {
            this.avPreset := ""
            this._PintarAvisos()
            this._MsgAjustes(r["error"] = "" ? this._L("msg.colocarNo") : this._L("msg.colocarError", r["error"]),
                r["error"] = "" ? SettingsWindow.C.naranja : SettingsWindow.C.rojo)
            return false
        }
        if (this.cfg["avisos"]["direccion"] != dir) {
            this._GuardarClave("avisos", "direccion", dir)
            if (SettingsWindow._ClaveAvisos(this.edit["avisos"]) != SettingsWindow._ClaveAvisos(this.cfg["avisos"]))
                this._PreviewAvisos(this.edit)       ; el programa aplicó lo guardado: volver a lo que se edita
        }
        this._PintarAvisos()
        this._MarcarAjustes()
        return true
    }

    ; Guarda al momento solo sec.k = v (lo demás sigue pendiente) y llama a OnConfigSave(cfg)
    _GuardarClave(sec, k, v) {
        nuevo := Config.Clone(this.cfg)
        nuevo[sec][k] := v
        nuevo := SettingsWindow._Completar(Config.Normalize(nuevo))
        if (this.rutas["configIni"] != "" && !Config.Save(this.rutas["configIni"], nuevo))
            return false
        this.cfg := nuevo
        this.edit[sec][k] := nuevo[sec][k]
        if (sec = "avisos")
            this.ultimoAvisos := SettingsWindow._ClaveAvisos(nuevo["avisos"])
        cbs := this.OnConfigSave
        try cbs(Config.Clone(nuevo))
        return true
    }

    _PintarAtajoComercio() {
        this.mrAtajo.Value := this._L("mas.atajo", SettingsWindow.HotkeyTexto(this.edit["atajos"]["comercio"]))
    }

    ; ----- botones de la pestaña Más y de Build -----
    ; Llama al callback nombre (propiedad) sin "this". Devuelve Map(ok, valor, error):
    ; ok = false si no está asignado (error = "") o si lanzó una excepción (error = mensaje).
    _Llamar(nombre, args*) {
        cb := this.HasOwnProp(nombre) ? this.%nombre% : ""
        if !HasMethod(cb)
            return Map("ok", false, "valor", "", "error", "")
        try {
            v := cb(args*)
            return Map("ok", true, "valor", IsSet(v) ? v : "", "error", "")
        } catch as e
            return Map("ok", false, "valor", "", "error", e.Message != "" ? e.Message : Type(e))
    }

    ; Abre la página del proyecto en el navegador (Config.UrlProyecto)
    AbrirProyecto() {
        try Run(Config.UrlProyecto)
        catch
            return false
        return true
    }

    _BotonActualizar() {
        this._LeerControlesAjustes()
        u := this.edit["actualizacion"]
        if (u["url"] = "") {
            this.SetUpdateStatus(this._L("upd.desactivadas"), "aviso")
            return false
        }
        ; la URL y la casilla se guardan antes (solo esa sección) para que el programa use las nuevas
        if (u["url"] != this.cfg["actualizacion"]["url"] || u["auto"] != this.cfg["actualizacion"]["auto"])
            if !this._GuardarSeccion("actualizacion") {
                this.SetUpdateStatus(this._L("msg.noIni"), "error")
                return false
            }
        this.SetUpdateStatus(this._L("upd.buscando"))
        r := this._Llamar("OnCheckUpdates")
        if (!r["ok"] && r["error"] = "")
            this.SetUpdateStatus(this._L("upd.noDisponible"), "aviso")
        else if !r["ok"]
            this.SetUpdateStatus(this._L("upd.error", r["error"]), "error")
        else if (this.mrUpd.Value = this._L("upd.buscando"))
            this.SetUpdateStatus(this._L("upd.lanzada", FormatTime(, "HH:mm")))
        return r["ok"]
    }

    _UrlCambiada() {
        this._PintarUpdDefecto(true)
        this._MarcarAjustes()
    }

    ; Texto por defecto del estado de actualizaciones (sin URL / sin comprobar). forzar = al cargar ajustes
    _PintarUpdDefecto(forzar := false) {
        if !this.HasOwnProp("mrUpd")
            return
        actual := this.mrUpd.Value
        if (!forzar && actual != "" && !InStr(actual, this._L("upd.marcaDesactivadas")) && actual != this._L("upd.sinComprobar"))
            return
        vacia := (Trim(this.edUrl.Value) = "")
        this.SetUpdateStatus(vacia ? this._L("upd.sinUrl") : this._L("upd.sinComprobar"), vacia ? SettingsWindow.C.tenue : "")
    }

    _BotonDiagnostico() {
        this.SetDiagStatus(this._L("diag.creando"))
        r := this._Llamar("OnDiagnostico")
        if (!r["ok"] && r["error"] = "")
            this.SetDiagStatus(this._L("diag.noDisponible"), "aviso")
        else if !r["ok"]
            this.SetDiagStatus(this._L("diag.error", r["error"]), "error")
        else if (Type(r["valor"]) = "String" && r["valor"] != "") {
            SplitPath(r["valor"], &nombre)
            this.SetDiagStatus(this._L("diag.creado", nombre), "ok")
        } else if (this.mrDiag.Value = this._L("diag.creando"))
            this.SetDiagStatus("")
        return r["ok"]
    }

    _BotonAsistente() {
        r := this._Llamar("OnWizard")
        if (!r["ok"] && r["error"] = "")
            this._MsgAjustes(this._L("msg.asistenteNo"), SettingsWindow.C.naranja)
        else if !r["ok"]
            this._MsgAjustes(this._L("msg.asistenteError", r["error"]), SettingsWindow.C.rojo)
        return r["ok"]
    }

    _BotonImportar() {
        r := this._Llamar("OnImportBuild")
        if (!r["ok"] && r["error"] = "")
            this._MsgAjustes(this._L("msg.importarNo"), SettingsWindow.C.naranja)
        else if !r["ok"]
            this._MsgAjustes(this._L("msg.importarError", r["error"]), SettingsWindow.C.rojo)
        return r["ok"]
    }

    _AjustesSucios() {
        this._LeerControlesAjustes()
        return SettingsWindow._Serializar(Config.Normalize(Config.Clone(this.edit)))
            != SettingsWindow._Serializar(this.cfg)
    }

    static _Serializar(cfg) {
        s := ""
        for sec, m in cfg
            for k, v in m
                s .= sec "." k "=" v "`n"
        return s
    }

    _MarcarAjustes() {
        C := SettingsWindow.C
        if this._AjustesSucios()
            this.msgAjustes := "", txt := this._L("msg.sinGuardar"), col := C.naranja
        else if (this.msgAjustes != "")
            txt := this.msgAjustes, col := this.msgAjustesColor
        else
            txt := this._L("msg.sinCambios"), col := C.txt3
        this._PieAjustes(txt, col)
    }

    _MsgAjustes(texto, color) {
        this.msgAjustes := texto, this.msgAjustesColor := color
        this._PieAjustes(texto, color)
    }

    ; El pie de Ajustes y el de Build muestran el mismo estado (comparten "Guardar ajustes")
    _PieAjustes(txt, col) {
        for ctl in [this.ajStatus, this.HasOwnProp("bdStatus") ? this.bdStatus : "",
                this.HasOwnProp("mrStatus") ? this.mrStatus : "", this.HasOwnProp("rxStatus") ? this.rxStatus : "",
                this.HasOwnProp("atStatus") ? this.atStatus : "", this.HasOwnProp("avStatus") ? this.avStatus : ""]
            if IsObject(ctl) {
                ctl.Value := txt
                this._Recolorear(ctl, col)
            }
    }

    _BotonGuardarAjustes() => this.SaveConfig()

    ; =================================================================== build ==
    ; Rellena el desplegable con "(ninguna)" + this.builds y selecciona edit.general.build
    _CargarBuilds() {
        if !this.HasOwnProp("ddBuild")
            return
        sel := this.edit["general"]["build"]
        this.ddItems := []
        nombres := [this._L("bd.ninguna")]
        idx := 1
        for b in this.builds {
            this.ddItems.Push(b)
            nombres.Push(this._EtiquetaBuild(b))
            if (sel != "" && StrLower(b["archivo"]) = StrLower(sel))
                idx := this.ddItems.Length + 1
        }
        if (sel != "" && idx = 1) {
            ; elegida en config.ini pero el archivo no está: se muestra para no perderla al guardar
            falta := Map("archivo", sel, "ruta", "", "nombre", sel, "clase", "", "ascendencia", "",
                "version", "", "autor", "", "fuente", "", "idioma", "", "valido", false, "error", "", "falta", true)
            this.ddItems.Push(falta)
            nombres.Push(this._L("bd.noEncontrada", sel))
            idx := this.ddItems.Length + 1
        }
        this.ddBuild.Delete()
        this.ddBuild.Add(nombres)
        this.ddBuild.Value := idx
        this._PintarBuild()
        this._PintarBuildActiva()
    }

    ; Build seleccionada en el desplegable (Map) o "" si "(ninguna)"
    _BuildElegida() {
        i := this.ddBuild.Value
        return (i >= 2 && i - 1 <= this.ddItems.Length) ? this.ddItems[i - 1] : ""
    }

    _ElegirBuild() {
        b := this._BuildElegida()
        this.edit["general"]["build"] := IsObject(b) ? b["archivo"] : ""
        this._PintarBuild()
        this._MarcarAjustes()
    }

    ; Elige por nombre de archivo ("" = ninguna) como si se hiciera en el desplegable. Pública para pruebas.
    SelectBuild(archivo) {
        this.edit["general"]["build"] := Config.NormBuild(archivo)
        this._CargarBuilds()
        this._MarcarAjustes()
        return this.ddBuild.Text
    }

    ; Texto del desplegable: "Nombre · Monk/Invoker · v0.5" (+ " (no válida)")
    _EtiquetaBuild(b) {
        t := ""
        try t := BuildData.Etiqueta(b)
        if (t = "")
            t := b["nombre"] != "" ? b["nombre"] : b["archivo"]
        if (b.Has("valido") && !b["valido"])
            t .= " " this._L("bd.noValidaCorto")
        return t
    }

    ; Resumen "3 tramos · 12 gemas · 8 bases · 5 pasivas" de una build válida (en caché por fecha)
    _ResumenBuild(b) {
        ruta := b["ruta"]
        fecha := ""
        try fecha := FileGetTime(ruta, "M")
        if (this.bdResumenCache.Has(ruta) && this.bdResumenCache[ruta][1] = fecha)
            return this.bdResumenCache[ruta][2]
        txt := ""
        try {
            v := BuildData.Validate(FileRead(ruta, "UTF-8"))
            r := v["resumen"]
            for k in ["tramos", "gemas", "bases", "pasivas"]
                if (r.Has(k) && r[k] != "")
                    txt .= (txt = "" ? "" : " · ") this._L(r[k] = 1 ? "bd.n1." k : "bd.n." k, r[k])
        }
        this.bdResumenCache[ruta] := [fecha, txt]
        return txt
    }

    _PintarBuild() {
        C := SettingsWindow.C
        b := this._BuildElegida()
        this.bdFuenteEtq.Value := "", this.bdFuente.Value := ""
        this.bdValido.Value := "", this.bdValidoIcono.Value := ""
        if !IsObject(b) {
            this.bdNombre.Value := this._L("bd.sinBuild")
            this.bdClase.Value := this._L("bd.soloNotas")
            this.bdAutor.Value := this.builds.Length
                ? (this.builds.Length = 1 ? this._L("bd.hay1") : this._L("bd.hayN", this.builds.Length))
                : this._L("bd.vacia")
            this.bdArchivo.Value := this._Recortar(this.bdArchivo, this.rutas["carpetaBuilds"] "\", 490)
            this._Recolorear(this.bdNombre, C.txt2)
            return
        }
        this._Recolorear(this.bdNombre, b.Has("falta") ? C.naranja : C.txt)
        this.bdNombre.Value := this._Recortar(this.bdNombre, b["nombre"], 490)
        if b.Has("falta") {
            this.bdClase.Value := this._L("bd.noExiste", b["archivo"])
            this.bdAutor.Value := "", this.bdArchivo.Value := ""
            return
        }
        partes := []
        if (b["clase"] != "")
            partes.Push(this._L("bd.clase", b["clase"]))
        if (b["ascendencia"] != "")
            partes.Push(this._L("bd.ascendencia", b["ascendencia"]))
        s := ""
        for p in partes
            s .= (s = "" ? "" : " · ") p
        this.bdClase.Value := s != "" ? s : this._L("bd.sinClaseCab")
        a := this._L("bd.autor", b["autor"] != "" ? b["autor"] : "—")
            . " · " this._L("bd.version", b["version"] != "" ? b["version"] : "—")
        this.bdAutor.Value := this._Recortar(this.bdAutor, a, 490)
        this.bdFuenteEtq.Value := this._L("bd.fuenteEtq")
        this.bdFuenteEtq.Move(, , this._AnchoTexto(this.bdFuenteEtq, this.bdFuenteEtq.Value) + 6)
        this.bdFuenteEtq.GetPos(&fx, , &fw)
        wf := 28 + 490 - (fx + fw)                  ; hasta el borde derecho del texto de la ficha
        this.bdFuente.Move(fx + fw, , wf)
        enlace := RegExMatch(b["fuente"], "i)^https?://\S+$")
        this.bdFuente.Value := b["fuente"] != "" ? this._Recortar(this.bdFuente, b["fuente"], wf - 12) : "—"
        this._Recolorear(this.bdFuente, enlace ? C.oro : C.txt3)
        this.bdArchivo.Value := this._Recortar(this.bdArchivo, "builds\" b["archivo"], 490)
        if b["valido"] {
            res := this._ResumenBuild(b)
            this.bdValidoIcono.Value := "✓", this.bdValido.Value := this._L("bd.valida") (res != "" ? " · " res : "")
            col := C.verde
        } else {
            err := Trim(StrReplace(b["error"], "`r"), " `t`n")
            this.bdValidoIcono.Value := "✗"
            this.bdValido.Value := this._L("bd.noValida") (err != "" ? "`n" err : "")
            col := C.rojo
        }
        this._Recolorear(this.bdValido, col)
        this._Recolorear(this.bdValidoIcono, col)
    }

    _PintarBuildActiva() {
        C := SettingsWindow.C
        if !this.HasOwnProp("bdActiva")
            return
        a := this.buildActiva
        if (a = "") {
            txt := this.edit["general"]["buildAuto"] && this.edit["general"]["build"] = ""
                ? this._L("bd.ningunaAuto")
                : this._L("bd.ningunaActiva")
            col := C.tenue
        } else {
            nombre := a
            for b in this.builds
                if (StrLower(b["archivo"]) = StrLower(a))
                    nombre := b["nombre"]
            txt := this._L(this.buildActivaAuto ? "bd.activaAuto" : "bd.activaAhora", nombre)
            col := C.verde
        }
        this.bdActiva.Value := this._Recortar(this.bdActiva, txt, 500)
        this._Recolorear(this.bdActiva, col)
        this._Recolorear(this.bdActivaIcono, col)
    }

    ; Abre la fuente de la build elegida en el navegador si es una URL http(s). Pública para pruebas:
    ; devuelve la URL abierta o "".
    AbrirFuenteBuild(abrir := true) {
        b := this._BuildElegida()
        if !IsObject(b) || !RegExMatch(b["fuente"], "i)^https?://\S+$")
            return ""
        if abrir
            try Run(b["fuente"])
        return b["fuente"]
    }

    _AbrirCarpetaBuilds() {
        dir := this.rutas["carpetaBuilds"]
        try DirCreate(dir)
        try Run('explorer.exe "' dir '"')
    }

    ; "Vista previa": OnPreviewBuild(ruta del .json elegido)
    _BotonVistaPrevia() {
        b := this._BuildElegida()
        if !IsObject(b) || b.Has("falta") || b["ruta"] = "" {
            this._MsgAjustes(this._L("msg.vistaPreviaElige"), SettingsWindow.C.naranja)
            return false
        }
        r := this._Llamar("OnPreviewBuild", b["ruta"])
        if (!r["ok"] && r["error"] = "")
            this._MsgAjustes(this._L("msg.vistaPreviaNo"), SettingsWindow.C.naranja)
        else if !r["ok"]
            this._MsgAjustes(this._L("msg.vistaPreviaError", r["error"]), SettingsWindow.C.rojo)
        return r["ok"]
    }

    ; Guía para crear una build en el idioma de la interfaz (builds\COMO_CREAR_UNA_BUILD.md o
    ; builds\HOW_TO_CREATE_A_BUILD.md; si falta, la otra). Devuelve la ruta abierta o "" (y lo indica en el pie).
    RutaGuiaBuilds() {
        dir := this.rutas["carpetaBuilds"]
        orden := I18n.Lang = "en" ? ["HOW_TO_CREATE_A_BUILD.md", "COMO_CREAR_UNA_BUILD.md"]
            : ["COMO_CREAR_UNA_BUILD.md", "HOW_TO_CREATE_A_BUILD.md"]
        for f in orden
            if FileExist(dir "\" f)
                return dir "\" f
        return ""
    }

    AbrirGuiaBuilds(abrir := true) {
        f := this.RutaGuiaBuilds()
        if (f = "") {
            this._MsgAjustes(this._L("bd.sinGuia", I18n.Lang = "en" ? "HOW_TO_CREATE_A_BUILD.md" : "COMO_CREAR_UNA_BUILD.md"),
                SettingsWindow.C.naranja)
            return ""
        }
        if abrir {
            try Run('"' f '"')
            catch {
                try Run('notepad.exe "' f '"')
            }
        }
        return f
    }

    ; =================================================================== regex ==
    ; Vuelve a leer data\regex.txt y repinta la lista (conserva la selección si sigue existiendo)
    RefreshRegex() {
        this.rxPresets := Config.LeerPresetsRegex(this.rutas["regexPresets"])
        this._RxCargar()
    }

    ; Filas: presets de serie (origen "serie") + [regex] del usuario (origen "tuya")
    _RxCargar(selNombre := "", selOrigen := "") {
        if !this.HasOwnProp("rxSlots")
            return
        if (selNombre = "" && this.rxSel && this.rxSel <= this.rxFilas.Length)
            selNombre := this.rxFilas[this.rxSel]["nombre"], selOrigen := this.rxFilas[this.rxSel]["origen"]
        filas := []
        for p in this.rxPresets
            filas.Push(Map("nombre", p["nombre"], "regex", p["regex"], "nivel", p["nivel"], "origen", "serie"))
        for k, v in this.edit["regex"]
            filas.Push(Map("nombre", k, "regex", v, "nivel", "", "origen", "tuya"))
        this.rxFilas := filas
        this.rxSel := 0
        for i, f in filas
            if (selNombre != "" && f["nombre"] = selNombre && f["origen"] = selOrigen)
                this.rxSel := i
        this.rxOff := Max(0, Min(this.rxOff, filas.Length - this.rxNumSlots))
        this._RxPintar()
    }

    _RxPintar() {
        C := SettingsWindow.C
        n := this.rxFilas.Length
        Loop this.rxNumSlots {
            slot := A_Index
            i := this.rxOff + slot
            celdas := this.rxSlots[slot]
            if (i > n) {
                for j, t in celdas {
                    t.Value := (n = 0 && slot = 1 && j = 2) ? this._L("rx.vacia") : ""
                    this._Recolorear(t, C.tenue, C.bg)
                }
                continue
            }
            f := this.rxFilas[i]
            sel := (i = this.rxSel)
            bg := sel ? "3a2f1a" : C.campo
            tuya := (f["origen"] = "tuya")
            vals := ["", this._Recortar(celdas[2], f["nombre"], 200), f["nivel"] != "" ? f["nivel"] : "—",
                this._Recortar(celdas[4], f["regex"], 440), this._L(tuya ? "rx.tuya" : "rx.serie"), "", this._L("copiar")]
            cols := [C.txt, sel ? "f2d9a8" : C.txt, C.txt3, tuya ? C.lila : C.txt2, tuya ? C.lila : C.tenue, C.txt, C.oro]
            for j, t in celdas {
                t.Value := vals[j]
                this._Recolorear(t, cols[j], j = 7 ? C.btn : (j = 6 ? C.bg : bg))
            }
        }
        this.rxPagina.Value := n = 0 ? "" : (n <= this.rxNumSlots ? this._L(n = 1 ? "rx.n1" : "rx.n", n)
            : this._L("rx.pagina", this.rxOff + 1, Min(n, this.rxOff + this.rxNumSlots), n))
    }

    _RxDesplazar(d) {
        this.rxOff := Max(0, Min(this.rxOff + d, this.rxFilas.Length - this.rxNumSlots))
        this._RxPintar()
    }

    _RxRueda(wParam, lParam, msg, hwnd) {
        if (this.pestana != "Regex" || !this.HasOwnProp("g") || !WinActive("ahk_id " this.g.Hwnd))
            return
        delta := (wParam >> 16) & 0xFFFF
        delta := delta >= 0x8000 ? delta - 0x10000 : delta
        this._RxDesplazar(delta > 0 ? -3 : 3)
        return 0
    }

    _RxClicSlot(slot) => this.RxSeleccionar(this.rxOff + slot)

    ; Selecciona la fila i (1 = primera) y la carga en el editor. Pública para pruebas.
    RxSeleccionar(i) {
        if (i < 1 || i > this.rxFilas.Length)
            return false
        this.rxSel := i
        f := this.rxFilas[i]
        this.edRxNombre.Value := f["nombre"]
        this.edRxExpr.Value := f["regex"]
        this._RxPintar()
        this._RxMsg(f["origen"] = "tuya" ? "" : this._L("rx.esSerie"))
        return true
    }

    _RxCopiarSlot(slot) => this.RxCopiar(this.rxOff + slot)

    ; Copia la expresión de la fila i al portapapeles. Pública para pruebas.
    RxCopiar(i) {
        if (i < 1 || i > this.rxFilas.Length)
            return false
        f := this.rxFilas[i]
        A_Clipboard := f["regex"]
        ToolTip(this._L("rx.copiado"))
        SetTimer(() => ToolTip(), -1200)
        this._RxMsg(this._L("rx.copiadoMsg", f["nombre"]), SettingsWindow.C.verde)
        return true
    }

    _RxMsg(t, color := "") {
        this.rxMsg.Value := this._Recortar(this.rxMsg, t, 500)
        this._Recolorear(this.rxMsg, color != "" ? color : SettingsWindow.C.txt3)
    }

    ; Nombre ya usado por otra expresión tuya (sin distinguir mayúsculas, como el .ini); "" si no
    _RxNombreUsado(nombre, salvo := "") {
        for k in this.edit["regex"]
            if (k = nombre && k != salvo)
                return k
        return ""
    }

    _RxLeerEditor(&nombre, &expr) {
        nombre := Trim(this.edRxNombre.Value), expr := Trim(StrReplace(StrReplace(this.edRxExpr.Value, "`r"), "`n", " "))
        if !Config.NombreRegexValido(nombre) {
            this._RxMsg(nombre = "" ? this._L("rx.faltaNombre") : this._L("rx.nombreMal"), SettingsWindow.C.rojo)
            return false
        }
        if (expr = "") {
            this._RxMsg(this._L("rx.faltaExpr"), SettingsWindow.C.rojo)
            return false
        }
        return true
    }

    _RxAnadir() {
        if !this._RxLeerEditor(&nombre, &expr)
            return false
        if (this._RxNombreUsado(nombre) != "") {
            this._RxMsg(this._L("rx.repetida", nombre), SettingsWindow.C.rojo)
            return false
        }
        this.edit["regex"][nombre] := expr
        return this._RxGuardar(nombre, this._L("rx.anadida", nombre))
    }

    _RxEditar() {
        if !this.rxSel || this.rxFilas[this.rxSel]["origen"] != "tuya" {
            this._RxMsg(this._L("rx.eligeEditar"), SettingsWindow.C.naranja)
            return false
        }
        viejo := this.rxFilas[this.rxSel]["nombre"]
        if !this._RxLeerEditor(&nombre, &expr)
            return false
        if (this._RxNombreUsado(nombre, viejo) != "") {
            this._RxMsg(this._L("rx.otra", nombre), SettingsWindow.C.rojo)
            return false
        }
        this.edit["regex"].Delete(viejo)
        this.edit["regex"][nombre] := expr
        return this._RxGuardar(nombre, this._L("rx.guardada", nombre))
    }

    _RxBorrar() {
        if !this.rxSel || this.rxFilas[this.rxSel]["origen"] != "tuya" {
            this._RxMsg(this._L("rx.eligeBorrar"), SettingsWindow.C.naranja)
            return false
        }
        nombre := this.rxFilas[this.rxSel]["nombre"]
        this.edit["regex"].Delete(nombre)
        this.rxSel := 0
        return this._RxGuardar("", this._L("rx.borrada", nombre))
    }

    ; Guarda al momento solo [regex] y avisa: OnConfigSave(cfg) y OnRegexChanged()
    _RxGuardar(selNombre, msg) {
        if !this._GuardarSeccion("regex") {
            this._RxMsg(this._L("msg.noIni"), SettingsWindow.C.rojo)
            this._RxCargar()
            return false
        }
        this._RxCargar(selNombre, "tuya")
        if (selNombre != "")
            for i, f in this.rxFilas
                if (f["origen"] = "tuya" && f["nombre"] = selNombre) {
                    if (i <= this.rxOff || i > this.rxOff + this.rxNumSlots)
                        this.rxOff := Max(0, Min(i - 1, this.rxFilas.Length - this.rxNumSlots))
                    this._RxPintar()
                }
        r := this._Llamar("OnRegexChanged")
        if (!r["ok"] && r["error"] != "")
            msg .= " " this._L("rx.noRecarga", r["error"])
        this._RxMsg(msg, r["ok"] || r["error"] = "" ? SettingsWindow.C.verde : SettingsWindow.C.naranja)
        return true
    }

    ; Guarda en config.ini solo la sección sec de lo que se está editando (lo demás sigue pendiente)
    ; y llama a OnConfigSave(cfg). Devuelve true/false.
    _GuardarSeccion(sec) {
        nuevo := Config.Clone(this.cfg)
        nuevo[sec] := Config.Clone(this.edit[sec])
        nuevo := Config.Normalize(nuevo)
        if (this.rutas["configIni"] != "" && !Config.Save(this.rutas["configIni"], nuevo))
            return false
        this.cfg := nuevo
        this.edit[sec] := Config.Clone(nuevo[sec])
        cbs := this.OnConfigSave
        try cbs(Config.Clone(nuevo))
        this._MarcarAjustes()
        return true
    }

    ; ----- versión nueva del programa: [actualizacion] programa = auto | avisar | no -----
    _ElegirProgramaUpd(v) {
        this.edit["actualizacion"]["programa"] := Config.NormProgramaUpd(v)
        this._PintarProgramaUpd()
        this._MarcarAjustes()
    }

    _PintarProgramaUpd() {
        C := SettingsWindow.C
        sel := Config.NormProgramaUpd(this.edit["actualizacion"].Has("programa") ? this.edit["actualizacion"]["programa"] : "")
        for v, seg in this.progSeg {
            on := (v = sel)
            this._Recolorear(seg.texto, on ? C.bg : C.txt, on ? C.oro : C.btn)
            for m in seg.marco
                this._Recolorear(m, , on ? C.oro : C.btnBorde)
        }
    }

    ; ----- idioma -----
    _ElegirIdioma(v) {
        this.edit["general"]["idioma"] := v
        this._PintarIdioma()
        this._MarcarAjustes()
    }

    _PintarIdioma() {
        C := SettingsWindow.C
        sel := this.edit["general"]["idioma"]
        for v, seg in this.idiomaSeg {
            on := (v = sel)
            this._Recolorear(seg.texto, on ? C.bg : C.txt, on ? C.oro : C.btn)
            for m in seg.marco
                this._Recolorear(m, , on ? C.oro : C.btnBorde)
        }
        this.ajIdiomaAyuda.Value := this._L("aj.idiomaAyuda",
            this._L(Config.Idioma(Map("general", Map("idioma", "auto"))) = "es" ? "aj.espanol" : "aj.ingles"))
    }

    ; ================================================================= resumen ==
    _ActualizarResumen() {
        C := SettingsWindow.C
        cfg := this.cfg
        ruta := cfg["general"]["rutaLog"] != "" ? cfg["general"]["rutaLog"] : this.rutas["clientLog"]
        ok := (ruta != "" && FileExist(ruta) && !InStr(FileExist(ruta), "D"))
        this.rsIcono.Value := ok ? "✓" : "!"
        this._Recolorear(this.rsIcono, ok ? C.verde : C.naranja)
        this.rsLog.Value := this._L(ok ? "rs.leyendo" : (ruta = "" ? "rs.noEncontrado" : "rs.noExiste"))
        this._Recolorear(this.rsLog, ok ? C.verde : C.naranja)
        this.rsRuta.Value := ruta = "" ? this._L("rs.configura") : this._PartirRuta(this.rsRuta, ruta, 172, 4)
        for k, caja in this.rsAtajos
            caja.texto.Value := SettingsWindow.HotkeyTexto(cfg["atajos"][k])
        this.rsOpac.texto.Value := cfg["general"]["opacidadPanel"]
        this.rsBarra.Value := cfg["general"]["opacidadPanel"]
        this.rsDiseno.texto.Value := SettingsWindow._NombreDiseno(cfg["general"]["diseño"])
    }

    _CopiarEstado() {
        A_Clipboard := this.edEstado.Value
        this.txEstadoHora.Value := this._L("est.copiado")
    }
}
