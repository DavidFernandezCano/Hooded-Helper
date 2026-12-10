#Requires AutoHotkey v2.0
; =============================================================================
; test_motor.ahk — prueba del motor (LogParser + GameState + LogTail) con un log real.
;   AutoHotkey64.exe test_motor.ahk [ruta\Client.txt]
; Vuelca un resumen por stdout (FileAppend a "*"). Código de salida 0 = OK, 1 = fallo.
; =============================================================================
#NoTrayIcon
FileEncoding("UTF-8")
#Include %A_ScriptDir%\..\lib\LogParser.ahk
#Include %A_ScriptDir%\..\lib\GameState.ahk
#Include %A_ScriptDir%\..\lib\LogTail.ahk
#Include %A_ScriptDir%\..\lib\GamePaths.ahk

Out(s := "") => FileAppend(s "`n", "*", "UTF-8")

logPath := A_Args.Length ? A_Args[1] : A_ScriptDir "\fixtures\Client_ejemplo.txt"
if !FileExist(logPath) {
    Out("ERROR: no existe el log " logPath)
    ExitApp(1)
}
appDir := A_ScriptDir "\.."
unknownTest := A_ScriptDir "\zonas_desconocidas_test.txt"
try FileDelete(unknownTest)
try FileDelete(A_ScriptDir "\frases_test.txt")
estadoTest := A_Temp "\hh_test_estado_" A_TickCount          ; pasivas_<pj>.txt (nunca en estado\ del repo)
try DirDelete(estadoTest, true)

parser := LogParser()
changes := Map()
gs := GameState(appDir, Map("unknownFile", unknownTest, "phrasesFile", A_ScriptDir "\frases_test.txt",
    "stateDir", estadoTest))
gs.OnChange := OnStateChange
OnStateChange(st, motivo) {
    global changes
    changes[motivo] := (changes.Has(motivo) ? changes[motivo] : 0) + 1
}

counts := Map()
visited := Map()          ; ID -> nombre mostrado
visitOrder := []
unnamed := Map()          ; IDs sin nombre en la tabla -> nombre de escena
lines := 0
t0 := A_TickCount

Loop Read, logPath {
    lines += 1
    ev := parser.Parse(A_LoopReadLine)
    if (ev = "") {
        if (parser.lastUnmatched != "")
            gs.NoteUnmatched(parser.lastUnmatched)   ; log EN: no apunta nada
        continue
    }
    t := ev["type"]
    counts[t] := (counts.Has(t) ? counts[t] : 0) + 1
    gs.Apply(ev)
    if (t = "area" && !visited.Has(gs.areaId)) {
        visited[gs.areaId] := true
        visitOrder.Push(gs.areaId)
    }
    if (!gs.zoneKnown && gs.areaId != "")
        unnamed[gs.areaId] := gs.sceneName
}
gs.Flush()
ms := A_TickCount - t0

Out("=== test_motor: " logPath)
Out("Lineas leidas: " lines "  (" ms " ms)")
s := "Eventos por tipo:"
for t in ["logopen", "level", "area", "scene", "death", "bonus", "points", "passive", "afk"]
    s .= " " t "=" (counts.Has(t) ? counts[t] : 0)
Out(s)
s := "OnChange por motivo:"
for k, v in changes
    s .= " " k "=" v
Out(s)
Out("Personaje: " gs.character " (" gs.cls ")  nivel final: " gs.level)
Out("Ultima zona: " gs.areaId " = " gs.zoneName "  acto=" gs.act "  AL=" gs.areaLevel
    "  dif=" gs.levelDiff "  banda=" gs.xpBand "  enBanda=" (gs.inXpBand ? "si" : "no"))
Out("Muertes: sesion=" gs.deaths " total=" gs.deathsTotal "  sesiones(logopen)=" gs.sessions)
b := gs.bonus
Out("Bonus: fuego=" b["fire"] " frio=" b["cold"] " rayo=" b["lightning"] " caos=" b["chaos"]
    " espiritu=" b["spirit"] " vida=" b["life"] " vida%=" b["lifePct"] " mana=" b["mana"]
    " mana%=" b["manaPct"] " fue=" b["str"] " des=" b["dex"] " int=" b["int"])
s := "Bonus sin clasificar (" gs.bonusOther.Length "):"
for x in gs.bonusOther
    s .= " [" x "]"
Out(s)
s := "Puntos de mision: pasiva=" gs.questPassive " weaponSet=" gs.questWeaponSet
for k, v in gs.questOther
    s .= " " k "=" v
Out(s)
Out("Pasivas asignadas (neto): " gs.passivesAllocated)
s := "Pasivas del personaje (" gs.passiveNames.Count "):"
for k, v in gs.passiveNames
    s .= " [" v "]"
Out(s)
Out("Gema: max=" gs.maxGemLevel "  siguiente=" gs.nextGemLevel " a nivel " gs.nextGemAt)
Out("Penalizacion resistencias: " gs.resPenalty)
Out("Zonas en tabla: " gs.zones.Count "  zonas visitadas: " visitOrder.Length "  sin nombre en tabla: " unnamed.Count)
s := ""
for id, sc in unnamed
    s .= " " id (sc != "" ? "(" sc ")" : "")
if (s != "")
    Out("  sin nombre:" s)
nUnk := 0
if FileExist(unknownTest) {
    Loop Read, unknownTest
        nUnk += 1
}
Out("zonas_desconocidas (test): " nUnk " lineas")

vm := gs.ToMap()
Out("ToMap: clase=" vm["clase"] " claseBase=" vm["claseBase"] " resist=" vm["resist"] " espiritu=" vm["espiritu"] "/" vm["espirituMax"]
    " gemaSig=" vm["gemaSig"] "@" vm["gemaNivel"] " penalizacion=" vm["penalizacion"])

; ---- comprobaciones puntuales del parser ----
fails := 0
Check(cond, what) {
    global fails
    if !cond {
        fails += 1
        Out("FALLO: " what)
    }
}
e := parser.Parse("2025/12/12 13:06:09 1004763718 3ef232c2 [INFO Client 1157464] : Foo (Gemling Legionnaire) es ahora nivel 42")
Check(e != "" && e["type"] = "level" && e["cls"] = "Gemling Legionnaire" && e["level"] = 42, "nivel ES")
e := parser.Parse("2025/12/12 13:06:09 1004763718 3ef232c2 [INFO Client 1157464] Generating level 5 area `"C_G1_5_`" with seed 77")
Check(e != "" && e["id"] = "G1_5" && e["areaLevel"] = 5, "area C_ normalizada")
e := parser.Parse("2025/12/12 13:06:09 1004763718 3ef232c2 [INFO Client 1157464] [SCENE] Set Source [Act 3]")
Check(e = "", "escena Act N filtrada")
e := parser.Parse("2025/12/12 13:06:09 1004763718 3ef232c2 [INFO Client 1157464] [SCENE] Set Source [Sel Khari Sanctuary ]")
Check(e != "" && e["name"] = "Sel Khari Sanctuary", "escena con trim")
e := parser.Parse("2025/12/12 13:06:09 1004763718 3ef232c2 [INFO Client 1157464] #Troll: : Foo has been slain.")
Check(e = "", "chat no falsea muerte")
e := parser.Parse("2025/12/12 13:06:09 1004763718 3ef232c2 [INFO Client 1157464] : You have received a Passive Skill Point.")
Check(e != "" && e["type"] = "points" && e["n"] = 1 && e["kind"] = "Passive", "puntos 'a'")
e := parser.Parse("2025/12/12 13:06:09 1004763718 3ef232c2 [INFO Client 1157464] : Foo has received +10% to [Resistances|Cold Resistance].")
Check(e != "" && e["type"] = "bonus" && e["text"] = "+10% to Cold Resistance", "bonus limpio")
P(msg) => parser.Parse("2025/12/12 13:06:09 1004763718 3ef232c2 [INFO Client 1157464] " msg)
e := P(": Foo ha sido asesinada.")
Check(e != "" && e["type"] = "death" && e["name"] = "Foo", "muerte ES")
e := P(": Has recibido 2 puntos de habilidad pasiva de set de armas.")
Check(e != "" && e["type"] = "points" && e["n"] = 2 && e["kind"] = "Weapon Set Passive", "puntos ES arma")
e := P(": Has recibido 2 puntos de habilidad pasiva.")
Check(e != "" && e["type"] = "points" && e["kind"] = "Passive", "puntos ES pasiva")
e := P(": Modo AFK desactivado.")
Check(e != "" && e["type"] = "afk" && e["state"] = "OFF", "afk ES off")
e := P(": El modo AFK está ahora activado. Respuesta automática")
Check(e != "" && e["type"] = "afk" && e["state"] = "ON", "afk ES on")
e := P(": Foo (Legionario gemita) es ahora nivel 33")
g2 := GameState(appDir, Map("unknownFile", unknownTest, "phrasesFile", A_ScriptDir "\frases_test.txt"))
g2.Apply(e)
Check(g2.clsEn = "Gemling Legionnaire" && g2.clsBase = "Mercenary" && g2.lang = "es", "clase ES->EN (" g2.clsEn "/" g2.clsBase ")")
P(": Foo ha palmado de forma rara 3 veces.")
Check(g2.NoteUnmatched(parser.lastUnmatched) && !g2.NoteUnmatched(parser.lastUnmatched), "frases_desconocidas sin duplicados")
g2.Apply(P(": Foo ha recibido +10% a la resistencia al frío."))
Check(g2.bonus["cold"] = 10, "bonus ES frío")
try FileDelete(A_ScriptDir "\frases_test.txt")
e := parser.Parse("2025/12/12 12:05:25 ***** LOG FILE OPENING *****")
Check(e != "" && e["type"] = "logopen", "logopen")

; ---- pasivas asignadas (conjunto por personaje, unallocated, persistencia) ----
; del log de ejemplo: Unbroken, Ice Breaker, Thin Ice, Flow Like Water, Glaciation; Melee Damage se quita
Check(gs.passiveNames.Count = 5, "pasivas del log de ejemplo (" gs.passiveNames.Count ")")
Check(gs.HasPassive("Thin Ice") && gs.HasPassive("glaciation") && gs.HasPassive("GLACIATION "), "HasPassive sin mayúsculas")
Check(!gs.HasPassive("Melee Damage") && !gs.HasPassive("Hail"), "unallocated / no asignada")
Check(gs.HasPassive("Nombre traducido", "cold_notable9"), "HasPassive por id")
fEj := estadoTest "\pasivas_DavidMonk.txt"
Check(FileExist(fEj) && InStr(FileRead(fEj, "UTF-8"), "Glaciation|cold_notable9"), "persistencia pasivas_DavidMonk.txt")

Lv(pj, n, cls := "Monk") => parser.Parse("2026/12/11 20:00:00 1 a [INFO Client 1] : " pj " (" cls ") is now level " n)
Pa(nombre, id, quitar := false) => parser.Parse("2026/12/11 20:00:00 1 a [DEBUG Client 1] Successfully "
    (quitar ? "unallocated" : "allocated") " passive skill id: " id ", name: " nombre)
e := Pa("Thin Ice", "cold_notable4")
Check(e != "" && e["type"] = "passive" && e["dir"] = "allocated" && e["id"] = "cold_notable4" && e["name"] = "Thin Ice", "parser pasiva")
eT := estadoTest "\b"
g3 := GameState(appDir, Map("unknownFile", unknownTest, "stateDir", eT))
g3.Apply(Lv("PjA", 10))
g3.Apply(Pa("Thin Ice", "cold_notable4"))
Check(g3.lastPassive["nueva"] && g3.HasPassive("thin ice"), "allocated nueva")
g3.Apply(Pa("Thin Ice", "cold_notable4"))
Check(!g3.lastPassive["nueva"], "allocated repetida no es nueva")
g3.Apply(Pa("Thin Ice", "cold_notable4", true))
Check(!g3.HasPassive("Thin Ice") && g3.lastPassive["dir"] = "unallocated", "unallocated quita")
g3.Apply(Pa("Thin Ice", "cold_notable4"))
Check(g3.lastPassive["nueva"], "reasignada tras quitar = nueva")
g3.Apply(Pa("Melee Damage", "melee17")), g3.Apply(Pa("Melee Damage", "melee18"))
g3.Apply(Pa("Melee Damage", "melee17", true))
Check(g3.HasPassive("Melee Damage"), "mismo nombre en dos nodos: quitar uno no lo borra")
g3.Apply(Pa("Melee Damage", "melee18", true))
Check(!g3.HasPassive("Melee Damage"), "quitar el último nodo con ese nombre")
g3.Apply(Pa("Wealthy Exiles", "AtlasRogueExilesNotable9"))
Check(!g3.HasPassive("Wealthy Exiles"), "atlas no cuenta")
; idioma: si el cliente traduce el nombre, solo sirve el id
g3.Apply(Pa("Glaciación", "cold_notable9"))
Check(g3.HasPassive("Glaciation", "cold_notable9") && !g3.HasPassive("Glaciation"), "nombre traducido: compara por id")
mk := g3.MarkPassives([Map("nombre", "Thin Ice", "nota", "a"), Map("nombre", "Hail", "nota", "b"),
    Map("nombre", "Glaciation", "nota", "c", "id", "cold_notable9"), Map("nombre", "Heavy Frost", "nota", "d")])
Check(mk.Length = 4 && mk[1]["nombre"] = "Hail" && !mk[1]["hecha"] && mk[2]["nombre"] = "Heavy Frost"
    && mk[3]["nombre"] = "Thin Ice" && mk[3]["hecha"] && mk[4]["nombre"] = "Glaciation" && mk[4]["hecha"], "MarkPassives: no hechas primero")
; cambio de personaje: el nuevo empieza vacío; al volver se recupera del archivo
g3.Apply(Lv("PjB", 3))
Check(g3.passiveNames.Count = 0 && g3.passiveIds.Count = 0 && !g3.HasPassive("Thin Ice"), "personaje nuevo vacío")
g3.Apply(Pa("Hail", "cold_notable7"))
g3.Apply(Lv("PjA", 11))
Check(g3.HasPassive("Thin Ice") && g3.HasPassive("x", "cold_notable9") && !g3.HasPassive("Hail"), "volver a PjA: cargado del archivo")
Check(FileExist(eT "\pasivas_PjA.txt") && FileExist(eT "\pasivas_PjB.txt"), "un archivo por personaje")
; logopen + personaje nuevo
g3.Apply(parser.Parse("2026/12/11 20:00:00 ***** LOG FILE OPENING *****"))
g3.Apply(Lv("PjNuevo", 2))
Check(g3.passiveNames.Count = 0, "logopen + personaje nuevo: vacío")
; "reinicio": instancia nueva; lo leído antes de conocer el personaje se suma a lo guardado
g4 := GameState(appDir, Map("unknownFile", unknownTest, "stateDir", eT))
g4.BeginReplay()
g4.Apply(Pa("Heavy Frost", "cold_notable5"))
g4.Apply(Lv("PjA", 12))
g4.EndReplay()
Check(g4.HasPassive("Thin Ice") && g4.HasPassive("Heavy Frost"), "reinicio: archivo + replay")
Check(InStr(FileRead(eT "\pasivas_PjA.txt", "UTF-8"), "Heavy Frost|cold_notable5"), "archivo con la unión")
g5 := GameState(appDir, Map("unknownFile", unknownTest, "stateDir", ""))
g5.Apply(Lv("PjA", 12))
Check(!g5.HasPassive("Thin Ice") && g5.PassivesFile() = "", "stateDir vacío: sin persistencia")
try DirDelete(estadoTest, true)

; ---- LogTail: lectura incremental, línea parcial y truncado ----
tmp := A_Temp "\poe2_logtail_test.txt"
try FileDelete(tmp)
FileAppend("vieja1`r`n", tmp, "UTF-8-RAW")
got := []
tail := LogTail(tmp, (l) => got.Push(l), 50)
tail.Start()                                   ; empieza al final: "vieja1" no se lee
FileAppend("nueva1`r`nparc", tmp, "UTF-8-RAW")
tail.Tick()
Check(got.Length = 1 && got[1] = "nueva1", "LogTail nueva línea (" got.Length ")")
FileAppend("ial ñ€`r`n", tmp, "UTF-8-RAW")
tail.Tick()
Check(got.Length = 2 && got[2] = "parcial ñ€", "LogTail línea parcial + UTF-8")
FileDelete(tmp)
FileAppend("tras truncado`r`n", tmp, "UTF-8-RAW")
tail.Tick()
Check(got.Length = 3 && got[3] = "tras truncado" && tail.resets = 1, "LogTail truncado")
tail.Stop()
last := LogTail.ReadLastLines(logPath, 64 * 1024, &endPos)
Check(last.Length > 100 && endPos = FileGetSize(logPath), "ReadLastLines (" last.Length " lineas)")
try FileDelete(tmp)

; GamePaths: aquí no hay juego; solo comprobar que no rompe
gp := FindClientLog(appDir "\config.ini")
Out("FindClientLog: `"" gp "`"")

Out(fails ? "RESULTADO: " fails " FALLOS" : "RESULTADO: OK")
ExitApp(fails ? 1 : 0)
