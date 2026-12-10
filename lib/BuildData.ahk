#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\Json.ahk
#Include %A_LineFile%\..\I18n.ahk
; =============================================================================
; BuildData.ahk — build en JSON de Hooded Helper (formato "hooded-helper-build", versión 1)
;
; Estáticos (no necesitan instancia):
;   lista := BuildData.ListBuilds(dir "\builds")   ; Array de Map(archivo, ruta, nombre, clase, ascendencia,
;                                                  ;   version, autor, fuente, idioma, valido, error), por archivo
;   b := BuildData.FindBuildFor(lista, clase, claseBase)  ; Map de la lista o "" (1º ascendencia, 2º clase base)
;   v := BuildData.Validate(texto)                 ; Map(ok, errores[], avisos[], resumen)
;        errores/avisos: Array de Map(ruta, msg)   p. ej. ruta "tramos[1].gemas[0].habilidad", msg "falta"
;        resumen: Map(nombre, clase, ascendencia, tramos, gemas, bases, pasivas, consejos)  (números = cuántos)
;   BuildData.Lineas(v["errores"], maxN := 12)      ; "ruta: msg`n..." para mostrar
;   BuildData.Etiqueta(b)                          ; "Nombre · Monk/Invoker · v0.5"
;   BuildData.NombreHueco("arma")                  ; nombre del hueco en el idioma de la interfaz
;   BuildData.HUECOS, BuildData.TIPOS              ; valores admitidos
;   BuildData.RutaComercio := ruta                 ; data\comercio.txt para comprobar alias de stats
;                                                  ; ("" = automático: lib\..\data\comercio.txt)
; Instancia:
;   bd := BuildData()          (o BuildData(ruta), que llama a Load)
;   bd.Load(ruta)  → true/false; si false, bd.error dice por qué y se conserva la build anterior
;   bd.info        → Map de "build" (nombre, clase, ascendencia, version_juego, autor, fuente, idioma,
;                    resumen) o "" si no hay build cargada.  bd.ruta, bd.archivo, bd.avisos, bd.resumen
;   bd.Tramo(nivel)                 → Map(indice, desde, hasta, titulo, gemas, bases, pasivas, consejos) o ""
;   bd.Gemas(nivel)                 → Array de Map(habilidad, soportes[], nota, principal, nuevo, desde_nivel)
;                                     (solo las ya disponibles: desde_nivel <= nivel; la principal primero;
;                                     nuevo = desde_nivel entre nivel-2 y nivel)
;   bd.SiguientesBases(nivel, n:=2) → Array de Map(hueco, base, nivel_objeto, nivel_personaje, stats[], nota, ya)
;                                     (tramos que acaban en nivel-2 o después, nivel_personaje >= nivel-2,
;                                     ordenadas por nivel_personaje; ya = nivel >= nivel_personaje; n<=0 = todas)
;   bd.Pasivas(nivel)               → Array de Map(nombre, nota, id)   (id: opcional, "" si no viene)
;   bd.PasivasTodas()               → Array de Map(nombre, nota, id, desde, hasta) de todos los tramos
;   bd.Consejos(nivel)              → Array de Map(tipo, texto, importante)  (importantes primero)
;   bd.EventosSubida(antes, ahora)  → Array de Map(tipo "tramo"|"gema"|"base", titulo, texto, dato)
;                                     (dato = Map del tramo / gema / base; solo lo alcanzado en los
;                                     últimos 3 niveles, para no inundar si se salta muchos niveles)
;   bd.EquipoFinal()                → Array de Map como las bases (ya = false)
;   bd.NeedsReload()                → true si el archivo cambió desde Load
;   bd.Clear()                      → sin build
; Valores por defecto al normalizar: nivel_personaje = desde del tramo; nivel_objeto = 0 (sin mínimo);
; desde_nivel de una gema = primera vez que aparece esa habilidad en la build (o desde del tramo).
; Nada lanza excepciones salvo errores de programación: Load/Validate devuelven el error.
; Textos visibles: I18n.T() con claves en lang\es_builddata.ini / lang\en_builddata.ini.
; =============================================================================

class BuildData {
    static FORMATO := "hooded-helper-build"
    static VERSION := 1
    static MAX_TEXTO := 110
    static MAX_ERRORES := 60
    static HUECOS := ["arma", "arma2", "casco", "pechera", "guantes", "botas", "cinturon", "amuleto",
        "anillo", "anillo2", "frasco", "charm", "joya"]
    static TIPOS := ["HAZ", "COMPRA", "VIGILA", "INFO"]
    static CLASES := ["Warrior", "Ranger", "Witch", "Sorceress", "Mercenary", "Monk", "Huntress", "Druid",
        "Marauder", "Duelist", "Shadow", "Templar"]
    static RutaComercio := ""
    static _aliasCache := ""
    static _aliasClave := ""

    ruta := ""
    archivo := ""
    info := ""
    error := ""
    avisos := []
    resumen := ""
    _tramos := []
    _equipo := []
    _mtime := ""

    __New(ruta := "") {
        if (ruta != "")
            this.Load(ruta)
    }

    ; ======================================================================= carga
    Load(ruta) {
        this.error := ""
        ruta := String(ruta)
        if (ruta = "" || !FileExist(ruta)) {
            this.error := I18n.T("bd.err.noExiste", ruta)
            return false
        }
        try txt := FileRead(ruta, "UTF-8")
        catch as e {
            this.error := I18n.T("bd.err.noLee", ruta, e.Message)
            return false
        }
        an := BuildData._Analizar(txt)
        res := an["res"]
        if !res["ok"] {
            this.error := I18n.T("bd.err.load", BuildData.Lineas(res["errores"], 8))
            return false
        }
        d := an["datos"]
        this.info := d["info"], this._tramos := d["tramos"], this._equipo := d["equipo"]
        this.avisos := res["avisos"], this.resumen := res["resumen"]
        this.ruta := ruta
        SplitPath(ruta, &nom)
        this.archivo := nom
        try this._mtime := FileGetTime(ruta, "M")
        return true
    }

    Clear() {
        this.ruta := "", this.archivo := "", this.info := "", this.error := ""
        this.avisos := [], this.resumen := "", this._tramos := [], this._equipo := [], this._mtime := ""
    }

    NeedsReload() {
        try return (this.ruta != "" && FileExist(this.ruta) && FileGetTime(this.ruta, "M") != this._mtime)
        return false
    }

    ; ======================================================== consultas por nivel
    Tramo(nivel) {
        try {
            i := this._Indice(nivel)
            return i ? this._CopiaTramo(this._tramos[i]) : ""
        }
        return ""
    }

    Gemas(nivel) {
        out := []
        try {
            n := BuildData._Nivel(nivel)
            i := this._Indice(n)
            if !i
                return out
            prin := [], resto := []
            for g in this._tramos[i]["gemas"] {
                ef := g["_desde"]
                if (ef > n)
                    continue
                m := Map("habilidad", g["habilidad"], "soportes", BuildData._CopiaLista(g["soportes"]),
                    "nota", g["nota"], "principal", g["principal"], "nuevo", (ef >= n - 2 && ef <= n),
                    "desde_nivel", ef)
                (g["principal"] ? prin : resto).Push(m)
            }
            for m in prin
                out.Push(m)
            for m in resto
                out.Push(m)
        }
        return out
    }

    SiguientesBases(nivel, n := 2) {
        out := []
        try {
            nv := BuildData._Nivel(nivel)
            if !nv
                return out
            cands := []
            for t in this._tramos {
                if (t["hasta"] < nv - 2)
                    continue
                for b in t["bases"]
                    if (b["nivel_personaje"] >= nv - 2)
                        cands.Push(b)
            }
            ; orden estable por nivel_personaje (inserción)
            orden := []
            for b in cands {
                pos := orden.Length + 1
                while (pos > 1 && orden[pos - 1]["nivel_personaje"] > b["nivel_personaje"])
                    pos -= 1
                orden.InsertAt(pos, b)
            }
            lim := (n > 0) ? n : orden.Length
            for b in orden {
                if (out.Length >= lim)
                    break
                c := BuildData._CopiaBase(b)
                c["ya"] := (nv >= b["nivel_personaje"])
                out.Push(c)
            }
        }
        return out
    }

    Pasivas(nivel) {
        out := []
        try {
            i := this._Indice(nivel)
            if i
                for p in this._tramos[i]["pasivas"]
                    out.Push(Map("nombre", p["nombre"], "nota", p["nota"], "id", p.Get("id", "")))
        }
        return out
    }

    ; Todas las pasivas clave de la build (todos los tramos): Array de Map(nombre, nota, id, desde, hasta)
    PasivasTodas() {
        out := []
        try {
            for t in this._tramos
                for p in t["pasivas"]
                    out.Push(Map("nombre", p["nombre"], "nota", p["nota"], "id", p.Get("id", ""),
                        "desde", t["desde"], "hasta", t["hasta"]))
        }
        return out
    }

    Consejos(nivel) {
        out := []
        try {
            i := this._Indice(nivel)
            if !i
                return out
            resto := []
            for c in this._tramos[i]["consejos"] {
                m := Map("tipo", c["tipo"], "texto", c["texto"], "importante", c["importante"])
                (c["importante"] ? out : resto).Push(m)
            }
            for m in resto
                out.Push(m)
        }
        return out
    }

    EquipoFinal() {
        out := []
        try for b in this._equipo
            out.Push(BuildData._CopiaBase(b))
        return out
    }

    ; Avisos al subir de nivel (antes < ahora). Orden: tramo, gemas nuevas, bases alcanzadas.
    EventosSubida(nivelAntes, nivelAhora) {
        out := []
        try {
            a := BuildData._Nivel(nivelAntes, 0), b := BuildData._Nivel(nivelAhora)
            if (!b || b <= a)
                return out
            desdeEv := Max(a, b - 3)
            idxA := a ? this._Indice(a) : 0
            idxN := this._Indice(b)
            if (idxN && idxN != idxA) {
                t := this._tramos[idxN]
                txt := t["titulo"]
                if (txt = "") {
                    for g in t["gemas"]
                        txt .= (txt = "" ? "" : ", ") g["habilidad"]
                }
                out.Push(Map("tipo", "tramo", "titulo", I18n.T("bd.ev.tramo", t["desde"], t["hasta"]),
                    "texto", txt, "dato", this._CopiaTramo(t)))
            }
            if idxN {
                for g in this.Gemas(b) {
                    ef := g["desde_nivel"]
                    if (ef <= desdeEv || ef > b)
                        continue
                    sop := ""
                    for s in g["soportes"]
                        sop .= (sop = "" ? "" : ", ") s
                    txt := (sop != "") ? I18n.T("bd.ev.soportes", sop) : ""
                    if (g["nota"] != "")
                        txt .= (txt = "" ? "" : " · ") g["nota"]
                    out.Push(Map("tipo", "gema", "titulo", I18n.T("bd.ev.gema", g["habilidad"]),
                        "texto", txt, "dato", g))
                }
            }
            for t in this._tramos {
                for bs in t["bases"] {
                    np := bs["nivel_personaje"]
                    if (np <= desdeEv || np > b)
                        continue
                    txt := BuildData.NombreHueco(bs["hueco"])
                    if (bs["nivel_objeto"] > 0)
                        txt .= " · " I18n.T("bd.ilvl", bs["nivel_objeto"])
                    if (bs["nota"] != "")
                        txt .= " · " bs["nota"]
                    c := BuildData._CopiaBase(bs)
                    c["ya"] := true
                    out.Push(Map("tipo", "base", "titulo", I18n.T("bd.ev.base", bs["base"]),
                        "texto", txt, "dato", c))
                }
            }
        }
        return out
    }

    ; índice (1..) del tramo que contiene el nivel, o 0
    _Indice(nivel) {
        n := BuildData._Nivel(nivel)
        if !n
            return 0
        for i, t in this._tramos
            if (n >= t["desde"] && n <= t["hasta"])
                return i
        return 0
    }

    _CopiaTramo(t) {
        gs := [], bs := [], ps := [], cs := []
        for g in t["gemas"]
            gs.Push(Map("habilidad", g["habilidad"], "soportes", BuildData._CopiaLista(g["soportes"]),
                "nota", g["nota"], "principal", g["principal"], "desde_nivel", g["_desde"]))
        for b in t["bases"]
            bs.Push(BuildData._CopiaBase(b))
        for p in t["pasivas"]
            ps.Push(Map("nombre", p["nombre"], "nota", p["nota"]))
        for c in t["consejos"]
            cs.Push(Map("tipo", c["tipo"], "texto", c["texto"], "importante", c["importante"]))
        return Map("indice", t["indice"], "desde", t["desde"], "hasta", t["hasta"], "titulo", t["titulo"],
            "gemas", gs, "bases", bs, "pasivas", ps, "consejos", cs)
    }

    static _CopiaBase(b) => Map("hueco", b["hueco"], "base", b["base"], "nivel_objeto", b["nivel_objeto"],
        "nivel_personaje", b["nivel_personaje"], "stats", BuildData._CopiaLista(b["stats"]), "nota", b["nota"],
        "ya", false)

    static _CopiaLista(a) {
        out := []
        for v in a
            out.Push(v)
        return out
    }

    ; nivel → entero 1..100 (más de 100 = 100); si no es válido, def
    static _Nivel(v, def := 0) {
        try {
            if IsObject(v)
                return def
            v := Trim(String(v))
            if (v = "" || !IsNumber(v))
                return def
            n := Integer(v)
            return n < 1 ? def : (n > 100 ? 100 : n)
        }
        return def
    }

    ; ================================================================ lista / búsqueda
    static ListBuilds(dir) {
        out := []
        try {
            carpeta := RTrim(String(dir), "\/")
            if (carpeta = "" || !DirExist(carpeta))
                return out
            lista := ""
            Loop Files carpeta "\*.json", "F"
                lista .= A_LoopFileFullPath "`n"
            lista := Trim(lista, "`n")
            if (lista = "")
                return out
            for f in StrSplit(Sort(lista, "CL"), "`n")
                out.Push(BuildData._Cabecera(f))
        }
        return out
    }

    static _Cabecera(ruta) {
        SplitPath(ruta, &archivo, , , &sinExt)
        b := Map("archivo", archivo, "ruta", ruta, "nombre", "", "clase", "", "ascendencia", "", "version", "",
            "autor", "", "fuente", "", "idioma", "", "valido", false, "error", "")
        try {
            an := BuildData._Analizar(FileRead(ruta, "UTF-8"))
            res := an["res"]
            b["valido"] := res["ok"]
            if !res["ok"]
                b["error"] := BuildData.Lineas(res["errores"], 3)
            if IsObject(an["datos"]) {
                inf := an["datos"]["info"]
                for k in ["nombre", "clase", "ascendencia", "autor", "fuente", "idioma"]
                    b[k] := inf[k]
                b["version"] := inf["version_juego"]
            }
        } catch as e {
            b["error"] := e.Message
        }
        if (b["nombre"] = "")
            b["nombre"] := sinExt
        return b
    }

    ; 1) build cuya ascendencia (o clase) = ascendencia del personaje; 2) build de su clase base que no
    ; fije otra ascendencia. Se saltan las builds no válidas. Devuelve el Map de la lista o "".
    static FindBuildFor(lista, clase, claseBase := "") {
        try {
            cl := StrLower(Trim(String(clase))), cb := StrLower(Trim(String(claseBase)))
            if (cb = "")
                cb := cl
            if (cl = "" && cb = "")
                return ""
            asc := (cl != "" && cl != cb) ? cl : ""
            if (asc != "")
                for b in lista
                    if (BuildData._Usable(b) && (StrLower(Trim(b["ascendencia"])) = asc || StrLower(Trim(b["clase"])) = asc))
                        return b
            for b in lista {
                if !BuildData._Usable(b)
                    continue
                bc := StrLower(Trim(b["clase"])), ba := StrLower(Trim(b["ascendencia"]))
                if (bc = cb && (asc = "" || ba = "" || ba = asc))
                    return b
            }
        }
        return ""
    }

    static _Usable(b) => (b is Map) && (!b.Has("valido") || b["valido"])

    static Etiqueta(b) {
        if !(b is Map)
            return ""
        s := b.Has("nombre") ? b["nombre"] : ""
        cl := b.Has("clase") ? b["clase"] : "", asc := b.Has("ascendencia") ? b["ascendencia"] : ""
        ca := cl (cl != "" && asc != "" ? "/" : "") asc
        if (ca != "")
            s .= " · " ca
        v := Trim(b.Has("version") ? b["version"] : (b.Has("version_juego") ? b["version_juego"] : ""))
        if (v != "")
            s .= " · " (RegExMatch(v, "i)^v") ? v : "v" v)
        return s
    }

    static NombreHueco(h) {
        k := "bd.hueco." StrLower(Trim(String(h)))
        return I18n.Has(k) ? I18n.T(k) : String(h)
    }

    static Lineas(lista, maxN := 12) {
        s := "", n := 0
        for it in lista {
            n += 1
            if (n > maxN) {
                s .= "`n" I18n.T("bd.yMas", lista.Length - maxN)
                break
            }
            r := (it is Map) ? it["ruta"] : ""
            s .= (s = "" ? "" : "`n") (r != "" ? r ": " : "") ((it is Map) ? it["msg"] : String(it))
        }
        return s
    }

    ; ================================================================== validación
    static Validate(texto) {
        return BuildData._Analizar(texto)["res"]
    }

    ; Map("res", resultado de Validate, "datos", Map(info, tramos, equipo) normalizado o "")
    static _Analizar(texto) {
        errs := [], avs := []
        resu := Map("nombre", "", "clase", "", "ascendencia", "", "tramos", 0, "gemas", 0, "bases", 0,
            "pasivas", 0, "consejos", 0)
        res := Map("ok", false, "errores", errs, "avisos", avs, "resumen", resu)
        out := Map("res", res, "datos", "")
        cx := {e: errs, a: avs}
        try {
            txt := BuildData._Limpiar(texto)
            if (txt = "") {
                BuildData._Err(cx, "", I18n.T("bd.err.textoVacio"))
                return out
            }
            try raiz := Json.Load(txt)
            catch as e {
                BuildData._Err(cx, "(json)", I18n.T("bd.err.json", e.Message))
                return out
            }
            if !(raiz is Map) {
                BuildData._Err(cx, "", I18n.T("bd.err.raiz"))
                return out
            }
            ; ---- formato / version
            f := BuildData._G(raiz, "formato")
            if BuildData._Vacio(f)
                BuildData._Av(cx, "formato", I18n.T("bd.av.formatoFalta", BuildData.FORMATO))
            else if (IsObject(f) || Trim(String(f)) != BuildData.FORMATO)
                BuildData._Err(cx, "formato", I18n.T("bd.err.formato", BuildData.FORMATO, IsObject(f) ? "{…}" : f))
            v := BuildData._G(raiz, "version")
            if BuildData._Vacio(v)
                BuildData._Av(cx, "version", I18n.T("bd.av.versionFalta", BuildData.VERSION))
            else if !(v is Number)
                BuildData._Err(cx, "version", I18n.T("bd.err.version", BuildData.VERSION, IsObject(v) ? "{…}" : v))
            else if (v != BuildData.VERSION)
                BuildData._Err(cx, "version", I18n.T("bd.err.versionNo", v, BuildData.VERSION))
            ; ---- build
            bm := BuildData._G(raiz, "build")
            if BuildData._Vacio(bm)
                BuildData._Err(cx, "build", I18n.T("bd.err.falta"))
            else if !(bm is Map)
                BuildData._Err(cx, "build", I18n.T("bd.err.tipoObjeto"))
            else {
                resu["nombre"] := BuildData._TxtReq(cx, bm, "nombre", "build")
                resu["clase"] := BuildData._TxtReq(cx, bm, "clase", "build")
                resu["ascendencia"] := BuildData._TxtOpt(cx, bm, "ascendencia", "build", false)
                if (resu["clase"] != "") {
                    conocida := false
                    for c in BuildData.CLASES
                        if (c = resu["clase"])
                            conocida := true
                    if !conocida
                        BuildData._Av(cx, "build.clase", I18n.T("bd.av.clase", resu["clase"]))
                }
                for k in ["version_juego", "autor", "fuente", "idioma"]
                    BuildData._TxtOpt(cx, bm, k, "build", false)
                BuildData._TxtOpt(cx, bm, "resumen", "build")
            }
            ; ---- tramos
            ts := BuildData._G(raiz, "tramos")
            if BuildData._Vacio(ts)
                BuildData._Err(cx, "tramos", I18n.T("bd.err.falta"))
            else if !(ts is Array)
                BuildData._Err(cx, "tramos", I18n.T("bd.err.tipoLista"))
            else if (ts.Length = 0)
                BuildData._Err(cx, "tramos", I18n.T("bd.err.sinTramos"))
            else {
                prev := "", ultimo := "", primero := true
                for i, t in ts {
                    p := "tramos[" (i - 1) "]"
                    if !(t is Map) {
                        BuildData._Err(cx, p, I18n.T("bd.err.tipoObjeto"))
                        continue
                    }
                    resu["tramos"] += 1
                    d := BuildData._NumCampo(cx, t, "desde", p, true)
                    h := BuildData._NumCampo(cx, t, "hasta", p, true)
                    if (d != "" && h != "") {
                        if (d > h)
                            BuildData._Err(cx, p, I18n.T("bd.err.desdeHasta", d, h))
                        else {
                            if primero {
                                if (d > 1)
                                    BuildData._Av(cx, p ".desde", I18n.T("bd.av.inicio", d, d - 1))
                                primero := false
                            } else if IsObject(prev) {
                                if (d < prev.d)
                                    BuildData._Err(cx, p ".desde", I18n.T("bd.err.orden", d, prev.i, prev.d))
                                else if (d <= prev.h)
                                    BuildData._Err(cx, p ".desde", I18n.T("bd.err.solape", prev.i, prev.d, prev.h, prev.h + 1))
                                else if (d > prev.h + 1)
                                    BuildData._Av(cx, p ".desde", I18n.T("bd.av.hueco", prev.h + 1, d - 1))
                            }
                            prev := {i: i - 1, d: d, h: h}
                            if (!IsObject(ultimo) || h > ultimo.h)
                                ultimo := {i: i - 1, h: h}
                        }
                    }
                    BuildData._TxtOpt(cx, t, "titulo", p)
                    BuildData._ValGemas(cx, t, p, h, resu)
                    for b in BuildData._Lista(cx, t, "bases", p)
                        BuildData._ValBase(cx, b[2], b[1], resu)
                    for b in BuildData._Lista(cx, t, "pasivas", p) {
                        if !(b[2] is Map) {
                            BuildData._Err(cx, b[1], I18n.T("bd.err.tipoObjeto"))
                            continue
                        }
                        resu["pasivas"] += 1
                        BuildData._TxtReq(cx, b[2], "nombre", b[1])
                        BuildData._TxtOpt(cx, b[2], "nota", b[1])
                    }
                    for b in BuildData._Lista(cx, t, "consejos", p) {
                        if !(b[2] is Map) {
                            BuildData._Err(cx, b[1], I18n.T("bd.err.tipoObjeto"))
                            continue
                        }
                        resu["consejos"] += 1
                        BuildData._TxtReq(cx, b[2], "texto", b[1])
                        tp := BuildData._TxtOpt(cx, b[2], "tipo", b[1], false)
                        if (tp != "" && !BuildData._EnLista(BuildData.TIPOS, tp))
                            BuildData._Av(cx, b[1] ".tipo", I18n.T("bd.av.tipo", tp))
                    }
                }
                if (IsObject(ultimo) && ultimo.h < 100)
                    BuildData._Av(cx, "tramos[" ultimo.i "].hasta", I18n.T("bd.av.final", ultimo.h, ultimo.h + 1))
            }
            ; ---- equipo_final
            for b in BuildData._Lista(cx, raiz, "equipo_final", "")
                BuildData._ValBase(cx, b[2], b[1], "")
        } catch as e {
            BuildData._Err(cx, "", I18n.T("bd.err.interno", e.Message))
            return out
        }
        res["ok"] := (errs.Length = 0)
        if res["ok"]
            try out["datos"] := BuildData._Normalizar(raiz)
            catch as e {
                BuildData._Err(cx, "", I18n.T("bd.err.interno", e.Message))
                res["ok"] := false
            }
        return out
    }

    static _ValGemas(cx, t, p, hasta, resu) {
        lista := BuildData._Lista(cx, t, "gemas", p)
        if (lista.Length = 0 && !IsObject(BuildData._G(t, "gemas")))
            BuildData._Av(cx, p ".gemas", I18n.T("bd.av.sinGemas"))
        for it in lista {
            pg := it[1], g := it[2]
            if !(g is Map) {
                BuildData._Err(cx, pg, I18n.T("bd.err.tipoObjeto"))
                continue
            }
            resu["gemas"] += 1
            BuildData._TxtReq(cx, g, "habilidad", pg)
            BuildData._ListaTextos(cx, g, "soportes", pg)
            dn := BuildData._NumCampo(cx, g, "desde_nivel", pg, false)
            if (dn != "" && hasta != "" && dn > hasta)
                BuildData._Av(cx, pg ".desde_nivel", I18n.T("bd.av.desdeNivel", dn, hasta))
            BuildData._TxtOpt(cx, g, "nota", pg)
        }
    }

    static _ValBase(cx, b, pb, resu) {
        if !(b is Map) {
            BuildData._Err(cx, pb, I18n.T("bd.err.tipoObjeto"))
            return
        }
        if IsObject(resu)
            resu["bases"] += 1
        h := BuildData._TxtReq(cx, b, "hueco", pb)
        if (h != "" && !BuildData._EnLista(BuildData.HUECOS, h))
            BuildData._Av(cx, pb ".hueco", I18n.T("bd.av.huecoDesc", h))
        BuildData._TxtReq(cx, b, "base", pb)
        BuildData._NumCampo(cx, b, "nivel_objeto", pb, false)
        BuildData._NumCampo(cx, b, "nivel_personaje", pb, false)
        st := BuildData._ListaTextos(cx, b, "stats", pb)
        al := BuildData._Aliases()
        if IsObject(al)
            for i, s in st {
                sa := RegExReplace(Trim(s), "\s*:\s*-?\d+(\.\d+)?$")    ; "alias:N" = alias con mínimo
                if !al.Has(sa)
                    BuildData._Av(cx, pb ".stats[" (i - 1) "]", I18n.T("bd.av.stat", s))
            }
        BuildData._TxtOpt(cx, b, "nota", pb)
    }

    ; Lista opcional: devuelve Array de [ruta, elemento]; error si no es lista
    static _Lista(cx, m, k, p) {
        out := []
        v := BuildData._G(m, k)
        r := (p = "") ? k : p "." k
        if BuildData._Vacio(v)
            return out
        if !(v is Array) {
            BuildData._Err(cx, r, I18n.T("bd.err.tipoLista"))
            return out
        }
        for i, x in v
            out.Push([r "[" (i - 1) "]", x])
        return out
    }

    ; Lista de textos (soportes, stats): devuelve Array de textos no vacíos
    static _ListaTextos(cx, m, k, p) {
        out := []
        v := BuildData._G(m, k)
        r := p "." k
        if BuildData._Vacio(v)
            return out
        if (v is Map) {
            BuildData._Err(cx, r, I18n.T("bd.err.tipoLista"))
            return out
        }
        if !(v is Array) {
            BuildData._Av(cx, r, I18n.T("bd.av.listaTexto"))
            for s in StrSplit(String(v), ",", " `t")
                if (s != "")
                    out.Push(s)
            return out
        }
        for i, s in v {
            if IsObject(s)
                BuildData._Err(cx, r "[" (i - 1) "]", I18n.T("bd.err.tipoTexto"))
            else if (Trim(String(s)) = "")
                BuildData._Err(cx, r "[" (i - 1) "]", I18n.T("bd.err.vacio"))
            else
                out.Push(Trim(String(s)))
        }
        return out
    }

    static _TxtReq(cx, m, k, p) {
        r := (p = "") ? k : p "." k
        v := BuildData._G(m, k)
        if IsObject(v) {
            BuildData._Err(cx, r, I18n.T("bd.err.tipoTexto"))
            return ""
        }
        if !BuildData._Tiene(m, k) {
            BuildData._Err(cx, r, I18n.T("bd.err.falta"))
            return ""
        }
        s := Trim(String(v))
        if (s = "") {
            BuildData._Err(cx, r, I18n.T("bd.err.vacio"))
            return ""
        }
        if (StrLen(s) > BuildData.MAX_TEXTO)
            BuildData._Av(cx, r, I18n.T("bd.av.largo", StrLen(s), BuildData.MAX_TEXTO))
        return s
    }

    static _TxtOpt(cx, m, k, p, largo := true) {
        r := (p = "") ? k : p "." k
        v := BuildData._G(m, k)
        if IsObject(v) {
            BuildData._Err(cx, r, I18n.T("bd.err.tipoTexto"))
            return ""
        }
        s := Trim(String(v))
        if (largo && StrLen(s) > BuildData.MAX_TEXTO)
            BuildData._Av(cx, r, I18n.T("bd.av.largo", StrLen(s), BuildData.MAX_TEXTO))
        return s
    }

    ; Número entero 1..100. Devuelve el entero o "" (si falta o es erróneo, con su error)
    static _NumCampo(cx, m, k, p, obligatorio) {
        r := (p = "") ? k : p "." k
        v := BuildData._G(m, k)
        if BuildData._Vacio(v) {
            if obligatorio
                BuildData._Err(cx, r, I18n.T("bd.err.falta"))
            return ""
        }
        if !(v is Number) {
            if (!IsObject(v) && IsNumber(Trim(v)))
                BuildData._Err(cx, r, I18n.T("bd.err.numComillas", Trim(v)))
            else
                BuildData._Err(cx, r, I18n.T("bd.err.tipoNumero"))
            return ""
        }
        if (v != Floor(v) || v < 1 || v > 100) {
            BuildData._Err(cx, r, I18n.T("bd.err.rango", v))
            return ""
        }
        return Integer(v)
    }

    static _Err(cx, ruta, msg) {
        if (cx.e.Length < BuildData.MAX_ERRORES)
            cx.e.Push(Map("ruta", ruta, "msg", msg))
    }

    static _Av(cx, ruta, msg) {
        if (cx.a.Length < BuildData.MAX_ERRORES)
            cx.a.Push(Map("ruta", ruta, "msg", msg))
    }

    static _EnLista(lista, v) {
        for x in lista
            if (x = v)
                return true
        return false
    }

    ; quita BOM, espacios y las vallas ``` de un chat
    static _Limpiar(texto) {
        if IsObject(texto)
            return ""
        s := Trim(String(texto), " `t`r`n" Chr(0xFEFF))
        if (SubStr(s, 1, 3) = "``````") {
            p := InStr(s, "`n")
            s := p ? SubStr(s, p + 1) : ""
            s := RTrim(s, " `t`r`n")
            if (SubStr(s, -3) = "``````")
                s := SubStr(s, 1, -3)
            s := Trim(s, " `t`r`n")
        }
        return s
    }

    ; ---- acceso a Map tolerante (clave exacta o sin distinguir mayúsculas)
    static _Clave(m, k) {
        if !(m is Map)
            return ""
        if m.Has(k)
            return k
        for kk in m
            if (!IsObject(kk) && kk = k)
                return kk
        return ""
    }

    static _Tiene(m, k) => BuildData._Clave(m, k) != ""

    static _G(m, k, def := "") {
        kk := BuildData._Clave(m, k)
        return (kk = "") ? def : m[kk]
    }

    static _Vacio(v) => !IsObject(v) && Trim(String(v)) = ""

    static _Bool(v) {
        if IsObject(v)
            return false
        s := StrLower(Trim(String(v)))
        return !(s = "" || s = "0" || s = "false" || s = "no")
    }

    static _Txt(v) => IsObject(v) ? "" : Trim(String(v))

    static _TextosDe(v) {
        out := []
        if (v is Array) {
            for s in v
                if (!IsObject(s) && Trim(String(s)) != "")
                    out.Push(Trim(String(s)))
        } else if !BuildData._Vacio(v) {
            for s in StrSplit(String(v), ",", " `t")
                if (s != "")
                    out.Push(s)
        }
        return out
    }

    static _Ent(v, def) {
        if (v is Number)
            return Integer(v)
        if (!IsObject(v) && IsNumber(Trim(String(v))))
            return Integer(Trim(String(v)))
        return def
    }

    ; ---- normalización (tras validar sin errores)
    static _Normalizar(raiz) {
        bm := BuildData._G(raiz, "build")
        inf := Map()
        for k in ["nombre", "clase", "ascendencia", "version_juego", "autor", "fuente", "idioma", "resumen"]
            inf[k] := BuildData._Txt(BuildData._G(bm, k))
        tramos := []
        primera := Map()
        primera.CaseSense := false
        for t in BuildData._G(raiz, "tramos") {
            if !(t is Map)
                continue
            d := BuildData._Ent(BuildData._G(t, "desde"), 1)
            h := BuildData._Ent(BuildData._G(t, "hasta"), 100)
            nt := Map("indice", tramos.Length + 1, "desde", d, "hasta", h,
                "titulo", BuildData._Txt(BuildData._G(t, "titulo")),
                "gemas", [], "bases", [], "pasivas", [], "consejos", [])
            gs := BuildData._G(t, "gemas")
            if (gs is Array)
                for g in gs {
                    if !(g is Map)
                        continue
                    hab := BuildData._Txt(BuildData._G(g, "habilidad"))
                    if (hab = "")
                        continue
                    dn := BuildData._Ent(BuildData._G(g, "desde_nivel"), "")
                    ef := (dn != "") ? dn : (primera.Has(hab) ? primera[hab] : d)
                    if (!primera.Has(hab) || ef < primera[hab])
                        primera[hab] := ef
                    nt["gemas"].Push(Map("habilidad", hab, "soportes", BuildData._TextosDe(BuildData._G(g, "soportes")),
                        "nota", BuildData._Txt(BuildData._G(g, "nota")),
                        "principal", BuildData._Bool(BuildData._G(g, "principal")), "_desde", ef))
                }
            bs := BuildData._G(t, "bases")
            if (bs is Array)
                for b in bs
                    if (b is Map)
                        nt["bases"].Push(BuildData._NormBase(b, d))
            ps := BuildData._G(t, "pasivas")
            if (ps is Array)
                for p in ps
                    if (p is Map)
                        nt["pasivas"].Push(Map("nombre", BuildData._Txt(BuildData._G(p, "nombre")),
                            "nota", BuildData._Txt(BuildData._G(p, "nota")),
                            "id", BuildData._Txt(BuildData._G(p, "id"))))   ; id interno del log (opcional)
            cs := BuildData._G(t, "consejos")
            if (cs is Array)
                for c in cs {
                    if !(c is Map)
                        continue
                    tp := StrUpper(BuildData._Txt(BuildData._G(c, "tipo")))
                    if !BuildData._EnLista(BuildData.TIPOS, tp)
                        tp := "INFO"
                    nt["consejos"].Push(Map("tipo", tp, "texto", BuildData._Txt(BuildData._G(c, "texto")),
                        "importante", BuildData._Bool(BuildData._G(c, "importante"))))
                }
            tramos.Push(nt)
        }
        equipo := []
        ef := BuildData._G(raiz, "equipo_final")
        if (ef is Array)
            for b in ef
                if (b is Map)
                    equipo.Push(BuildData._NormBase(b, 100))
        return Map("info", inf, "tramos", tramos, "equipo", equipo)
    }

    static _NormBase(b, nivelDef) => Map(
        "hueco", StrLower(BuildData._Txt(BuildData._G(b, "hueco"))),
        "base", BuildData._Txt(BuildData._G(b, "base")),
        "nivel_objeto", BuildData._Ent(BuildData._G(b, "nivel_objeto"), 0),
        "nivel_personaje", BuildData._Ent(BuildData._G(b, "nivel_personaje"), nivelDef),
        "stats", BuildData._TextosDe(BuildData._G(b, "stats")),
        "nota", BuildData._Txt(BuildData._G(b, "nota")))

    ; ---- alias de stats de data\comercio.txt, sección [stats] (Map sin distinguir mayúsculas) o ""
    static _Aliases() {
        ruta := BuildData._RutaComercio()
        if (ruta = "")
            return ""
        try clave := ruta "|" FileGetTime(ruta, "M") "|" FileGetSize(ruta)
        catch
            return ""
        if (clave == BuildData._aliasClave)
            return BuildData._aliasCache
        m := Map()
        m.CaseSense := false
        try {
            enStats := false
            for linea in StrSplit(FileRead(ruta, "UTF-8"), "`n", "`r") {
                l := Trim(linea, " `t" Chr(0xFEFF))
                if (l = "" || SubStr(l, 1, 1) = "#" || SubStr(l, 1, 1) = ";")
                    continue
                if RegExMatch(l, "^\[\s*([^\]]*?)\s*\]$", &sm) {
                    enStats := (StrLower(sm[1]) = "stats")
                    continue
                }
                if (enStats && (p := InStr(l, "=")) > 1) {
                    k := Trim(SubStr(l, 1, p - 1))
                    if (q := InStr(k, "@"))                 ; variante "alias@grupo"
                        k := Trim(SubStr(k, 1, q - 1))
                    m[k] := Trim(SubStr(l, p + 1))
                }
            }
        } catch
            return ""
        BuildData._aliasClave := clave
        BuildData._aliasCache := m
        return m
    }

    static _RutaComercio() {
        if (BuildData.RutaComercio != "")
            return FileExist(BuildData.RutaComercio) ? BuildData.RutaComercio : ""
        cands := A_IsCompiled ? [A_ScriptDir "\data\comercio.txt"]
            : [A_LineFile "\..\..\data\comercio.txt", A_ScriptDir "\data\comercio.txt"]
        for c in cands
            if FileExist(c)
                return c
        return ""
    }
}
