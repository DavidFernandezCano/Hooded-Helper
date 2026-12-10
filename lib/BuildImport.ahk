#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\Tips.ahk
#Include %A_LineFile%\..\I18n.ahk
; =============================================================================
; BuildImport.ahk — ventana "Importar build" de Hooded Helper
;
;   bi := BuildImport(dir "\builds", dir "\lib")
;   bi.OnImported := (ruta, meta) => ...   ; tras guardar: ruta del .txt y Map de cabecera
;                                         ;   (Tips.ReadBuildHeader + bloques, consejos, ignoradas)
;   bi.Show()                    ; o bi.Show(texto) para abrirla con un texto ya pegado
;   bi.Hide(), bi.IsVisible()
;   bi.SetText(t), bi.GetText()  ; texto del cuadro grande (con `n)
;   r := bi.Validate()           ; analiza ya y repinta (lo hace solo 400 ms después de teclear)
;   ruta := bi.Save(sobrescribir := -1)   ; -1 = preguntar si existe, 1 = sustituir, 0 = no. "" si no guarda
;   bi.ultimo                    ; último resultado de Validate()
;
; Estáticos (sin ventana):
;   BuildImport.Clean(texto, &offset)    ; quita las ``` de un chat (y la prosa de alrededor) y las
;                                        ;   líneas vacías de los bordes; offset = líneas quitadas arriba
;   BuildImport.Analyze(texto, dirTmp)   ; Map: ok, vacio, texto (limpio), offset, nombre, clase,
;                                        ;   ascendencia, version, autor, fuente, bloques, consejos,
;                                        ;   ignoradas [Map(linea, texto, motivo)], largas [nº línea],
;                                        ;   avisos [texto], errores [texto], nombreArchivo
;   BuildImport.SanitizeName(nombre)     ; letras ASCII, dígitos, espacios, _ y - ("" si no queda nada)
;
; La validación usa el mismo analizador que el programa: escribe el texto limpio en una carpeta
; temporal y carga ahí una instancia de Tips como build (Stats() e ignoradas). Los números de línea
; que se muestran son los del cuadro de texto tal como se pegó (con las ``` incluidas).
; Se guarda en <dirBuilds>\<NombreSaneado>.txt (UTF-8 con BOM, CRLF), sin las ```.
; dirLib es opcional: Tips.ahk ya va por #Include; solo se usa como respaldo para encontrar
; builds\COMO_CREAR_UNA_BUILD.md (<dirLib>\..\builds) si no está en dirBuilds.
; Estilo: el de SettingsWindow (tema oscuro, botones planos). Ctrl+S guarda, Esc cierra.
; Textos: I18n.T("import.*") (lang\es.ini / lang\en.ini); los motivos de r["ignoradas"] y los textos de
; avisos/errores salen en el idioma activo.
; =============================================================================

class BuildImport {
    static C := {bg: "101012", barra: "16161a", campo: "0b0b0d", borde: "2c2c30", btn: "1c1c20",
        btnBorde: "3a3a40", txt: "e8e6e3", txt2: "b8b4ad", txt3: "a9a59e", tenue: "8f8a83",
        oro: "e0b56a", verde: "7cc47f", naranja: "f0a35e", rojo: "ff7a6b", azul: "9fb4c8", lila: "c9a8ff"}
    static W := 900
    static H := 560
    static RETARDO := 400            ; ms tras teclear hasta validar
    static MAX_CHARS := 110
    static TMP_NOMBRE := "__hh_validar__"
    static Clases := ["Warrior", "Mercenary", "Ranger", "Huntress", "Monk", "Witch", "Sorceress",
        "Druid", "Duelist", "Shadow"]

    __New(dirBuilds, dirLib := "") {
        this.dirBuilds := RTrim(String(dirBuilds), "\/")
        this.dirLib := RTrim(String(dirLib), "\/")
        this.dirTmp := A_Temp "\HoodedHelper_import_" DllCall("GetCurrentProcessId", "uint")
        this.OnImported := (*) => 0
        this.ultimo := ""
        this.nValidaciones := 0
        this.nombreAuto := ""            ; último nombre de archivo propuesto automáticamente
        this.nombreManual := false       ; el usuario ha escrito su propio nombre de archivo
        this.msg := "", this.msgColor := ""
        this.mostrada := false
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
        try DirDelete(this.dirTmp, true)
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
        r := BuildImport.Analyze(this.GetText(), this.dirTmp)
        this.ultimo := r
        this.nValidaciones += 1
        if !this.nombreManual {
            this.nombreAuto := r["nombreArchivo"]
            this.edArchivo.Value := this.nombreAuto
        }
        this._Pintar()
        return r
    }

    ; Guarda la build en <dirBuilds>\<nombre>.txt y llama a OnImported(ruta, meta).
    ; sobrescribir: -1 = preguntar si ya existe, 1 = sustituir sin preguntar, 0 = no sustituir.
    Save(sobrescribir := -1) {
        C := BuildImport.C
        r := this.Validate()
        if !r["ok"] {
            this._Msg(BuildImport._Mayus(r["errores"][1]), C.rojo)
            return ""
        }
        n := BuildImport.SanitizeName(this.edArchivo.Value)
        if (n = "") {
            this._Msg(I18n.T("import.sinNombre"), C.rojo)
            return ""
        }
        ruta := this.dirBuilds "\" n ".txt"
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
            if !DirExist(this.dirBuilds)
                DirCreate(this.dirBuilds)
            tmp := ruta ".tmp"
            f := FileOpen(tmp, "w", "UTF-8")
            f.Write(StrReplace(RTrim(r["texto"], "`n") "`n", "`n", "`r`n"))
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
        meta := Tips.ReadBuildHeader(ruta)
        meta["bloques"] := r["bloques"], meta["consejos"] := r["consejos"]
        meta["ignoradas"] := r["ignoradas"].Length
        this._Msg(I18n.T("import.guardada", n, r["consejos"]), C.verde)
        cb := this.OnImported
        try cb(ruta, meta)
        catch as e
            this._Msg(I18n.T("import.guardadaFallo", n, e.Message), C.naranja)
        return ruta
    }

    ; ============================================================== estáticos ==
    ; Quita las vallas ``` (o ~~~) de un chat y lo que haya fuera de ellas, y las líneas vacías
    ; de los bordes. offset = nº de líneas del texto original que quedan por encima del resultado.
    static Clean(texto, &offset := 0) {
        s := StrReplace(StrReplace(String(texto), "`r`n", "`n"), "`r", "`n")
        s := StrReplace(s, Chr(0xFEFF), "")
        lineas := StrSplit(s, "`n")
        vallas := []
        for i, l in lineas
            if RegExMatch(l, "^\s*(``````|~~~)")
                vallas.Push(i)
        ini := 1, fin := lineas.Length
        if (vallas.Length >= 2) {
            ; primer bloque de código que parezca una build (cabecera o [bloque]); si no, el primero
            ini := vallas[1] + 1, fin := vallas[2] - 1
            k := 1
            while (k + 1 <= vallas.Length) {
                a := vallas[k] + 1, b := vallas[k + 1] - 1, pareceBuild := false
                Loop Max(0, b - a + 1)
                    if RegExMatch(lineas[a + A_Index - 1], "i)^\s*(#\s*build\s*[:=]|\[)") {
                        pareceBuild := true
                        break
                    }
                if pareceBuild {
                    ini := a, fin := b
                    break
                }
                k += 2
            }
        } else if (vallas.Length = 1) {
            ; una sola valla: se queda el lado con más líneas con texto
            v := vallas[1], antes := 0, despues := 0
            for i, l in lineas
                if (Trim(l) != "" && i != v)
                    (i < v) ? antes++ : despues++
            if (despues >= antes)
                ini := v + 1
            else
                fin := v - 1
        }
        while (ini <= fin && Trim(lineas[ini], " `t") = "")
            ini++
        while (fin >= ini && Trim(lineas[fin], " `t") = "")
            fin--
        offset := ini - 1
        out := ""
        Loop Max(0, fin - ini + 1)
            out .= (A_Index = 1 ? "" : "`n") RTrim(lineas[ini + A_Index - 1], " `t")
        return out
    }

    ; Valida el texto con el analizador de Tips.ahk (ver cabecera del archivo).
    static Analyze(texto, dirTmp := "") {
        r := Map("ok", false, "vacio", false, "texto", "", "offset", 0, "nombre", "", "clase", "",
            "ascendencia", "", "version", "", "autor", "", "fuente", "", "bloques", 0, "consejos", 0,
            "ignoradas", [], "largas", [], "avisos", [], "errores", [], "nombreArchivo", "")
        limpio := BuildImport.Clean(texto, &off)
        r["texto"] := limpio, r["offset"] := off
        if (Trim(limpio, " `t`n") = "") {
            r["vacio"] := true
            r["errores"].Push(I18n.T("import.err.vacio"))
            return r
        }
        if (dirTmp = "")
            dirTmp := A_Temp "\HoodedHelper_import"
        ruta := dirTmp "\" BuildImport.TMP_NOMBRE ".txt"
        try {
            DirCreate(dirTmp)
            f := FileOpen(ruta, "w", "UTF-8")
            f.Write(limpio)
            f.Close()
        } catch as e {
            r["errores"].Push(I18n.T("import.err.tmp", e.Message))
            return r
        }
        tp := Tips("", "", ruta)
        tp.Load()
        st := tp.Stats()
        r["bloques"] := st["bloquesBuild"], r["consejos"] := st["consejosBuild"]
        lineas := StrSplit(limpio, "`n")
        for _, s in tp.ignoradas
            if RegExMatch(s, "^[^:]*:(\d+): (.*)$", &m)
                r["ignoradas"].Push(Map("linea", Integer(m[1]) + off, "texto", m[2],
                    "motivo", BuildImport._Motivo(lineas, Integer(m[1]))))
        for _, e in tp.errores
            r["errores"].Push(I18n.T("import.err.leer", e))
        cab := IsObject(tp.BuildInfo()) ? tp.BuildInfo() : Tips.ReadBuildHeader(ruta)
        for k in ["nombre", "clase", "ascendencia", "version", "autor", "fuente"]
            r[k] := cab[k]
        if (r["nombre"] = BuildImport.TMP_NOMBRE)
            r["nombre"] := ""
        for i, l in lineas
            if RegExMatch(Trim(l), "i)^!?\s*(HAZ|COMPRA|VIGILA|INFO)\s*:\s*(.*)$", &m)
                && StrLen(Trim(m[2])) > BuildImport.MAX_CHARS
                r["largas"].Push(i + off)

        ; cabeceras que Tips acepta pero que seguramente están mal: [clase Witch nivl 3] se lee
        ; como la clase «Witch nivl 3» y ese bloque no saldría nunca
        for i, l in lineas {
            if !RegExMatch(Trim(l), "^\[([^\]]*)\]", &mh)
                continue
            enClase := false, claseCab := ""
            for _, pal in StrSplit(Trim(RegExReplace(mh[1], "[\s,]+", " ")), " ") {
                if Tips.KW.Has(StrLower(pal)) {
                    if enClase
                        break
                    enClase := (Tips.KW[StrLower(pal)] = "clase")
                    continue
                }
                if enClase
                    claseCab .= (claseCab = "" ? "" : " ") pal
            }
            if (claseCab = "")
                continue
            sospechosa := RegExMatch(claseCab, "\d")
            if (!sospechosa && InStr(claseCab, " "))
                for _, cb in BuildImport.Clases
                    if (StrLower(StrSplit(claseCab, " ")[1]) = StrLower(cb))
                        sospechosa := true
            if sospechosa
                r["avisos"].Push(I18n.T("import.aviso.claseRara", i + off, claseCab))
        }

        ; ---- errores (impiden guardar) ----
        if (r["consejos"] = 0) {
            compacto := RegExReplace(limpio, "\s+")
            if RegExMatch(limpio, "i)^\s*https?://\S+\s*$")
                r["errores"].Push(I18n.T("import.err.enlace"))
            else if (StrLen(compacto) >= 200 && RegExMatch(compacto, "^[A-Za-z0-9_\-+/=]+$"))
                r["errores"].Push(I18n.T("import.err.pob"))
            else
                r["errores"].Push(I18n.T("import.err.sinConsejos"))
        }
        base := (r["nombre"] != "") ? r["nombre"] : (r["clase"] != "" ? Trim(r["ascendencia"] " " r["clase"]) : "")
        r["nombreArchivo"] := BuildImport.SanitizeName(base)
        if (r["nombreArchivo"] = "")
            r["nombreArchivo"] := I18n.T("import.nombrePorDefecto")
        ; ---- avisos (se puede guardar igualmente; sin consejos ya lo explica el error) ----
        if (r["consejos"] = 0) {
            r["ok"] := false
            return r
        }
        if (r["nombre"] = "")
            r["avisos"].Push(I18n.T("import.aviso.faltaBuild"))
        if (r["clase"] = "")
            r["avisos"].Push(I18n.T("import.aviso.faltaClase"))
        else {
            conocida := false
            for _, cl in BuildImport.Clases
                if (StrLower(Trim(r["clase"])) = StrLower(cl))
                    conocida := true
            if !conocida
                r["avisos"].Push(I18n.T("import.aviso.claseDesconocida", r["clase"]))
        }
        if (r["version"] = "")
            r["avisos"].Push(I18n.T("import.aviso.faltaVersion"))
        if r["largas"].Length
            r["avisos"].Push(I18n.T(r["largas"].Length = 1 ? "import.aviso.larga1" : "import.aviso.largaN",
                r["largas"].Length, BuildImport.MAX_CHARS, BuildImport._ListaNums(r["largas"], 4)))
        if (r["consejos"] > 0 && r["consejos"] < 40)
            r["avisos"].Push(I18n.T("import.aviso.pocos", r["consejos"]))
        else if (r["consejos"] > 80)
            r["avisos"].Push(I18n.T("import.aviso.muchos", r["consejos"]))

        r["ok"] := (r["errores"].Length = 0)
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

    static _Motivo(lineas, nl) {
        l := (nl >= 1 && nl <= lineas.Length) ? Trim(lineas[nl], " `t") : ""
        if RegExMatch(l, "^\[")
            return I18n.T("import.motivo.cabecera")
        if RegExMatch(l, "i)^(!?)\s*(HAZ|COMPRA|VIGILA|INFO)\s*:\s*(.*)$", &m)
            return (Trim(m[3]) = "") ? I18n.T("import.motivo.vacio") : I18n.T("import.motivo.sinBloque")
        if RegExMatch(l, "i)^!?\s*(HAZ|COMPRA|VIGILA|INFO)\b")
            return I18n.T("import.motivo.faltaDosPuntos")
        if RegExMatch(l, "^(``````|~~~)")
            return I18n.T("import.motivo.valla")
        return I18n.T("import.motivo.noReconocida")
    }

    static _MotivoCorto(m) {
        for id in ["cabecera", "vacio", "sinBloque", "faltaDosPuntos", "valla", "noReconocida"]
            if (m == I18n.T("import.motivo." id))
                return I18n.T("import.corto." id)
        return m
    }

    static _ListaNums(arr, maxN) {
        s := ""
        for i, n in arr {
            if (i > maxN) {
                s .= "…"
                break
            }
            s .= (i = 1 ? "" : ", ") n
        }
        return I18n.T((arr.Length = 1) ? "import.linea" : "import.lineas", s)
    }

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
        lg := this._Txt("x" (ancho - 14 - 260) " y0 w260 h40 0x200 Right", I18n.T("import.guia"),
            12, C.oro, C.barra, 600)
        lg.OnEvent("Click", (*) => this.AbrirGuia())

        y0 := 55
        ; ---- columna izquierda: texto ----
        this._Txt("x14 y" y0 " w250 h20", I18n.T("import.pega"), 13, C.oro, C.bg, 600)
        this._Txt("x264 y" (y0 + 2) " w306 h18 Right", I18n.T("import.pegaSub"), 12, C.tenue)
        this.ed := this._CajaEdit(14, y0 + 24, 556, alto - 52 - 14 - (y0 + 24), "Multi VScroll WantTab", 8, 10)
        this.ed.OnEvent("Change", (*) => this._AlTeclear())
        DllCall("SendMessage", "ptr", this.ed.Hwnd, "uint", 0xC5, "ptr", 0, "ptr", 0)   ; EM_LIMITTEXT: sin límite

        ; ---- columna derecha: validación ----
        this._Rect(584, y0, 1, alto - 52 - 14 - y0, C.borde)
        x := 598, wc := 288
        this._Txt("x" x " y" y0 " w" wc " h20", I18n.T("import.validacion"), 13, C.oro, C.bg, 600)
        this.vIcono := this._Txt("x" x " y" (y0 + 26) " w20 h20", "•", 13, C.tenue, C.bg, 700, "Segoe UI Symbol")
        this.vEstado := this._Txt("x" (x + 22) " y" (y0 + 26) " w" (wc - 22) " h20", "", 13, C.txt, C.bg, 600)
        this.vDetalle := this._Txt("x" (x + 22) " y" (y0 + 48) " w" (wc - 22) " h50", "", 12, C.txt3)
        y := y0 + 102
        this.vCampos := Map()
        for k in ["nombre", "clase", "ascendencia", "version", "autor", "fuente"] {
            this._Txt("x" x " y" y " w96 h19", I18n.T("import.campo." k), 12, C.txt3)
            this.vCampos[k] := this._Txt("x" (x + 96) " y" y " w" (wc - 96) " h19", "", 12, C.txt)
            y += 20
        }
        y += 6
        this.vCuentas := Map()
        for i, k in ["bloques", "consejos", "ignoradas"] {
            bx := x + (i - 1) * 99
            this._Marco(bx, y, 90, 48, C.borde)
            this._Rect(bx + 1, y + 1, 88, 46, C.campo)
            num := this._Txt(Format("x{} y{} w{} h24 Center", bx + 1, y + 4, 88), "0", 17, C.txt, C.campo, 600)
            this._Txt(Format("x{} y{} w{} h16 Center", bx + 1, y + 28, 88),
                I18n.T("import.cuenta." k), 11, C.tenue, C.campo)
            this.vCuentas[k] := num
        }
        y += 58
        this.vAvisos := this._Txt("x" x " y" y " w" wc " h16", "", 12, C.naranja)
        this.vIgnTit := this._Txt("x" x " y" y " w" wc " h18", "", 12, C.txt2, C.bg, 600)
        this.vIgnTit.OnEvent("Click", (*) => this._IrAIgnorada())
        this.vIgn := this._Txt("x" x " y" y " w" wc " h16", "", 12, C.txt3, C.bg, 400, "Consolas")
        this.vIgn.OnEvent("Click", (*) => this._IrAIgnorada())
        this.yDetalles := y
        this.yFinDetalles := alto - 52 - 14

        ; ---- pie (52 px) ----
        this._Rect(0, alto - 52, ancho, 1, C.borde)
        this._Rect(0, alto - 51, ancho, 51, C.barra)
        this._Txt("x14 y" (alto - 41) " w56 h30 0x200", I18n.T("import.archivo"), 12, C.txt2, C.barra)
        this._Txt("x70 y" (alto - 41) " w54 h30 0x200 Right", "builds\", 12, C.tenue, C.barra, 400, "Consolas")
        this.edArchivo := this._CajaEdit(126, alto - 41, 226, 30, "-Multi", 6, 6)
        this.edArchivo.OnEvent("Change", (*) => this._AlCambiarArchivo())
        this._Txt("x354 y" (alto - 41) " w40 h30 0x200", ".txt", 12, C.tenue, C.barra, 400, "Consolas")
        bx := ancho - 14 - 150
        this.btnGuardar := this._Boton(bx, alto - 41, 150, 30, I18n.T("import.guardar"), true, "_BotonGuardar")
        bx -= 10 + 206
        this._Boton(bx, alto - 41, 206, 30, I18n.T("import.pegar"), false, "_Pegar", 0xE77F)
        bx -= 10 + 92
        this._Boton(bx, alto - 41, 92, 30, I18n.T("import.cerrar"), false, "Hide")

        HotIfWinActive("ahk_id " g.Hwnd)
        Hotkey("^s", (*) => this.Save(), "On")
        HotIfWinActive()
    }

    ; ================================================================= pintar ==
    _Pintar() {
        C := BuildImport.C
        r := this.ultimo
        ; ---- estado ----
        n := BuildImport.SanitizeName(this.edArchivo.Value)
        destino := (n = "") ? "" : "builds\" n ".txt"
        existe := (n != "" && FileExist(this.dirBuilds "\" n ".txt"))
        guardable := r["ok"] && n != ""
        if r["vacio"] {
            icono := "•", colIcono := C.tenue, estado := I18n.T("import.est.esperando"), colEstado := C.txt2
            detalle := I18n.T("import.det.esperando")
        } else if !r["ok"] {
            icono := "✗", colIcono := C.rojo, estado := I18n.T("import.est.noGuardable"), colEstado := C.rojo
            detalle := BuildImport._Mayus(r["errores"][1])
        } else if (n = "") {
            icono := "✗", colIcono := C.rojo, estado := I18n.T("import.est.faltaNombre"), colEstado := C.rojo
            detalle := I18n.T("import.det.faltaNombre")
        } else {
            limpio := !r["ignoradas"].Length && !r["avisos"].Length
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

        ; ---- cabecera ----
        for k, ctl in this.vCampos {
            v := r[k]
            if (v = "") {
                falta := (k = "nombre" || k = "clase" || k = "version") && !r["vacio"]
                ctl.Value := falta ? I18n.T("import.falta") : "—"
                this._Recolorear(ctl, falta ? C.naranja : C.tenue)
            } else {
                ctl.Value := this._CortarFinal(ctl, v, 192)
                this._Recolorear(ctl, k = "nombre" ? C.oro : C.txt)
            }
        }
        ; ---- cuentas ----
        for k, ctl in this.vCuentas {
            v := (k = "ignoradas") ? r["ignoradas"].Length : r[k]
            ctl.Value := v
            col := C.txt
            if (k = "ignoradas" && !r["vacio"])
                col := v ? C.naranja : C.verde
            else if (k = "consejos" && !r["vacio"] && v = 0)
                col := C.rojo
            this._Recolorear(ctl, col)
        }
        ; ---- avisos + líneas ignoradas (apilados, alto según contenido) ----
        wc := 288, y := this.yDetalles, yFin := this.yFinDetalles
        av := ""
        for _, a in r["avisos"]
            av .= (av = "" ? "" : "`n") "• " a
        hAv := (av = "") ? 0 : this._AltoTexto(this.vAvisos, av, wc)
        this.vAvisos.Value := av
        this.vAvisos.Move(, y, , Max(1, hAv))
        this.vAvisos.Visible := (av != "")
        y += hAv + (hAv ? 8 : 0)
        ign := r["ignoradas"]
        if ign.Length {
            this.vIgnTit.Value := I18n.T("import.ignTitulo")
            this.vIgnTit.Move(, y, , 18)
            this.vIgnTit.Visible := true
            y += 20
            hLinea := this._AltoTexto(this.vIgn, "X", wc)
            caben := Max(1, (yFin - y) // hLinea)
            s := "", usadas := 0
            dosLineas := (ign.Length * 2 <= caben)       ; si no caben todas, una línea por entrada
            for i, it in ign {
                resto := ign.Length - i + 1
                if (!dosLineas && resto > 1 && usadas + 2 > caben) {
                    s .= (s = "" ? "" : "`n") I18n.T("import.yMas", resto)
                    usadas += 1
                    break
                }
                if dosLineas {
                    s .= (s = "" ? "" : "`n") this._CortarFinal(this.vIgn, "L" it["linea"] " · " it["motivo"], wc - 4)
                    s .= "`n  " this._CortarFinal(this.vIgn, it["texto"], wc - 20)
                    usadas += 2
                } else {
                    s .= (s = "" ? "" : "`n") this._CortarFinal(this.vIgn,
                        "L" it["linea"] " " BuildImport._MotivoCorto(it["motivo"]) ": " it["texto"], wc - 4)
                    usadas += 1
                }
            }
            this.vIgn.Value := s
            this.vIgn.Move(, y, , Max(1, Min(usadas * hLinea, yFin - y)))
            this.vIgn.Visible := true
        } else {
            this.vIgnTit.Visible := false
            this.vIgn.Visible := false
        }
        this._Redibujar()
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

    _BotonGuardar() => this.Save()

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

    ; Selecciona en el cuadro de texto la primera línea ignorada
    _IrAIgnorada() {
        if !IsObject(this.ultimo) || !this.ultimo["ignoradas"].Length
            return
        this.IrALinea(this.ultimo["ignoradas"][1]["linea"])
    }

    IrALinea(n) {
        lineas := StrSplit(this.ed.Value, "`n", "`r")
        if (n < 1 || n > lineas.Length)
            return false
        pos := 0
        Loop n - 1
            pos += StrLen(lineas[A_Index]) + 2
        try {
            this.ed.Focus()
            SendMessage(0xB1, pos, pos + StrLen(lineas[n]), this.ed)    ; EM_SETSEL
            SendMessage(0xB7, 0, 0, this.ed)                            ; EM_SCROLLCARET
        }
        return true
    }

    AbrirGuia() {
        f := this.dirBuilds "\COMO_CREAR_UNA_BUILD.md"
        if (!FileExist(f) && this.dirLib != "")
            f := this.dirLib "\..\builds\COMO_CREAR_UNA_BUILD.md"
        if !FileExist(f) {
            this._Msg(I18n.T("import.sinGuia"), BuildImport.C.naranja)
            return false
        }
        try Run('"' f '"')
        catch {
            try Run('notepad.exe "' f '"')
        }
        return true
    }

    static _Mayus(s) => StrUpper(SubStr(s, 1, 1)) SubStr(s, 2)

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
