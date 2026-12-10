#Requires AutoHotkey v2.0
; =============================================================================
; LogParser.ahk — convierte una línea de Client.txt en un evento (Map con "type")
;
;   p := LogParser()
;   ev := p.Parse(linea)     ; Map o "" si la línea no interesa
;   if (ev != "") ... ev["type"]
;
; Tipos (ver SPEC.md):
;   level   name, cls, level, lang   area   id, areaLevel, seed
;   scene   name                     death  name
;   bonus   name, text, rawText      points n, kind
;   passive dir, id, name            logopen —
;   afk     state ("ON"/"OFF")
; Todos los eventos llevan además: date, time, raw (mensaje sin prefijo; "" en logopen).
;
; Las regex se aplican SOLO al mensaje que va tras el prefijo y están ancladas (^...$):
; un texto de chat nunca empieza por ": " ni por "Generating", así que no puede falsear eventos.
; Cada tipo tiene un array de patrones alternativos con grupos con nombre; para añadir frases
; de otro idioma: p.AddPattern("death", "^: (?<name>\S+) ha muerto\.$").
; =============================================================================

class LogParser {
    ; Prefijo: 2025/12/12 13:06:09 1004763718 3ef232c2 [INFO Client 1157464] <msg>
    static PrefixRe := "^(\d{4}/\d{2}/\d{2}) (\d{2}:\d{2}:\d{2}) \d+ [0-9a-fA-F]+ \[[A-Z]+ Client \d+\] ?(.*?)\s*$"
    static OpenRe := "^(\d{4}/\d{2}/\d{2}) (\d{2}:\d{2}:\d{2}) \*+ LOG FILE OPENING \*+"

    __New() {
        ; ---- patrones por tipo (inglés primero, luego alternativas en español) --------------
        ; Grupos con nombre obligatorios por tipo: ver tabla de arriba.
        this.patterns := Map()
        this.patterns["level"] := [
            "^: (?<name>\S+) \((?<cls>[^)]+)\) is now level (?<level>\d+)$",
            "^: (?<name>\S+) \((?<cls>[^)]+)\) es ahora nivel (?<level>\d+)$",
            "^: (?<name>\S+) \((?<cls>[^)]+)\) (?:ahora es|es ahora|ha subido al|ha alcanzado el) (?:de )?nivel (?<level>\d+)\.?$"  ; [?]
        ]
        this.patterns["area"] := [
            "^Generating level (?<areaLevel>\d+) area `"(?<id>[^`"]+)`" with seed (?<seed>\d+)$"
        ]
        this.patterns["scene"] := [
            "^\[SCENE\] Set Source \[(?<name>.*)\]$"
        ]
        this.patterns["death"] := [
            "^: (?<name>\S+) has been slain\.$",
            "^: (?<name>\S+) has committed suicide\.$",
            ; español [?] (log_es.md: sin verificar; redacciones tolerantes)
            "^: (?<name>\S+) ha (?:sido (?:asesinad|abatid|eliminad|matad)[oa]|muerto)\.$",
            "^: (?<name>\S+) se ha suicidado\.$"
        ]
        this.patterns["points"] := [
            "^: You have received (?<n>\d+|an?) (?<kind>.+?) Skill Points?\.$",
            ; español [?]: "Has recibido 2 puntos de habilidad pasiva." -> tipo por palabras clave
            "^: Has recibido (?<n>\d+|una?) (?<kind>.*?\bpuntos? .+?)\.$"
        ]
        this.patterns["bonus"] := [
            "^: (?<name>\S+) has received (?<text>.+)\.$",
            "^: (?<name>\S+) ha recibido (?<text>.+)\.$"                              ; [?]
        ]
        this.patterns["passive"] := [
            "^Successfully (?<dir>allocated|unallocated) passive skill id: (?<id>[^,]+), name: (?<name>.+)$"
        ]
        this.patterns["afk"] := [
            "^: AFK mode is now (?<state>ON|OFF)\b",
            ; español [?]: "Modo AFK activado..." / "El modo AFK está ahora desactivado"
            "^: (?i)(?:el )?modo (?:AFK|ausente)\b.*?\b(?<state>activad[oa]|desactivad[oa]|ON|OFF)\b"
        ]

        ; Orden de prueba de los mensajes que empiezan por ": " (points antes que bonus).
        this.colonOrder := ["level", "death", "points", "bonus", "afk"]

        ; ---- escenas que no son una zona ----------------------------------------------------
        this.sceneIgnore := [
            "^\((?:null|unknown|nulo|desconocido)\)$",
            "i)^(?:Act|Acto) \d+$",
            "i)^(?:Interlude|Interludio)s?$",
            "i)^Atlas$"
        ]

        ; ---- tipos de punto: alternativas en español -> nombre canónico inglés ---------------
        this.kindAliases := [
            ["i)(?:weapon|arma)", "Weapon Set Passive"],
            ["i)atlas.*abis|abyss.*atlas|abismo", "Abyss Atlas"],
            ["i)atlas", "Atlas"],
            ["i)passive|pasiv", "Passive"]
        ]

        ; ---- estado AFK: alternativas -> ON/OFF ---------------------------------------------
        this.lastUnmatched := ""            ; último mensaje ": ..." que no casó con nada
        this.afkOn := "i)^(?:ON|activ)"     ; "desactivado" -> OFF
    }

    ; Añade un patrón alternativo (con grupos con nombre) para un tipo de evento.
    AddPattern(type, regex) {
        if !this.patterns.Has(type)
            this.patterns[type] := []
        this.patterns[type].Push(regex)
        return this
    }

    ; Carga frases extra desde un archivo de texto "tipo|regex" (líneas # = comentario).
    LoadPatterns(path) {
        if !FileExist(path)
            return 0
        n := 0
        for line in StrSplit(FileRead(path, "UTF-8"), "`n", "`r") {
            line := Trim(line)
            if (line = "" || SubStr(line, 1, 1) = "#" || SubStr(line, 1, 1) = ";")
                continue
            p := InStr(line, "|")
            if !p
                continue
            this.AddPattern(Trim(SubStr(line, 1, p - 1)), SubStr(line, p + 1))
            n += 1
        }
        return n
    }

    ; Línea completa -> Map de evento o "".
    Parse(line) {
        this.lastUnmatched := ""
        if (line = "")
            return ""
        if !RegExMatch(line, LogParser.PrefixRe, &pm) {
            if RegExMatch(line, LogParser.OpenRe, &om)
                return Map("type", "logopen", "date", om[1], "time", om[2], "raw", "")
            return ""   ; líneas sin prefijo (diálogos multilínea, etc.)
        }
        return this.ParseMessage(pm[3], pm[1], pm[2])
    }

    ; Solo el mensaje (sin prefijo) -> Map de evento o "".
    ParseMessage(msg, date := "", time := "") {
        this.lastUnmatched := ""
        if (msg = "")
            return ""
        c1 := SubStr(msg, 1, 1)
        ev := ""
        if (c1 = ":") {
            if (SubStr(msg, 1, 2) != ": ")
                return ""
            for type in this.colonOrder {
                ev := this._Try(type, msg)
                if (ev != "")
                    break
            }
        } else if (c1 = "G") {
            ev := this._Try("area", msg)
        } else if (c1 = "[") {
            ev := this._Try("scene", msg)
        } else if (c1 = "S") {
            ev := this._Try("passive", msg)
        }
        if (ev = "") {
            if (c1 = ":")
                this.lastUnmatched := msg   ; mensaje de sistema sin patrón (ver GameState.NoteUnmatched)
            return ""
        }
        ev["raw"] := msg
        if !this._PostProcess(ev)
            return ""
        ev["date"] := date
        ev["time"] := time
        return ev
    }

    _Try(type, msg) {
        if !this.patterns.Has(type)
            return ""
        for re in this.patterns[type] {
            if RegExMatch(msg, re, &m) {
                ev := Map("type", type)
                Loop m.Count {
                    nm := m.Name[A_Index]
                    if (nm != "")
                        ev[nm] := m[A_Index]
                }
                return ev
            }
        }
        return ""
    }

    ; Normaliza campos. Devuelve false si el evento hay que descartarlo.
    _PostProcess(ev) {
        switch ev["type"] {
            case "level":
                ev["level"] := Integer(ev["level"])
                ev["cls"] := Trim(ev["cls"])
                ev["lang"] := InStr(ev["raw"], " is now level ") ? "en" : "es"
            case "area":
                ev["id"] := LogParser.NormalizeId(ev["id"])
                ev["areaLevel"] := Integer(ev["areaLevel"])
                ev["seed"] := ev.Has("seed") ? ev["seed"] : ""
            case "scene":
                name := Trim(ev["name"])
                if (name = "")
                    return false
                for re in this.sceneIgnore
                    if RegExMatch(name, re)
                        return false
                ev["name"] := name
            case "bonus":
                ev["rawText"] := ev["text"]                 ; sin limpiar: "+1 [Charm] Slot"
                ev["text"] := LogParser.CleanText(ev["text"])
            case "points":
                n := ev["n"]
                ev["n"] := IsInteger(n) ? Integer(n) : 1   ; "a"/"an"/"un"/"una" -> 1
                ev["kind"] := this.NormalizeKind(ev["kind"])
            case "passive":
                ev["dir"] := StrLower(ev["dir"])
                ev["id"] := Trim(ev["id"])
                ev["name"] := Trim(ev["name"])
            case "afk":
                ev["state"] := RegExMatch(ev["state"], this.afkOn) ? "ON" : "OFF"
        }
        return true
    }

    NormalizeKind(kind) {
        kind := Trim(kind)
        for pair in this.kindAliases
            if RegExMatch(kind, pair[1])
                return pair[2]
        return kind
    }

    ; "C_G1_1_" -> "G1_1"  (prefijo de dificultad Cruel antiguo y guion bajo final)
    static NormalizeId(id) {
        id := Trim(id)
        id := RegExReplace(id, "i)^C_", "")
        id := RegExReplace(id, "_+$", "")
        return id
    }

    ; "+10% to [Resistances|Cold Resistance]" -> "+10% to Cold Resistance"; "[Charm]" -> "Charm"
    static CleanText(text) {
        return Trim(RegExReplace(text, "\[(?:[^\]|]*\|)*([^\]|]*)\]", "$1"))
    }
}
