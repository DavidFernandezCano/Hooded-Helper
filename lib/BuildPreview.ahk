#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\Json.ahk
#Include %A_LineFile%\..\BuildData.ahk
#Include %A_LineFile%\..\I18n.ahk
; =============================================================================
; BuildPreview.ahk — vista previa de una build JSON antes de importarla (o para consultarla)
;
;   pv := BuildPreview()
;   pv.OnAccept := (info) => ...     ; botón Importar: info = Map(ruta, texto, nombre, archivo, valido,
;                                    ;   errores, avisos)  (ruta "" si se abrió con texto)
;   pv.OnCancel := () => ...         ; Cancelar / Cerrar / Esc / la X
;   pv.Show(fuente, opts := "")      ; fuente: ruta de un .json | instancia de BuildData (usa su .ruta)
;                                    ;   | texto JSON ya limpio. Devuelve true si se pudo leer.
;     opts (Map, todo opcional):
;       "soloVer"  true  -> solo botón "Cerrar" (consultar una build ya instalada, p. ej. desde Ajustes)
;       "aceptar"  texto del botón principal (por defecto "Importar")
;       "nota"     texto del pie (p. ej. "Se guardará como builds\X.json")
;       "archivo"  nombre a enseñar en la barra (por defecto el del archivo)
;       "owner"    hwnd de la ventana dueña (la vista queda encima de ella)
;   pv.Hide(), pv.IsVisible(), pv.Accept(), pv.Cancel()
;   pv.GoTo(i)        lleva el detalle a la sección i de la lista de la izquierda (pv.secciones[i])
;   pv.secciones      Array de Map(id ("validacion" | "tramo" | "equipo"), titulo, detalle, pos (carácter))
;   pv.plano          texto plano del detalle (lo mismo que se ve, sin formato; para pruebas)
;   pv.validacion     Map de BuildData.Validate (ok, errores, avisos, resumen)
;
; Contenido: cabecera (nombre, clase, ascendencia, versión del juego, autor, fuente, resumen, cuentas,
; estado de la validación); izquierda, lista de secciones (validación, un tramo por fila, equipo final);
; derecha, el detalle completo desplazable (RichEdit de solo lectura): por tramo gemas (principal +
; soportes, desde_nivel, nota), bases (hueco, base, ilvl, nivel pj, stats con bpanel.stat.<alias> si
; existe, nota), pasivas clave, consejos (tipo + texto); y el equipo final.
; Con errores de validación el botón Importar queda atenuado (y Accept() no hace nada).
; Textos: I18n.T("bpreview.*") (lang\es_buildpreview.ini / lang\en_buildpreview.ini).
; Estilo: el de SettingsWindow / Wizard (tema oscuro, botones planos, Segoe UI).
; =============================================================================

class BuildPreview {
    static C := {bg: "101012", barra: "16161a", campo: "0b0b0d", borde: "2c2c30", btn: "1c1c20",
        btnBorde: "3a3a40", txt: "e8e6e3", txt2: "b8b4ad", txt3: "a9a59e", tenue: "8f8a83",
        oro: "e0b56a", verde: "7cc47f", naranja: "f0a35e", rojo: "ff7a6b", azul: "9fb4c8", lila: "c9a8ff",
        sel: "3a2f1a", selTxt: "f2d9a8", chip: "26262c"}
    static W := 980
    static H := 660
    static FILAS := 8                 ; filas visibles en la lista de secciones

    __New() {
        this.OnAccept := (*) => 0
        this.OnCancel := (*) => 0
        this.secciones := []
        this.plano := ""
        this.validacion := ""
        this.info := Map()
        this.opts := Map()
        this.selSec := 0
        this.scroll := 0
        this.mostrada := false
        this.cerrando := false
        this.iconos := BuildPreview._FuenteIconos()
        this._Construir()
    }

    ; ============================================================ API pública ==
    Show(fuente, opts := "") {
        this.opts := (opts is Map) ? opts : Map()
        this.cerrando := false
        ok := this._Cargar(fuente)
        this._PintarCabecera()
        this._PintarDetalle()
        this.scroll := 0, this.selSec := 0
        this._PintarSecciones()
        this._PintarPie()
        if this.opts.Has("owner") && this.opts["owner"]
            try this.g.Opt("+Owner" this.opts["owner"])
        if !this.mostrada {
            this.g.Show("w" BuildPreview.W " h" BuildPreview.H " Center")
            this.mostrada := true
        } else
            this.g.Show()
        this._Arriba()
        this._Redibujar()
        return ok
    }

    Hide() => this.g.Hide()
    IsVisible() => DllCall("IsWindowVisible", "ptr", this.g.Hwnd)

    ; Importar (solo si la build es válida y no es solo para ver)
    Accept() {
        if (this.SoloVer() || !this.info["valido"])
            return false
        this.cerrando := true
        this.g.Hide()
        cb := this.OnAccept
        cb(this.info)
        return true
    }

    Cancel() {
        if !this.IsVisible() && this.cerrando
            return
        this.cerrando := true
        this.g.Hide()
        cb := this.OnCancel
        cb()
    }

    SoloVer() => this.opts.Has("soloVer") && this.opts["soloVer"]

    GoTo(i) {
        if (i < 1 || i > this.secciones.Length)
            return false
        this.selSec := i
        if (i <= this.scroll)
            this.scroll := i - 1
        else if (i > this.scroll + BuildPreview.FILAS)
            this.scroll := i - BuildPreview.FILAS
        this._PintarSecciones()
        this._IrAPos(this.secciones[i]["pos"])
        return true
    }

    ; línea (0-based) del detalle que se ve arriba del todo / línea de una sección (para pruebas)
    PrimeraLinea() => SendMessage(0xCE, 0, 0, this.re)
    LineaDe(i) => SendMessage(0x436, 0, this.secciones[i]["pos"], this.re)

    ; ================================================================= carga ==
    _Cargar(fuente) {
        this.info := Map("ruta", "", "texto", "", "nombre", "", "archivo", "", "valido", false,
            "errores", 0, "avisos", 0)
        this.obj := ""
        this.errorCarga := ""
        texto := ""
        if IsObject(fuente) {                         ; instancia de BuildData
            ruta := ""
            try ruta := fuente.ruta
            fuente := ruta
        }
        fuente := String(fuente)
        if (fuente != "" && !InStr(fuente, "{") && FileExist(fuente)) {
            this.info["ruta"] := fuente
            SplitPath(fuente, &arch)
            this.info["archivo"] := arch
            try texto := FileRead(fuente, "UTF-8")
            catch as e
                this.errorCarga := I18n.T("bpreview.err.leer", e.Message)
        } else if InStr(fuente, "{")
            texto := fuente
        else
            this.errorCarga := I18n.T("bpreview.err.noExiste", fuente)
        if this.opts.Has("archivo") && this.opts["archivo"] != ""
            this.info["archivo"] := this.opts["archivo"]
        this.info["texto"] := texto
        v := Map("ok", false, "errores", [], "avisos", [], "resumen", Map())
        if (this.errorCarga = "") {
            try v := BuildData.Validate(texto)
            catch as e
                v["errores"].Push(Map("ruta", "", "msg", e.Message))
            try this.obj := Json.Load(texto)
        } else
            v["errores"].Push(Map("ruta", "", "msg", this.errorCarga))
        this.validacion := v
        this.info["valido"] := !!v["ok"]
        this.info["errores"] := v["errores"].Length
        this.info["avisos"] := v["avisos"].Length
        b := this._G(this.obj, "build")
        this.info["nombre"] := this._S(b, "nombre")
        return this.errorCarga = "" && IsObject(this.obj)
    }

    ; ============================================================ construcción ==
    _Construir() {
        Pal := BuildPreview.C, ancho := BuildPreview.W, alto := BuildPreview.H
        g := Gui("-DPIScale +MinimizeBox -MaximizeBox", I18n.T("bpreview.titulo"))
        this.g := g
        g.BackColor := Pal.bg
        g.MarginX := 0, g.MarginY := 0
        g.OnEvent("Close", (*) => (this.Cancel(), true))
        g.OnEvent("Escape", (*) => this.Cancel())
        BuildPreview._BarraOscura(g.Hwnd)

        ; ---- barra superior (40 px) ----
        this._Rect(0, 0, ancho, 40, Pal.barra)
        this._Rect(0, 40, ancho, 1, Pal.borde)
        this._Txt("x14 y0 w360 h40 0x200", I18n.T("bpreview.cabecera"), 14, Pal.oro, Pal.barra, 600)
        this.tArchivo := this._Txt("x" (ancho - 14 - 500) " y0 w500 h40 0x200 Right", "", 12, Pal.tenue, Pal.barra, 400, "Consolas")

        ; ---- tarjeta con los datos de la build (y 52-150) ----
        x := 14, y := 52, wt := ancho - 28, ht := 100
        this._Marco(x, y, wt, ht, Pal.borde)
        this._Rect(x + 1, y + 1, wt - 2, ht - 2, Pal.campo)
        this.tNombre := this._Txt(Format("x{} y{} w{} h28 0x200", x + 16, y + 8, 560), "", 18, Pal.oro, Pal.campo, 600)
        this.tClase := this._Txt(Format("x{} y{} w{} h20", x + 16, y + 38, 560), "", 13, Pal.txt, Pal.campo)
        this.tFuente := this._Txt(Format("x{} y{} w{} h18", x + 16, y + 58, 560), "", 12, Pal.txt3, Pal.campo)
        this.tResumen := this._Txt(Format("x{} y{} w{} h18", x + 16, y + 77, 560), "", 12, Pal.txt2, Pal.campo)
        ; cuentas
        this.tCuentas := Map()
        cx := x + 600, bw := 64
        for i, k in ["tramos", "gemas", "bases", "pasivas", "consejos"] {
            bx := cx + (i - 1) * (bw + 4)
            this._Marco(bx, y + 12, bw, 44, Pal.borde)
            this.tCuentas[k] := this._Txt(Format("x{} y{} w{} h22 Center", bx + 1, y + 14, bw - 2), "0", 16, Pal.txt, Pal.campo, 600)
            this._Txt(Format("x{} y{} w{} h16 Center", bx + 1, y + 37, bw - 2), I18n.T("bpreview.cuenta." k), 11, Pal.tenue, Pal.campo)
        }
        this.tEstadoIc := this._Txt(Format("x{} y{} w18 h20", cx, y + 66), "", 13, Pal.verde, Pal.campo, 700, "Segoe UI Symbol")
        this.tEstado := this._Txt(Format("x{} y{} w{} h20", cx + 20, y + 66, wt - (cx - x) - 36), "", 12, Pal.verde, Pal.campo, 600)
        this.tEstado.OnEvent("Click", (*) => this.GoTo(1))

        ; ---- lista de secciones (izquierda) ----
        yL := 164, wl := 214, rh := 46
        this.yLista := yL
        this._Txt(Format("x14 y{} w{} h20", yL, wl), I18n.T("bpreview.contenido"), 13, Pal.oro, Pal.bg, 600)
        this.filas := []
        Loop BuildPreview.FILAS {
            fila := A_Index
            fy := yL + 26 + (fila - 1) * (rh + 4)
            marco := this._Marco(14, fy, wl, rh, Pal.borde)
            fondo := this._Rect(15, fy + 1, wl - 2, rh - 2, Pal.campo)
            nom := this._Txt(Format("x{} y{} w{} h20 0x200", 26, fy + 4, wl - 22), "", 13, Pal.txt, Pal.campo, 600)
            det := this._Txt(Format("x{} y{} w{} h18", 26, fy + 24, wl - 22), "", 12, Pal.txt3, Pal.campo)
            for ctrl in [fondo, nom, det]
                ctrl.OnEvent("Click", this._Cb("_ClicFila", fila))
            this.filas.Push({marco: marco, fondo: fondo, nom: nom, det: det, idx: 0})
        }
        yA := yL + 26
        this.btArriba := this._Txt(Format("x{} y{} w20 h22 0x200 Center", 14 + wl + 4, yA), "▲", 10, Pal.txt3, Pal.btn, 400, "Segoe UI Symbol")
        this.btAbajo := this._Txt(Format("x{} y{} w20 h22 0x200 Center", 14 + wl + 4, yA + BuildPreview.FILAS * (rh + 4) - 4 - 22), "▼", 10, Pal.txt3, Pal.btn, 400, "Segoe UI Symbol")
        this.btArriba.OnEvent("Click", (*) => this._Desplazar(-1))
        this.btAbajo.OnEvent("Click", (*) => this._Desplazar(1))

        ; ---- detalle (derecha): RichEdit de solo lectura ----
        xr := 14 + wl + 30, yr := yL, wr := ancho - 14 - xr, hr := alto - 52 - 12 - yr
        this._Marco(xr, yr, wr, hr, Pal.borde)
        DllCall("LoadLibrary", "str", "msftedit.dll", "ptr")
        ; ES_MULTILINE | ES_AUTOVSCROLL | ES_READONLY | WS_VSCROLL | WS_CLIPSIBLINGS; sin borde. Nada
        ; detrás (un Text debajo se pinta encima y se desplaza con él)
        this.re := g.Add("Custom", Format("ClassRICHEDIT50W x{} y{} w{} h{} +0x4200844 -E0x200", xr + 1, yr + 1, wr - 2, hr - 2))
        SendMessage(0x443, 0, BuildPreview._Bgr(Pal.campo), this.re)             ; EM_SETBKGNDCOLOR
        SendMessage(0xD3, 3, (14 << 16) | 14, this.re)                            ; EM_SETMARGINS izq./dcha.
        try DllCall("uxtheme\SetWindowTheme", "ptr", this.re.Hwnd, "str", "DarkMode_Explorer", "ptr", 0)

        ; ---- pie (52 px) ----
        this._Rect(0, alto - 52, ancho, 1, Pal.borde)
        this._Rect(0, alto - 51, ancho, 51, Pal.barra)
        this.tNota := this._Txt(Format("x14 y{} w{} h51 0x200", alto - 51, ancho - 14 - 300), "", 12, Pal.txt3, Pal.barra)
        this.btCancelar := this._Boton(ancho - 14 - 160 - 10 - 120, alto - 41, 120, 32, I18n.T("bpreview.cancelar"), false, "Cancel")
        this.btAceptar := this._Boton(ancho - 14 - 160, alto - 41, 160, 32, I18n.T("bpreview.importar"), true, "Accept", 0xE896)
        this.btCerrar := this._Boton(ancho - 14 - 160, alto - 41, 160, 32, I18n.T("bpreview.cerrar"), false, "Cancel")

        HotIfWinActive("ahk_id " g.Hwnd)
        Hotkey("^Enter", (*) => this.Accept(), "On")
        HotIfWinActive()
        this._ruedaFn := ObjBindMethod(this, "_Rueda")
        OnMessage(0x020A, this._ruedaFn)
    }

    ; ================================================================= pintar ==
    _PintarCabecera() {
        Pal := BuildPreview.C
        b := this._G(this.obj, "build")
        nombre := this._S(b, "nombre")
        this.tNombre.Value := this._Cortar(this.tNombre, nombre != "" ? nombre : I18n.T("bpreview.sinNombre"), 560)
        partes := []
        for par in [[this._S(b, "clase"), ""], [this._S(b, "ascendencia"), ""],
                [this._S(b, "version_juego"), "bpreview.versionJuego"]]
            if (par[1] != "")
                partes.Push(par[2] != "" ? I18n.T(par[2], par[1]) : par[1])
        this.tClase.Value := this._Cortar(this.tClase, this._Unir(partes, " · "), 560)
        partes := []
        if (this._S(b, "autor") != "")
            partes.Push(I18n.T("bpreview.autor", this._S(b, "autor")))
        if (this._S(b, "fuente") != "")
            partes.Push(I18n.T("bpreview.fuente", this._S(b, "fuente")))
        if (this._S(b, "idioma") != "")
            partes.Push(I18n.T("bpreview.idioma", this._S(b, "idioma")))
        this.tFuente.Value := this._Cortar(this.tFuente, this._Unir(partes, " · "), 560)
        this.tResumen.Value := this._Cortar(this.tResumen, this._S(b, "resumen"), 560)
        res := this.validacion.Has("resumen") ? this.validacion["resumen"] : Map()
        for k, ctl in this.tCuentas
            ctl.Value := (res is Map && res.Has(k)) ? res[k] : 0
        ne := this.validacion["errores"].Length, na := this.validacion["avisos"].Length
        if ne
            ic := "✗", col := Pal.rojo, t := I18n.T(ne = 1 ? "bpreview.est.error1" : "bpreview.est.errores", ne, na)
        else if na
            ic := "!", col := Pal.naranja, t := I18n.T(na = 1 ? "bpreview.est.aviso1" : "bpreview.est.avisos", na)
        else
            ic := "✓", col := Pal.verde, t := I18n.T("bpreview.est.ok")
        this.tEstadoIc.Value := ic, this.tEstado.Value := t
        this._Recolorear(this.tEstadoIc, col), this._Recolorear(this.tEstado, col)
        this.tArchivo.Value := this.info["archivo"]
    }

    _PintarPie() {
        Pal := BuildPreview.C
        solo := this.SoloVer()
        this._BotonVisible(this.btCerrar, solo)
        this._BotonVisible(this.btCancelar, !solo)
        this._BotonVisible(this.btAceptar, !solo)
        if !solo {
            txt := this.opts.Has("aceptar") && this.opts["aceptar"] != "" ? this.opts["aceptar"] : I18n.T("bpreview.importar")
            this.btAceptar.t.Value := txt
            this._BotonActivo(this.btAceptar, this.info["valido"])
        }
        nota := this.opts.Has("nota") ? this.opts["nota"] : ""
        if (!solo && !this.info["valido"])
            nota := I18n.T("bpreview.notaErrores"), col := Pal.rojo
        else
            col := Pal.txt3
        this.tNota.Value := nota
        this._Recolorear(this.tNota, col)
    }

    _PintarSecciones() {
        Pal := BuildPreview.C
        n := this.secciones.Length
        this.scroll := Max(0, Min(this.scroll, n - BuildPreview.FILAS))
        for i, f in this.filas {
            idx := this.scroll + i
            vis := idx <= n
            for ctrl in [f.fondo, f.nom, f.det]
                ctrl.Visible := vis
            for ctrl in f.marco
                ctrl.Visible := vis
            f.idx := vis ? idx : 0
            if !vis
                continue
            s := this.secciones[idx]
            sel := (idx = this.selSec)
            fondo := sel ? Pal.sel : Pal.campo
            colNom := (s["id"] = "validacion") ? (this.validacion["errores"].Length ? Pal.rojo : Pal.naranja)
                : sel ? Pal.selTxt : Pal.txt
            f.nom.Value := this._Cortar(f.nom, s["titulo"], 188)
            f.det.Value := this._Cortar(f.det, s["detalle"], 188)
            for r in f.marco
                this._Recolorear(r, , sel ? Pal.oro : Pal.borde)
            this._Recolorear(f.fondo, , fondo)
            this._Recolorear(f.nom, colNom, fondo)
            this._Recolorear(f.det, sel ? Pal.txt2 : Pal.txt3, fondo)
        }
        hay := n > BuildPreview.FILAS
        this.btArriba.Visible := hay, this.btAbajo.Visible := hay
        if hay {
            this._Recolorear(this.btArriba, this.scroll > 0 ? Pal.txt : Pal.borde)
            this._Recolorear(this.btAbajo, this.scroll < n - BuildPreview.FILAS ? Pal.txt : Pal.borde)
        }
    }

    ; ---- detalle en RTF ----
    _PintarDetalle() {
        this._rtf := "", this.plano := "", this.secciones := []
        v := this.validacion
        ne := v["errores"].Length, na := v["avisos"].Length
        if (ne + na) {
            this._Seccion("validacion", I18n.T("bpreview.sec.validacion"),
                I18n.T("bpreview.sec.validacionDet", ne, na))
            this._Titulo(I18n.T("bpreview.sec.validacion"), "oro")
            for par in [["errores", "rojo", "✗"], ["avisos", "naranja", "!"]]
                for it in v[par[1]] {
                    ruta := (it is Map && it.Has("ruta")) ? it["ruta"] : ""
                    msg := (it is Map) ? (it.Has("msg") ? it["msg"] : "") : String(it)
                    this._Par([[par[3] "  ", par[2], 1, "sym"], [ruta != "" ? ruta ": " : "", "txt2", 0, "mono"], [msg, par[2]]], 1)
                }
            this._Par([[" ", "txt"]])
        }
        tr := this._G(this.obj, "tramos")
        if (tr is Array) {
            for i, t in tr {
                if !(t is Map)
                    continue
                d := this._S(t, "desde"), h := this._S(t, "hasta"), tit := this._S(t, "titulo")
                ng := this._Len(t, "gemas"), nb := this._Len(t, "bases")
                this._Seccion("tramo", I18n.T("bpreview.sec.tramo", d, h, tit),
                    I18n.T("bpreview.sec.tramoDet", d, h, ng, nb), tit != "" ? tit : I18n.T("bpreview.tramoN", i))
                this._Titulo(I18n.T("bpreview.tramoCab", i, d, h) (tit != "" ? "  ·  " tit : ""), "oro")
                this._Gemas(t)
                this._Bases(this._G(t, "bases"), true)
                this._Pasivas(t)
                this._Consejos(t)
                this._Par([[" ", "txt"]])
            }
        }
        eq := this._G(this.obj, "equipo_final")
        if (eq is Array && eq.Length) {
            this._Seccion("equipo", I18n.T("bpreview.sec.equipo"), I18n.T("bpreview.sec.equipoDet", eq.Length))
            this._Titulo(I18n.T("bpreview.sec.equipo"), "oro")
            this._Bases(eq, false)
        }
        if (this.plano = "")
            this._Par([[this.errorCarga != "" ? this.errorCarga : I18n.T("bpreview.vacio"), "tenue"]])
        this._PonerRtf()
    }

    _Gemas(t) {
        gm := this._G(t, "gemas")
        if !(gm is Array) || !gm.Length
            return
        this._Sub(I18n.T("bpreview.gemas"))
        for g in gm {
            if !(g is Map)
                continue
            princ := this._B(g, "principal")
            hab := this._S(g, "habilidad")
            trozos := [[princ ? "★ " : "• ", princ ? "oro" : "tenue", 1, "sym"],
                hab != "" ? [hab, princ ? "selTxt" : "txt", 1] : [I18n.T("bpreview.sinHabilidad"), "rojo", 0, "", "", 1]]
            dn := this._S(g, "desde_nivel")
            if (dn != "")
                trozos.Push(["   " I18n.T("bpreview.desdeNivel", dn), "tenue"])
            if princ
                trozos.Push(["   " I18n.T("bpreview.principal"), "oro"])
            this._Par(trozos, 1)
            sp := this._G(g, "soportes")
            if (sp is Array && sp.Length) {
                trozos := []
                for s in sp
                    trozos.Push([" " String(s) " ", "txt2", 0, "", "chip"]), trozos.Push(["  ", "txt"])
                this._Par(trozos, 2)
            }
            this._Nota(this._S(g, "nota"), 2)
        }
    }

    _Bases(lista, conSub) {
        if !(lista is Array) || !lista.Length
            return
        if conSub
            this._Sub(I18n.T("bpreview.bases"))
        for b in lista {
            if !(b is Map)
                continue
            trozos := [["• ", "tenue", 1, "sym"], [BuildData.NombreHueco(this._S(b, "hueco")) ": ", "txt3"],
                [this._S(b, "base"), "txt", 1]]
            io := this._S(b, "nivel_objeto"), np := this._S(b, "nivel_personaje")
            extra := []
            if (io != "" && io != "0")
                extra.Push(I18n.T("bpreview.ilvl", io))
            if (np != "")
                extra.Push(I18n.T("bpreview.nivelPj", np))
            if extra.Length
                trozos.Push(["   " this._Unir(extra, " · "), "tenue"])
            this._Par(trozos, 1)
            st := this._G(b, "stats")
            if (st is Array && st.Length) {
                trozos := []
                for s in st {
                    k := "bpanel.stat." StrLower(Trim(String(s)))
                    trozos.Push([" " (I18n.Has(k) ? I18n.T(k) : String(s)) " ", "azul", 0, "", "chip"]), trozos.Push(["  ", "txt"])
                }
                this._Par(trozos, 2)
            }
            this._Nota(this._S(b, "nota"), 2)
        }
    }

    _Pasivas(t) {
        pa := this._G(t, "pasivas")
        if !(pa is Array) || !pa.Length
            return
        this._Sub(I18n.T("bpreview.pasivas"))
        for p in pa {
            if !(p is Map)
                continue
            trozos := [["• ", "tenue", 1, "sym"], [this._S(p, "nombre"), "lila", 1]]
            if (this._S(p, "nota") != "")
                trozos.Push(["  —  " this._S(p, "nota"), "txt3"])
            this._Par(trozos, 1)
        }
    }

    _Consejos(t) {
        co := this._G(t, "consejos")
        if !(co is Array) || !co.Length
            return
        this._Sub(I18n.T("bpreview.consejos"))
        for c0 in co {
            if !(c0 is Map)
                continue
            tipo := StrUpper(this._S(c0, "tipo"))
            col := (tipo = "COMPRA") ? "verde" : (tipo = "VIGILA") ? "naranja" : (tipo = "INFO") ? "azul" : "txt"
            imp := this._B(c0, "importante")
            etq := I18n.Has("bpreview.tipo." tipo) ? I18n.T("bpreview.tipo." tipo) : tipo
            this._Par([[(imp ? "! " : "") etq "   ", col, 1], [this._S(c0, "texto"), imp ? "txt" : "txt2", imp]], 1)
        }
    }

    _Nota(txt, nivel) {
        if (txt != "")
            this._Par([[txt, "tenue", 0, "", "", 1]], nivel)
    }

    _Seccion(id, titulo, detalle, corto := "") {
        this.secciones.Push(Map("id", id, "titulo", corto != "" ? corto : titulo, "detalle", detalle,
            "pos", StrLen(this.plano)))
    }

    _Titulo(txt, col) {
        this._Par([[txt, col, 1, "", "", 0, 15]], 0, 120)
    }

    _Sub(txt) {
        this._Par([[StrUpper(txt), "tenue", 1, "", "", 0, 11]], 0, 100)
    }

    ; párrafo: trozos = [[texto, color, negrita, fuente ("" | "mono" | "sym"), "chip", cursiva, px], ...]; nivel = sangría
    _Par(trozos, nivel := 0, antes := 0) {
        static colores := ["txt", "txt2", "txt3", "tenue", "oro", "verde", "naranja", "rojo", "azul", "lila", "selTxt", "chip"]
        r := "\pard\li" (nivel * 300) "\sb" antes "\sa30 "
        for tz in trozos {
            txt := tz[1]
            if (txt = "")
                continue
            ci := 1
            for j, nom in colores
                if (nom = tz[2])
                    ci := j
            px := (tz.Length >= 7 && tz[7]) ? tz[7] : 12
            fs := Round(px * 144 / A_ScreenDPI)
            fu := (tz.Length >= 4) ? tz[4] : ""
            r .= "{" (fu = "mono" ? "\f1" : fu = "sym" ? "\f2" : "\f0") "\fs" fs "\cf" ci
            if (tz.Length >= 3 && tz[3])
                r .= "\b"
            if (tz.Length >= 6 && tz[6])
                r .= "\i"
            if (tz.Length >= 5 && tz[5] = "chip")
                r .= "\highlight12"
            r .= " " BuildPreview._Esc(txt) "}"
            this.plano .= txt
        }
        this._rtf .= r "\par`n"
        this.plano .= "`r"
    }

    _PonerRtf() {
        Pal := BuildPreview.C
        tabla := ""
        for nom in ["txt", "txt2", "txt3", "tenue", "oro", "verde", "naranja", "rojo", "azul", "lila", "selTxt", "chip"] {
            hex := Pal.%nom%
            tabla .= Format("\red{}\green{}\blue{};", Integer("0x" SubStr(hex, 1, 2)), Integer("0x" SubStr(hex, 3, 2)), Integer("0x" SubStr(hex, 5, 2)))
        }
        rtf := "{\rtf1\ansi\ansicpg1252\deff0{\fonttbl{\f0\fnil Segoe UI;}{\f1\fmodern Consolas;}{\f2\fnil Segoe UI Symbol;}}"
            . "{\colortbl;" tabla "}\viewkind4\uc1 " this._rtf "}"
        buf := Buffer(StrPut(rtf, "CP0"))
        StrPut(rtf, buf, "CP0")
        st := Buffer(8, 0)                      ; SETTEXTEX {flags = ST_DEFAULT, codepage = CP_ACP}
        SendMessage(0x461, st.Ptr, buf.Ptr, this.re)     ; EM_SETTEXTEX
        this._Arriba()
    }

    ; desplaza el detalle para que el carácter pos quede arriba del todo (en píxeles: las líneas
    ; tienen alturas distintas y EM_LINESCROLL no cuadra). La línea queda pegada al borde de arriba
    ; del área de texto (EM_GETRECT): con un margen fijo asomaba la línea anterior en Windows.
    _IrAPos(pos) {
        act := Buffer(8, 0), pc := Buffer(8, 0), rc := Buffer(16, 0)
        SendMessage(0x4DD, 0, act.Ptr, this.re)                 ; EM_GETSCROLLPOS
        SendMessage(0xD6, pc.Ptr, pos, this.re)                 ; EM_POSFROMCHAR (POINTL*, índice)
        SendMessage(0xB2, 0, rc.Ptr, this.re)                   ; EM_GETRECT (área de texto)
        y := NumGet(act, 4, "int") + NumGet(pc, 4, "int") - NumGet(rc, 4, "int")
        nuevo := Buffer(8, 0)
        NumPut("int", 0, nuevo, 0), NumPut("int", Max(0, y), nuevo, 4)
        SendMessage(0x4DE, 0, nuevo.Ptr, this.re)               ; EM_SETSCROLLPOS
        SendMessage(0xB1, pos, pos, this.re)                    ; cursor ahí (sin selección)
    }

    _Arriba() {
        SendMessage(0xB1, 0, 0, this.re)                  ; EM_SETSEL al principio
        primera := SendMessage(0xCE, 0, 0, this.re)
        if primera
            SendMessage(0xB6, 0, -primera, this.re)
    }

    static _Esc(s) {
        s := StrReplace(StrReplace(StrReplace(String(s), "\", "\\"), "{", "\{"), "}", "\}")
        if !RegExMatch(s, "[^\x00-\x7F]")
            return s
        out := ""
        Loop Parse s {
            o := Ord(A_LoopField)
            if (o < 128)
                out .= A_LoopField
            else if (o > 0xFFFF) {        ; fuera del plano básico: par sustituto
                o -= 0x10000
                hi := 0xD800 + (o >> 10), lo := 0xDC00 + (o & 0x3FF)
                out .= "\u" (hi - 65536) "?\u" (lo - 65536) "?"
            } else
                out .= "\u" (o > 32767 ? o - 65536 : o) "?"
        }
        return out
    }

    static _Bgr(hex) => (Integer("0x" SubStr(hex, 5, 2)) << 16) | (Integer("0x" SubStr(hex, 3, 2)) << 8) | Integer("0x" SubStr(hex, 1, 2))

    ; ================================================================= eventos ==
    _ClicFila(i) {
        idx := this.filas[i].idx
        if idx
            this.GoTo(idx)
    }

    _Desplazar(d) {
        this.scroll += d
        this._PintarSecciones()
    }

    _Rueda(wParam, lParam, msg, hwnd) {
        if !this.IsVisible()
            return
        try {
            if (DllCall("GetAncestor", "ptr", hwnd, "uint", 2, "ptr") != this.g.Hwnd || hwnd = this.re.Hwnd)
                return
        } catch
            return
        ; solo sobre la lista de la izquierda (el RichEdit se desplaza solo)
        CoordMode("Mouse", "Client")
        MouseGetPos(&mx, &my)
        if (mx > 14 + 214 + 26 || my < this.yLista)
            return
        d := (wParam >> 16) & 0xFFFF
        this._Desplazar(d > 0x7FFF ? 1 : -1)
        return 0
    }

    ; ================================================================ datos ==
    _G(o, k) => (o is Map && o.Has(k)) ? o[k] : ""
    _S(o, k) {
        x := this._G(o, k)
        return IsObject(x) ? "" : Trim(String(x))
    }
    _B(o, k) {
        x := this._G(o, k)
        return !IsObject(x) && (x = 1 || x = "true")
    }
    _Len(o, k) {
        x := this._G(o, k)
        return (x is Array) ? x.Length : 0
    }
    _Unir(arr, sep) {
        s := ""
        for x in arr
            s .= (s = "" ? "" : sep) x
        return s
    }

    ; ================================================================ helpers UI ==
    _Pt(px) => Round(px * 72 / A_ScreenDPI)

    _Fuente(px, color, peso := 400, cara := "Segoe UI") {
        this.g.SetFont("norm s" this._Pt(px) " w" peso " c" color, cara)
    }

    _Txt(opts, texto, px := 12, color := "e8e6e3", bg := "101012", peso := 400, cara := "Segoe UI") {
        this._Fuente(px, color, peso, cara)
        return this.g.Add("Text", opts (bg != "" ? " Background" bg : ""), texto)
    }

    _Rect(x, y, w, h, color) => this.g.Add("Text", Format("x{} y{} w{} h{} Background{}", x, y, w, h, color))

    _Marco(x, y, w, h, color) {
        return [this._Rect(x, y, w, 1, color), this._Rect(x, y + h - 1, w, 1, color),
            this._Rect(x, y + 1, 1, h - 2, color), this._Rect(x + w - 1, y + 1, 1, h - 2, color)]
    }

    _Boton(x, y, w, h, texto, primario, metodo, icono := 0) {
        Pal := BuildPreview.C
        fondo := primario ? Pal.oro : Pal.btn
        color := primario ? Pal.bg : Pal.txt
        marco := this._Marco(x, y, w, h, primario ? Pal.oro : Pal.btnBorde)
        cb := this._Cb(metodo)
        ctrls := []
        for m in marco
            ctrls.Push(m)
        if (icono && this.iconos != "") {
            t := this._Txt(Format("x{} y{} h{} 0x200", x + 1, y + 1, h - 2), texto, 13, color, fondo, 600)
            tw := this._AnchoTexto(t, texto)
            ix := x + (w - (tw + 21)) // 2
            ctrls.Push(this._Rect(x + 1, y + 1, ix - x - 1, h - 2, fondo))
            ic := this._Txt(Format("x{} y{} w21 h{} 0x200", ix, y + 1, h - 2), Chr(icono), 12, color, fondo, 400, this.iconos)
            t.Move(ix + 21, , x + w - 1 - (ix + 21))
            ic.OnEvent("Click", cb)
            ctrls.Push(ic)
        } else
            t := this._Txt(Format("x{} y{} w{} h{} 0x200 Center", x + 1, y + 1, w - 2, h - 2), texto, 13, color, fondo, 600)
        t.OnEvent("Click", cb)
        ctrls.Push(t)
        return {t: t, marco: marco, ctrls: ctrls, primario: primario, activo: true}
    }

    _BotonVisible(bt, v) {
        for ctrl in bt.ctrls
            ctrl.Visible := v
    }

    _BotonActivo(btn, activo) {
        Pal := BuildPreview.C
        btn.activo := activo
        fondo := activo ? Pal.oro : Pal.btn
        for m in btn.marco
            this._Recolorear(m, , activo ? Pal.oro : Pal.btnBorde)
        for ctrl in btn.ctrls
            if !btn.marco.Has(1) || !BuildPreview._En(btn.marco, ctrl)
                this._Recolorear(ctrl, activo ? Pal.bg : Pal.tenue, fondo)
    }

    static _En(arr, x) {
        for y in arr
            if (y = x)
                return true
        return false
    }

    _Cb(metodo, args*) => (*) => this.%metodo%(args*)

    _AnchoTexto(ctrl, texto) {
        hdc := DllCall("GetDC", "ptr", ctrl.Hwnd, "ptr")
        hf := SendMessage(0x31, 0, 0, ctrl)
        old := DllCall("SelectObject", "ptr", hdc, "ptr", hf, "ptr")
        sz := Buffer(8, 0)
        DllCall("GetTextExtentPoint32W", "ptr", hdc, "str", texto, "int", StrLen(texto), "ptr", sz)
        DllCall("SelectObject", "ptr", hdc, "ptr", old)
        DllCall("ReleaseDC", "ptr", ctrl.Hwnd, "ptr", hdc)
        return NumGet(sz, 0, "int")
    }

    _Cortar(ctrl, texto, w) {
        if (texto = "" || this._AnchoTexto(ctrl, texto) <= w)
            return texto
        n := StrLen(texto)
        while (n > 1) {
            n -= Max(1, n // 12)
            s := RTrim(SubStr(texto, 1, n)) "…"
            if (this._AnchoTexto(ctrl, s) <= w)
                return s
        }
        return "…"
    }

    _Recolorear(ctrl, colorTexto := "", fondo := "") {
        if (colorTexto != "")
            ctrl.Opt("c" colorTexto)
        if (fondo != "")
            ctrl.Opt("Background" fondo)
        ctrl.Redraw()
    }

    _Redibujar() => DllCall("RedrawWindow", "ptr", this.g.Hwnd, "ptr", 0, "ptr", 0, "uint", 0x185)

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
