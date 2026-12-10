#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\I18n.ahk
; =============================================================================
; Rewards.ahk — checklist de recompensas permanentes (data\recompensas.txt)
;
;   rw := Rewards(A_ScriptDir "\estado")            ; carpeta de estado\<personaje>.ini
;   rw.Load(A_ScriptDir "\data\recompensas.txt")    ; nº de recompensas cargadas
;   rw.LoadZones(A_ScriptDir "\data\zonas.txt")     ; opcional: acto de IDs raros (Abyss_*, subáreas)
;   rw.OnEvent(ev, estado)                          ; ev = Map de LogParser; estado = GameState o su ToMap() (opcional)
;                                                   ;   -> Array de ids marcados automáticamente por este evento
;   rw.Toggle(id) / rw.Set(id, hecho, origen)       ; a mano (origen "manual")
;   rw.Items(acto, areaIdActual)                    ; Array de Map como vm["items"] (SPEC_UI.md)
;   rw.Totales(acto)                                ; Map con resist, espíritu, pasivas, vida...
;   rw.OnAutoMark := (id, item) => ...              ; callback opcional al marcar algo automáticamente
;
; Opciones (Map, 2º parámetro de __New): version ("0.5" por defecto; "1.0" oculta las [0.5] y muestra las [1.0]),
;   ownName (nombre del personaje propio: ignora a otros jugadores del grupo).
;
; Persistencia: estado\<personaje>.ini (UTF-8), secciones [hecho] id=1/0, [origen] id=auto/manual,
;   [texto] id=texto del evento, [puntos] acto=nº de eventos de pasivas vistos, [meta] ultimo/ultimoN (marca de
;   tiempo del último evento procesado: al releer el log al arrancar no se cuenta dos veces).
; Sin dependencias (no necesita LogParser ni GameState; si se le pasa un GameState usa su personaje/zona/acto).
; Idioma: los premios vienen ya traducidos en data\recompensas*.txt y se entienden en español o inglés para los
;   totales ("+2 pasivas" / "+2 passives", "+10% resist. frío" / "+10% cold resist."...; una regla puntos:<n> sin
;   premio reconocible cuenta 2 pasivas). El único texto propio, Totales()["resistTexto"], sale de
;   I18n.T("rewards.*") (lang\es_panel.ini, lang\en_panel.ini) en el idioma activo en cada llamada.
; =============================================================================

class Rewards {
    static ActOrder := ["1", "2", "3", "4", "5", "6", "I1", "I2", "I3"]
    static BaseClasses := Map(
        "warrior", 1, "mercenary", 1, "ranger", 1, "huntress", 1, "monk", 1, "witch", 1, "sorceress", 1,
        "druid", 1, "duelist", 1, "shadow", 1, "marauder", 1, "templar", 1,
        "guerrero", 1, "mercenario", 1, "mercenaria", 1, "exploradora", 1, "cazadora", 1, "monje", 1, "bruja", 1,
        "hechicera", 1, "druida", 1, "duelista", 1, "sombra", 1, "merodeador", 1, "templario", 1)

    __New(dirEstado := "", opts := "") {
        o := (opts is Map) ? opts : Map()
        this.dir := RTrim(dirEstado != "" ? dirEstado : A_ScriptDir "\estado", "\/")
        this.version := o.Has("version") ? String(o["version"]) : "0.5"
        this.ownName := o.Has("ownName") ? o["ownName"] : ""
        this.OnAutoMark := o.Has("onAutoMark") ? o["onAutoMark"] : ""
        this.list := []                 ; recompensas en orden del archivo (objetos)
        this.byId := Map()
        this.byId.CaseSense := false
        this.zoneAct := Map()           ; zonaId -> acto (de zonas.txt, opcional)
        this.zoneAct.CaseSense := false
        this.character := ""
        this.cls := ""
        this.areaId := ""
        this.act := ""
        this.lastCampaignAct := ""
        this.errors := []               ; líneas de recompensas.txt que no se entendieron
        this._pending := []             ; eventos de pasivas antes de conocer el personaje
        this._curStamp := ""
        this._curN := 0
        this._estadoChar := false       ; ¿el personaje/acto vienen del estado externo en este evento?
        this._estadoAct := false
        this._ResetCharacterState()
    }

    _ResetCharacterState() {
        this.state := Map()             ; id -> 1/0
        this.state.CaseSense := false
        this.origins := Map()            ; id -> auto/manual
        this.origins.CaseSense := false
        this.texts := Map()             ; id -> texto del evento que lo marcó
        this.texts.CaseSense := false
        this.pointCount := Map()        ; acto -> nº de eventos "Passive Skill Points"
        this.pointCount.CaseSense := false
        this.lastStamp := ""
        this.lastStampN := 0
        this.ascendedSeen := ""         ; clase con la que se detectó la ascendencia
    }

    ; ---------------------------------------------------------------- carga
    Load(ruta) {
        this.list := []
        this.byId.Clear()
        this.errors := []
        if !FileExist(ruta)
            return 0
        text := FileRead(ruta, "UTF-8")
        for line in StrSplit(text, "`n", "`r") {
            line := Trim(line, " `t" Chr(0xFEFF))
            if (line = "" || SubStr(line, 1, 1) = "#" || SubStr(line, 1, 1) = ";")
                continue
            f := StrSplit(line, "|")
            if (f.Length < 7) {
                this.errors.Push(line)
                continue
            }
            regla := f[7]
            Loop f.Length - 7
                regla .= "|" f[7 + A_Index]
            it := this._MakeItem(Trim(f[1]), Trim(f[2]), Trim(f[3]), Trim(f[4]), Trim(f[5]), Trim(f[6]), Trim(regla))
            if (it = "") {
                this.errors.Push(line)
                continue
            }
            if (it.only05 && this.version != "0.5") || (it.only10 && this.version = "0.5")
                continue
            if this.byId.Has(it.id) {
                this.errors.Push(line)
                continue
            }
            this.list.Push(it)
            this.byId[it.id] := it
        }
        return this.list.Length
    }

    ; data\zonas.txt: ID|acto|... -> acto de cada zona (para IDs que no siguen G<n>_/P<n>_)
    LoadZones(ruta) {
        if !FileExist(ruta)
            return 0
        n := 0
        for line in StrSplit(FileRead(ruta, "UTF-8"), "`n", "`r") {
            line := Trim(line, " `t" Chr(0xFEFF))
            if (line = "" || SubStr(line, 1, 1) = "#")
                continue
            f := StrSplit(line, "|")
            if (f.Length >= 2 && Trim(f[1]) != "") {
                this.zoneAct[Trim(f[1])] := Trim(f[2])
                n += 1
            }
        }
        return n
    }

    _MakeItem(id, acto, nombre, premio, zonaId, zona, regla) {
        if (id = "" || acto = "" || nombre = "")
            return ""
        it := {id: id, acto: acto, premio: premio, zona: zona, regla: regla,
               importante: false, only05: false, only10: false,
               tipo: "manual", re: "", acts: "", n: 0, countAct: acto, zones: []}
        if (SubStr(nombre, 1, 1) = "!") {
            it.importante := true
            nombre := LTrim(SubStr(nombre, 2))
        }
        if InStr(nombre, "[0.5]")
            it.only05 := true
        if InStr(nombre, "[1.0]")
            it.only10 := true
        it.nombre := Trim(RegExReplace(nombre, "\s*\[(?:0\.5|1\.0)\]\s*", " "))
        for z in StrSplit(zonaId, ",")
            if (Trim(z) != "")
                it.zones.Push(Trim(z))
        it.zonaId := it.zones.Length ? it.zones[1] : ""

        if !RegExMatch(regla, "^(\w+)(?::(.*))?$", &m)
            return it
        kind := StrLower(m[1])
        arg := m[2]
        switch kind {
            case "bonus":
                if RegExMatch(arg, "^(.*)@([A-Za-z0-9_,]+)$", &mm) {
                    arg := mm[1]
                    it.acts := StrSplit(mm[2], ",")
                }
                if (arg = "")
                    return ""
                it.re := Rewards._WithOpts(arg)
                try RegExMatch("", it.re)          ; regex inválida -> error de carga, no de ejecución
                catch
                    return ""
                it.tipo := "bonus"
            case "puntos", "points":
                if !RegExMatch(arg, "^\s*(\d+)\s*(?:@\s*([A-Za-z0-9]+))?\s*$", &mm)
                    return ""
                it.tipo := "puntos"
                it.n := Integer(mm[1])
                if (mm[2] != "")
                    it.countAct := mm[2]
            case "visita", "visit":
                it.tipo := "visita"
                it.visit := []
                for z in StrSplit(arg, ",")
                    if (Trim(z) != "")
                        it.visit.Push(Trim(z))
                if !it.visit.Length
                    return ""
            case "ascend":
                it.n := IsInteger(Trim(arg)) ? Integer(Trim(arg)) : 1
                it.tipo := (it.n = 1) ? "ascend" : "manual"     ; solo la 1ª se detecta
            default:
                it.tipo := "manual"
        }
        return it
    }

    ; regex sin opciones AHK -> sin distinguir mayúsculas
    static _WithOpts(re) {
        if RegExMatch(re, "^[imsxADJUXPSC``]+\)")
            return re
        return "i)" re
    }

    ; ---------------------------------------------------------------- personaje y persistencia
    SetCharacter(name) {
        name := Trim(name)
        if (name = this.character)
            return false
        if (this.character != "")
            this.Save()
        this.character := name
        this._ResetCharacterState()
        this._curStamp := ""
        this._curN := 0
        if (name != "")
            this._LoadState()
        if (name != "" && this._pending.Length) {
            pend := this._pending
            this._pending := []
            for ev in pend
                this._OnPoints(ev)
        }
        return true
    }

    StatePath(name := "") {
        name := name != "" ? name : this.character
        safe := RegExReplace(name, "[\\/:*?`"<>|\s]", "_")
        return this.dir "\" safe ".ini"
    }

    _LoadState() {
        path := this.StatePath()
        if !FileExist(path)
            return false
        sec := ""
        for line in StrSplit(FileRead(path, "UTF-8"), "`n", "`r") {
            line := Trim(line, " `t" Chr(0xFEFF))
            if (line = "" || SubStr(line, 1, 1) = ";" || SubStr(line, 1, 1) = "#")
                continue
            if RegExMatch(line, "^\[([^\]]+)\]$", &m) {
                sec := StrLower(Trim(m[1]))
                continue
            }
            eq := InStr(line, "=")
            if !eq
                continue
            k := Trim(SubStr(line, 1, eq - 1))
            v := Trim(SubStr(line, eq + 1))
            switch sec {
                case "hecho":  this.state[k] := (v = "1") ? 1 : 0
                case "origen": this.origins[k] := v
                case "texto":  this.texts[k] := v
                case "puntos": this.pointCount[k] := IsInteger(v) ? Integer(v) : 0
                case "meta":
                    if (k = "ultimo")
                        this.lastStamp := v
                    else if (k = "ultimoN")
                        this.lastStampN := IsInteger(v) ? Integer(v) : 0
                    else if (k = "ascendencia")
                        this.ascendedSeen := v
            }
        }
        return true
    }

    Save() {
        if (this.character = "")
            return false
        try DirCreate(this.dir)
        s := "; PoE2 Consejero — recompensas permanentes de " this.character "`r`n"
        s .= "; hecho: 1/0 · origen: auto (detectado en el log) / manual`r`n"
        s .= "[hecho]`r`n"
        for id, v in this.state
            s .= id "=" v "`r`n"
        s .= "[origen]`r`n"
        for id, v in this.origins
            s .= id "=" v "`r`n"
        s .= "[texto]`r`n"
        for id, v in this.texts
            s .= id "=" v "`r`n"
        s .= "[puntos]`r`n"
        for a, v in this.pointCount
            s .= a "=" v "`r`n"
        s .= "[meta]`r`n"
        s .= "personaje=" this.character "`r`n"
        s .= "ultimo=" this.lastStamp "`r`n"
        s .= "ultimoN=" this.lastStampN "`r`n"
        if (this.ascendedSeen != "")
            s .= "ascendencia=" this.ascendedSeen "`r`n"
        path := this.StatePath()
        tmp := path ".tmp"
        try {
            f := FileOpen(tmp, "w", "UTF-8")
            f.Write(s)
            f.Close()
            FileMove(tmp, path, 1)
        } catch {
            return false
        }
        return true
    }

    ; Borra todas las marcas del personaje actual (y su archivo de estado).
    Reset() {
        this._ResetCharacterState()
        if (this.character != "")
            try FileDelete(this.StatePath())
        this._curStamp := ""
        this._curN := 0
    }

    ; ---------------------------------------------------------------- marcas
    IsDone(id) => this.state.Has(id) && this.state[id] = 1

    Origin(id) => this.origins.Has(id) ? this.origins[id] : ""

    Toggle(id) {
        if !this.byId.Has(id)
            return ""
        nuevo := !this.IsDone(id)
        this.Set(id, nuevo, "manual")
        return nuevo
    }

    Set(id, hecho, origen := "manual", texto := "") {
        if !this.byId.Has(id)
            return false
        this.state[id] := hecho ? 1 : 0
        this.origins[id] := origen
        if (texto != "")
            this.texts[id] := texto
        else if (origen = "manual" && this.texts.Has(id))
            this.texts.Delete(id)
        this.Save()
        return true
    }

    _AutoMark(it, texto, marked) {
        this.state[it.id] := 1
        this.origins[it.id] := "auto"
        if (texto != "")
            this.texts[it.id] := texto
        marked.Push(it.id)
        if HasMethod(this.OnAutoMark)
            try this.OnAutoMark.Call(it.id, this._ItemMap(it, this.areaId))
    }

    ; ---------------------------------------------------------------- eventos
    ; ev: Map de LogParser. estado: GameState (objeto) o Map de ToMap(); opcional.
    ; Devuelve Array de ids marcados automáticamente por este evento.
    OnEvent(ev, estado := "") {
        marked := []
        if !(ev is Map) || !ev.Has("type")
            return marked
        this._SyncState(estado)
        switch ev["type"] {
            case "level":
                name := ev.Has("name") ? ev["name"] : ""
                if (this.ownName != "" && name != this.ownName)
                    return marked
                if (name != "" && !this._estadoChar)
                    this.SetCharacter(name)
                if ev.Has("cls")
                    this.cls := Trim(ev["cls"])
                this._CheckAscend(marked)
            case "area":
                id := Rewards.NormalizeId(ev.Has("id") ? ev["id"] : "")
                this.areaId := id
                if !this._estadoAct
                    this.act := this.ActOf(id)
                if Rewards._IsCampaignAct(this.act)
                    this.lastCampaignAct := this.act
                for it in this.list
                    if (it.tipo = "visita" && !this.IsDone(it.id))
                        for z in it.visit
                            if (z = id) {
                                this._AutoMark(it, "", marked)
                                break
                            }
                if marked.Length
                    this.Save()
            case "bonus":
                name := ev.Has("name") ? ev["name"] : ""
                if (this.ownName != "" && name != this.ownName)
                    return marked
                if (this.character = "" && name != "")
                    this.SetCharacter(name)
                else if (this.character != "" && name != "" && name != this.character)
                    return marked           ; otro jugador
                if !this._Fresh(ev)
                    return marked
                text := Rewards.CleanText(ev.Has("text") ? ev["text"] : "")
                it := this._PickBonus(text)
                if (it != "")
                    this._AutoMark(it, text, marked)
                this.Save()
            case "points":
                kind := ev.Has("kind") ? ev["kind"] : ""
                if (kind != "Passive")
                    return marked           ; Weapon Set Passive, Atlas... no cuentan
                if (this.character = "") {
                    if (this._pending.Length < 50)
                        this._pending.Push(Rewards._PointsCopy(ev, this.act, this.areaId))
                    return marked
                }
                marked := this._OnPoints(Rewards._PointsCopy(ev, this.act, this.areaId))
        }
        return marked
    }

    ; Copia del evento de puntos con el acto/zona en que ocurrió (para la cola de pendientes).
    static _PointsCopy(ev, act, areaId) {
        c := Map()
        for k, v in ev
            c[k] := v
        c["_act"] := act
        c["_area"] := areaId
        return c
    }

    _OnPoints(ev) {
        marked := []
        if !this._Fresh(ev)
            return marked
        act := ev.Has("_act") ? ev["_act"] : this.act
        area := ev.Has("_area") ? ev["_area"] : this.areaId
        if !Rewards._IsCampaignAct(act)
            act := this.lastCampaignAct
        if (act = "") {
            this.Save()
            return marked
        }
        cnt := (this.pointCount.Has(act) ? this.pointCount[act] : 0) + 1
        this.pointCount[act] := cnt
        it := this._PickPoints(act, cnt, area)
        if (it != "")
            this._AutoMark(it, (ev.Has("n") ? ev["n"] : 2) " Passive", marked)
        this.Save()
        return marked
    }

    _PickPoints(act, cnt, area) {
        cands := []
        for it in this.list
            if (it.tipo = "puntos" && it.countAct = act && !this.IsDone(it.id))
                cands.Push(it)
        if !cands.Length
            return ""
        if !Rewards._IsTownId(area)
            for it in cands
                for z in it.zones
                    if (z = area)
                        return it
        for it in cands
            if (it.n = cnt)
                return it
        best := cands[1]
        for it in cands
            if (it.n < best.n)
                best := it
        return best
    }

    _PickBonus(text) {
        if (text = "")
            return ""
        cands := []
        for it in this.list {
            if (it.tipo != "bonus" || this.IsDone(it.id))
                continue
            if (it.acts != "") {
                ok := false
                for a in it.acts
                    if (a = this.act)
                        ok := true
                if !ok
                    continue
            }
            if RegExMatch(text, it.re)
                cands.Push(it)
        }
        if !cands.Length
            return ""
        for it in cands
            for z in it.zones
                if (z = this.areaId)
                    return it
        for it in cands
            if (it.acto = this.act)
                return it
        return cands[1]
    }

    _CheckAscend(marked) {
        if (this.cls = "" || !Rewards.IsAscendancy(this.cls))
            return
        changed := false
        for it in this.list
            if (it.tipo = "ascend" && it.n = 1 && !this.IsDone(it.id)) {
                this._AutoMark(it, this.cls, marked)
                changed := true
            }
        if (this.ascendedSeen != this.cls) {
            this.ascendedSeen := this.cls
            changed := true
        }
        if changed
            this.Save()
    }

    ; ¿Evento nuevo? (false si ya se procesó antes de guardar: relectura del log al arrancar)
    _Fresh(ev) {
        if !ev.Has("date") || ev["date"] = ""
            return true
        st := ev["date"] " " (ev.Has("time") ? ev["time"] : "")
        if (st != this._curStamp) {
            this._curStamp := st
            this._curN := 0
        }
        this._curN += 1
        c := StrCompare(st, this.lastStamp)
        if (c < 0)
            return false
        if (c = 0 && this._curN <= this.lastStampN)
            return false
        this.lastStamp := st
        this.lastStampN := this._curN
        return true
    }

    ; Toma personaje/zona/acto/clase del estado del programa si se pasa.
    _SyncState(estado) {
        this._estadoChar := false
        this._estadoAct := false
        if (estado = "")
            return
        ch := "", ar := "", ac := "", cl := ""
        if (estado is Map) {
            ch := estado.Has("personaje") ? estado["personaje"] : ""
            ar := estado.Has("areaId") ? estado["areaId"] : ""
            ac := estado.Has("acto") ? estado["acto"] : ""
            cl := estado.Has("claseLog") ? estado["claseLog"] : (estado.Has("clase") ? estado["clase"] : "")
        } else if IsObject(estado) {
            try ch := estado.character
            try ar := estado.areaId
            try ac := estado.act
            try cl := estado.cls
        }
        if (ch != "") {
            this._estadoChar := true
            if (ch != this.character)
                this.SetCharacter(ch)
        }
        if (ar != "")
            this.areaId := ar
        if (ac != "") {
            this._estadoAct := true
            this.act := ac
            if Rewards._IsCampaignAct(ac)
                this.lastCampaignAct := ac
        }
        if (cl != "")
            this.cls := cl
    }

    ; ---------------------------------------------------------------- vistas
    ; Array de Map para vm["items"]. acto "" = todas; "I" = los tres interludios.
    Items(acto := "", areaIdActual := "") {
        out := []
        for it in this.list
            if Rewards._ActMatch(it.acto, acto)
                out.Push(this._ItemMap(it, areaIdActual))
        return out
    }

    _ItemMap(it, area) {
        aqui := false
        if (area != "")
            for z in it.zones
                if (z = area)
                    aqui := true
        return Map("id", it.id, "nombre", it.nombre, "premio", it.premio, "zona", it.zona, "zonaId", it.zonaId,
                   "hecho", this.IsDone(it.id), "aqui", aqui, "importante", it.importante,
                   "origen", this.Origin(it.id), "acto", it.acto, "auto", it.tipo != "manual",
                   "tipo", it.tipo, "v05", it.only05, "texto", this.texts.Has(it.id) ? this.texts[it.id] : "")
    }

    ; Actos que tienen recompensas, en orden.
    Acts() {
        out := []
        seen := Map()
        for a in Rewards.ActOrder
            for it in this.list
                if (it.acto = a && !seen.Has(a)) {
                    seen[a] := 1
                    out.Push(a)
                }
        return out
    }

    ; Totales de lo marcado (auto o manual). acto: hechos/total de ese acto y pasivasMax hasta ese acto.
    Totales(acto := "") {
        res := Map("fuego", 0, "frio", 0, "rayo", 0, "caos", 0)
        attr := Map("fue", 0, "des", 0, "int", 0)
        t := Map("espiritu", 0, "espirituMax", 0, "vida", 0, "vidaPct", 0, "manaPct", 0,
                 "pasivas", 0, "pasivasMax", 0, "pasivasTotal", 0, "ascendencias", 0, "charms", 0,
                 "hechos", 0, "total", 0, "hechosTodos", 0, "totalTodos", 0, "auto", 0, "manual", 0)
        lim := Rewards._ActIndex(acto)
        for it in this.list {
            pv := Rewards._Values(it.premio)          ; valor nominal (para máximos)
            if (it.tipo = "puntos" && !pv.Has("pasivas"))
                pv["pasivas"] := 2                      ; cada evento "Passive Skill Points" da 2
            if pv.Has("espiritu")
                t["espirituMax"] += pv["espiritu"]
            if (it.tipo = "puntos" && pv.Has("pasivas")) {
                t["pasivasTotal"] += pv["pasivas"]
                if (acto = "" || lim = 0 || Rewards._ActIndex(it.acto) <= lim)
                    t["pasivasMax"] += pv["pasivas"]
            }
            enActo := Rewards._ActMatch(it.acto, acto)
            if enActo
                t["total"] += 1
            t["totalTodos"] += 1
            if !this.IsDone(it.id)
                continue
            t["hechosTodos"] += 1
            if enActo
                t["hechos"] += 1
            if (this.Origin(it.id) = "auto")
                t["auto"] += 1
            else
                t["manual"] += 1
            if (it.tipo = "ascend" || InStr(it.premio, "ascendencia") || InStr(it.premio, "ascendancy"))
                t["ascendencias"] += 1
            v := this.texts.Has(it.id) ? Rewards._Values(this.texts[it.id]) : Map()
            if !v.Count
                v := pv
            for k, n in v {
                switch k {
                    case "fuego", "frio", "rayo", "caos": res[k] += n
                    case "todas":
                        for kk in ["fuego", "frio", "rayo"]
                            res[kk] += n
                    case "fue", "des", "int": attr[k] += n
                    case "atributos":
                        for kk in ["fue", "des", "int"]
                            attr[kk] += n
                    default:
                        if t.Has(k)
                            t[k] += n
                }
            }
        }
        t["resist"] := res
        t["atributos"] := attr
        parts := ""
        for k in ["frio", "rayo", "fuego", "caos"]
            if res[k]
                parts .= (parts != "" ? ", " : "") I18n.T("rewards.resItem", res[k], I18n.T("rewards.res." k))
        t["resistTexto"] := parts != "" ? parts : I18n.T("rewards.sinResist")
        return t
    }

    ; Texto de evento (inglés) o premio (español o inglés) -> Map de valores.
    static _Values(s) {
        v := Map()
        s := Trim(s)
        if (s = "")
            return v
        static resEn := Map("fire", "fuego", "cold", "frio", "lightning", "rayo", "chaos", "caos")
        static resEs := Map("fuego", "fuego", "frío", "frio", "frio", "frio", "rayo", "rayo", "caos", "caos")
        static attrEn := Map("strength", "fue", "dexterity", "des", "intelligence", "int")
        if RegExMatch(s, "i)^\+(\d+)% to (Fire|Cold|Lightning|Chaos) Resistance$", &m)
            v[resEn[StrLower(m[2])]] := Integer(m[1])
        else if RegExMatch(s, "i)^\+(\d+)% to all Elemental Resistances$", &m)
            v["todas"] := Integer(m[1])
        else if RegExMatch(s, "i)^\+(\d+) to Spirit$", &m)
            v["espiritu"] := Integer(m[1])
        else if RegExMatch(s, "i)^\+(\d+) to maximum Life$", &m)
            v["vida"] := Integer(m[1])
        else if RegExMatch(s, "i)^(\d+)% increased maximum Life$", &m)
            v["vidaPct"] := Integer(m[1])
        else if RegExMatch(s, "i)^(\d+)% increased maximum Mana$", &m)
            v["manaPct"] := Integer(m[1])
        else if RegExMatch(s, "i)^\+(\d+) to (Strength|Dexterity|Intelligence)$", &m)
            v[attrEn[StrLower(m[2])]] := Integer(m[1])
        else if RegExMatch(s, "i)^\+(\d+) to all Attributes$", &m)
            v["atributos"] := Integer(m[1])
        else if RegExMatch(s, "i)^\+\d+ Charm Slots?$")
            v["charms"] := 1
        else if RegExMatch(s, "i)^(\d+) Passive$", &m)
            v["pasivas"] := Integer(m[1])
        ; premios en español del archivo de datos
        else if RegExMatch(s, "i)^\+(\d+)% resist\. (fuego|frío|frio|rayo|caos)$", &m)
            v[resEs[StrLower(m[2])]] := Integer(m[1])
        else if RegExMatch(s, "i)^\+(\d+) espíritu$", &m)
            v["espiritu"] := Integer(m[1])
        else if RegExMatch(s, "i)^\+(\d+) pasivas?$", &m)
            v["pasivas"] := Integer(m[1])
        else if RegExMatch(s, "i)^\+(\d+) vida$", &m)
            v["vida"] := Integer(m[1])
        else if RegExMatch(s, "i)^\+(\d+)% vida$", &m)
            v["vidaPct"] := Integer(m[1])
        else if RegExMatch(s, "i)^\+(\d+)% maná$", &m)
            v["manaPct"] := Integer(m[1])
        else if RegExMatch(s, "i)^\+1 hueco de charm$")
            v["charms"] := 1
        ; premios en inglés (data\recompensas_en.txt)
        else if RegExMatch(s, "i)^\+(\d+)% (fire|cold|lightning|chaos) res(?:ist(?:ance)?)?\.?$", &m)
            v[resEn[StrLower(m[2])]] := Integer(m[1])
        else if RegExMatch(s, "i)^\+(\d+) spirit$", &m)
            v["espiritu"] := Integer(m[1])
        else if RegExMatch(s, "i)^\+(\d+) passives?(?: skill points?)?$", &m)
            v["pasivas"] := Integer(m[1])
        else if RegExMatch(s, "i)^\+(\d+) (?:maximum )?life$", &m)
            v["vida"] := Integer(m[1])
        else if RegExMatch(s, "i)^\+(\d+)% (?:maximum )?life$", &m)
            v["vidaPct"] := Integer(m[1])
        else if RegExMatch(s, "i)^\+(\d+)% (?:maximum )?mana$", &m)
            v["manaPct"] := Integer(m[1])
        return v
    }

    ; ---------------------------------------------------------------- utilidades
    ActOf(id) {
        if (id = "")
            return ""
        if this.zoneAct.Has(id)
            return this.zoneAct[id]
        if RegExMatch(id, "i)^G(\d+)_", &m)
            return String(Integer(m[1]))
        if RegExMatch(id, "i)^P(\d+)_", &m)
            return "I" Integer(m[1])
        if RegExMatch(id, "i)^Hideout")
            return "H"
        if RegExMatch(id, "i)^(?:G_Endgame|Map)")
            return "E"
        return ""
    }

    static IsAscendancy(cls) {
        k := StrLower(Trim(cls))
        return k != "" && !Rewards.BaseClasses.Has(k)
    }

    static NormalizeId(id) {
        id := RegExReplace(Trim(id), "i)^C_", "")
        return RegExReplace(id, "_+$", "")
    }

    ; "+10% to [Resistances|Cold Resistance]" -> "+10% to Cold Resistance" (idempotente); quita el punto final.
    static CleanText(text) {
        text := RegExReplace(text, "\[(?:[^\]|]*\|)*([^\]|]*)\]", "$1")
        return Trim(RegExReplace(Trim(text), "\.$", ""))
    }

    static _IsTownId(id) => RegExMatch(id, "i)_town$|^Hideout|^G_Endgame_Town") > 0

    static _IsCampaignAct(a) => RegExMatch(a, "^(?:[1-6]|I[1-3])$") > 0

    static _ActIndex(a) {
        for i, x in Rewards.ActOrder
            if (x = a)
                return i
        return 0
    }

    static _ActMatch(itemAct, acto) {
        if (acto = "")
            return true
        if (acto = "I")
            return SubStr(itemAct, 1, 1) = "I"
        return itemAct = acto
    }
}
