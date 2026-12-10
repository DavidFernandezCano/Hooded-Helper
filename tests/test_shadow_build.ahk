#Requires AutoHotkey v2.0
#SingleInstance Force
#Include %A_ScriptDir%\..\lib\BuildData.ahk
#Include %A_ScriptDir%\..\lib\TradeLinks.ahk
; Prueba de builds/Shadow_Daggers_League_Starter.json: Validate, Load, consultas por nivel,
; FindBuildFor y URLs de comercio (securable). Solo lee archivos del programa.

PROG := A_ScriptDir "\.."
RUTA := PROG "\builds\Shadow_Daggers_League_Starter.json"
Out(s) => FileAppend(s "`n", "*", "UTF-8")
J(a) {
    s := ""
    for x in a
        s .= (s = "" ? "" : ", ") x
    return s
}

texto := FileRead(RUTA, "UTF-8")
v := BuildData.Validate(texto)
Out("Validate ok=" v["ok"] " errores=" v["errores"].Length " avisos=" v["avisos"].Length)
for e in v["errores"]
    Out("  ERROR " e["ruta"] ": " e["msg"])
for a in v["avisos"]
    Out("  AVISO " a["ruta"] ": " a["msg"])
r := v["resumen"]
Out("Resumen: " r["nombre"] " | " r["clase"] " | asc='" r["ascendencia"] "' | tramos=" r["tramos"] " gemas=" r["gemas"]
    " bases=" r["bases"] " pasivas=" r["pasivas"] " consejos=" r["consejos"])

bd := BuildData()
Out("Load=" bd.Load(RUTA) " error='" bd.error "' version=" bd.info["version_juego"] " autor=" bd.info["autor"])

for nv in [1, 10, 25, 45, 70, 85] {
    t := bd.Tramo(nv)
    Out("`n== nivel " nv " · tramo " (t = "" ? "(ninguno)" : t["desde"] "-" t["hasta"] " " t["titulo"]))
    for gm in bd.Gemas(nv)
        Out("  gema: " gm["habilidad"] (gm["principal"] ? " [P]" : "") (gm["nuevo"] ? " [NUEVA]" : "")
            " {" J(gm["soportes"]) "} " gm["nota"])
    for bs in bd.SiguientesBases(nv)
        Out("  base: " bs["hueco"] " " bs["base"] " ilvl " bs["nivel_objeto"] " nv " bs["nivel_personaje"]
            (bs["ya"] ? " [ya]" : "") " stats=" J(bs["stats"]))
    for p in bd.Pasivas(nv)
        Out("  pasiva: " p["nombre"])
    for c in bd.Consejos(nv)
        Out("  " c["tipo"] (c["importante"] ? "!" : "") ": " c["texto"])
}
ev := bd.EventosSubida(5, 6)
Out("`nEventosSubida(5,6): " ev.Length)
for e in ev
    Out("  " e["tipo"] ": " e["titulo"] " · " e["texto"])
Out("EquipoFinal: " bd.EquipoFinal().Length " piezas")

lista := BuildData.ListBuilds(PROG "\builds")
for par in [["Assassin", "Shadow"], ["Infiltrator", "Shadow"], ["Shadow", "Shadow"], ["Invoker", "Monk"]] {
    f := BuildData.FindBuildFor(lista, par[1], par[2])
    Out("FindBuildFor(" par[1] ", " par[2] ") -> " (f = "" ? "(nada)" : f["archivo"]))
}

tl := TradeLinks(PROG, Map("comercio", Map("liga", "auto")))
tl.Load()
for par in [[bd.Tramo(10)["bases"][1], 10], [bd.Tramo(45)["bases"][4], 40], [bd.Tramo(70)["bases"][1], 70]] {
    bm := par[1], nv := par[2]
    url := tl.UrlForBase(bm, nv)
    js := tl.JsonForBase(bm, nv)
    Out("`nURL " bm["base"] " (" bm["hueco"] ", nv " nv ") cat='" tl.Categoria(bm["hueco"], bm["base"]) "' securable="
        (InStr(js, '"status":{"option":"securable"}') ? "SI" : "NO") " enUrl=" (InStr(url, "securable") ? "SI" : "NO"))
    Out("  " js)
    Out("  " url)
}
ExitApp(v["ok"] && v["errores"].Length = 0 ? 0 : 1)
