#Requires AutoHotkey v2.0
#SingleInstance Force
#Include ..\lib\BuildData.ahk
; Test de lib/BuildData.ahk (build JSON): Validate, Load, consultas por nivel, SiguientesBases,
; EventosSubida, ListBuilds y FindBuildFor. Imprime PASS/FAIL por stdout; rc = nº de fallos.
; Uso: tests\ejecutar_pruebas.ps1 -Solo test_builddata
; Trabaja en una carpeta temporal para ListBuilds: no toca los archivos del programa.

global gPass := 0, gFail := 0
global PROG := A_ScriptDir "\.."
global EJEMPLO := A_ScriptDir "\fixtures\Ejemplo_Monk_Invoker.json"   ; copia congelada para el test

Out(s) => FileAppend(s "`n", "*", "UTF-8")

Check(nombre, got, esperado) {
    global gPass, gFail
    if (got == esperado) {
        gPass += 1
        Out("PASS " nombre)
    } else {
        gFail += 1
        Out("FAIL " nombre "`n     esperado: [" esperado "]`n     obtenido: [" got "]")
    }
}

Ok(nombre, cond, detalle := "") => Check(nombre (detalle != "" && !cond ? " (" detalle ")" : ""), cond ? 1 : 0, 1)

Escribir(ruta, texto) {
    f := FileOpen(ruta, "w", "UTF-8")
    f.Write(texto)
    f.Close()
}

; "ruta: msg | ..." de una lista de errores/avisos
L(lista) {
    s := ""
    for it in lista
        s .= (s = "" ? "" : " | ") it["ruta"] ": " it["msg"]
    return s
}

; ¿hay un elemento con esa ruta y cuyo msg contenga sub?
Tiene(lista, ruta, sub := "") {
    for it in lista
        if (it["ruta"] == ruta && (sub = "" || InStr(it["msg"], sub)))
            return true
    return false
}

Nombres(arr, campo := "habilidad") {
    s := ""
    for m in arr
        s .= (s = "" ? "" : ",") m[campo]
    return s
}

Flags(arr, campo) {
    s := ""
    for m in arr
        s .= m[campo] ? "1" : "0"
    return s
}

Ev(arr) {
    s := ""
    for e in arr
        s .= (s = "" ? "" : " | ") e["tipo"] ":" e["titulo"]
    return s
}

; JSON mínimo válido con los tramos dados (texto JSON del array) y build/raíz modificables
Mini(tramos, build := '"build": {"nombre": "Prueba", "clase": "Monk"}', extra := '"formato": "hooded-helper-build", "version": 1,') {
    return "{" extra " " build ', "tramos": ' tramos "}"
}

T1 := '{"desde": 1, "hasta": 50, "gemas": [{"habilidad": "Ice Strike"}]}'
T2 := '{"desde": 51, "hasta": 100, "gemas": [{"habilidad": "Ice Strike"}]}'

I18n.SetLang("es")

; ============================================================ Validate: ejemplo
txtEj := FileRead(EJEMPLO, "UTF-8")
v := BuildData.Validate(txtEj)
Check("ejemplo.ok", v["ok"], true)
Check("ejemplo.errores", L(v["errores"]), "")
Check("ejemplo.avisos", L(v["avisos"]), "")
r := v["resumen"]
Check("ejemplo.resumen", r["nombre"] "|" r["clase"] "|" r["ascendencia"] "|" r["tramos"] "|" r["gemas"] "|" r["bases"] "|" r["pasivas"] "|" r["consejos"],
    "Ice Strike Invoker (ejemplo)|Monk|Invoker|6|30|36|10|27")
; vallas de chat
v := BuildData.Validate("``````json`n" txtEj "`n``````")
Check("ejemplo.vallas", v["ok"], true)
; mínimo válido
v := BuildData.Validate(Mini("[" T1 "," T2 "]"))
Check("mini.ok", v["ok"] "|" L(v["errores"]) "|" L(v["avisos"]), "1||")

; ============================================================ Validate: inválidos
v := BuildData.Validate('{"formato": "hooded-helper-build", "tramos": [ {"desde": 1,, } ]}')
Ok("json.roto", !v["ok"] && Tiene(v["errores"], "(json)", "línea"), L(v["errores"]))
v := BuildData.Validate("")
Ok("vacio", !v["ok"] && v["errores"].Length = 1, L(v["errores"]))
v := BuildData.Validate('[1, 2]')
Ok("raiz.array", !v["ok"] && Tiene(v["errores"], "", "objeto"), L(v["errores"]))

; falta habilidad en tramos[1].gemas[0] (el ejemplo del contrato)
v := BuildData.Validate(Mini('[' T1 ', {"desde": 51, "hasta": 100, "gemas": [{"soportes": ["Rage"]}]}]'))
Check("gema.sinHabilidad", L(v["errores"]), "tramos[1].gemas[0].habilidad: falta")
Check("gema.sinHabilidad.ok", v["ok"], false)

v := BuildData.Validate(Mini("[" T1 "," T2 "]", , '"formato": "otra-cosa", "version": 2,'))
Ok("formato.version", Tiene(v["errores"], "formato", "hooded-helper-build") && Tiene(v["errores"], "version", "no soportada"), L(v["errores"]))
v := BuildData.Validate(Mini("[" T1 "," T2 "]", , ""))
Ok("formato.falta=aviso", v["ok"] && Tiene(v["avisos"], "formato") && Tiene(v["avisos"], "version"), L(v["avisos"]))
v := BuildData.Validate(Mini("[" T1 "," T2 "]", , '"formato": "hooded-helper-build", "version": "1",'))
Ok("version.texto", Tiene(v["errores"], "version"), L(v["errores"]))

v := BuildData.Validate(Mini("[" T1 "," T2 "]", '"build": {"nombre": "", "autor": "x"}'))
Check("build.campos", L(v["errores"]), "build.nombre: está vacío | build.clase: falta")
v := BuildData.Validate(Mini("[" T1 "," T2 "]", '"x": 1'))
Check("build.falta", L(v["errores"]), "build: falta")
v := BuildData.Validate(Mini("[" T1 "," T2 "]", '"build": {"nombre": "P", "clase": "Invoker"}'))
Ok("build.claseDesconocida=aviso", v["ok"] && Tiene(v["avisos"], "build.clase", "ascendencia"), L(v["avisos"]))

v := BuildData.Validate(Mini('[]'))
Check("tramos.vacio", L(v["errores"]), "tramos: no hay ningún tramo")
v := BuildData.Validate(Mini('{"desde": 1}'))
Check("tramos.noLista", L(v["errores"]), "tramos: debe ser una lista [ ... ]")
v := BuildData.Validate(Mini('[' T1 ', {"desde": "51", "hasta": 100.5}]'))
Ok("desde.comillas+rango", Tiene(v["errores"], "tramos[1].desde", "sin comillas") && Tiene(v["errores"], "tramos[1].hasta", "entero"), L(v["errores"]))
v := BuildData.Validate(Mini('[{"desde": 1, "hasta": 12}, {"desde": 10, "hasta": 100}]'))
Ok("solape", Tiene(v["errores"], "tramos[1].desde", "se solapa con tramos[0] (1-12)"), L(v["errores"]))
v := BuildData.Validate(Mini('[{"desde": 20, "hasta": 30}, {"desde": 1, "hasta": 10}]'))
Ok("desordenados", Tiene(v["errores"], "tramos[1].desde", "no están ordenados"), L(v["errores"]))
v := BuildData.Validate(Mini('[{"desde": 30, "hasta": 20}]'))
Ok("desde>hasta", Tiene(v["errores"], "tramos[0]", "mayor que"), L(v["errores"]))
v := BuildData.Validate(Mini('[{"desde": 1, "hasta": 100, "gemas": "Ice Strike"}]'))
Ok("gemas.noLista", Tiene(v["errores"], "tramos[0].gemas", "lista"), L(v["errores"]))

; bases: hueco/base obligatorios, hueco desconocido = aviso, stat desconocido = aviso
TB := '[{"desde": 1, "hasta": 100, "gemas": [{"habilidad": "Ice Strike"}], "bases": ['
    . '{"hueco": "arma", "base": "Long Quarterstaff", "stats": ["vel_ataque", "dano_inventado"]},'
    . '{"base": "Hunting Shoes"},'
    . '{"hueco": "pies", "base": "Hunting Shoes"},'
    . '{"hueco": "casco"}]}]'
v := BuildData.Validate(Mini(TB))
Check("bases.errores", L(v["errores"]), "tramos[0].bases[1].hueco: falta | tramos[0].bases[3].base: falta")
Ok("bases.aviso.hueco", Tiene(v["avisos"], "tramos[0].bases[2].hueco", "pies"), L(v["avisos"]))
Ok("bases.aviso.stat", Tiene(v["avisos"], "tramos[0].bases[0].stats[1]", "dano_inventado") && !Tiene(v["avisos"], "tramos[0].bases[0].stats[0]"), L(v["avisos"]))
BuildData.RutaComercio := A_Temp "\no_existe_comercio.txt"
v := BuildData.Validate(Mini(TB))
Ok("bases.sinComercio=sinAvisoStat", !Tiene(v["avisos"], "tramos[0].bases[0].stats[1]"), L(v["avisos"]))
BuildData.RutaComercio := ""

; avisos: cobertura 1..100, huecos entre tramos, textos largos, tipo de consejo
largo := ""
Loop 12
    largo .= "0123456789"
TA := '[{"desde": 5, "hasta": 20, "titulo": "' largo '", "gemas": [{"habilidad": "A", "nota": "' largo '"}],'
    . ' "consejos": [{"tipo": "OJO", "texto": "x"}, {"tipo": "HAZ"}]},'
    . ' {"desde": 25, "hasta": 60, "gemas": [{"habilidad": "B", "desde_nivel": 70}]}]'
v := BuildData.Validate(Mini(TA))
Check("avisos.errores", L(v["errores"]), "tramos[0].consejos[1].texto: falta")
Ok("aviso.inicio", Tiene(v["avisos"], "tramos[0].desde", "1-4"), L(v["avisos"]))
Ok("aviso.final", Tiene(v["avisos"], "tramos[1].hasta", "61 al 100"), L(v["avisos"]))
Ok("aviso.hueco", Tiene(v["avisos"], "tramos[1].desde", "21-24"), L(v["avisos"]))
Ok("aviso.largo", Tiene(v["avisos"], "tramos[0].titulo", "120 caracteres") && Tiene(v["avisos"], "tramos[0].gemas[0].nota", "110"), L(v["avisos"]))
Ok("aviso.tipo", Tiene(v["avisos"], "tramos[0].consejos[0].tipo", "OJO"), L(v["avisos"]))
Ok("aviso.desdeNivel", Tiene(v["avisos"], "tramos[1].gemas[0].desde_nivel", "70"), L(v["avisos"]))
Out("     ej. avisos: " L(v["avisos"]))

; inglés
I18n.SetLang("en")
v := BuildData.Validate(Mini('[' T1 ', {"desde": 51, "hasta": 100, "gemas": [{"nota": "x"}]}]'))
Check("ingles", L(v["errores"]), "tramos[1].gemas[0].habilidad: missing")
I18n.SetLang("es")

; ============================================================ Load
bd := BuildData()
Check("sinCarga.info", bd.info, "")
Check("sinCarga.Tramo", bd.Tramo(10), "")
Check("sinCarga.Gemas", bd.Gemas(10).Length, 0)
Check("sinCarga.Eventos", bd.EventosSubida(1, 2).Length, 0)
Check("Load.ok", bd.Load(EJEMPLO), true)
Check("Load.info", bd.info["nombre"] "|" bd.info["clase"] "|" bd.info["ascendencia"] "|" bd.info["version_juego"] "|" bd.info["idioma"],
    "Ice Strike Invoker (ejemplo)|Monk|Invoker|0.5|es")
Check("Load.archivo", bd.archivo, "Ejemplo_Monk_Invoker.json")
Check("Load.NeedsReload", bd.NeedsReload(), false)
tmp := A_Temp "\hh_test_builddata"
try DirDelete(tmp, 1)
DirCreate(tmp)
Escribir(tmp "\Rota.json", '{"formato": "hooded-helper-build", "version": 1, "build": {"nombre": "Rota", "clase": "Monk"}, "tramos": [{"desde": 1, "hasta": 100, "gemas": [{"soportes": []}]}]}')
Check("Load.invalida", bd.Load(tmp "\Rota.json"), false)
Ok("Load.invalida.error", InStr(bd.error, "tramos[0].gemas[0].habilidad: falta"), bd.error)
Check("Load.invalida.conservaAnterior", bd.info["nombre"], "Ice Strike Invoker (ejemplo)")
Check("Load.noExiste", bd.Load(tmp "\nada.json"), false)

; ============================================================ consultas por nivel
t := bd.Tramo(1)
Check("Tramo(1)", t["desde"] "-" t["hasta"] " " t["titulo"], "1-12 Arranque: Quarterstaff Strike + Tempest Bell")
Check("Gemas(1)", Nombres(bd.Gemas(1)) " nuevo=" Flags(bd.Gemas(1), "nuevo"), "Quarterstaff Strike nuevo=1")
g := bd.Gemas(12)
Check("Gemas(12)", Nombres(g), "Quarterstaff Strike,Falling Thunder,Tempest Bell,Ice Strike,Herald of Ice")
Check("Gemas(12).nuevo", Flags(g, "nuevo"), "00001")
Check("Gemas(12).principal", Flags(g, "principal"), "10000")
Check("Gemas(12).soportes", g[4]["soportes"].Length ":" g[4]["soportes"][1], "1:Martial Tempo")
Check("Tramo(12)", bd.Tramo(12)["indice"], 1)
Check("Tramo(13)", bd.Tramo(13)["desde"] "-" bd.Tramo(13)["hasta"], "13-25")
g := bd.Gemas(13)
Check("Gemas(13)", Nombres(g) " nuevo=" Flags(g, "nuevo"), "Ice Strike,Tempest Bell,Herald of Ice nuevo=000")
Check("Gemas(13).IceStrike", Join(g[1]["soportes"]) " desde=" g[1]["desde_nivel"], "Concentrated Effect,Rapid Attacks desde=5")
Check("Gemas(16).FreezingMark", Nombres(bd.Gemas(16)) " nuevo=" Flags(bd.Gemas(16), "nuevo"), "Ice Strike,Tempest Bell,Herald of Ice,Freezing Mark nuevo=0001")
Check("Pasivas(13)", Nombres(bd.Pasivas(13), "nombre"), "I am the Blizzard…,Daño de frío y congelación")
c := bd.Consejos(13)
Check("Consejos(13)", c.Length " " Flags(c, "importante") " " c[1]["tipo"], "6 110000 HAZ")
g := bd.Gemas(27)
Check("Gemas(27)", Nombres(g), "Ice Strike,Shattering Palm,Combat Frenzy,Tempest Bell,Herald of Ice")
Check("Gemas(27).nuevo", Flags(g, "nuevo"), "01100")
Check("Tramo(27)", bd.Tramo(27)["titulo"], "Acto 3: Shattering Palm, Combat Frenzy y 3er soporte")
Check("Gemas(31).Charged", InStr(Nombres(bd.Gemas(31)), "Charged Staff") > 0, true)
g := bd.Gemas(64)
Check("Gemas(64)", Nombres(g) " nuevo=" Flags(g, "nuevo"), "Ice Strike,Tempest Bell,Unbound Avatar,Combat Frenzy,Herald of Ice nuevo=00000")
Check("Tramo(64)", bd.Tramo(64)["desde"], 56)
Check("Pasivas(64)", Nombres(bd.Pasivas(64), "nombre"), "Lead me through Grace…")
Check("Tramo(100)", bd.Tramo(100)["desde"] "-" bd.Tramo(100)["hasta"], "66-100")
Check("Gemas(100)", bd.Gemas(100).Length, 5)
Check("Consejos(100)[1]", bd.Consejos(100)[1]["importante"], true)
Check("Tramo(0)", bd.Tramo(0), "")
Check("Tramo(abc)", bd.Tramo("abc"), "")
Check("Tramo(150)=100", bd.Tramo(150)["desde"], 66)
Check("Tramo('27')", bd.Tramo("27")["desde"], 26)

; ============================================================ SiguientesBases
SB(nv, n := 2) {
    global bd
    s := ""
    for b in bd.SiguientesBases(nv, n)
        s .= (s = "" ? "" : ", ") b["hueco"] ":" b["base"] "@" b["nivel_personaje"] (b["ya"] ? "✓" : "")
    return s
}
Check("SiguientesBases(1)", SB(1), "arma:Long Quarterstaff@4, guantes:Gauze Wraps@4")
Check("SiguientesBases(12)", SB(12), "casco:Face Mask@10✓, pechera:Waxed Jacket@11✓")
Check("SiguientesBases(13)", SB(13), "pechera:Waxed Jacket@11✓, arma:Gothic Quarterstaff@11✓")
Check("SiguientesBases(27)", SB(27), "arma:Steelpoint Quarterstaff@28, pechera:Wayfarer Jacket@28")
Check("SiguientesBases(64)", SB(64), "casco:Death Mask@66, arma:Sinister Quarterstaff@67")
Check("SiguientesBases(64,3)", SB(64, 3), "casco:Death Mask@66, arma:Sinister Quarterstaff@67, pechera:Devout Garb@68")
Check("SiguientesBases(100)", SB(100), "")
Check("SiguientesBases(27,0)", bd.SiguientesBases(27, 0).Length, 24)
b := bd.SiguientesBases(27)[1]
Check("SiguientesBases.campos", b["nivel_objeto"] "|" Join(b["stats"]) "|" b["nota"], "28|vel_ataque,pdps,edps|")
b["base"] := "MODIFICADA"
Check("SiguientesBases.copia", bd.SiguientesBases(27)[1]["base"], "Steelpoint Quarterstaff")
Check("EquipoFinal", bd.EquipoFinal().Length " " bd.EquipoFinal()[1]["base"], "9 Razor Quarterstaff")

; ============================================================ EventosSubida
e := bd.EventosSubida(12, 13)
Check("Ev(12→13)", Ev(e), "tramo:Nueva etapa de la build · nv 13-25")
Check("Ev(12→13).texto", e[1]["texto"] "|" e[1]["dato"]["desde"], "Ice Strike como habilidad principal|13")
e := bd.EventosSubida(9, 10)
Check("Ev(9→10)", Ev(e), "gema:Gema nueva: Herald of Ice | base:Ya puedes llevar: Face Mask")
Check("Ev(9→10).base.texto", e[2]["texto"] "|" e[2]["dato"]["ya"], "Casco · ilvl 10|1")
e := bd.EventosSubida(15, 16)
Check("Ev(15→16)", Ev(e), "gema:Gema nueva: Freezing Mark | base:Ya puedes llevar: Crackling Quarterstaff | base:Ya puedes llevar: Marabout Garb | base:Ya puedes llevar: Hooded Mask | base:Ya puedes llevar: Linen Wraps | base:Ya puedes llevar: Threaded Shoes")
e := bd.EventosSubida(4, 5)
Check("Ev(4→5)", Ev(e), "gema:Gema nueva: Ice Strike | base:Ya puedes llevar: Frayed Shoes")
Check("Ev(4→5).texto", e[1]["texto"], "Soportes: Martial Tempo · Tállala en cuanto tengas una Uncut Skill Gem [?]")
e := bd.EventosSubida(25, 26)
Check("Ev(25→26)", Ev(e), "tramo:Nueva etapa de la build · nv 26-40 | gema:Gema nueva: Shattering Palm | gema:Gema nueva: Combat Frenzy")
Check("Ev(30→31)", Ev(bd.EventosSubida(30, 31)), "gema:Gema nueva: Charged Staff")
Check("Ev(40→41)", Ev(bd.EventosSubida(40, 41)), "tramo:Nueva etapa de la build · nv 41-55 | gema:Gema nueva: Unbound Avatar")
Check("Ev(1→60) salto", Ev(bd.EventosSubida(1, 60)), "tramo:Nueva etapa de la build · nv 56-65 | base:Ya puedes llevar: Avian Mask | base:Ya puedes llevar: Adorned Wraps | base:Ya puedes llevar: Treerunner Shoes | base:Ya puedes llevar: Bladed Quarterstaff")
Check("Ev(20→21) nada", Ev(bd.EventosSubida(20, 21)), "")
Check("Ev(5→5)", bd.EventosSubida(5, 5).Length, 0)
Check("Ev(10→5)", bd.EventosSubida(10, 5).Length, 0)
Check("Ev(x→y)", bd.EventosSubida("x", "y").Length, 0)

; ============================================================ ListBuilds / FindBuildFor
FileCopy(EJEMPLO, tmp "\Ejemplo_Monk_Invoker.json")
Escribir(tmp "\Monk_Generico.json", Mini("[" T1 "," T2 "]", '"build": {"nombre": "Monk genérico", "clase": "Monk", "version_juego": "1.0"}'))
Escribir(tmp "\Titan.json", Mini("[" T1 "," T2 "]", '"build": {"nombre": "Titan Slam", "clase": "Warrior", "ascendencia": "Titan"}'))
Escribir(tmp "\Rota2.json", '{"build": {"nombre": "Rota2", "clase": "Warrior", "ascendencia": "Titan"}, "tramos": [}')
Escribir(tmp "\Vieja.txt", "# build: Vieja`n# clase: Monk`n")
lista := BuildData.ListBuilds(tmp)
Check("ListBuilds.archivos", Nombres(lista, "archivo"), "Ejemplo_Monk_Invoker.json,Monk_Generico.json,Rota.json,Rota2.json,Titan.json")
Check("ListBuilds.valido", Flags(lista, "valido"), "11001")
x := lista[1]
Check("ListBuilds.campos", x["nombre"] "|" x["clase"] "|" x["ascendencia"] "|" x["version"] "|" x["autor"] "|" (x["ruta"] = tmp "\Ejemplo_Monk_Invoker.json"),
    "Ice Strike Invoker (ejemplo)|Monk|Invoker|0.5|Hooded Helper (ejemplo)|1")
Ok("ListBuilds.error", lista[4]["nombre"] = "Rota2" && InStr(lista[4]["error"], "JSON"), lista[4]["nombre"] " / " lista[4]["error"])
Check("ListBuilds.dirNoExiste", BuildData.ListBuilds(tmp "\nada").Length, 0)
FB(cl, cb) {
    global lista
    b := BuildData.FindBuildFor(lista, cl, cb)
    return IsObject(b) ? b["archivo"] : "(ninguna)"
}
Check("FindBuildFor(Invoker,Monk)", FB("Invoker", "Monk"), "Ejemplo_Monk_Invoker.json")
Check("FindBuildFor(Monk,Monk)", FB("Monk", "Monk"), "Ejemplo_Monk_Invoker.json")
Check("FindBuildFor(Monk,'')", FB("Monk", ""), "Ejemplo_Monk_Invoker.json")
Check("FindBuildFor(Chayula,Monk)", FB("Acolyte of Chayula", "Monk"), "Monk_Generico.json")
Check("FindBuildFor(Titan,Warrior)", FB("Titan", "Warrior"), "Titan.json")
Check("FindBuildFor(Witch)", FB("Witch", "Witch"), "(ninguna)")
Check("FindBuildFor('')", FB("", ""), "(ninguna)")
Check("Etiqueta", BuildData.Etiqueta(lista[1]), "Ice Strike Invoker (ejemplo) · Monk/Invoker · v0.5")
Check("NombreHueco", BuildData.NombreHueco("cinturon") "|" BuildData.NombreHueco("raro"), "Cinturón|raro")

; ============================================================ rendimiento (~200 KB)
big := '{"formato": "hooded-helper-build", "version": 1, "build": {"nombre": "Grande", "clase": "Monk"}, "tramos": ['
Loop 100 {
    i := A_Index
    gs := ""
    Loop 12
        gs .= (A_Index = 1 ? "" : ",") '{"habilidad": "Gema ' A_Index '", "soportes": ["A", "B", "C", "D"], "nota": "Una nota de ejemplo bastante normal"}'
    bs := ""
    Loop 4
        bs .= (A_Index = 1 ? "" : ",") '{"hueco": "arma", "base": "Long Quarterstaff", "nivel_personaje": ' i ', "stats": ["vida", "vel"], "nota": "nota"}'
    big .= (i = 1 ? "" : ",") '{"desde": ' i ', "hasta": ' i ', "titulo": "Tramo ' i '", "gemas": [' gs '], "bases": [' bs '], "consejos": [{"tipo": "HAZ", "texto": "Haz algo útil en este tramo"}]}'
}
big .= "]}"
t0 := A_TickCount
v := BuildData.Validate(big)
ms := A_TickCount - t0
Ok("rendimiento.ok", v["ok"], L(v["errores"]))
Ok("rendimiento < 3 s (" Round(StrLen(big) / 1024) " KB, " ms " ms)", ms < 3000)

try DirDelete(tmp, 1)
Out("`nRESULTADO: " gPass " PASS, " gFail " FAIL")
ExitApp(gFail)

Join(arr) {
    s := ""
    for x in arr
        s .= (s = "" ? "" : ",") x
    return s
}
