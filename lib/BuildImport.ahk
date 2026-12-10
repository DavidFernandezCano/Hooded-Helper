#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\Json.ahk
#Include %A_LineFile%\..\BuildData.ahk
#Include %A_LineFile%\..\BuildPreview.ahk
#Include %A_LineFile%\..\I18n.ahk
; =============================================================================
; BuildImport.ahk — ventana "Importar build" de Hooded Helper (builds JSON, formato v1)
;
;   bi := BuildImport(dir "\builds", dir "\lib")
;   bi.OnImported := (ruta, meta) => ...   ; tras guardar: ruta del .json y Map meta (archivo, ruta,
;                                         ;   nombre, clase, ascendencia, version, autor, fuente,
;                                         ;   tramos, gemas, bases, pasivas, consejos, avisos)
;   bi.Show()                    ; o bi.Show(texto) para abrirla con un texto ya pegado
;   bi.Hide(), bi.IsVisible()
;   bi.SetText(t), bi.GetText()  ; texto del cuadro grande (con `n)
;   r := bi.Validate()           ; analiza ya y repinta (lo hace solo 400 ms después de teclear)
;   ruta := bi.Save(sobrescribir := -1)   ; -1 = preguntar si existe, 1 = sustituir, 0 = no. "" si no guarda
;   bi.Preview()                 ; botón "Revisar e importar…" (y Ctrl+S): si valida, abre la vista previa
;                                ;   (BuildPreview, bi.vista) y su botón Importar llama a Save(-1)
;   bi.OpenFile(ruta := "")      ; botón "Abrir .json…": carga el archivo en el cuadro, valida y, si
;                                ;   es válido, abre la vista previa. Sin ruta, pregunta con FileSelect
;   bi.ultimo                    ; último resultado de Validate()
;   bi.IrALinea(n), bi.IrAEntrada(i)      ; seleccionar una línea del cuadro / la entrada i de la lista
;
; Estáticos (sin ventana):
;   BuildImport.Clean(texto, &offset)    ; el objeto JSON principal del texto: quita las ``` de un chat y
;                                        ;   la prosa de antes y de después. offset = nº de caracteres
;                                        ;   (con saltos `n) que quedan por delante en el texto original
;   BuildImport.Analyze(texto)           ; Map: ok, vacio, tipo, texto (limpio), offset, obj, nombre, clase,
;                                        ;   ascendencia, version, autor, fuente, resumen (Map de
;                                        ;   BuildData.Validate), tramos [Map(desde, hasta, titulo, gemas,
;                                        ;   bases, linea)], errores / avisos [Map(ruta, msg, linea, col)],
;                                        ;   nombreArchivo
;       tipo: "vacio" | "json" (se pudo leer) | "malformado" (JSON roto: errores[1] lleva línea y col) |
;             "pob" (código de Path of Building) | "enlace" | "txt" (build .txt antigua) | "nojson"
;       linea/col = posición en el texto TAL COMO SE PEGÓ (la que ve el usuario en el cuadro)
;   BuildImport.SanitizeName(nombre)     ; letras ASCII, dígitos, espacios, _ y - ("" si no queda nada)
;   BuildImport.PathPositions(json)      ; Map(ruta JSON -> posición (1-based) en el texto) de cada valor
;
; Validación: Json.Load (errores de sintaxis con línea y columna) + BuildData.Validate (formato v1;
; errores con su ruta JSON, p. ej. tramos[2].gemas[0].habilidad). Clic en un error -> selecciona en el
; cuadro la línea donde está esa ruta (o la del objeto que la contiene si la clave falta).
; Se guarda en <dirBuilds>\<NombreSaneado>.json formateado con Json.Dump (UTF-8 sin BOM, CRLF).
; dirLib es opcional: solo se usa como respaldo para encontrar builds\COMO_CREAR_UNA_BUILD.md.
; Estilo: el de SettingsWindow (tema oscuro, botones planos). Ctrl+S guarda, Esc cierra.
; Textos: I18n.T("import.*") (lang\es.ini / lang\en.ini).
; =============================================================================

class BuildImport {
    static C := {bg: "101012", barra: "16161a", campo: "0b0b0d", borde: "2c2c30", btn: "1c1c20",
        btnBorde: "3a3a40", txt: "e8e6e3", txt2: "b8b4ad", txt3: "a9a59e", tenue: "8f8a83",
        oro: "e0b56a", verde: "7cc47f", naranja: "f0a35e", rojo: "ff7a6b", azul: "9fb4c8", lila: "c9a8ff"}
    static W := 900
    static H := 560
    static RETARDO := 400            ; ms tras teclear hasta validar
    static FILAS := 9                ; filas de la lista de errores / tramos
    static Cuentas := ["tramos", "gemas", "bases", "pasivas", "consejos"]

    __New(dirBuilds, dirLib := "") {
        this.dirBuilds := RTrim(String(dirBuilds), "\/")
        this.dirLib := RTrim(String(dirLib), "\/")
        this.OnImported := (*) => 0
        this.ultimo := ""
        this.nValidaciones := 0
        this.nombreAuto := ""            ; último nombre de archivo propuesto automáticamente
        this.nombreManual := false       ; el usuario ha escrito su propio nombre de archivo
        this.msg := "", this.msgColor := ""
        this.mostrada := false
        this.lista := []                 ; entradas pintadas en la lista (Map con linea)
        this.vista := ""                 ; BuildPreview (se crea al usarla)
        this.iconos := BuildImport._FuenteIconos()
        this._valFn := ObjBindMethod(this, "Validate")
        this._Construir()
        this.Validate()
    }

    ; ============================================================ API pública ==
    Show(textoInicial := "") {
        if (textoInicial != "") {
            this.SetText(textoInicial)
            this.msg := ""
        }
        this.Validate()
        if !this.mostrada {
            this.g.Show("w" BuildImport.W " h" BuildImport.H " Center")
            this.mostrada := true
        } else
            this.g.Show()
        this._Redibujar()
        try {
            this.ed.Focus()
            SendMessage(0xB1, 0, 0, this.ed)      ; EM_SETSEL: cursor al principio, sin selección
            SendMessage(0xB7, 0, 0, this.ed)      ; EM_SCROLLCARET
        }
    }

    Hide() {
        SetTimer(this._valFn, 0)
        this.g.Hide()
    }

    IsVisible() => DllCall("IsWindowVisible", "ptr", this.g.Hwnd)

    GetText() => StrReplace(this.ed.Value, "`r`n", "`n")

    SetText(texto) {
        s := StrReplace(StrReplace(String(texto), "`r`n", "`n"), "`r", "`n")
        this.ed.Value := StrReplace(s, "`n", "`r`n")
        this.msg := ""
    }

    ; Analiza el texto actual, propone el nombre de archivo y repinta el panel. Devuelve el Map.
    Validate() {
        SetTimer(this._valFn, 0)
        r := BuildImport.Analyze(this.GetText())
        this.ultimo := r
        this.nValidaciones += 1
        if !this.nombreManual {
            this.nombreAuto := r["nombreArchivo"]
            this.edArchivo.Value := this.nombreAuto
        }
        this._Pintar()
        return r
    }

    ; Guarda la build en <dirBuilds>\<nombre>.json y llama a OnImported(ruta, meta).
    ; sobrescribir: -1 = preguntar si ya existe, 1 = sustituir sin preguntar, 0 = no sustituir.
    Save(sobrescribir := -1) {
        C := BuildImport.C
        r := this.Validate()
        if !r["ok"] {
            e1 := r["errores"].Length ? r["errores"][1] : BuildImport._Entrada("", I18n.T("import.err.vacio"))
            this._Msg((r["tipo"] = "json") ? I18n.T("import.noGuardada", (e1["ruta"] != "" ? e1["ruta"] ": " : "") e1["msg"])
                : (r["tipo"] = "malformado") ? I18n.T("import.det.malformado", e1["linea"]) : BuildImport._Mayus(e1["msg"]), C.rojo)
            return ""
        }
        n := BuildImport.SanitizeName(this.edArchivo.Value)
        if (n = "") {
            this._Msg(I18n.T("import.sinNombre"), C.rojo)
            return ""
        }
        ruta := this.dirBuilds "\" n ".json"
        if FileExist(ruta) {
            if (sobrescribir = -1) {
                this.g.Opt("+OwnDialogs")
                resp := MsgBox(I18n.T("import.existePregunta", n),
                    "Hooded Helper", "YesNo Icon? Default2")
                sobrescribir := (resp = "Yes") ? 1 : 0
            }
            if !sobrescribir {
                this._Msg(I18n.T("import.existeNo", n), C.naranja)
                return ""
            }
        }
        try {
            txt := Json.Dump(r["obj"], 2)
            txt := StrReplace(StrReplace(RTrim(txt, "`r`n") "`n", "`r`n", "`n"), "`n", "`r`n")
            if !DirExist(this.dirBuilds)
                DirCreate(this.dirBuilds)
            tmp := ruta ".tmp"
            f := FileOpen(tmp, "w", "UTF-8-RAW")
            f.Write(txt)
            f.Close()
            FileMove(tmp, ruta, 1)
        } catch as e {
            try FileDelete(ruta ".tmp")
            this._Msg(I18n.T("import.errGuardar", e.Message), C.rojo)
            return ""
        }
        if (this.edArchivo.Value != n) {
            this.edArchivo.Value := n
            this.nombreManual := (n != this.nombreAuto)
        }
        res := r["resumen"]
        meta := Map("archivo", n ".json", "ruta", ruta)
        for k in ["nombre", "clase", "ascendencia", "version", "autor", "fuente"]
            meta[k] := r[k]
        for k in BuildImport.Cuentas
            meta[k] := BuildImport._Num(res, k)
        meta["avisos"] := r["avisos"].Length
        this._Msg(I18n.T("import.guardada", n, meta["tramos"]), C.verde)
        cb := this.OnImported
        try cb(ruta, meta)
        catch as e
            this._Msg(I18n.T("import.guardadaFallo", n, e.Message), C.naranja)
        return ruta
    }

    ; Valida y, si se puede guardar, abre la vista previa; Importar en ella = Save(-1).
    ; Devuelve true si se abrió la vista previa.
    Preview() {
        C := BuildImport.C
        r := this.Validate()
        n := BuildImport.SanitizeName(this.edArchivo.Value)
        if !r["ok"] || n = "" {
            if !r["ok"] {
                e1 := r["errores"].Length ? r["errores"][1] : BuildImport._Entrada("", I18n.T("import.err.vacio"))
                this._Msg((r["tipo"] = "json") ? I18n.T("import.noGuardada", (e1["ruta"] != "" ? e1["ruta"] ": " : "") e1["msg"])
                    : (r["tipo"] = "malformado") ? I18n.T("import.det.malformado", e1["linea"]) : BuildImport._Mayus(e1["msg"]), C.rojo)
            } else
                this._Msg(I18n.T("import.sinNombre"), C.rojo)
            return false
        }
        if !IsObject(this.vista)
            this.vista := BuildPreview()
        this.vista.OnAccept := (info) => this.Save(-1)
        this.vista.OnCancel := (*) => this._Msg(I18n.T("import.vistaCancelada"), C.txt3)
        existe := FileExist(this.dirBuilds "\" n ".json")
        this.vista.Show(r["texto"], Map("owner", this.g.Hwnd, "archivo", "builds\" n ".json",
            "nota", I18n.T(existe ? "import.det.seGuardaraExiste" : "import.det.seGuardara", "builds\" n ".json")))
        return true
    }

    ; Carga un .json en el cuadro (sin ruta: FileSelect), valida y, si vale, abre la vista previa
    OpenFile(ruta := "") {
        if (ruta = "") {
            this.g.Opt("+OwnDialogs")
            ini := DirExist(this.dirBuilds) ? this.dirBuilds : ""
            ruta := FileSelect(1, ini, I18n.T("import.fsTitulo"), I18n.T("import.fsFiltro"))
            if (ruta = "")
                return false
        }
        try t := FileRead(ruta, "UTF-8")
        catch as e {
            this._Msg(I18n.T("import.errAbrir", e.Message), BuildImport.C.rojo)
            return false
        }
        this.SetText(t)
        this.nombreManual := false
        if this.Validate()["ok"]
            return this.Preview()
        return false
    }

    ; ============================================================== estáticos ==
    ; Saca el objeto JSON principal: primero se queda con el bloque ``` que lo contiene (si hay
    ; vallas) y luego, dentro, desde la primera "{" que abre el objeto de la build hasta su "}".
    ; Devuelve una subcadena exacta del texto (saltos normalizados a `n), así las posiciones
    ; se pueden llevar al cuadro sumando offset.
    static Clean(texto, &offset := 0) {
        s := BuildImport._Normalizar(texto)
        offset := 0
        ; ---- zona de búsqueda: bloques de código ``` / ~~~ ----
        zonas := []                             ; [inicio, fin] (posiciones de carácter, 1-based)
        vallas := []
        p := 1
        while (p := RegExMatch(s, "m)^[ \t]*(``````|~~~)[^\n]*$", &m, p)) {
            vallas.Push([m.Pos, m.Pos + m.Len])     ; inicio de la línea de la valla, carácter tras ella
            p := m.Pos + Max(1, m.Len)
        }
        k := 1
        while (k + 1 <= vallas.Length) {
            zonas.Push([vallas[k][2] + 1, vallas[k + 1][1] - 1])
            k += 2
        }
        if (vallas.Length & 1)                  ; valla sin cerrar: hasta el final
            zonas.Push([vallas[vallas.Length][2] + 1, StrLen(s)])
        zonas.Push([1, StrLen(s)])              ; y, si ningún bloque sirve, todo el texto
        mejor := ""
        for z in zonas {
            if (z[2] < z[1])
                continue
            c := BuildImport._ObjetoPrincipal(s, z[1], z[2])
            if !IsObject(c)
                continue
            if (c[3] >= 2) {                    ; parece la build: se queda con este
                mejor := c
                break
            }
            if (!IsObject(mejor) || c[3] > mejor[3] || (c[3] = mejor[3] && c[2] - c[1] > mejor[2] - mejor[1]))
                mejor := c
        }
        if !IsObject(mejor)
            return ""
        offset := mejor[1] - 1
        return SubStr(s, mejor[1], mejor[2] - mejor[1] + 1)
    }

    ; Valida el texto (ver cabecera del archivo).
    static Analyze(texto) {
        r := Map("ok", false, "vacio", false, "tipo", "", "texto", "", "offset", 0, "obj", "",
            "nombre", "", "clase", "", "ascendencia", "", "version", "", "autor", "", "fuente", "",
            "resumen", Map(), "tramos", [], "errores", [], "avisos", [], "nombreArchivo", "")
        orig := BuildImport._Normalizar(texto)
        if (Trim(orig, " `t`n") = "") {
            r["vacio"] := true, r["tipo"] := "vacio"
            r["errores"].Push(BuildImport._Entrada("", I18n.T("import.err.vacio")))
            r["nombreArchivo"] := I18n.T("import.nombrePorDefecto")
            return r
        }
        limpio := BuildImport.Clean(orig, &off)
        r["texto"] := limpio, r["offset"] := off
        if (limpio = "") {
            r["tipo"] := BuildImport._TipoNoJson(orig)
            r["errores"].Push(BuildImport._Entrada("", I18n.T("import.err." r["tipo"])))
            r["nombreArchivo"] := I18n.T("import.nombrePorDefecto")
            return r
        }
        ; ---- sintaxis ----
        try
            obj := Json.Load(limpio)
        catch as e {
            r["tipo"] := "malformado"
            msg := String(e.Message), L := 0, col := 0
            if (e.HasOwnProp("JsonLine") && IsInteger(e.JsonLine) && e.JsonLine > 0)
                L := e.JsonLine, col := (e.HasOwnProp("JsonCol") && IsInteger(e.JsonCol)) ? e.JsonCol : 1
            else if RegExMatch(msg, "i)\(\s*(?:l[íi]nea|line)\s*(\d+)\s*,\s*col(?:umna|umn)?\.?\s*(\d+)\s*\)", &mm)
                L := Integer(mm[1]), col := Integer(mm[2])
            det := Trim(RegExReplace(msg, "i)^\s*JSON\s*:\s*"))
            det := Trim(RegExReplace(det, "i)\s*\(\s*(?:l[íi]nea|line)\s*\d+\s*,\s*col[^)]*\)\s*$"))
            if (L > 0) {
                abs := off + BuildImport._PosDeLineaCol(limpio, L, col)
                BuildImport._LineaCol(orig, abs, &bl, &bc)
                ent := BuildImport._Entrada("", I18n.T("import.err.malformado", bl, bc, det), bl, bc)
            } else
                ent := BuildImport._Entrada("", I18n.T("import.err.malformadoSin", det), BuildImport._LineaDe(orig, off + 1))
            r["errores"].Push(ent)
            r["nombreArchivo"] := I18n.T("import.nombrePorDefecto")
            return r
        }
        r["tipo"] := "json", r["obj"] := obj
        ; ---- formato de build (BuildData) ----
        v := ""
        try v := BuildData.Validate(limpio)
        catch as e
            r["errores"].Push(BuildImport._Entrada("", I18n.T("import.err.validar", e.Message)))
        pos := ""                                   ; rutas -> posición (solo si hace falta)
        if IsObject(v) {
            if (v.Has("resumen") && v["resumen"] is Map)
                r["resumen"] := v["resumen"]
            for tipo in ["errores", "avisos"]
                if (v.Has(tipo) && IsObject(v[tipo]))
                    for it in v[tipo] {
                        ruta := "", msg := ""
                        if (it is Map) {
                            ruta := it.Has("ruta") ? String(it["ruta"]) : ""
                            msg := it.Has("msg") ? String(it["msg"]) : ""
                        } else
                            msg := String(it)
                        if !IsObject(pos)
                            pos := BuildImport.PathPositions(limpio)
                        p := BuildImport._PosRuta(pos, ruta)
                        r[tipo].Push(BuildImport._Entrada(ruta, msg, BuildImport._LineaDe(orig, off + p)))
                    }
        }
        ; ---- cabecera y tramos (para el resumen) ----
        b := BuildImport._Get(obj, "build")
        for par in [["nombre", "nombre"], ["clase", "clase"], ["ascendencia", "ascendencia"],
                ["version", "version_juego"], ["autor", "autor"], ["fuente", "fuente"]] {
            x := BuildImport._Get(b, par[2])
            r[par[1]] := IsObject(x) ? "" : Trim(String(x))
        }
        tr := BuildImport._Get(obj, "tramos")
        if (tr is Array) {
            if !IsObject(pos)
                pos := BuildImport.PathPositions(limpio)
            for i, t in tr {
                if !(t is Map)
                    continue
                ruta := "tramos[" (i - 1) "]"
                r["tramos"].Push(Map("desde", BuildImport._Txt0(t, "desde"), "hasta", BuildImport._Txt0(t, "hasta"),
                    "titulo", BuildImport._Txt0(t, "titulo"), "gemas", BuildImport._Largo(t, "gemas"),
                    "bases", BuildImport._Largo(t, "bases"), "ruta", ruta,
                    "linea", BuildImport._LineaDe(orig, off + BuildImport._PosRuta(pos, ruta))))
            }
        }
        if (r["resumen"].Count = 0)                 ; por si BuildData no da resumen
            r["resumen"] := BuildImport._ResumenPropio(obj)
        base := (r["nombre"] != "") ? r["nombre"] : (r["clase"] r["ascendencia"] != "" ? Trim(r["ascendencia"] " " r["clase"]) : "")
        r["nombreArchivo"] := BuildImport.SanitizeName(base)
        if (r["nombreArchivo"] = "")
            r["nombreArchivo"] := I18n.T("import.nombrePorDefecto")
        okV := IsObject(v) && v.Has("ok") ? !!v["ok"] : false
        r["ok"] := okV && r["errores"].Length = 0
        if (!r["ok"] && r["errores"].Length = 0)
            r["errores"].Push(BuildImport._Entrada("", I18n.T("import.err.validar", "?")))
        return r
    }

    ; Nombre de archivo seguro: quita tildes, deja letras ASCII, dígitos, espacios, _ y -.
    static SanitizeName(nombre) {
        static tr := [["á", "a"], ["à", "a"], ["ä", "a"], ["â", "a"], ["ã", "a"], ["é", "e"], ["è", "e"],
            ["ë", "e"], ["ê", "e"], ["í", "i"], ["ì", "i"], ["ï", "i"], ["î", "i"], ["ó", "o"], ["ò", "o"],
            ["ö", "o"], ["ô", "o"], ["õ", "o"], ["ú", "u"], ["ù", "u"], ["ü", "u"], ["û", "u"], ["ñ", "n"],
            ["ç", "c"], ["Á", "A"], ["À", "A"], ["Ä", "A"], ["Â", "A"], ["Ã", "A"], ["É", "E"], ["È", "E"],
            ["Ë", "E"], ["Ê", "E"], ["Í", "I"], ["Ì", "I"], ["Ï", "I"], ["Î", "I"], ["Ó", "O"], ["Ò", "O"],
            ["Ö", "O"], ["Ô", "O"], ["Õ", "O"], ["Ú", "U"], ["Ù", "U"], ["Ü", "U"], ["Û", "U"], ["Ñ", "N"],
            ["Ç", "C"]]
        s := String(nombre)
        for par in tr
            s := StrReplace(s, par[1], par[2], true)
        s := RegExReplace(s, "['’‘``´]", "")
        s := RegExReplace(s, "[^A-Za-z0-9 _\-]", " ")
        s := Trim(RegExReplace(s, "\s+", " "), " _-")
        if (StrLen(s) > 60)
            s := Trim(SubStr(s, 1, 60), " _-")
        if RegExMatch(s, "i)^(CON|PRN|AUX|NUL|COM\d|LPT\d)$")
            s .= "_build"
        return s
    }

    ; Map(ruta -> posición del valor (o de su clave) en el texto JSON). Rutas como las de
    ; BuildData: "" (raíz), "build", "build.nombre", "tramos[0]", "tramos[0].gemas[1].habilidad".
    ; Tolerante: con JSON roto devuelve lo que haya podido recorrer.
    static PathPositions(s) {
        rutas := Map()
        rutas.CaseSense := false
        pos := 1
        try BuildImport._Recorrer(s, &pos, "", rutas, 0)
        return rutas
    }

    ; ---------------------------------------------------------------- internos --
    static _Normalizar(texto) {
        s := StrReplace(StrReplace(String(texto), "`r`n", "`n"), "`r", "`n")
        return StrReplace(s, Chr(0xFEFF), " ")         ; misma longitud: las posiciones no cambian
    }

    ; Objeto {..} principal dentro de s[a..b]: [inicio, fin, puntuación] o "".
    ; Puntuación: 3 = tiene "formato": "hooded-helper-build"; 2 = tiene "tramos" o "build"; 1 = otro.
    ; Si un objeto no se cierra (JSON cortado/roto), va desde su "{" hasta b (el parser dirá dónde falla).
    static _ObjetoPrincipal(s, a, b) {
        mejor := "", intentos := 0, p := a
        while (p <= b && intentos < 40) {
            p := InStr(s, "{", true, p)
            if (!p || p > b)
                break
            intentos++
            fin := BuildImport._Cierre(s, p, b)
            cierra := (fin > 0)
            if !cierra
                fin := b
            trozo := SubStr(s, p, fin - p + 1)
            punt := RegExMatch(trozo, "i)`"formato`"\s*:\s*`"hooded-helper-build`"") ? 3
                : RegExMatch(trozo, "`"(tramos|build)`"\s*:") ? 2 : 1
            ; un objeto de una línea dentro de la prosa ({x}) no cuenta como build si luego hay otro mejor
            if (!IsObject(mejor) || punt > mejor[3] || (punt = mejor[3] && fin - p > mejor[2] - mejor[1]))
                mejor := [p, cierra ? fin : BuildImport._FinSinBlancos(s, p, b), punt]
            if (punt >= 2)
                break
            p := cierra ? fin + 1 : p + 1
        }
        return mejor
    }

    ; Posición de la "}" que cierra la "{" de p (respetando cadenas); 0 si no se cierra antes de b
    static _Cierre(s, p, b) {
        nivel := 0, i := p
        while (i <= b) {
            if !RegExMatch(s, "[{}`"\[\]]", &m, i)
                return 0
            i := m.Pos
            if (i > b)
                return 0
            c := m[0]
            if (c = "`"") {
                if !RegExMatch(s, "\G`"(?:[^`"\\\n]|\\.)*`"", &ms, i)
                    return 0                     ; cadena sin cerrar en la línea
                i += ms.Len
                continue
            }
            if (c = "{" || c = "[")
                nivel++
            else {
                nivel--
                if (nivel = 0)
                    return (c = "}") ? i : 0
            }
            i++
        }
        return 0
    }

    static _FinSinBlancos(s, a, b) {
        while (b > a && InStr(" `t`n", SubStr(s, b, 1)))
            b--
        return b
    }

    static _TipoNoJson(s) {
        t := Trim(s, " `t`n")
        if RegExMatch(t, "i)^(\S*\s*)?https?://\S+\s*$") && !InStr(t, "`n")
            return "enlace"
        if InStr(t, "<PathOfBuilding")
            return "pob"
        compacto := RegExReplace(t, "\s+")
        if (StrLen(compacto) >= 200 && RegExMatch(compacto, "^[A-Za-z0-9_\-+/=]+$"))
            return "pob"
        ; build .txt antigua: cabeceras "# build:", bloques [nivel ...] o consejos HAZ:/COMPRA:...
        n := 0, p := 1
        while (p := RegExMatch(t, "im)^\s*(#\s*(build|clase|ascendencia)\s*:|\[(nivel|clase|siempre|acto|zona|ascendencia)\b|!?\s*(HAZ|COMPRA|VIGILA|INFO)\s*:)", &m, p)) {
            n++, p += m.Len
            if (n >= 2)
                return "txt"
        }
        if RegExMatch(t, "i)https?://(pobb\.in|poe\.ninja|pastebin\.com|maxroll\.gg|mobalytics\.gg)")
            return "enlace"
        return "nojson"
    }

    static _Entrada(ruta, msg, linea := 0, col := 0) => Map("ruta", ruta, "msg", msg, "linea", linea, "col", col)

    ; posición (1-based) de la línea L, columna C (1-based) dentro de s
    static _PosDeLineaCol(s, L, C) {
        p := 1
        Loop L - 1 {
            q := InStr(s, "`n", true, p)
            if !q
                return StrLen(s) + 1
            p := q + 1
        }
        q := InStr(s, "`n", true, p)
        finLinea := q ? q : StrLen(s) + 1
        return Min(p + Max(0, C - 1), finLinea)
    }

    static _LineaCol(s, p, &L, &C) {
        p := Max(1, Min(p, StrLen(s) + 1))
        antes := SubStr(s, 1, p - 1)
        StrReplace(antes, "`n", "`n", true, &n)
        L := n + 1
        q := InStr(antes, "`n", true, -1)
        C := p - q
    }

    static _LineaDe(s, p) {
        BuildImport._LineaCol(s, p, &L, &C)
        return L
    }

    ; ruta -> posición; si no existe (clave que falta), la del objeto que la contiene
    static _PosRuta(pos, ruta) {
        ruta := RegExReplace(Trim(String(ruta)), "^\$\.?", "")
        loop {
            if pos.Has(ruta)
                return pos[ruta]
            if (ruta = "")
                return 1
            if RegExMatch(ruta, "^(.*)\[\d+\]$", &m)
                ruta := m[1]
            else if RegExMatch(ruta, "^(.*)\.[^.\[\]]*$", &m)
                ruta := m[1]
            else
                ruta := ""
        }
    }

    static _Ws(s, p) => RegExMatch(s, "\G\s*", &m, p) ? p + m.Len : p

    static _Recorrer(s, &p, ruta, rutas, prof) {
        p := BuildImport._Ws(s, p)
        if !rutas.Has(ruta)
            rutas[ruta] := p
        if (prof > 64)
            throw Error("profundidad")
        c := SubStr(s, p, 1)
        if (c = "{") {
            p++
            loop {
                p := BuildImport._Ws(s, p)
                c := SubStr(s, p, 1)
                if (c = "}") {
                    p++
                    return
                }
                if (c = ",") {
                    p++
                    continue
                }
                if (c != "`"")
                    throw Error("clave")
                pk := p
                if !RegExMatch(s, "\G`"((?:[^`"\\]|\\.)*)`"", &m, p)
                    throw Error("cadena")
                p += m.Len
                p := BuildImport._Ws(s, p)
                if (SubStr(s, p, 1) != ":")
                    throw Error("dos puntos")
                p++
                sub := (ruta = "") ? m[1] : ruta "." m[1]
                rutas[sub] := pk                      ; la línea de la clave
                BuildImport._Recorrer(s, &p, sub, rutas, prof + 1)
            }
        } else if (c = "[") {
            p++, i := 0
            loop {
                p := BuildImport._Ws(s, p)
                c := SubStr(s, p, 1)
                if (c = "]") {
                    p++
                    return
                }
                if (c = ",") {
                    p++
                    continue
                }
                if (c = "")
                    throw Error("fin")
                BuildImport._Recorrer(s, &p, ruta "[" i "]", rutas, prof + 1)
                i++
            }
        } else if (c = "`"") {
            if !RegExMatch(s, "\G`"(?:[^`"\\]|\\.)*`"", &m, p)
                throw Error("cadena")
            p += m.Len
        } else if RegExMatch(s, "\G[^,\]\}\s]+", &m, p)
            p += m.Len
        else
            throw Error("valor")
    }

    static _Get(o, k) {
        if (o is Map && o.Has(k))
            return o[k]
        return ""
    }

    static _Txt0(o, k) {
        x := BuildImport._Get(o, k)
        return IsObject(x) ? "" : String(x)
    }

    static _Largo(o, k) {
        x := BuildImport._Get(o, k)
        return (x is Array) ? x.Length : 0
    }

    static _Num(m, k) {
        try {
            if (m is Map && m.Has(k))
                return IsNumber(m[k]) ? m[k] + 0 : (m[k] is Array ? m[k].Length : 0)
        }
        return 0
    }

    static _ResumenPropio(obj) {
        res := Map("tramos", 0, "gemas", 0, "bases", 0, "pasivas", 0, "consejos", 0)
        tr := BuildImport._Get(obj, "tramos")
        if (tr is Array) {
            res["tramos"] := tr.Length
            for t in tr
                for k in ["gemas", "bases", "pasivas", "consejos"]
                    res[k] += BuildImport._Largo(t, k)
        }
        return res
    }

    static _Mayus(s) => StrUpper(SubStr(s, 1, 1)) SubStr(s, 2)

    ; ============================================================ construcción ==
    _Construir() {
        C := BuildImport.C, ancho := BuildImport.W, alto := BuildImport.H
        g := Gui("-DPIScale +MinimizeBox -MaximizeBox", I18n.T("import.titulo"))
        this.g := g
        g.BackColor := C.bg
        g.MarginX := 0, g.MarginY := 0
        g.OnEvent("Close", (*) => this.Hide())
        g.OnEvent("Escape", (*) => this.Hide())
        BuildImport._BarraOscura(g.Hwnd)

        ; ---- barra superior (40 px) ----
        this._Rect(0, 0, ancho, 40, C.barra)
        this._Rect(0, 40, ancho, 1, C.borde)
        this._Txt("x14 y0 w300 h40 0x200", I18n.T("import.cabecera"), 14, C.oro, C.barra, 600)
        lg := this._Txt("x" (ancho - 14 - 300) " y0 w300 h40 0x200 Right", I18n.T("import.guia"),
            12, C.oro, C.barra, 600)
        lg.OnEvent("Click", (*) => this.AbrirGuia())

        y0 := 55
        ; ---- columna izquierda: texto ----
        this._Txt("x14 y" y0 " w250 h20", I18n.T("import.pega"), 13, C.oro, C.bg, 600)
        this._Txt("x264 y" (y0 + 2) " w306 h18 Right", I18n.T("import.pegaSub"), 12, C.tenue)
        this.ed := this._CajaEdit(14, y0 + 24, 556, alto - 52 - 14 - (y0 + 24), "Multi VScroll HScroll WantTab", 8, 10)
        this.ed.OnEvent("Change", (*) => this._AlTeclear())
        DllCall("SendMessage", "ptr", this.ed.Hwnd, "uint", 0xC5, "ptr", 0, "ptr", 0)   ; EM_LIMITTEXT: sin límite

        ; ---- columna derecha: validación ----
        this._Rect(584, y0, 1, alto - 52 - 14 - y0, C.borde)
        x := 598, wc := 288
        this._Txt("x" x " y" y0 " w" wc " h20", I18n.T("import.validacion"), 13, C.oro, C.bg, 600)
        this.vIcono := this._Txt("x" x " y" (y0 + 26) " w20 h20", "•", 13, C.tenue, C.bg, 700, "Segoe UI Symbol")
        this.vEstado := this._Txt("x" (x + 22) " y" (y0 + 26) " w" (wc - 22) " h20", "", 13, C.txt, C.bg, 600)
        this.vDetalle := this._Txt("x" (x + 22) " y" (y0 + 48) " w" (wc - 22) " h50", "", 12, C.txt3)
        this.vDetalle.OnEvent("Click", (*) => this.IrAEntrada(1))
        y := y0 + 102
        this.vCampos := Map()
        for k in ["nombre", "clase", "ascendencia", "version", "autor", "fuente"] {
            this._Txt("x" x " y" y " w96 h19", I18n.T("import.campo." k), 12, C.txt3)
            this.vCampos[k] := this._Txt("x" (x + 96) " y" y " w" (wc - 96) " h19", "", 12, C.txt)
            y += 20
        }
        y += 6
        this.vCuentas := Map()
        bw := 54, gap := (wc - 5 * bw) / 4
        for i, k in BuildImport.Cuentas {
            bx := Round(x + (i - 1) * (bw + gap))
            this._Marco(bx, y, bw, 46, C.borde)
            this._Rect(bx + 1, y + 1, bw - 2, 44, C.campo)
            num := this._Txt(Format("x{} y{} w{} h24 Center", bx + 1, y + 3, bw - 2), "0", 17, C.txt, C.campo, 600)
            this._Txt(Format("x{} y{} w{} h16 Center", bx + 1, y + 27, bw - 2),
                I18n.T("import.cuenta." k), 11, C.tenue, C.campo)
            this.vCuentas[k] := num
        }
        y += 56
        this.vListaTit := this._Txt("x" x " y" y " w" wc " h18", "", 12, C.txt2, C.bg, 600)
        y += 20
        this.yLista := y
        this.yFinLista := alto - 52 - 10
        this.vFilas := []
        Loop BuildImport.FILAS {
            i := A_Index
            t := this._Txt("x" x " y" y " w" wc " h16", "", 12, C.txt3)
            t.OnEvent("Click", this._Cb("IrAEntrada", i))
            t.Visible := false
            this.vFilas.Push(t)
        }

        ; ---- pie (52 px) ----
        this._Rect(0, alto - 52, ancho, 1, C.borde)
        this._Rect(0, alto - 51, ancho, 51, C.barra)
        this._Txt("x14 y" (alto - 41) " w56 h30 0x200", I18n.T("import.archivo"), 12, C.txt2, C.barra)
        this._Txt("x70 y" (alto - 41) " w54 h30 0x200 Right", "builds\", 12, C.tenue, C.barra, 400, "Consolas")
        this.edArchivo := this._CajaEdit(126, alto - 41, 196, 30, "-Multi", 6, 6)
        this.edArchivo.OnEvent("Change", (*) => this._AlCambiarArchivo())
        this._Txt("x324 y" (alto - 41) " w44 h30 0x200", ".json", 12, C.tenue, C.barra, 400, "Consolas")
        bx := ancho - 14 - 166
        this.btnGuardar := this._Boton(bx, alto - 41, 166, 30, I18n.T("import.guardar"), true, "_BotonGuardar")
        bx -= 8 + 120
        this._Boton(bx, alto - 41, 120, 30, I18n.T("import.pegar"), false, "_Pegar", 0xE77F)
        bx -= 8 + 124
        this._Boton(bx, alto - 41, 124, 30, I18n.T("import.abrir"), false, "_Abrir", 0xE8E5)
        bx -= 8 + 80
        this._Boton(bx, alto - 41, 80, 30, I18n.T("import.cerrar"), false, "Hide")

        HotIfWinActive("ahk_id " g.Hwnd)
        Hotkey("^s", (*) => this.Preview(), "On")
        HotIfWinActive()
    }

    ; ================================================================= pintar ==
    _Pintar() {
        C := BuildImport.C
        r := this.ultimo
        ; ---- estado ----
        n := BuildImport.SanitizeName(this.edArchivo.Value)
        destino := (n = "") ? "" : "builds\" n ".json"
        existe := (n != "" && FileExist(this.dirBuilds "\" n ".json"))
        guardable := r["ok"] && n != ""
        if r["vacio"] {
            icono := "•", colIcono := C.tenue, estado := I18n.T("import.est.esperando"), colEstado := C.txt2
            detalle := I18n.T("import.det.esperando")
        } else if !r["ok"] {
            icono := "✗", colIcono := C.rojo, colEstado := C.rojo
            estado := I18n.T("import.est." (r["tipo"] = "json" ? "noGuardable" : r["tipo"]))
            detalle := (r["tipo"] = "json") ? I18n.T(r["errores"].Length = 1 ? "import.det.errores1" : "import.det.erroresN", r["errores"].Length)
                : (r["tipo"] = "malformado") ? I18n.T("import.det.malformado", r["errores"][1]["linea"])
                : BuildImport._Mayus(r["errores"][1]["msg"])
        } else if (n = "") {
            icono := "✗", colIcono := C.rojo, estado := I18n.T("import.est.faltaNombre"), colEstado := C.rojo
            detalle := I18n.T("import.det.faltaNombre")
        } else {
            limpio := !r["avisos"].Length
            icono := limpio ? "✓" : "!", colIcono := limpio ? C.verde : C.naranja
            estado := limpio ? I18n.T("import.est.lista") : I18n.T("import.est.avisos")
            colEstado := limpio ? C.verde : C.naranja
            detalle := I18n.T(existe ? "import.det.seGuardaraExiste" : "import.det.seGuardara", destino)
        }
        colDetalle := C.txt3
        if (this.msg != "")
            detalle := this.msg, colDetalle := this.msgColor
        this.vIcono.Value := icono
        this._Recolorear(this.vIcono, colIcono)
        this.vEstado.Value := estado
        this._Recolorear(this.vEstado, colEstado)
        this.vDetalle.Value := detalle
        this._Recolorear(this.vDetalle, colDetalle)
        this._BotonActivo(this.btnGuardar, guardable)

        ; ---- cabecera de la build ----
        esJson := (r["tipo"] = "json")
        for k, ctl in this.vCampos {
            v := r[k]
            if (v = "") {
                falta := esJson && (k = "nombre" || k = "clase")
                ctl.Value := falta ? I18n.T("import.falta") : "—"
                this._Recolorear(ctl, falta ? C.naranja : C.tenue)
            } else {
                ctl.Value := this._CortarFinal(ctl, v, 192)
                this._Recolorear(ctl, k = "nombre" ? C.oro : C.txt)
            }
        }
        ; ---- cuentas ----
        for k, ctl in this.vCuentas {
            v := esJson ? BuildImport._Num(r["resumen"], k) : 0
            ctl.Value := esJson ? v : "—"
            col := !esJson ? C.tenue : (k = "tramos" && v = 0) ? C.rojo : C.txt
            this._Recolorear(ctl, col)
        }
        ; ---- lista: errores + avisos (clic = ir al sitio) o, si no hay, los tramos ----
        ent := []
        for e in r["errores"]
            ent.Push(Map("tipo", "error", "texto", (e["ruta"] != "" ? e["ruta"] ": " : "") e["msg"], "linea", e["linea"], "col", e["col"]))
        for a in r["avisos"]
            ent.Push(Map("tipo", "aviso", "texto", (a["ruta"] != "" ? a["ruta"] ": " : "") a["msg"], "linea", a["linea"], "col", a["col"]))
        if r["vacio"] || !ent.Length && !r["tramos"].Length
            tit := "", ent := []
        else if ent.Length {
            ne := r["errores"].Length, na := r["avisos"].Length
            tit := (ne && na) ? I18n.T("import.lista.ambos", ne, na) : ne ? I18n.T("import.lista.errores", ne) : I18n.T("import.lista.avisos", na)
            if (r["tipo"] != "json" && r["tipo"] != "malformado")
                ent := [], tit := I18n.T("import.lista.ayuda")
        } else {
            tit := I18n.T("import.lista.tramos")
            for t in r["tramos"]
                ent.Push(Map("tipo", "tramo", "linea", t["linea"], "col", 0,
                    "texto", I18n.T("import.tramo", t["desde"], t["hasta"], t["titulo"], t["gemas"], t["bases"])))
        }
        if (r["tipo"] != "json" && r["tipo"] != "malformado" && !r["vacio"]) {
            ; pegaron otra cosa: explicar los pasos en vez de una lista
            for paso in StrSplit(I18n.T("import.pasos"), "`n")
                ent.Push(Map("tipo", "paso", "texto", paso, "linea", 0, "col", 0))
        }
        this.vListaTit.Value := tit
        this.vListaTit.Visible := (tit != "")
        this._PintarLista(ent)
        this._Redibujar()
    }

    _PintarLista(ent) {
        C := BuildImport.C, wc := 288
        this.lista := []
        y := this.yLista, yFin := this.yFinLista
        hLinea := this._AltoTexto(this.vFilas[1], "X", wc)
        filas := this.vFilas.Length
        dos := (ent.Length * 2 * hLinea <= yFin - y)          ; si caben, hasta 2 líneas por entrada
        for i, ctl in this.vFilas {
            if (i > ent.Length || y + hLinea > yFin) {
                ctl.Visible := false
                continue
            }
            e := ent[i]
            pre := (e["linea"] > 0 && e["tipo"] != "tramo") ? "L" e["linea"] " · " : ""
            txt := pre e["texto"]
            ultima := (i = filas || y + 2 * hLinea > yFin) && ent.Length > i
            if ultima {
                txt := I18n.T("import.yMas", ent.Length - i + 1)
                e := Map("tipo", "mas", "linea", 0, "col", 0)
            }
            if dos && !ultima {
                h := Min(2 * hLinea, this._AltoTexto(ctl, txt, wc))
                if (h > hLinea)
                    txt := this._CortarDos(ctl, txt, wc)
            } else {
                h := hLinea
                txt := this._CortarFinal(ctl, txt, wc - 2)
            }
            col := (e["tipo"] = "error") ? C.rojo : (e["tipo"] = "aviso") ? C.naranja
                : (e["tipo"] = "tramo") ? C.txt : (e["tipo"] = "paso") ? C.txt2 : C.tenue
            ctl.Value := txt
            ctl.Move(, y, , h)
            this._Recolorear(ctl, col)
            ctl.Visible := true
            this.lista.Push(e)
            y += h + 3
        }
    }

    _AlTeclear() {
        this.msg := ""
        SetTimer(this._valFn, -BuildImport.RETARDO)
    }

    _AlCambiarArchivo() {
        v := this.edArchivo.Value
        this.nombreManual := (v != "" && v != this.nombreAuto)
        this.msg := ""
        if IsObject(this.ultimo)
            this._Pintar()
    }

    _Msg(texto, color) {
        this.msg := texto, this.msgColor := color
        if IsObject(this.ultimo)
            this._Pintar()
    }

    _BotonGuardar() => this.Preview()
    _Abrir() => this.OpenFile()

    _Pegar() {
        t := ""
        try t := A_Clipboard
        if (Trim(t, " `t`r`n") = "") {
            this._Msg(I18n.T("import.portapapelesVacio"), BuildImport.C.naranja)
            return
        }
        this.SetText(t)
        this.msg := ""
        this.Validate()
        try {
            this.ed.Focus()
            SendMessage(0xB1, 0, 0, this.ed)
            SendMessage(0xB7, 0, 0, this.ed)
        }
    }

    ; Clic en la entrada i de la lista: selecciona su línea en el cuadro de texto
    IrAEntrada(i) {
        if (i < 1 || i > this.lista.Length)
            return false
        e := this.lista[i]
        if (e["linea"] < 1)
            return false
        return this.IrALinea(e["linea"], e["col"])
    }

    ; Selecciona la línea n del cuadro (sin los espacios de la izquierda). Con col > 0 (error de
    ; sintaxis) selecciona desde esa columna hasta el final de la línea (o el carácter, si es el último).
    IrALinea(n, col := 0) {
        lineas := StrSplit(this.ed.Value, "`n", "`r")
        if (n < 1 || n > lineas.Length)
            return false
        pos := 0
        Loop n - 1
            pos += StrLen(lineas[A_Index]) + 2
        l := lineas[n], largo := StrLen(l)
        sangria := StrLen(l) - StrLen(LTrim(l, " `t"))
        ini := pos + sangria, fin := pos + largo
        if (col > 0) {
            ini := pos + Min(col - 1, largo)
            if (ini >= fin)
                ini := Max(pos, fin - 1)
        }
        if (fin <= ini)
            fin := Min(ini + 1, pos + largo)
        try {
            this.ed.Focus()
            SendMessage(0xB1, ini, fin, this.ed)    ; EM_SETSEL
            SendMessage(0xB7, 0, 0, this.ed)        ; EM_SCROLLCARET
        }
        this.selIni := ini, this.selFin := fin
        return true
    }

    AbrirGuia() {
        nombres := (I18n.Lang = "en") ? ["HOW_TO_CREATE_A_BUILD.md", "COMO_CREAR_UNA_BUILD.md"]
            : ["COMO_CREAR_UNA_BUILD.md", "HOW_TO_CREATE_A_BUILD.md"]
        f := ""
        for nom in nombres
            for d in [this.dirBuilds, this.dirLib != "" ? this.dirLib "\..\builds" : ""]
                if (f = "" && d != "" && FileExist(d "\" nom))
                    f := d "\" nom
        if (f = "") {
            this._Msg(I18n.T("import.sinGuia"), BuildImport.C.naranja)
            return false
        }
        try Run('"' f '"')
        catch {
            try Run('notepad.exe "' f '"')
        }
        return true
    }

    ; ================================================================ helpers UI ==
    ; (copiados del estilo de SettingsWindow.ahk)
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

    _CajaEdit(x, y, w, h, opts, pv, ph, color := "e8e6e3") {
        C := BuildImport.C
        this._Marco(x, y, w, h, C.borde)
        this._Rect(x + 1, y + 1, w - 2, h - 2, C.campo)
        this._Fuente(12, color, 400, "Consolas")
        ed := this.g.Add("Edit", Format("x{} y{} w{} h{} -E0x200 Background{} c{} {}",
            x + ph, y + pv, w - 2 * ph, h - 2 * pv, C.campo, color, opts))
        try DllCall("uxtheme\SetWindowTheme", "ptr", ed.Hwnd, "str", "DarkMode_Explorer", "ptr", 0)
        return ed
    }

    ; Botón plano: borde + Text clicable (+ icono de Segoe Fluent/MDL2 si existe la fuente)
    ; Devuelve {t, marco, fondos, primario} para poder atenuarlo (_BotonActivo)
    _Boton(x, y, w, h, texto, primario, metodo, icono := 0) {
        C := BuildImport.C
        fondo := primario ? C.oro : C.btn
        color := primario ? C.bg : C.txt
        marco := this._Marco(x, y, w, h, primario ? C.oro : C.btnBorde)
        cb := this._Cb(metodo)
        fondos := []
        if (icono && this.iconos != "") {
            t := this._Txt(Format("x{} y{} h{} 0x200", x + 1, y + 1, h - 2), texto, 13, color, fondo, 600)
            tw := this._AnchoTexto(t, texto)
            ix := x + (w - (tw + 21)) // 2
            fondos.Push(this._Rect(x + 1, y + 1, ix - x - 1, h - 2, fondo))
            ic := this._Txt(Format("x{} y{} w21 h{} 0x200", ix, y + 1, h - 2), Chr(icono), 12, color, fondo, 400, this.iconos)
            t.Move(ix + 21, , x + w - 1 - (ix + 21))
            ic.OnEvent("Click", cb)
            fondos.Push(ic)
        } else
            t := this._Txt(Format("x{} y{} w{} h{} 0x200 Center", x + 1, y + 1, w - 2, h - 2), texto, 13, color, fondo, 600)
        t.OnEvent("Click", cb)
        return {t: t, marco: marco, fondos: fondos, primario: primario, activo: true}
    }

    ; Primario activo = dorado; inactivo = gris (sigue siendo clicable: Save explica por qué no guarda)
    _BotonActivo(btn, activo) {
        C := BuildImport.C
        if (btn.activo = activo)
            return
        btn.activo := activo
        fondo := activo ? C.oro : C.btn
        borde := activo ? C.oro : C.btnBorde
        for m in btn.marco
            this._Recolorear(m, , borde)
        this._Recolorear(btn.t, activo ? C.bg : C.tenue, fondo)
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

    ; Alto (px) que ocupa texto con saltos `n en un Text de ancho w (cuenta el ajuste de línea)
    _AltoTexto(ctrl, texto, w) {
        hdc := DllCall("GetDC", "ptr", ctrl.Hwnd, "ptr")
        hf := SendMessage(0x31, 0, 0, ctrl)
        old := DllCall("SelectObject", "ptr", hdc, "ptr", hf, "ptr")
        rc := Buffer(16, 0)
        NumPut("int", w, rc, 8)
        ; DT_CALCRECT | DT_WORDBREAK | DT_NOPREFIX | DT_EDITCONTROL
        h := DllCall("DrawTextW", "ptr", hdc, "str", texto, "int", -1, "ptr", rc, "uint", 0x400 | 0x10 | 0x800 | 0x2000)
        DllCall("SelectObject", "ptr", hdc, "ptr", old)
        DllCall("ReleaseDC", "ptr", ctrl.Hwnd, "ptr", hdc)
        return Max(h, NumGet(rc, 12, "int"))
    }

    ; Corta por el final con "…" hasta que quepa en w px
    _CortarFinal(ctrl, texto, w) {
        if (this._AnchoTexto(ctrl, texto) <= w)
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

    ; Corta por el final para que ocupe como mucho 2 líneas de ancho w
    _CortarDos(ctrl, texto, w) {
        h1 := this._AltoTexto(ctrl, "X", w)
        if (this._AltoTexto(ctrl, texto, w) <= 2 * h1)
            return texto
        n := StrLen(texto)
        while (n > 1) {
            n -= Max(1, n // 16)
            s := RTrim(SubStr(texto, 1, n)) "…"
            if (this._AltoTexto(ctrl, s, w) <= 2 * h1)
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

    _Redibujar() {
        ; RDW_INVALIDATE | RDW_ERASE | RDW_ALLCHILDREN | RDW_UPDATENOW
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
}
