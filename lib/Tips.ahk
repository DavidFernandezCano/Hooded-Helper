#Requires AutoHotkey v2.0
; =============================================================================
; Tips.ahk — cargador de consejos de PoE2 Consejero
;
; Lee consejos/*.txt (fuente "general"), la build activa (fuente "build") y
; mis_notas.txt (fuente "usuario"), en UTF-8, y devuelve los consejos que tocan
; según el estado.
;
; Uso:
;   t := Tips(A_ScriptDir "\consejos", A_ScriptDir "\mis_notas.txt")
;   t.Load()
;   r := t.Get(Map("nivel", 27, "clase", "Monk", "areaId", "G2_8", "acto", "2"))
;   for _, c in r["haz"]   ; también "compra", "vigila", "info"
;       MsgBox c["texto"] " " c["importante"] " " c["fuente"] " " c["archivo"]
;   avisos := t.Events("subida", estado)   ; Array plano de consejos (Map, con "tipo")
;   if t.NeedsReload()
;       t.Load()
;
; Estado (Map): nivel, clase, areaId, acto. Opcional: claseBase (si clase es
; una ascendencia, permite que también casen los bloques [clase <base>]).
; Nunca lanza excepciones: lo que no entiende se ignora (ver Stats()/ignoradas).
;
; BUILDS (builds\<Nombre>.txt): mismo formato de consejos, con una cabecera de
; comentarios al principio (# build:, # clase:, # ascendencia:, # version:,
; # autor:, # fuente:). La build activa es una tercera fuente ("build"):
;   lista := Tips.ListBuilds(dir "\builds")    ; Array de Map(archivo, ruta, nombre, clase,
;                                              ;   ascendencia, version, autor, fuente), por archivo
;   t.SetBuild(dir "\builds\Invoker.txt")      ; "" = ninguna. Recarga (Load) y devuelve true si existe
;   act := t.ChooseBuild(dir "\builds", cfg["general"]["build"], cfg["general"]["buildAuto"],
;                        clase, claseBase)    ; elegida > automática (por ascendencia/clase) > ninguna.
;                                              ; Solo recarga si cambia. Devuelve el archivo activo o "".
;   t.BuildInfo()                              ; Map de cabecera de la build activa ("" si ninguna)
;   Tips.FindBuildFor(lista, clase, claseBase) ; Map de la build que casa con el personaje, o ""
;   Tips.BuildLabel(b)                         ; "Nombre · Monk/Invoker · v0.5"
; Prioridad en Get()/Events(): usuario > build > importantes > zona > acto > clase > nivel > siempre.
; Los bloques de la build sin [clase] aplican siempre: la build la elige el usuario
; (la clase de la cabecera solo sirve para la elección automática).
; =============================================================================

class Tips {
    ; Palabras clave de cabecera (en minúsculas) -> nombre canónico
    static KW := Map(
        "nivel", "nivel", "level", "nivel",
        "zona", "zona", "zone", "zona",
        "acto", "acto", "act", "acto",
        "clase", "clase", "class", "clase",
        "siempre", "siempre", "always", "siempre",
        "evento", "evento", "event", "evento")

    ; Tipos de evento admitidos -> nombre canónico
    static EvAlias := Map(
        "subida", "subida", "nivel", "subida", "level", "subida", "levelup", "subida",
        "muerte", "muerte", "death", "muerte",
        "zona", "zona", "zone", "zona", "area", "zona")

    ; Prioridad por tipo de condición más específica del bloque
    static CAT_ZONA := 5
    static CAT_ACTO := 4
    static CAT_CLASE := 3
    static CAT_NIVEL := 2
    static CAT_SIEMPRE := 1

    ; Claves admitidas en la cabecera de una build (sin tildes, minúsculas) -> clave canónica
    static BuildKW := Map(
        "build", "nombre", "nombre", "nombre", "name", "nombre", "titulo", "nombre",
        "clase", "clase", "class", "clase",
        "ascendencia", "ascendencia", "ascendancy", "ascendencia", "ascendency", "ascendencia",
        "version", "version", "parche", "version", "patch", "version",
        "autor", "autor", "author", "autor",
        "fuente", "fuente", "source", "fuente", "url", "fuente", "enlace", "fuente", "link", "fuente")

    __New(carpetaConsejos, rutaMisNotas := "", rutaBuild := "") {
        this.carpeta := RTrim(carpetaConsejos, "\/")
        this.rutaNotas := rutaMisNotas
        this.rutaBuild := rutaBuild   ; build activa (ruta completa) o ""
        this.build := ""              ; Map de cabecera de la build activa (o "")
        this.buildAuto := false       ; true si ChooseBuild la eligió automáticamente
        this.nBloquesBuild := 0
        this.nConsejosBuild := 0
        this.blocks := []
        this.ignoradas := []      ; "archivo:línea: texto"
        this.errores := []        ; archivos que no se pudieron leer
        this.archivos := []
        this.nConsejos := 0
        this.seq := 0
        this.firma := ""
    }

    ; ---------------------------------------------------------------- carga --
    Load() {
        this.blocks := []
        this.ignoradas := []
        this.errores := []
        this.archivos := []
        this.nConsejos := 0
        this.seq := 0
        this.build := ""
        this.nBloquesBuild := 0
        this.nConsejosBuild := 0
        try {
            notasLower := StrLower(this.rutaNotas)
            buildLower := StrLower(this.rutaBuild)
            lista := ""
            if (this.carpeta != "" && DirExist(this.carpeta)) {
                Loop Files this.carpeta "\*.txt", "F" {
                    if (StrLower(A_LoopFileFullPath) = notasLower || StrLower(A_LoopFileFullPath) = buildLower)
                        continue
                    lista .= A_LoopFileFullPath "`n"
                }
            }
            lista := Trim(lista, "`n")
            if (lista != "") {
                lista := Sort(lista)
                for _, f in StrSplit(lista, "`n")
                    this._LoadFile(f, "general")
            }
            if (this.rutaBuild != "" && FileExist(this.rutaBuild) && !InStr(FileExist(this.rutaBuild), "D")) {
                b0 := this.blocks.Length, c0 := this.nConsejos
                this._LoadFile(this.rutaBuild, "build")
                this.nBloquesBuild := this.blocks.Length - b0
                this.nConsejosBuild := this.nConsejos - c0
                this.build := Tips.ReadBuildHeader(this.rutaBuild)
            }
            if (this.rutaNotas != "" && FileExist(this.rutaNotas))
                this._LoadFile(this.rutaNotas, "usuario")
        } catch as e {
            this.errores.Push("Load: " e.Message)
        }
        this.firma := this._Signature()
        return this.blocks.Length
    }

    ; true si algún archivo cambió (fecha/tamaño), apareció o desapareció
    ; (consejos\*.txt, mis_notas.txt y el archivo de la build activa)
    NeedsReload() {
        try return this._Signature() != this.firma
        return false
    }

    ; build*: bloques/consejos de la build activa (ya incluidos en bloques/consejos);
    ; build = nombre legible de la build activa ("" si ninguna)
    Stats() {
        return Map("archivos", this.archivos.Length, "bloques", this.blocks.Length,
            "consejos", this.nConsejos, "ignoradas", this.ignoradas.Length,
            "errores", this.errores.Length, "bloquesBuild", this.nBloquesBuild,
            "consejosBuild", this.nConsejosBuild,
            "build", IsObject(this.build) ? this.build["nombre"] : "")
    }

    ; ---------------------------------------------------------------- builds --
    ; Activa la build de rutaArchivo ("" = ninguna) y recarga todo.
    ; Devuelve true si hay build y el archivo existe (false si "" o no existe;
    ; si no existe se queda apuntada y NeedsReload() avisa cuando aparezca).
    SetBuild(rutaArchivo := "") {
        this.rutaBuild := Trim(String(rutaArchivo), " `t`"")
        this.buildAuto := false
        this.Load()
        return IsObject(this.build)
    }

    ; Ruta completa de la build activa ("" si ninguna)
    BuildPath() => this.rutaBuild

    ; Map de la cabecera de la build activa (mismas claves que ListBuilds) o "" si no hay
    BuildInfo() => this.build

    ; Decide la build activa y la aplica (solo recarga si cambia):
    ;   elegida (nombre de archivo dentro de carpetaBuilds) si no está vacía;
    ;   si no, y auto es 1, la que casa con clase/claseBase (FindBuildFor); si no, ninguna.
    ; Devuelve el nombre de archivo activo ("" = ninguna). this.buildAuto indica si fue automática.
    ChooseBuild(carpetaBuilds, elegida := "", auto := 1, clase := "", claseBase := "") {
        carpeta := RTrim(String(carpetaBuilds), "\/")
        archivo := Trim(String(elegida), " `t`"")
        esAuto := false
        if (archivo = "" && auto && (Trim(clase) != "" || Trim(claseBase) != "")) {
            b := Tips.FindBuildFor(Tips.ListBuilds(carpeta), clase, claseBase)
            if IsObject(b)
                archivo := b["archivo"], esAuto := true
        }
        ruta := (archivo = "") ? "" : carpeta "\" archivo
        if (StrLower(ruta) != StrLower(this.rutaBuild))
            this.SetBuild(ruta)
        this.buildAuto := esAuto
        return archivo
    }

    ; Lista las builds de carpetaBuilds (*.txt), ordenadas por nombre de archivo, leyendo
    ; solo la cabecera. Cada una: Map(archivo, ruta, nombre, clase, ascendencia, version, autor, fuente).
    ; nombre = "# build:" o, si falta, el nombre del archivo sin .txt.
    static ListBuilds(carpetaBuilds) {
        out := []
        try {
            carpeta := RTrim(String(carpetaBuilds), "\/")
            if (carpeta = "" || !DirExist(carpeta))
                return out
            lista := ""
            Loop Files carpeta "\*.txt", "F"
                lista .= A_LoopFileFullPath "`n"
            lista := Trim(lista, "`n")
            if (lista = "")
                return out
            for _, f in StrSplit(Sort(lista, "CL"), "`n")
                out.Push(Tips.ReadBuildHeader(f))
        }
        return out
    }

    ; Lee la cabecera de comentarios de una build (hasta la primera línea que no sea
    ; comentario). Claves en español o inglés, con o sin tilde ("versión"), "clave: valor".
    static ReadBuildHeader(ruta) {
        SplitPath(ruta, &archivo, , , &sinExt)
        b := Map("archivo", archivo, "ruta", ruta, "nombre", "", "clase", "", "ascendencia", "",
            "version", "", "autor", "", "fuente", "")
        try {
            f := FileOpen(ruta, "r", "UTF-8")
            Loop 80 {
                if f.AtEOF
                    break
                l := Trim(f.ReadLine(), " `t`r`n" Chr(0xFEFF))
                if (l = "")
                    continue
                if (SubStr(l, 1, 1) != "#")
                    break
                if RegExMatch(l, "^#+\s*([^:=]{1,30}?)\s*[:=]\s*(.*)$", &m) {
                    k := Tips._SinTildes(StrLower(Trim(m[1])))
                    if Tips.BuildKW.Has(k) {
                        k := Tips.BuildKW[k]
                        if (b[k] = "")
                            b[k] := Trim(m[2])
                    }
                }
            }
            f.Close()
        }
        if (b["nombre"] = "")
            b["nombre"] := sinExt
        return b
    }

    ; Primera build (en el orden de la lista) para el personaje:
    ;   1) su ascendencia = clase (si clase es ya una ascendencia, es decir, distinta de claseBase);
    ;   2) su clase = claseBase (o clase) y no fija una ascendencia distinta de la del personaje
    ;      (sin ascendencia aún: vale cualquier build de su clase).
    ; Devuelve el Map de la build o "".
    static FindBuildFor(builds, clase, claseBase := "") {
        cl := StrLower(Trim(String(clase))), base := StrLower(Trim(String(claseBase)))
        if (base = "")
            base := cl
        if (cl = "" && base = "")
            return ""
        asc := (cl != "" && cl != base) ? cl : ""       ; ascendencia del personaje, si la tiene
        if (asc != "")
            for _, b in builds
                if (StrLower(Trim(b["ascendencia"])) = asc || (StrLower(Trim(b["clase"])) = asc))
                    return b
        for _, b in builds {
            bc := StrLower(Trim(b["clase"])), ba := StrLower(Trim(b["ascendencia"]))
            if (bc != base)
                continue
            if (asc = "" || ba = "" || ba = asc)
                return b
        }
        return ""
    }

    ; "Nombre · Monk/Invoker · v0.5" (omite lo que falte)
    static BuildLabel(b) {
        if !IsObject(b)
            return ""
        s := b["nombre"]
        ca := b["clase"] (b["clase"] != "" && b["ascendencia"] != "" ? "/" : "") b["ascendencia"]
        if (ca != "")
            s .= " · " ca
        v := Trim(b["version"])
        if (v != "")
            s .= " · " (RegExMatch(v, "i)^v") ? v : "v" v)
        return s
    }

    static _SinTildes(s) {
        static tr := Map("á", "a", "é", "e", "í", "i", "ó", "o", "ú", "u", "ü", "u", "ñ", "n")
        for k, v in tr
            s := StrReplace(s, k, v)
        return s
    }

    ; ------------------------------------------------------------- consultas --
    ; Devuelve Map("haz",[...], "compra",[...], "vigila",[...], "info",[...])
    Get(estado) {
        res := Map("haz", [], "compra", [], "vigila", [], "info", [])
        try {
            st := Tips._NormState(estado)
            for _, c in this._Collect(st, "") {
                if res.Has(c["tipo"])
                    res[c["tipo"]].Push(c)
            }
        }
        return res
    }

    ; Consejos de bloques [evento tipo] que casan con el estado (Array plano)
    Events(tipo, estado) {
        try {
            t := StrLower(Trim(String(tipo)))
            if !Tips.EvAlias.Has(t)
                return []
            return this._Collect(Tips._NormState(estado), Tips.EvAlias[t])
        }
        return []
    }

    ; ------------------------------------------------------------- internos --
    _Collect(st, evento) {
        cands := []
        for _, blk in this.blocks {
            if (blk.evento != evento)
                continue
            if !Tips._Match(blk, st)
                continue
            for _, it in blk.items
                cands.Push({it: it, blk: blk})
        }
        out := []
        if (cands.Length = 0)
            return out
        ; clave ordenable: usuario, build, importantes, categoría, orden de archivo
        lineas := ""
        for i, c in cands {
            src := (c.blk.fuente = "usuario") ? 0 : (c.blk.fuente = "build") ? 1 : 2
            imp := c.it.imp ? 0 : 1
            lineas .= Format("{}{}{}{:08d}|{}`n", src, imp, 9 - c.blk.cat, c.it.orden, i)
        }
        lineas := Sort(Trim(lineas, "`n"))
        visto := Map()
        for _, ln in StrSplit(lineas, "`n") {
            c := cands[Integer(SubStr(ln, InStr(ln, "|") + 1))]
            clave := StrLower(RegExReplace(c.it.texto, "\s+", " "))
            if visto.Has(clave)
                continue
            visto[clave] := true
            out.Push(Map("texto", c.it.texto, "importante", c.it.imp ? true : false,
                "fuente", c.blk.fuente, "archivo", c.blk.archivo, "tipo", c.it.tipo))
        }
        return out
    }

    _LoadFile(path, fuente) {
        try txt := FileRead(path, "UTF-8")
        catch {
            this.errores.Push(path)
            return
        }
        SplitPath(path, &nombre)
        this.archivos.Push(nombre)
        blk := ""
        for nl, linea in StrSplit(txt, "`n", "`r") {
            l := Trim(linea, " `t`r" Chr(0xFEFF))
            if (l = "" || SubStr(l, 1, 1) = "#")
                continue
            if RegExMatch(l, "^\[([^\]]*)\]\s*(?:#.*)?$", &m) {
                nb := ""
                try nb := this._ParseHeader(m[1])
                if IsObject(nb) {
                    nb.fuente := fuente
                    nb.archivo := nombre
                    this.blocks.Push(nb)
                    blk := nb
                } else {
                    blk := ""
                    this.ignoradas.Push(nombre ":" nl ": " l)
                }
                continue
            }
            if (IsObject(blk) && RegExMatch(l, "i)^(!?)\s*(HAZ|COMPRA|VIGILA|INFO)\s*:\s*(.*)$", &m)) {
                texto := Trim(m[3])
                if (texto != "") {
                    this.seq += 1
                    blk.items.Push({tipo: StrLower(m[2]), texto: texto, imp: (m[1] = "!"), orden: this.seq})
                    this.nConsejos += 1
                    continue
                }
            }
            this.ignoradas.Push(nombre ":" nl ": " l)
        }
    }

    ; "[clase Gemling Legionnaire nivel 1-20]" -> objeto bloque, o "" si no vale
    _ParseHeader(inner) {
        s := RegExReplace(inner, ",", " , ")
        s := Trim(RegExReplace(s, "\s+", " "))
        if (s = "")
            return ""
        blk := {tieneNivel: false, nivMin: 0, nivMax: 0, zonas: [], actos: [], clases: [],
            siempre: false, evento: "", cat: 0, items: [], fuente: "", archivo: ""}
        cur := ""
        args := []
        evPend := false
        for _, t in StrSplit(s, " ") {
            tl := StrLower(t)
            if evPend {
                ; la palabra tras "evento" es su tipo (aunque sea "zona" o "nivel")
                evPend := false
                if !Tips.EvAlias.Has(tl)
                    return ""
                blk.evento := Tips.EvAlias[tl]
                if (Tips.KW.Has(tl) && (Tips.KW[tl] = "zona" || Tips.KW[tl] = "nivel")) {
                    cur := Tips.KW[tl]     ; [evento zona G1_2] -> los IDs siguientes son zonas
                    args := []
                }
                continue
            }
            if Tips.KW.Has(tl) {
                if (cur != "" && !Tips._ApplyKw(blk, cur, args))
                    return ""
                cur := Tips.KW[tl]
                args := []
                if (cur = "evento") {
                    if (blk.evento != "")
                        return ""
                    evPend := true
                    cur := ""
                }
                continue
            }
            if (cur = "")
                return ""             ; palabra sin palabra clave delante
            args.Push(t)
        }
        if evPend
            return ""                 ; [evento] sin tipo
        if (cur != "" && !Tips._ApplyKw(blk, cur, args))
            return ""
        if (blk.zonas.Length)
            blk.cat := Tips.CAT_ZONA
        else if (blk.actos.Length)
            blk.cat := Tips.CAT_ACTO
        else if (blk.clases.Length)
            blk.cat := Tips.CAT_CLASE
        else if (blk.tieneNivel)
            blk.cat := Tips.CAT_NIVEL
        else if (blk.siempre || blk.evento != "")
            blk.cat := Tips.CAT_SIEMPRE
        else
            return ""
        return blk
    }

    static _ApplyKw(blk, kw, args) {
        switch kw {
            case "nivel":
                s := ""
                for _, a in args
                    s .= a
                if (s = "")
                    return blk.evento != ""        ; [evento nivel] = subida sin filtro
                if RegExMatch(s, "^(\d+)-(\d+)$", &m) {
                    blk.nivMin := Integer(m[1]), blk.nivMax := Integer(m[2])
                } else if RegExMatch(s, "^(\d+)\+$", &m) {
                    blk.nivMin := Integer(m[1]), blk.nivMax := 9999
                } else if RegExMatch(s, "^(\d+)$", &m) {
                    blk.nivMin := Integer(m[1]), blk.nivMax := Integer(m[1])
                } else
                    return false
                if (blk.nivMin > blk.nivMax) {
                    tmp := blk.nivMin, blk.nivMin := blk.nivMax, blk.nivMax := tmp
                }
                blk.tieneNivel := true
                return true
            case "zona":
                for _, a in args
                    if (a != ",")
                        blk.zonas.Push(StrLower(a))
                return blk.zonas.Length > 0 || blk.evento != ""
            case "acto":
                for _, a in args {
                    if (a = ",")
                        continue
                    v := Tips._NormActo(a)
                    if (v != "")
                        blk.actos.Push(v)
                }
                return blk.actos.Length > 0
            case "clase":
                s := ""
                for _, a in args
                    s .= (a = ",") ? "," : " " a
                for _, c in StrSplit(s, ",") {
                    c := Trim(c)
                    if (c != "")
                        blk.clases.Push(StrLower(c))
                }
                return blk.clases.Length > 0
            case "siempre":
                blk.siempre := true
                return true
        }
        return false
    }

    static _Match(blk, st) {
        if blk.tieneNivel {
            if (st.nivel = "")
                return false
            if (st.nivel < blk.nivMin || st.nivel > blk.nivMax)
                return false
        }
        if (blk.zonas.Length && !Tips._In(blk.zonas, st.area))
            return false
        if (blk.actos.Length && !Tips._In(blk.actos, st.acto))
            return false
        if (blk.clases.Length && !Tips._In(blk.clases, st.clase) && !Tips._In(blk.clases, st.claseBase))
            return false
        return true
    }

    static _NormState(estado) {
        st := {nivel: "", clase: "", claseBase: "", area: "", acto: ""}
        if !(estado is Map)
            return st
        try {
            v := Tips._MapGet(estado, "nivel")
            if (v != "" && IsNumber(v))
                st.nivel := Integer(v)
        }
        try st.clase := StrLower(Trim(String(Tips._MapGet(estado, "clase"))))
        try st.claseBase := StrLower(Trim(String(Tips._MapGet(estado, "claseBase"))))
        try {
            a := Tips._MapGet(estado, "areaId")
            if (a = "")
                a := Tips._MapGet(estado, "area")
            st.area := StrLower(Trim(String(a)))
        }
        try {
            v := Tips._MapGet(estado, "acto")
            if (v != "")
                st.acto := Tips._NormActo(v)
        }
        if (st.acto = "" && RegExMatch(st.area, "^g(\d+)_", &m))
            st.acto := String(Integer(m[1]))
        return st
    }

    ; "2", "02", "Acto 2", "I1", "Interludio 1" -> "2" / "i1"
    static _NormActo(v) {
        v := StrLower(Trim(String(v)))
        if RegExMatch(v, "^(?:interludio|interlude)\s*(\d+)$", &m)
            return "i" Integer(m[1])
        v := RegExReplace(v, "^(?:acto|act)\s*", "")
        v := RegExReplace(v, "\s+", "")
        if RegExMatch(v, "^(\d+)$", &m)
            return String(Integer(m[1]))
        if RegExMatch(v, "^i0*(\d+)$", &m)
            return "i" Integer(m[1])
        return v
    }

    static _In(arr, val) {
        if (val = "")
            return false
        for _, x in arr
            if (x == val)
                return true
        return false
    }

    static _MapGet(m, k) {
        if m.Has(k)
            return m[k]
        for kk, vv in m
            if (kk = k)
                return vv
        return ""
    }

    _Signature() {
        sig := ""
        try {
            lista := ""
            if (this.carpeta != "" && DirExist(this.carpeta)) {
                Loop Files this.carpeta "\*.txt", "F"
                    lista .= A_LoopFileFullPath "|" FileGetTime(A_LoopFileFullPath, "M") "|" A_LoopFileSize "`n"
            }
            lista := Trim(lista, "`n")
            if (lista != "")
                sig := Sort(lista)
            if (this.rutaNotas != "" && FileExist(this.rutaNotas))
                sig .= "`nN|" FileGetTime(this.rutaNotas, "M") "|" FileGetSize(this.rutaNotas)
            if (this.rutaBuild != "")
                sig .= "`nB|" this.rutaBuild "|" (FileExist(this.rutaBuild)
                    ? FileGetTime(this.rutaBuild, "M") "|" FileGetSize(this.rutaBuild) : "no existe")
        }
        return sig
    }
}
