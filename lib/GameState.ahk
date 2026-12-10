#Requires AutoHotkey v2.0
; =============================================================================
; GameState.ahk — estado del juego a partir de los eventos de LogParser
;
;   gs := GameState(A_ScriptDir)                    ; carpeta del programa (data\, zonas_desconocidas.txt)
;   gs.OnChange := (st, motivo) => Refrescar(st, motivo)
;   gs.Apply(parser.Parse(linea))                   ; devuelve el motivo del cambio o ""
;
; Opciones (Map, 2º parámetro): ownName, zonesFile, tablesFile, unknownFile, onChange, stateDir.
;
; Recuperar estado al arrancar sin disparar avisos:
;   gs.BeginReplay()  ... Apply(...) de las últimas líneas ...  gs.EndReplay()
;
; Propiedades que puede mostrar la UI:
;   character, cls (como en el log), clsEn, clsBase, lang, level, ownName
;   areaId, areaLevel, seed, isTown, zoneName (ES si existe, si no EN), zoneNameEn, zoneNameEs,
;   zoneKnown, zoneNotes, sceneName, act ("1".."6", "I1".."I3", "E", "H" o "")
;   xpBand, levelDiff (nivel pj - nivel área), inXpBand, xpWarn (fuera de banda y no en ciudad)
;   deaths (desde el último arranque del juego), deathsTotal
;   bonus: Map fire, cold, lightning, chaos, spirit, life, lifePct, mana, manaPct, str, dex, int
;   bonusOther: Array de textos de bonus no clasificados ("+1 Charm Slot", ...)
;   questPassive, questWeaponSet, questOther (Map tipo -> n)
;   passivesAllocated (contador neto, árbol del personaje y del atlas)
;   passiveNames / passiveIds: Map(clave en minúsculas -> nombre o id tal cual) de las pasivas que el
;     personaje actual tiene asignadas (allocated/unallocated del log; las del atlas, id "Atlas...", no cuentan)
;   lastPassive: Map(dir, id, name, nueva) de la última pasiva del log ("nueva" = no estaba ya asignada)
;   HasPassive(nombre, id := "") -> bool  ·  MarkPassives(lista) -> Array (ver abajo)
;   Persistencia: opción stateDir (por defecto <baseDir>\estado; "" = no guardar). Archivo
;     estado\pasivas_<personaje>.txt (UTF-8, una pasiva por línea: "nombre|id"). Se carga al conocer el
;     personaje (primera línea de nivel o cambio de personaje) y se reescribe al cambiar el conjunto.
;   OJO idioma: el log trae el nombre en el idioma del cliente (en un cliente en inglés, inglés; en español
;     NO comprobado con un log real: puede venir traducido). Las builds guardan el nombre en inglés, así que
;     HasPassive también compara por id interno ("melee17", "ranger_huntress_notable2") si la pasiva de la
;     build lo trae (campo opcional "id").
;   maxGemLevel, nextGemLevel, nextGemAt (0 si no hay más)
;   resPenalty (negativo, p. ej. -30), afk, sessions, lastReason
; ToMap() -> Map con las claves del modelo de vista de SPEC_UI.md (personaje, clase, nivel, zona...).
; =============================================================================

class GameState {
    __New(baseDir := "", opts := "") {
        if (baseDir = "")
            baseDir := A_ScriptDir
        this.baseDir := RTrim(baseDir, "\/")
        o := (opts is Map) ? opts : Map()
        this.ownName := o.Has("ownName") ? o["ownName"] : ""
        this.zonesFile := o.Has("zonesFile") ? o["zonesFile"] : this.baseDir "\data\zonas.txt"
        this.tablesFile := o.Has("tablesFile") ? o["tablesFile"] : this.baseDir "\data\tablas.ini"
        this.unknownFile := o.Has("unknownFile") ? o["unknownFile"] : this.baseDir "\zonas_desconocidas.txt"
        this.phrasesFile := o.Has("phrasesFile") ? o["phrasesFile"] : this.baseDir "\frases_desconocidas.txt"
        this.spiritMax := o.Has("spiritMax") ? o["spiritMax"] : 100     ; 0.5: 30+30+40
        this.OnChange := o.Has("onChange") ? o["onChange"] : ""
        this.stateDir := o.Has("stateDir") ? RTrim(o["stateDir"], "\/") : this.baseDir "\estado"
        this.lastPassive := ""
        this._passDirty := false

        this.replaying := false
        this._replayDirty := false

        this.zones := Map()
        this.zones.CaseSense := false
        this.unknownSeen := Map()
        this.unknownSeen.CaseSense := false
        this._pendingUnknown := ""

        this.LoadZones()
        this.LoadTables()
        this.LoadUnknown()

        this.character := ""
        this.cls := ""          ; tal cual sale en el log (puede venir en español)
        this.clsEn := ""        ; en inglés (para [clase X] de los consejos)
        this.clsBase := ""      ; clase base en inglés (Monk aunque sea Invoker)
        this.lang := ""         ; "en"/"es" según la línea de nivel
        this.level := 0
        this.deaths := 0
        this.deathsTotal := 0
        this.afk := false
        this.sessions := 0
        this.lastReason := ""
        this.ResetArea()
        this.ResetCharacterData()
        this._Recalc()
    }

    ; ---------------------------------------------------------------- carga de datos
    ; data/zonas.txt: ID|acto|nombre_en|nombre_es|nivel_area_aprox|notas
    LoadZones() {
        this.zones.Clear()
        if !FileExist(this.zonesFile)
            return 0
        text := ""
        try text := FileRead(this.zonesFile, "UTF-8")
        for line in StrSplit(text, "`n", "`r") {
            line := Trim(line, " `t" Chr(0xFEFF))
            if (line = "" || SubStr(line, 1, 1) = "#" || SubStr(line, 1, 1) = ";")
                continue
            f := StrSplit(line, "|")
            id := Trim(f[1])
            if (id = "" || id = "ID")
                continue
            z := {id: id, act: "", en: "", es: "", level: 0, notes: ""}
            if (f.Length >= 2)
                z.act := Trim(f[2])
            if (f.Length >= 3)
                z.en := Trim(f[3])
            if (f.Length >= 4)
                z.es := Trim(f[4])
            if (f.Length >= 5 && IsInteger(Trim(f[5])))
                z.level := Integer(Trim(f[5]))
            if (f.Length >= 6)
                z.notes := Trim(f[6])
            this.zones[id] := z
        }
        return this.zones.Count
    }

    ; data/tablas.ini ([gema], [resistencias], [xp]); si falta algo, valores de RESEARCH.md
    LoadTables() {
        ini := GameState.ParseIni(this.tablesFile)

        ; nivel de gema -> nivel de personaje mínimo
        this.gemTable := []
        if ini.Has("gema") {
            for k, v in ini["gema"]
                if IsInteger(k) && IsInteger(v)
                    this.gemTable.Push([Integer(k), Integer(v)])
        }
        if (this.gemTable.Length = 0) {
            for pair in [[1,1],[2,3],[3,6],[4,10],[5,14],[6,18],[7,22],[8,26],[9,31],[10,36],[11,41],
                         [12,46],[13,52],[14,58],[15,64],[16,66],[17,72],[18,78],[19,84],[20,90]]
                this.gemTable.Push(pair)
        }
        GameState._SortPairs(this.gemTable)

        ; penalización de resistencias: por acto (actoN / aN / N / I1 / E) y por nivel de área (alN / nivelN)
        this.resActs := Map()
        this.resActs.CaseSense := false
        this.resLevels := []
        if ini.Has("resistencias") {
            for k, v in ini["resistencias"] {
                v := Trim(v)
                if !IsInteger(v)
                    continue
                v := -Abs(Integer(v))
                if RegExMatch(k, "i)^(?:acto?|a)?_?(\d+|I\d+|E|H)$", &m)
                    this.resActs[m[1]] := v
                else if RegExMatch(k, "i)^(?:al|nivel|nivel_?area|area|level)_?(\d+)$", &m)
                    this.resLevels.Push([Integer(m[1]), v])
            }
        }
        if (this.resActs.Count = 0 && this.resLevels.Length = 0) {
            ; 0.5: -10 tras A1, -20 tras A2, -30 tras A3; AL54 -40, AL60 -50, AL65 -60.
            ; 1.0 [?]: -10 por acto (A5 -40, A6 -50); se sobrescribe desde tablas.ini.
            for pair in [["1", 0], ["2", -10], ["3", -20], ["4", -30], ["5", -40], ["6", -50]]
                this.resActs[pair[1]] := pair[2]
            this.resLevels := [[54, -40], [60, -50], [65, -60]]
        }
        GameState._SortPairs(this.resLevels)

        ; banda de XP: base + floor(nivel/divisor)
        this.xpBase := 3
        this.xpDiv := 16
        if ini.Has("xp") {
            x := ini["xp"]
            if x.Has("base") && IsInteger(x["base"])
                this.xpBase := Integer(x["base"])
            if x.Has("divisor") && IsInteger(x["divisor"]) && Integer(x["divisor"]) > 0
                this.xpDiv := Integer(x["divisor"])
        }
    }

    ; zonas_desconocidas.txt (para no repetir IDs)
    LoadUnknown() {
        this.unknownSeen.Clear()
        if !FileExist(this.unknownFile)
            return
        text := ""
        try text := FileRead(this.unknownFile, "UTF-8")
        for line in StrSplit(text, "`n", "`r") {
            line := Trim(line, " `t" Chr(0xFEFF))
            if (line = "" || SubStr(line, 1, 1) = "#")
                continue
            this.unknownSeen[Trim(StrSplit(line, "|")[1])] := true
        }
    }

    ; ---------------------------------------------------------------- reinicios
    ResetArea() {
        this.areaId := ""
        this.areaLevel := 0
        this.seed := ""
        this.isTown := false
        this.zoneName := ""
        this.zoneNameEn := ""
        this.zoneNameEs := ""
        this.zoneKnown := false
        this.zoneNotes := ""
        this.sceneName := ""
        this.act := ""
    }

    ; Datos que son de un personaje concreto (al cambiar de personaje se borran).
    ResetCharacterData() {
        this.bonus := Map("fire", 0, "cold", 0, "lightning", 0, "chaos", 0, "spirit", 0,
                          "life", 0, "lifePct", 0, "mana", 0, "manaPct", 0, "str", 0, "dex", 0, "int", 0)
        this.bonusOther := []
        this.questPassive := 0
        this.questWeaponSet := 0
        this.questOther := Map()
        this.passivesAllocated := 0
        this.passiveNames := Map()
        this.passiveIds := Map()
        this._idName := Map()          ; id (minúsculas) -> nombre (minúsculas)
        this.resPenalty := 0
    }

    ; ---------------------------------------------------------------- reproducción
    BeginReplay() {
        this.replaying := true
        this._replayDirty := false
    }

    EndReplay() {
        this.replaying := false
        this._SavePassives()
        if this._replayDirty
            this._Notify("replay")
        this._replayDirty := false
    }

    ; ---------------------------------------------------------------- eventos
    ; Consume un evento (Map de LogParser). Devuelve el motivo del cambio o "".
    Apply(ev) {
        if !(ev is Map) || !ev.Has("type")
            return ""
        r := ""
        switch ev["type"] {
            case "level":   r := this._OnLevel(ev)
            case "area":    r := this._OnArea(ev)
            case "scene":   r := this._OnScene(ev)
            case "death":   r := this._OnDeath(ev)
            case "bonus":   r := this._OnBonus(ev)
            case "points":  r := this._OnPoints(ev)
            case "passive": r := this._OnPassive(ev)
            case "logopen": r := this._OnLogOpen(ev)
            case "afk":     r := this._OnAfk(ev)
        }
        if (this._passDirty && !this.replaying)
            this._SavePassives()
        if (r != "")
            this._Notify(r)
        return r
    }

    Consume(ev) => this.Apply(ev)

    _Notify(reason) {
        this.lastReason := reason
        if this.replaying {
            this._replayDirty := true
            return
        }
        if HasMethod(this.OnChange) {
            try this.OnChange.Call(this, reason)
        }
    }

    ; ¿El nombre es el del personaje propio? (si aún no se conoce ninguno, se acepta)
    _IsOwn(name) {
        own := this.ownName != "" ? this.ownName : this.character
        return own = "" || name = own
    }

    _OnLevel(ev) {
        name := ev["name"]
        if (this.ownName != "" && name != this.ownName)
            return ""               ; otro jugador del grupo
        reason := "level"
        if (this.character != "" && name != this.character) {
            this._SavePassives()        ; lo pendiente del personaje anterior (p. ej. durante el replay)
            this.ResetCharacterData()   ; cambio de personaje
            reason := "character"
            this.character := name
            this._LoadPassives(false)
        } else if (this.character = "") {
            reason := "character"
            this.character := name
            this._LoadPassives(true)    ; se suma a lo leído antes de conocer el personaje
        }
        this.character := name
        this.cls := ev["cls"]
        this.clsEn := GameState.ClassToEn(this.cls)
        this.clsBase := GameState.BaseClass(this.clsEn)
        if ev.Has("lang")
            this.lang := ev["lang"]
        this.level := Integer(ev["level"])
        this._Recalc()
        return reason
    }

    _OnArea(ev) {
        this._FlushUnknown()
        id := GameState.NormalizeId(ev["id"])
        this.ResetArea()
        this.areaId := id
        this.areaLevel := Integer(ev["areaLevel"])
        this.seed := ev.Has("seed") ? ev["seed"] : ""
        this.isTown := (this.seed = "1") || RegExMatch(id, "i)_town$|^Hideout") > 0
        if this.zones.Has(id) {
            z := this.zones[id]
            this.zoneKnown := true
            this.zoneNameEn := z.en
            this.zoneNameEs := z.es
            this.zoneNotes := z.notes
            ; nombre en el idioma del cliente (inglés salvo que el log esté en español)
            this.zoneName := (this.lang = "es" && z.es != "") ? z.es : (z.en != "" ? z.en : (z.es != "" ? z.es : id))
            this.act := z.act != "" ? z.act : GameState.ActFromId(id)
            if (this.areaLevel = 0)
                this.areaLevel := z.level
        } else {
            this.zoneName := id
            this.act := GameState.ActFromId(id)
            if !RegExMatch(id, "i)^(?:Hideout|Map)")      ; hideouts y mapas: no hacen falta en la tabla
                this._pendingUnknown := {id: id, level: this.areaLevel, date: ev.Has("date") ? ev["date"] : ""}
        }
        this._Recalc()
        return "area"
    }

    _OnScene(ev) {
        name := ev["name"]
        this.sceneName := name
        if (this._pendingUnknown != "")
            this._FlushUnknown(name)
        if (!this.zoneKnown && this.zoneName != name) {
            this.zoneName := name      ; zona sin tabla: usar el nombre que da el juego
            this.zoneNameEn := name
            return "scene"
        }
        return ""
    }

    _OnDeath(ev) {
        if !this._IsOwn(ev["name"])
            return ""
        this.deaths += 1
        this.deathsTotal += 1
        return "death"
    }

    _OnBonus(ev) {
        if !this._IsOwn(ev["name"])
            return ""
        this._AddBonus(ev["text"])
        return "bonus"
    }

    _OnPoints(ev) {
        n := Integer(ev["n"])
        kind := ev["kind"]
        if (kind = "Passive")
            this.questPassive += n
        else if (kind = "Weapon Set Passive")
            this.questWeaponSet += n
        else
            this.questOther[kind] := (this.questOther.Has(kind) ? this.questOther[kind] : 0) + n
        return "points"
    }

    _OnPassive(ev) {
        alloc := (ev["dir"] = "allocated")
        this.passivesAllocated += alloc ? 1 : -1
        id := ev.Has("id") ? Trim(ev["id"]) : ""
        name := ev.Has("name") ? Trim(ev["name"]) : ""
        nueva := false
        if !RegExMatch(id, "i)^Atlas") {            ; el árbol del atlas va aparte
            kn := GameState.PassiveKey(name), ki := GameState.PassiveKey(id)
            if alloc {
                nueva := !((kn != "" && this.passiveNames.Has(kn)) || (ki != "" && this.passiveIds.Has(ki)))
                if ((kn != "" && !this.passiveNames.Has(kn)) || (ki != "" && !this.passiveIds.Has(ki)))
                    this._passDirty := true
                if (kn != "")
                    this.passiveNames[kn] := name
                if (ki != "") {
                    this.passiveIds[ki] := id
                    if (kn != "")
                        this._idName[ki] := kn
                }
            } else {
                ; quitar por id; por nombre solo si no queda otro nodo asignado con el mismo nombre
                if (ki != "" && this.passiveIds.Has(ki))
                    this.passiveIds.Delete(ki), this._passDirty := true
                if (kn != "" && this.passiveNames.Has(kn) && !this._OtherIdWithName(kn))
                    this.passiveNames.Delete(kn), this._passDirty := true
            }
        }
        this.lastPassive := Map("dir", alloc ? "allocated" : "unallocated", "id", id, "name", name, "nueva", nueva)
        return "passive"
    }

    ; Los nodos pequeños se repiten ("Melee Damage" en melee17, melee18...): al quitar uno, el nombre sigue
    ; asignado si queda otro id con ese nombre (solo se sabe para los ids guardados con nombre).
    _OtherIdWithName(kn) {
        for ki, k2 in this._idName
            if (k2 = kn && this.passiveIds.Has(ki))
                return true
        return false
    }

    ; ¿El personaje tiene asignada esta pasiva? Por nombre (minúsculas) o por id interno.
    HasPassive(nombre, id := "") {
        kn := GameState.PassiveKey(nombre), ki := GameState.PassiveKey(id)
        return (kn != "" && this.passiveNames.Has(kn)) || (ki != "" && this.passiveIds.Has(ki))
    }

    ; Marca una lista de pasivas de la build (Array de Map con nombre[, id]) con "hecha" true|false y la
    ; devuelve ordenada: primero las no hechas y luego las hechas (cada grupo en su orden original).
    ; Devuelve Maps nuevos (no toca los de la build).
    MarkPassives(lista) {
        pend := [], hechas := []
        if !(lista is Array)
            return pend
        for p in lista {
            if !(p is Map)
                continue
            q := p.Clone()
            q["hecha"] := this.HasPassive(q.Get("nombre", ""), q.Get("id", ""))
            if q["hecha"]
                hechas.Push(q)
            else
                pend.Push(q)
        }
        for q in hechas
            pend.Push(q)
        return pend
    }

    static PassiveKey(s) {
        s := StrReplace(Trim(s), Chr(0x2019), "'")
        return StrLower(RegExReplace(s, "\s+", " "))
    }

    PassivesFile(character := "") {
        if (character = "")
            character := this.character
        if (this.stateDir = "" || character = "")
            return ""
        return this.stateDir "\pasivas_" RegExReplace(character, "[\\/:*?`"<>|\s]", "_") ".txt"
    }

    ; Carga estado\pasivas_<personaje>.txt. merge = sumar a lo que ya hay (si no, se empieza de cero).
    _LoadPassives(merge) {
        if !merge {
            this.passiveNames := Map(), this.passiveIds := Map(), this._idName := Map()
        }
        hadBefore := this.passiveNames.Count + this.passiveIds.Count
        f := this.PassivesFile()
        if (f = "" || !FileExist(f)) {
            this._passDirty := hadBefore > 0
            return 0
        }
        text := ""
        try text := FileRead(f, "UTF-8")
        n := 0
        for line in StrSplit(text, "`n", "`r") {
            line := Trim(line, " `t" Chr(0xFEFF))
            if (line = "" || SubStr(line, 1, 1) = "#")
                continue
            parts := StrSplit(line, "|",, 2)
            name := Trim(parts[1]), id := parts.Length > 1 ? Trim(parts[2]) : ""
            kn := GameState.PassiveKey(name), ki := GameState.PassiveKey(id)
            if (kn != "")
                this.passiveNames[kn] := name
            if (ki != "") {
                this.passiveIds[ki] := id
                if (kn != "")
                    this._idName[ki] := kn
            }
            n += 1
        }
        ; si antes de conocer el personaje ya se leyeron pasivas, el archivo se reescribe con la unión
        this._passDirty := hadBefore > 0
        return n
    }

    ; Reescribe el archivo del personaje actual (si hay cambios). Una línea por pasiva: "nombre|id".
    _SavePassives() {
        if !this._passDirty
            return false
        f := this.PassivesFile()
        if (f = "")
            return false
        this._passDirty := false
        ; nombre por id: lo recordado del archivo + lo visto en el log
        out := "", usados := Map()
        for ki, id in this.passiveIds {
            kn := this._idName.Has(ki) ? this._idName[ki] : ""
            nm := (kn != "" && this.passiveNames.Has(kn)) ? this.passiveNames[kn] : ""
            if (nm != "")
                usados[kn] := true
            out .= nm "|" id "`n"
        }
        for kn, nm in this.passiveNames
            if !usados.Has(kn)
                out .= nm "`n"
        try {
            DirCreate(this.stateDir)
            tmp := f ".tmp"
            try FileDelete(tmp)
            FileAppend(out, tmp, "UTF-8-RAW")
            FileMove(tmp, f, 1)
            return true
        }
        return false
    }

    _OnLogOpen(ev) {
        this._FlushUnknown()
        this.sessions += 1
        this.deaths := 0
        this.afk := false
        return "logopen"
    }

    _OnAfk(ev) {
        v := ev["state"] = "ON"
        if (v = this.afk)
            return ""
        this.afk := v
        return "afk"
    }

    ; ---------------------------------------------------------------- bonus
    ; Reglas: [regex, clave]. Grupo 1 = número. Clave "@res"/"@attr": grupo 2 = nombre a traducir.
    ; "@allres": a las tres elementales. Añadir frases de otros idiomas con BonusRules.Push(...).
    static BonusRules := [
        ["i)^\+?(\d+)% to all Elemental Resistances$", "@allres"],
        ["i)^\+?(\d+)% to (Fire|Cold|Lightning|Chaos) Resistance$", "@res"],
        ["i)^\+?(\d+) to (?:maximum )?Spirit$", "spirit"],
        ["i)^\+?(\d+) to maximum Life$", "life"],
        ["i)^(\d+)% increased maximum Life$", "lifePct"],
        ["i)^\+?(\d+) to maximum Mana$", "mana"],
        ["i)^(\d+)% increased maximum Mana$", "manaPct"],
        ["i)^\+?(\d+) to (Strength|Dexterity|Intelligence)$", "@attr"],
        ; español [?] (frases sin confirmar con un log real en español)
        ["i)^\+?(\d+) ?% a (?:todas las )?resistencias elementales$", "@allres"],
        ["i)^\+?(\d+) ?% (?:a la |de )?resistencia (?:al |a |de |del )?(fuego|fr[ií]o|rayo|caos)$", "@res"],
        ["i)^\+?(\d+) (?:a |de )?(?:esp[ií]ritu)(?: m[aá]ximo)?$", "spirit"],
        ["i)^\+?(\d+) (?:a |de )?(?:la )?vida m[aá]xima$", "life"],
        ["i)^(\d+) ?% (?:de )?(?:aumento de (?:la )?vida m[aá]xima|vida m[aá]xima aumentada)$", "lifePct"],
        ["i)^\+?(\d+) (?:a |de )?(?:el )?man[aá] m[aá]ximo$", "mana"],
        ["i)^(\d+) ?% (?:de )?(?:aumento de(?:l)? man[aá] m[aá]ximo|man[aá] m[aá]ximo aumentado)$", "manaPct"],
        ["i)^\+?(\d+) (?:a |de )?(fuerza|destreza|inteligencia)$", "@attr"]
    ]

    static BonusNames := Map(
        "fire", "fire", "fuego", "fire",
        "cold", "cold", "frío", "cold", "frio", "cold",
        "lightning", "lightning", "rayo", "lightning",
        "chaos", "chaos", "caos", "chaos",
        "strength", "str", "fuerza", "str",
        "dexterity", "dex", "destreza", "dex",
        "intelligence", "int", "inteligencia", "int")

    _AddBonus(text) {
        for rule in GameState.BonusRules {
            if !RegExMatch(text, rule[1], &m)
                continue
            n := Integer(m[1])
            key := rule[2]
            if (key = "@allres") {
                for k in ["fire", "cold", "lightning"]
                    this.bonus[k] += n
            } else if (key = "@res" || key = "@attr") {
                nm := StrLower(m[2])
                if !GameState.BonusNames.Has(nm)
                    break
                this.bonus[GameState.BonusNames[nm]] += n
            } else {
                this.bonus[key] += n
            }
            return true
        }
        this.bonusOther.Push(text)
        return false
    }

    ; ---------------------------------------------------------------- derivados
    _Recalc() {
        ; banda de XP
        this.xpBand := this.xpBase + Floor(this.level / this.xpDiv)
        if (this.level > 0 && this.areaLevel > 0) {
            this.levelDiff := this.level - this.areaLevel
            this.inXpBand := Abs(this.levelDiff) <= this.xpBand
        } else {
            this.levelDiff := 0
            this.inXpBand := true
        }
        this.xpWarn := !this.inXpBand && !this.isTown

        ; gemas
        this.maxGemLevel := 0
        this.nextGemLevel := 0
        this.nextGemAt := 0
        for pair in this.gemTable {
            if (pair[2] <= this.level) {
                this.maxGemLevel := pair[1]
            } else if (this.nextGemLevel = 0) {
                this.nextGemLevel := pair[1]
                this.nextGemAt := pair[2]
            }
        }

        ; penalización de resistencias (solo empeora: depende del progreso, no de volver atrás)
        p := 0
        if (this.act != "" && this.resActs.Has(this.act))
            p := Min(p, this.resActs[this.act])
        if (this.areaLevel > 0 && !RegExMatch(this.areaId, "i)^Hideout")) {
            for pair in this.resLevels
                if (this.areaLevel >= pair[1])
                    p := Min(p, pair[2])
        }
        this.resPenalty := Min(this.resPenalty, p)
    }

    ; ---------------------------------------------------------------- zonas desconocidas
    _FlushUnknown(sceneName := "") {
        u := this._pendingUnknown
        if (u = "")
            return
        this._pendingUnknown := ""
        if this.unknownSeen.Has(u.id)
            return
        this.unknownSeen[u.id] := true
        line := u.id "|" u.level "|" sceneName "|" u.date "`n"
        try FileAppend(line, this.unknownFile, "UTF-8-RAW")
    }

    ; Llamar al cerrar el programa (apunta la última zona desconocida si quedó pendiente).
    Flush() => this._FlushUnknown()

    ; ---------------------------------------------------------------- diagnóstico de idioma
    ; Llamar con parser.lastUnmatched cuando Parse() devuelve "". Si el cliente está en español y
    ; el mensaje de sistema menciona al personaje, se apunta en frases_desconocidas.txt para poder
    ; corregir las regex ES sin verificar (muerte, bonus...). Máximo 200 frases, sin duplicados.
    NoteUnmatched(msg) {
        if (msg = "" || this.lang != "es" || this.character = "" || !InStr(msg, this.character, true))
            return false
        if !this.HasOwnProp("_phrases") {
            this._phrases := Map()
            if FileExist(this.phrasesFile) {
                try {
                    Loop Parse, FileRead(this.phrasesFile, "UTF-8"), "`n", "`r"
                        if (A_LoopField != "")
                            this._phrases[A_LoopField] := true
                }
            }
        }
        key := StrReplace(msg, this.character, "<pj>")
        key := RegExReplace(key, "\d+", "N")
        if (this._phrases.Has(key) || this._phrases.Count >= 200)
            return false
        this._phrases[key] := true
        try FileAppend(key "`n", this.phrasesFile, "UTF-8-RAW")
        return true
    }

    ; ---------------------------------------------------------------- modelo de vista
    ToMap() {
        b := this.bonus
        parts := []
        for pair in [["fire", "fuego"], ["cold", "frío"], ["lightning", "rayo"], ["chaos", "caos"]]
            if (b[pair[1]] != 0)
                parts.Push("+" b[pair[1]] "% " pair[2])
        resist := ""
        for x in parts
            resist .= (A_Index > 1 ? ", " : "") x
        return Map(
            "personaje", this.character, "clase", this.clsEn != "" ? this.clsEn : this.cls,
            "claseBase", this.clsBase, "claseLog", this.cls, "nivel", this.level,
            "areaId", this.areaId, "areaNivel", this.areaLevel, "zona", this.zoneName,
            "zonaEn", this.zoneNameEn, "acto", this.act, "ciudad", this.isTown,
            "enBanda", this.inXpBand, "difNivel", this.levelDiff, "bandaXp", this.xpBand, "avisoXp", this.xpWarn,
            "muertes", this.deaths, "muertesTotal", this.deathsTotal,
            "resist", resist != "" ? resist : "—", "penalizacion", this.resPenalty,
            "espiritu", b["spirit"], "espirituMax", this.spiritMax,
            "vida", b["life"], "vidaPct", b["lifePct"], "mana", b["mana"], "manaPct", b["manaPct"],
            "pasivas", this.questPassive, "pasivasArma", this.questWeaponSet,
            "gemaSig", this.nextGemLevel ? this.nextGemLevel : "", "gemaNivel", this.nextGemLevel ? this.nextGemAt : "",
            "gemaMax", this.maxGemLevel, "afk", this.afk)
    }

    ; ---------------------------------------------------------------- clases
    ; Nombre de clase/ascendencia del cliente español -> inglés (log_es.md, poe2db). Ampliable.
    static ClassEs := Map(
        "exploradora", "Ranger", "cazadora", "Huntress", "monje", "Monk", "bruja", "Witch",
        "hechicera", "Sorceress", "guerrero", "Warrior", "duelista", "Duelist", "mercenario", "Mercenary",
        "druida", "Druid", "sombra", "Shadow", "merodeador", "Marauder", "templario", "Templar",
        "tiradora", "Deadeye", "rastreadora", "Pathfinder", "amazona", "Amazon",
        "caminante espiritual", "Spirit Walker", "ritualista", "Ritualist", "artista marcial", "Martial Artist",
        "invocador", "Invoker", "acólito de chayula", "Acolyte of Chayula", "infernalista", "Infernalist",
        "maga de sangre", "Blood Mage", "liche", "Lich", "liche abisal", "Abyssal Lich",
        "tejetormentas", "Stormweaver", "cronomante", "Chronomancer", "discípula de varashta", "Disciple of Varashta",
        "titan", "Titan", "titán", "Titan", "adalid de guerra", "Warbringer", "herrero de kitava", "Smith of Kitava",
        "estratega", "Tactician", "cazador de brujas", "Witchhunter", "legionario gemita", "Gemling Legionnaire",
        "oráculo", "Oracle", "chamán", "Shaman")

    ; Ascendencia (inglés) -> clase base. Las de la 1.0 marcadas [1.0].
    static AscBase := Map(
        "Titan", "Warrior", "Warbringer", "Warrior", "Smith of Kitava", "Warrior",
        "Witchhunter", "Mercenary", "Gemling Legionnaire", "Mercenary", "Tactician", "Mercenary",
        "Deadeye", "Ranger", "Pathfinder", "Ranger",
        "Amazon", "Huntress", "Ritualist", "Huntress", "Spirit Walker", "Huntress",
        "Invoker", "Monk", "Acolyte of Chayula", "Monk", "Martial Artist", "Monk",
        "Infernalist", "Witch", "Blood Mage", "Witch", "Lich", "Witch", "Abyssal Lich", "Witch",
        "Stormweaver", "Sorceress", "Chronomancer", "Sorceress", "Disciple of Varashta", "Sorceress",
        "Oracle", "Druid", "Shaman", "Druid",
        "Knight", "Duelist", "Master-at-Arms", "Duelist",          ; [1.0]
        "Assassin", "Shadow", "Infiltrator", "Shadow")              ; [1.0]

    static ClassToEn(cls) {
        k := StrLower(Trim(cls))
        return GameState.ClassEs.Has(k) ? GameState.ClassEs[k] : Trim(cls)
    }

    static BaseClass(clsEn) {
        for asc, base in GameState.AscBase
            if (asc = clsEn)
                return base
        return clsEn
    }

    ; ---------------------------------------------------------------- utilidades
    ; "C_G1_1_" -> "G1_1" (igual que LogParser.NormalizeId; GameState no depende de LogParser)
    static NormalizeId(id) {
        id := RegExReplace(Trim(id), "i)^C_", "")
        return RegExReplace(id, "_+$", "")
    }

    ; Acto a partir del ID: G<n>_ -> "n", P<n>_ -> "I<n>", G_Endgame/Map -> "E", Hideout -> "H"
    static ActFromId(id) {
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

    ; INI mínimo (UTF-8, comentarios ; o # también al final de línea) -> Map(sección -> Map(clave -> valor))
    static ParseIni(path) {
        out := Map()
        out.CaseSense := false
        if !FileExist(path)
            return out
        text := ""
        try text := FileRead(path, "UTF-8")
        sec := ""
        for line in StrSplit(text, "`n", "`r") {
            line := Trim(line, " `t" Chr(0xFEFF))
            if (line = "" || SubStr(line, 1, 1) = ";" || SubStr(line, 1, 1) = "#")
                continue
            if RegExMatch(line, "^\[([^\]]+)\]", &m) {
                sec := Trim(m[1])
                if !out.Has(sec) {
                    mm := Map()
                    mm.CaseSense := false
                    out[sec] := mm
                }
                continue
            }
            eq := InStr(line, "=")
            if (!eq || sec = "")
                continue
            k := Trim(SubStr(line, 1, eq - 1))
            v := SubStr(line, eq + 1)
            v := Trim(RegExReplace(v, "\s+[;#].*$", ""))
            out[sec][k] := v
        }
        return out
    }

    static _SortPairs(arr) {
        ; inserción (tablas pequeñas)
        i := 2
        while (i <= arr.Length) {
            x := arr[i]
            j := i - 1
            while (j >= 1 && arr[j][1] > x[1]) {
                arr[j + 1] := arr[j]
                j -= 1
            }
            arr[j + 1] := x
            i += 1
        }
    }
}
