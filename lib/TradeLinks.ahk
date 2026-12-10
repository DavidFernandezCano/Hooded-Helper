#Requires AutoHotkey v2.0
; =============================================================================
; TradeLinks.ahk — enlaces a la web de trade de PoE2 (https://www.pathofexile.com/trade2/)
;
;   tl := TradeLinks(A_ScriptDir, cfg)        ; cfg = Map de Config.Load (opcional)
;   tl.Load()                                 ; lee data\comercio.txt -> nº de presets
;   url := tl.UrlFor(textoConsejo, estado)    ; URL de la etiqueta {trade:preset} del consejo, o ""
;   url := tl.Generic(estado)                 ; búsqueda razonable para el nivel (preset "generico", botas)
;   tl.Open(url)                              ; abre la URL en el navegador -> true/false
;   txt := TradeLinks.Strip(textoConsejo)     ; quita las etiquetas {trade:...} para mostrar
;
; Más:
;   TradeLinks.Tag(texto)        -> nombre del preset de la primera etiqueta {trade:x} o ""
;   tl.UrlForPreset(nombre, estado), tl.JsonFor(nombre, estado) -> URL / JSON de la consulta o ""
;   tl.Title(nombre, estado)     -> título del preset ya resuelto (p. ej. "arma" -> el de la clase)
;   tl.Resolve(nombre, estado)   -> nombre del preset que se usa de verdad ("arma" -> "baston") o ""
;   tl.Liga(ahoraUtc := "")      -> liga usada en la URL
;   tl.PresetNames()             -> Array con los nombres de los presets (tl.presets = Map nombre -> preset)
;   tl.avisos                    -> Array de textos con las líneas ignoradas de comercio.txt
;   TradeLinks.UrlEncode(s) / TradeLinks.UrlDecode(s)   (UTF-8, percent-encoding)
;
; estado: el GameState, su ToMap() (claves nivel, clase, claseBase, claseLog) o un número (nivel).
;
; Todas las búsquedas llevan "status":{"option":"securable"} (Instant Buyout / compra inmediata).
; URL: https://www.pathofexile.com/trade2/search/poe2/<Liga>?q=<JSON con percent-encoding UTF-8>
;
; Liga: config.ini [comercio] liga=...  (vacío o "auto" = data\comercio.txt: liga, que vale a partir
; de liga_desde (UTC); antes se usa liga_antes). Si no hay nada: "Standard".
; Config.ahk no conoce la sección [comercio]: si cfg no la trae, se lee con IniRead de config.ini.
;
; Sin red: solo construye URLs; Open() solo abre URLs de www.pathofexile.com/trade2/.
; Nunca lanza excepciones en Load/UrlFor/Generic/Open.
; =============================================================================

class TradeLinks {
    static BaseUrl := "https://www.pathofexile.com/trade2/search/poe2/"
    static LigaPorDefecto := "Standard"
    static Grupos := ["type_filters", "equipment_filters", "req_filters"]

    __New(dir := "", cfg := "") {
        this.dir := RTrim(dir = "" ? A_ScriptDir : dir, "\/")
        this.file := this.dir "\data\comercio.txt"
        this.cfg := cfg
        this.avisos := []
        this._Reset()
        this.ligaCfg := this._LeerLigaCfg()
    }

    ; ------------------------------------------------------------------ carga
    Load(ruta := "") {
        if (ruta != "")
            this.file := ruta
        this._Reset()
        this.avisos := []
        texto := ""
        try texto := FileRead(this.file, "UTF-8")
        catch {
            this.avisos.Push("No se pudo leer " this.file " (se usan las botas por defecto)")
            this._Defaults()
            return this.presets.Count
        }
        sec := "", pre := ""
        for n, linea in StrSplit(texto, "`n", "`r") {
            l := Trim(linea, " `t" Chr(0xFEFF))
            if (l = "" || SubStr(l, 1, 1) = "#" || SubStr(l, 1, 1) = ";")
                continue
            if RegExMatch(l, "^\[\s*([^\]]+?)\s*\]$", &m) {
                h := StrLower(m[1])
                if (h = "ajustes" || h = "stats") {
                    sec := h, pre := ""
                } else if RegExMatch(h, "^preset\s+([a-z0-9_]+)$", &mp) {
                    sec := "preset", pre := mp[1]
                    this.presets[pre] := Map("titulo", "", "categoria", "", "tipo", "", "rareza", "",
                        "requisito", 1, "stats", "", "tramos", [], "clases", [])
                } else {
                    sec := "", pre := ""
                    this.avisos.Push("línea " n ": sección desconocida: " l)
                }
                continue
            }
            p := InStr(l, "=")
            if (p < 2 || sec = "") {
                this.avisos.Push("línea " n ": ignorada: " l)
                continue
            }
            k := Trim(SubStr(l, 1, p - 1))
            v := Trim(RegExReplace(SubStr(l, p + 1), "\s+;\s.*$"))
            if (sec = "ajustes") {
                this.ajustes[StrLower(k)] := v
            } else if (sec = "stats") {
                if (RegExMatch(k, "i)^[a-z0-9_]+$") && v != "")
                    this.stats[StrLower(k)] := v
                else
                    this.avisos.Push("línea " n ": stat no válido: " l)
            } else {
                if !this._LineaPreset(this.presets[pre], k, v)
                    this.avisos.Push("línea " n ": ignorada en [preset " pre "]: " l)
            }
        }
        this._Defaults()
        return this.presets.Count
    }

    PresetNames() {
        a := []
        for k in this.presets
            a.Push(k)
        return a
    }

    ; ------------------------------------------------------------------ API principal
    UrlFor(textoConsejo, estado := "") {
        try {
            nombre := TradeLinks.Tag(textoConsejo)
            return nombre = "" ? "" : this.UrlForPreset(nombre, estado)
        }
        return ""
    }

    Generic(estado := "") {
        try {
            g := this.ajustes.Has("generico") ? StrLower(this.ajustes["generico"]) : "botas"
            url := this.UrlForPreset(g, estado)
            if (url = "" && g != "botas")
                url := this.UrlForPreset("botas", estado)
            return url
        }
        return ""
    }

    UrlForPreset(nombre, estado := "") {
        json := this.JsonFor(nombre, estado)
        if (json = "")
            return ""
        return TradeLinks.BaseUrl TradeLinks.UrlEncode(this.Liga()) "?q=" TradeLinks.UrlEncode(json)
    }

    Open(url) {
        if (url = "" || SubStr(url, 1, StrLen("https://www.pathofexile.com/trade2/")) != "https://www.pathofexile.com/trade2/")
            return false
        try {
            Run(url)
            return true
        }
        return false
    }

    static Strip(texto) {
        if !InStr(texto, "{trade")
            return texto
        return Trim(RegExReplace(texto, "i)\s*\{trade:[^{}]*\}"), " `t")
    }

    static Tag(texto) {
        return RegExMatch(texto, "i)\{trade:\s*([a-z0-9_]+)\s*\}", &m) ? StrLower(m[1]) : ""
    }

    Title(nombre, estado := "") {
        r := this.Resolve(nombre, estado)
        return r = "" ? "" : this.presets[r]["titulo"]
    }

    ; Nombre del preset final (sigue las líneas "clase X=otro"), o "" si no hay búsqueda posible
    Resolve(nombre, estado := "") {
        nombre := StrLower(Trim(nombre))
        clases := TradeLinks._Clases(estado)
        loop 4 {
            if !this.presets.Has(nombre)
                return ""
            p := this.presets[nombre]
            if (p["clases"].Length = 0)
                return p["categoria"] != "" ? nombre : ""
            destino := "", comodin := ""
            for regla in p["clases"] {
                if regla[1].Has("*")
                    comodin := regla[2]
                for c in clases
                    if regla[1].Has(c) {
                        destino := regla[2]
                        break 2
                    }
            }
            if (destino = "")
                destino := comodin
            if (destino = "")
                return p["categoria"] != "" ? nombre : ""
            nombre := destino
        }
        return ""
    }

    Liga(ahoraUtc := "") {
        l := Trim(this.ligaCfg)
        if (l != "" && l != "auto")
            return l
        liga := this.ajustes.Has("liga") && this.ajustes["liga"] != "" ? this.ajustes["liga"] : TradeLinks.LigaPorDefecto
        antes := this.ajustes.Has("liga_antes") && this.ajustes["liga_antes"] != "" ? this.ajustes["liga_antes"] : TradeLinks.LigaPorDefecto
        desde := this.ajustes.Has("liga_desde") ? RegExReplace(this.ajustes["liga_desde"], "\D") : ""
        if (desde != "") {
            desde := SubStr(desde "00000000000000", 1, 14)
            ahora := ahoraUtc != "" ? SubStr(RegExReplace(ahoraUtc, "\D") "00000000000000", 1, 14) : A_NowUTC
            if (StrCompare(ahora, desde) < 0)
                return antes
        }
        return liga
    }

    ; ------------------------------------------------------------------ JSON
    JsonFor(nombre, estado := "") {
        r := this.Resolve(nombre, estado)
        if (r = "")
            return ""
        p := this.presets[r]
        nivel := TradeLinks._Nivel(estado)

        tokens := p["stats"]
        for t in p["tramos"]
            if (nivel >= t[1] && nivel <= t[2]) || (nivel <= 0 && A_Index = 1) {
                tokens .= (tokens != "" ? ";" : "") t[3]
                break
            }

        ands := [], counts := []
        filtros := Map()
        for g in TradeLinks.Grupos
            filtros[g] := Map()
        filtros["type_filters"]["category"] := '{"option":' TradeLinks._J(p["categoria"]) '}'
        if (p["rareza"] != "")
            filtros["type_filters"]["rarity"] := '{"option":' TradeLinks._J(p["rareza"]) '}'

        for tok in StrSplit(tokens, ";") {
            tok := Trim(tok)
            if (tok = "" || !RegExMatch(tok, "i)^([a-z0-9_|\s]+?)\s+(\d+(?:\.\d+)?)?\s*(?:(-)\s*(\d+(?:\.\d+)?))?$", &m))
                continue
            rango := TradeLinks._Rango(m[2], m[4])
            if (rango = "")
                continue
            alias := StrSplit(RegExReplace(m[1], "\s+"), "|")
            if (alias.Length > 1) {
                fs := ""
                for a in alias {
                    a := StrLower(a)
                    if this.stats.Has(a) && !InStr(this.stats[a], "filtro:")
                        fs .= (fs != "" ? "," : "") '{"id":' TradeLinks._J(this.stats[a]) ',"value":' rango '}'
                }
                if (fs != "")
                    counts.Push('{"type":"count","value":{"min":1},"filters":[' fs ']}')
                continue
            }
            a := StrLower(alias[1])
            if !this.stats.Has(a)
                continue
            id := this.stats[a]
            if RegExMatch(id, "i)^filtro:\s*(type_filters|equipment_filters|req_filters)\.([a-z_]+)$", &mf)
                filtros[mf[1]][mf[2]] := rango
            else
                ands.Push('{"id":' TradeLinks._J(id) ',"value":' rango '}')
        }

        req := !this.ajustes.Has("nivel_requisito") || this.ajustes["nivel_requisito"] != "0"
        if (req && p["requisito"] && nivel > 0 && !filtros["req_filters"].Has("lvl"))
            filtros["req_filters"]["lvl"] := '{"max":' nivel '}'

        q := '{"query":{"status":{"option":"securable"}'
        if (p["tipo"] != "")
            q .= ',"type":' TradeLinks._J(p["tipo"])
        st := ""
        for x in ands
            st .= (A_Index > 1 ? "," : "") x
        q .= ',"stats":[{"type":"and","filters":[' st ']}'
        for x in counts
            q .= "," x
        q .= '],"filters":{'
        primero := true
        for g in TradeLinks.Grupos {
            f := filtros[g]
            if (f.Count = 0)
                continue
            cuerpo := ""
            ; orden estable: category y rarity primero
            for clave in ["category", "rarity"]
                if f.Has(clave)
                    cuerpo .= (cuerpo != "" ? "," : "") TradeLinks._J(clave) ":" f[clave]
            for clave, val in f
                if (clave != "category" && clave != "rarity")
                    cuerpo .= (cuerpo != "" ? "," : "") TradeLinks._J(clave) ":" val
            q .= (primero ? "" : ",") TradeLinks._J(g) ':{"filters":{' cuerpo '}}'
            primero := false
        }
        q .= '}},"sort":{"price":"asc"}}'
        return q
    }

    ; ------------------------------------------------------------------ URL
    static UrlEncode(s) {
        n := StrPut(s, "UTF-8")
        buf := Buffer(n)
        StrPut(s, buf, "UTF-8")
        out := ""
        loop n - 1 {
            b := NumGet(buf, A_Index - 1, "UChar")
            if ((b >= 0x30 && b <= 0x39) || (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A)
                || b = 0x2D || b = 0x2E || b = 0x5F || b = 0x7E)
                out .= Chr(b)
            else
                out .= Format("%{:02X}", b)
        }
        return out
    }

    static UrlDecode(s) {
        s := StrReplace(s, "+", " ")
        ; los caracteres no ASCII sueltos se pasan antes a %XX para decodificar todo como bytes UTF-8
        t := ""
        loop parse s
            t .= Ord(A_LoopField) < 128 ? A_LoopField : TradeLinks.UrlEncode(A_LoopField)
        buf := Buffer(StrLen(t) + 1, 0)
        j := 0, i := 1, n := StrLen(t)
        while (i <= n) {
            c := SubStr(t, i, 1)
            if (c = "%" && RegExMatch(SubStr(t, i + 1, 2), "^[0-9A-Fa-f]{2}$")) {
                NumPut("UChar", Integer("0x" SubStr(t, i + 1, 2)), buf, j)
                i += 3
            } else {
                NumPut("UChar", Ord(c), buf, j)
                i += 1
            }
            j += 1
        }
        return StrGet(buf, j, "UTF-8")
    }

    ; ------------------------------------------------------------------ internos
    _Reset() {
        this.ajustes := Map()
        this.ajustes.CaseSense := false
        this.stats := Map()
        this.stats.CaseSense := false
        this.presets := Map()
        this.presets.CaseSense := false
    }

    ; Mínimo imprescindible si falta data\comercio.txt: liga Standard y botas por tramo
    _Defaults() {
        if !this.stats.Has("vel")
            this.stats["vel"] := "explicit.stat_2250533757"
        if !this.stats.Has("res_ele")
            this.stats["res_ele"] := "pseudo.pseudo_total_elemental_resistance"
        if !this.presets.Has("botas") {
            p := Map("titulo", "Botas con velocidad de movimiento y resistencias", "categoria", "armour.boots",
                "tipo", "", "rareza", "", "requisito", 1, "stats", "", "tramos", [], "clases", [])
            for t in [[1, 15, "vel 10"], [16, 32, "vel 15; res_ele 20"], [33, 45, "vel 20; res_ele 35"],
                [46, 64, "vel 25; res_ele 50"], [65, 100, "vel 30; res_ele 60"]]
                p["tramos"].Push(t)
            this.presets["botas"] := p
        }
    }

    _LineaPreset(p, k, v) {
        kl := StrLower(k)
        if (kl = "titulo" || kl = "título") {
            p["titulo"] := v
        } else if (kl = "categoria" || kl = "categoría") {
            if !RegExMatch(v, "i)^[a-z0-9_.]+$")
                return false
            p["categoria"] := StrLower(v)
        } else if (kl = "tipo") {
            p["tipo"] := v
        } else if (kl = "rareza") {
            p["rareza"] := StrLower(v)
        } else if (kl = "requisito") {
            p["requisito"] := (v = "0") ? 0 : 1
        } else if (kl = "stats") {
            p["stats"] := v
        } else if RegExMatch(kl, "^nivel\s+(\d+)(?:\s*-\s*(\d+))?$", &m) {
            a := Integer(m[1]), b := m[2] != "" ? Integer(m[2]) : a
            p["tramos"].Push([Min(a, b), Max(a, b), v])
        } else if RegExMatch(k, "i)^clase\s+(.+)$", &m) {
            nombres := Map()
            nombres.CaseSense := false
            for c in StrSplit(m[1], ",")
                if ((c := Trim(c)) != "")
                    nombres[c] := true
            if (nombres.Count = 0 || v = "")
                return false
            p["clases"].Push([nombres, StrLower(v)])
        } else {
            return false
        }
        return true
    }

    _LeerLigaCfg() {
        c := this.cfg
        try {
            if (c is Map && c.Has("comercio") && c["comercio"] is Map && c["comercio"].Has("liga"))
                return Trim(c["comercio"]["liga"])
        }
        ini := this.dir "\config.ini"
        if FileExist(ini)
            try return Trim(IniRead(ini, "comercio", "liga", ""))
        return ""
    }

    static _Rango(mn, mx) {
        if (mn != "" && mx != "")
            return '{"min":' mn ',"max":' mx '}'
        if (mn != "")
            return '{"min":' mn '}'
        if (mx != "")
            return '{"max":' mx '}'
        return ""
    }

    static _J(s) {
        s := StrReplace(s, "\", "\\")
        s := StrReplace(s, '"', '\"')
        s := StrReplace(s, "`n", "\n")
        s := StrReplace(s, "`r", "\r")
        s := StrReplace(s, "`t", "\t")
        return '"' s '"'
    }

    static _Nivel(e) {
        try {
            if (e is Integer)
                return e
            if (e is String)
                return IsInteger(e) ? Integer(e) : 0
            if (e is Map) {
                for k in ["nivel", "level"]
                    if e.Has(k) && IsInteger(e[k])
                        return Integer(e[k])
                return 0
            }
            if IsObject(e) && e.HasProp("level") && IsInteger(e.level)
                return Integer(e.level)
        }
        return 0
    }

    static _Clases(e) {
        a := []
        try {
            if (e is Map) {
                for k in ["clase", "claseBase", "claseLog"]
                    if e.Has(k) && e[k] != ""
                        a.Push(Trim(e[k]))
            } else if IsObject(e) {
                for k in ["clsEn", "clsBase", "cls"]
                    if e.HasProp(k) && e.%k% != ""
                        a.Push(Trim(e.%k%))
            }
        }
        return a
    }
}
