#Requires AutoHotkey v2.0
; =============================================================================
; test_trade.ahk — prueba de lib\TradeLinks.ahk + data\comercio.txt (presets y bases de la build JSON)
;   + data\comercio_alias.md (todos los alias documentados)
;   Uso: tests\ejecutar_pruebas.ps1 -Solo test_trade
; Imprime PASS/FAIL por stdout y las URLs de ejemplo con el prefijo "URL ". Salida 0 = todo OK.
; =============================================================================
#NoTrayIcon
#SingleInstance Off
FileEncoding("UTF-8")
#Include %A_ScriptDir%\..\lib\TradeLinks.ahk

global gPass := 0, gFail := 0
Out(s := "") => FileAppend(s "`n", "*", "UTF-8")
Check(nombre, ok, detalle := "") {
    global gPass, gFail
    if ok {
        gPass += 1
        Out("PASS " nombre)
    } else {
        gFail += 1
        Out("FAIL " nombre (detalle != "" ? "  -> " detalle : ""))
    }
}

; ---------------------------------------------------------------- JSON mínimo (solo para validar)
JParse(s) {
    pos := 1
    v := JValue(s, &pos)
    JWs(s, &pos)
    if (pos <= StrLen(s))
        throw Error("basura al final en " pos)
    return v
}
JWs(s, &pos) {
    while (pos <= StrLen(s) && InStr(" `t`r`n", SubStr(s, pos, 1)))
        pos++
}
JValue(s, &pos) {
    JWs(s, &pos)
    c := SubStr(s, pos, 1)
    if (c = "{") {
        m := Map(), pos++
        JWs(s, &pos)
        if (SubStr(s, pos, 1) = "}") {
            pos++
            return m
        }
        loop {
            JWs(s, &pos)
            if (SubStr(s, pos, 1) != '"')
                throw Error("se esperaba clave en " pos)
            k := JString(s, &pos)
            JWs(s, &pos)
            if (SubStr(s, pos, 1) != ":")
                throw Error("se esperaba : en " pos)
            pos++
            if m.Has(k)
                throw Error("clave repetida " k)
            m[k] := JValue(s, &pos)
            JWs(s, &pos)
            c := SubStr(s, pos++, 1)
            if (c = "}")
                return m
            if (c != ",")
                throw Error("se esperaba , o } en " (pos - 1))
        }
    }
    if (c = "[") {
        a := [], pos++
        JWs(s, &pos)
        if (SubStr(s, pos, 1) = "]") {
            pos++
            return a
        }
        loop {
            a.Push(JValue(s, &pos))
            JWs(s, &pos)
            c := SubStr(s, pos++, 1)
            if (c = "]")
                return a
            if (c != ",")
                throw Error("se esperaba , o ] en " (pos - 1))
        }
    }
    if (c = '"')
        return JString(s, &pos)
    if RegExMatch(s, "-?\d+(\.\d+)?", &m, pos) && m.Pos = pos {
        pos += m.Len
        return m[0] + 0
    }
    for lit, val in Map("true", true, "false", false, "null", "")
        if (SubStr(s, pos, StrLen(lit)) == lit) {
            pos += StrLen(lit)
            return val
        }
    throw Error("valor no válido en " pos ": " SubStr(s, pos, 20))
}
JString(s, &pos) {
    pos++, out := ""
    loop {
        if (pos > StrLen(s))
            throw Error("cadena sin cerrar")
        c := SubStr(s, pos++, 1)
        if (c = '"')
            return out
        if (c = "\") {
            e := SubStr(s, pos++, 1)
            out .= e = "n" ? "`n" : e = "t" ? "`t" : e = "r" ? "`r" : e
        } else
            out .= c
    }
}

; Valida la estructura de la consulta; devuelve "" si está bien o el motivo
Validar(q) {
    if !(q is Map) || !q.Has("query") || !q.Has("sort")
        return "sin query/sort"
    qq := q["query"]
    if !(qq.Has("status") && qq["status"] is Map && qq["status"].Has("option"))
        return "sin status"
    if (qq["status"]["option"] !== "securable")
        return "status no es securable: " qq["status"]["option"]
    if !(qq.Has("stats") && qq["stats"] is Array && qq["stats"].Length >= 1)
        return "stats no es array"
    for g in qq["stats"] {
        if !(g is Map && g.Has("type") && g.Has("filters") && g["filters"] is Array)
            return "grupo de stats mal formado"
        if !(g["type"] = "and" || g["type"] = "count")
            return "tipo de grupo raro " g["type"]
        if (g["type"] = "count" && !(g.Has("value") && g["value"]["min"] >= 1 && g["filters"].Length >= 2))
            return "grupo count sin value.min"
        for f in g["filters"] {
            if !(f.Has("id") && RegExMatch(f["id"], "^(explicit|implicit|pseudo|rune|enchant)\.[a-z0-9_]+$"))
                return "id de stat raro"
            if !(f.Has("value") && (f["value"].Has("min") || f["value"].Has("max")))
                return "stat sin min/max"
        }
    }
    if !(qq.Has("filters") && qq["filters"] is Map)
        return "sin filters"
    fl := qq["filters"]
    if !(fl.Has("type_filters") && fl["type_filters"]["filters"].Has("category"))
        return "sin category"
    if !RegExMatch(fl["type_filters"]["filters"]["category"]["option"], "^(armour|weapon|accessory|gem)\.[a-z]+$")
        return "categoría rara"
    for g, v in fl {
        if !(g = "type_filters" || g = "equipment_filters" || g = "req_filters")
            return "grupo de filtros raro " g
        if !(v is Map && v.Has("filters") && v["filters"] is Map)
            return "grupo " g " sin filters"
    }
    if (q["sort"]["price"] != "asc")
        return "sort raro"
    return ""
}

; Decodifica la URL -> Map(liga, json, q) o lanza error
Decodificar(url) {
    if !RegExMatch(url, "^https://www\.pathofexile\.com/trade2/search/poe2/([^?/]+)\?q=([A-Za-z0-9%._~-]+)$", &m)
        throw Error("URL con forma rara")
    j := TradeLinks.UrlDecode(m[2])
    return Map("liga", TradeLinks.UrlDecode(m[1]), "json", j, "q", JParse(j))
}

Get(q, path*) {
    v := q
    for k in path {
        if (v is Map && v.Has(k))
            v := v[k]
        else if (v is Array && IsInteger(k) && k <= v.Length)
            v := v[k]
        else
            return ""
    }
    return v
}

; Busca el min de un stat por id en los grupos "and"
StatMin(q, id) {
    for g in q["query"]["stats"]
        for f in g["filters"]
            if (f["id"] = id)
                return f["value"].Has("min") ? f["value"]["min"] : ""
    return ""
}

class FakeGS {
    __New(level, clsEn, clsBase) {
        this.level := level, this.clsEn := clsEn, this.clsBase := clsBase, this.cls := clsEn
    }
}

appDir := A_ScriptDir "\.."
VEL := "explicit.stat_2250533757", RES := "pseudo.pseudo_total_elemental_resistance"

; ---------------------------------------------------------------- carga
tl := TradeLinks(appDir, Map("comercio", Map("liga", "auto")))
n := tl.Load()
Check("Load: presets cargados (" n ")", n >= 25)
av := ""
for x in tl.avisos
    av .= x " | "
Check("Load: sin líneas ignoradas", tl.avisos.Length = 0, av)
Check("Liga auto antes de la 1.0 = Standard", tl.Liga("2026-12-11 18:59") = "Standard", tl.Liga("2026-12-11 18:59"))
Check("Liga auto tras la 1.0 = Conquerors of Wraeclast", tl.Liga("2026-12-11 19:00") = "Conquerors of Wraeclast")

; ---------------------------------------------------------------- Strip / Tag
Check("Strip al final", TradeLinks.Strip("Botas con 10% de velocidad. {trade:botas10}") == "Botas con 10% de velocidad.")
Check("Strip en medio", TradeLinks.Strip("Anillo {trade:anillo_frio} para Geonor") == "Anillo para Geonor")
Check("Strip mayúsculas y espacios", TradeLinks.Strip("X  {TRADE: Botas }") == "X")
Check("Strip sin etiqueta no cambia", TradeLinks.Strip("  Texto normal {no} ") == "  Texto normal {no} ")
Check("Strip varias", TradeLinks.Strip("a {trade:x} b {trade:y}") == "a b")
Check("Tag", TradeLinks.Tag("COMPRA: algo {trade:Anillo_Frio}") == "anillo_frio")
Check("Tag vacía", TradeLinks.Tag("sin etiqueta") == "")

; ---------------------------------------------------------------- UrlEncode
Check("UrlEncode UTF-8", TradeLinks.UrlEncode('a b{"}é€ñ') == "a%20b%7B%22%7D%C3%A9%E2%82%AC%C3%B1", TradeLinks.UrlEncode('a b{"}é€ñ'))
Check("UrlDecode ida y vuelta", TradeLinks.UrlDecode(TradeLinks.UrlEncode('{"x":"Ñandú 漢字 😀"}')) == '{"x":"Ñandú 漢字 😀"}')

; ---------------------------------------------------------------- UrlFor / Generic
Check("UrlFor sin etiqueta = vacío", tl.UrlFor("COMPRA: Botas con 10%", Map("nivel", 5)) = "")
Check("UrlFor preset desconocido = vacío", tl.UrlFor("COMPRA: x {trade:noexiste}", Map("nivel", 5)) = "")

ejemplos := []
for par in [[5, 10, ""], [20, 15, 20], [35, 20, 35], [50, 25, 50], [70, 30, 60]] {
    url := tl.Generic(Map("nivel", par[1], "clase", "Monk"))
    try {
        d := Decodificar(url)
        q := d["q"]
        Check("Generic nivel " par[1] ": estructura", Validar(q) = "", Validar(q))
        Check("Generic nivel " par[1] ": botas " par[2] "% vel", Get(q, "query", "filters", "type_filters", "filters", "category", "option") = "armour.boots" && StatMin(q, VEL) = par[2])
        Check("Generic nivel " par[1] ": resist " par[3], StatMin(q, RES) = par[3])
        Check("Generic nivel " par[1] ": requisito <= nivel", Get(q, "query", "filters", "req_filters", "filters", "lvl", "max") = par[1])
        if (par[1] = 35)
            ejemplos.Push(["Generic (botas) nivel 35", url, d["json"]])
    } catch as e {
        Check("Generic nivel " par[1], false, e.Message)
    }
}

; Arma por clase (Map de ToMap, objeto tipo GameState, ascendencia sola)
url := tl.UrlFor("COMPRA: Cambia de arma {trade:arma}", Map("nivel", 30, "clase", "Invoker", "claseBase", "Monk"))
d := Decodificar(url), q := d["q"]
Check("arma Monk/Invoker 30 -> quarterstaff pdps 65", Get(q, "query", "filters", "type_filters", "filters", "category", "option") = "weapon.warstaff"
    && Get(q, "query", "filters", "equipment_filters", "filters", "pdps", "min") = 65, d["json"])
Check("arma: estructura", Validar(q) = "", Validar(q))
Check("Resolve arma con solo ascendencia", tl.Resolve("arma", Map("clase", "Gemling Legionnaire")) = "ballesta")
Check("Resolve arma con GameState", tl.Resolve("arma", FakeGS(40, "Stormweaver", "Sorceress")) = "baston_hechizos")
Check("Title arma Huntress", InStr(tl.Title("arma", Map("clase", "Huntress")), "Lanza"))
Check("arma sin clase = vacío", tl.UrlFor("x {trade:arma}", Map("nivel", 30)) = "")
url := tl.UrlFor("COMPRA: bastón {trade:arma}", FakeGS(40, "Stormweaver", "Sorceress"))
d := Decodificar(url), q := d["q"]
cnt := Get(q, "query", "stats", 2)
Check("arma Sorceress 40 -> staff con grupo count +3", Get(q, "query", "filters", "type_filters", "filters", "category", "option") = "weapon.staff"
    && cnt is Map && cnt["type"] = "count" && cnt["filters"].Length = 6 && cnt["filters"][1]["value"]["min"] = 3, d["json"])
Check("arma Sorceress: ilvl 36", Get(q, "query", "filters", "type_filters", "filters", "ilvl", "min") = 36)
Check("arma Sorceress: estructura", Validar(q) = "", Validar(q))
ejemplos.Push(["arma Sorceress/Stormweaver nivel 40", url, d["json"]])

; Anillo con base exacta
url := tl.UrlFor("COMPRA: Anillo Sapphire {trade:anillo_frio}", Map("nivel", 14))
d := Decodificar(url), q := d["q"]
Check("anillo_frio: type Sapphire Ring + res frío 20", Get(q, "query", "type") = "Sapphire Ring"
    && StatMin(q, "pseudo.pseudo_total_cold_resistance") = 20 && InStr(url, "Sapphire%20Ring"))
Check("anillo_frio: estructura", Validar(q) = "", Validar(q))
ejemplos.Push(["anillo_frio nivel 14", url, d["json"]])

; soporte: sin requisito de nivel
d := Decodificar(tl.UrlFor("x {trade:soporte}", Map("nivel", 20))), q := d["q"]
Check("soporte: sin req_filters", !Get(q, "query", "filters").Has("req_filters") && Validar(q) = "", d["json"])

; Liga desde config (Map) y desde config.ini en otra carpeta
tl2 := TradeLinks(appDir, Map("comercio", Map("liga", "HC Conquerors of Wraeclast")))
tl2.Load()
url := tl2.Generic(Map("nivel", 20))
Check("liga de cfg con espacios en la ruta", InStr(url, "/trade2/search/poe2/HC%20Conquerors%20of%20Wraeclast?q="), url)
tmp := A_Temp "\tl_test_" A_TickCount
DirCreate(tmp "\data")
FileAppend("[comercio]`r`nliga=Liga Ñandú`r`n", tmp "\config.ini", "UTF-16")
tl3 := TradeLinks(tmp, Map("general", Map()))
c3 := tl3.Load()
url := tl3.Generic(Map("nivel", 50))
Check("sin comercio.txt: botas por defecto", c3 >= 1 && url != "" && tl3.avisos.Length = 1)
Check("liga leída de config.ini (UTF-16) y codificada UTF-8", InStr(url, "/poe2/Liga%20%C3%91and%C3%BA?q="), url)
d := Decodificar(url)
Check("liga decodificada", d["liga"] == "Liga Ñandú" && StatMin(d["q"], VEL) = 25 && Validar(d["q"]) = "")
try DirDelete(tmp, true)

; ---------------------------------------------------------------- todos los presets x niveles x clases
total := 0, malos := 0, primero := ""
clases := ["Monk", "Mercenary", "Ranger", "Huntress", "Warrior", "Witch", "Sorceress", "Druid", "Duelist", "Shadow"]
for nombre in tl.PresetNames() {
    for nivel in [0, 1, 8, 15, 16, 22, 33, 40, 46, 55, 65, 80, 100] {
        for cl in clases {
            url := tl.UrlForPreset(nombre, Map("nivel", nivel, "clase", cl))
            if (url = "") {
                malos++, primero := primero ? primero : nombre "/" nivel "/" cl " vacío"
                continue
            }
            total++
            try {
                d := Decodificar(url)
                r := Validar(d["q"])
                if (r != "" || !InStr(d["json"], '"status":{"option":"securable"}'))
                    malos++, primero := primero ? primero : nombre "/" nivel ": " r
                if (StrLen(url) > 2000)
                    malos++, primero := primero ? primero : nombre " URL demasiado larga " StrLen(url)
            } catch as e {
                malos++, primero := primero ? primero : nombre "/" nivel ": " e.Message
            }
            if (nombre != "arma")
                break       ; la clase solo importa al preset "arma"
        }
    }
}
Check("todos los presets: " total " URLs válidas con securable", malos = 0 && total > 300, primero)

; ---------------------------------------------------------------- etiquetas de general_niveles.txt (si aún existe)
txt := FileExist(appDir "\consejos\general_niveles.txt") ? FileRead(appDir "\consejos\general_niveles.txt", "UTF-8") : ""
etiquetas := 0, rotas := ""
loop parse txt, "`n", "`r" {
    if !InStr(A_LoopField, "{trade:") || SubStr(A_LoopField, 1, 1) = "#"
        continue
    etiquetas++
    t := TradeLinks.Tag(A_LoopField)
    if !RegExMatch(A_LoopField, "^!?COMPRA:")
        rotas .= " [no es COMPRA] " t
    if !tl.presets.Has(t) || tl.UrlFor(A_LoopField, Map("nivel", 30, "clase", "Monk")) = ""
        rotas .= " " t
    if (StrLen(TradeLinks.Strip(SubStr(A_LoopField, InStr(A_LoopField, ":") + 1))) > 115)
        rotas .= " [largo]"
}
if (txt != "")
    Check("general_niveles.txt: " etiquetas " etiquetas, todas con preset", etiquetas >= 15 && rotas = "", rotas)

; ================================================================ bases de la build (JSON v1, SPEC_V3)
; Valida una consulta de base: securable, type, filtros de stats con o sin mínimo, categoría
ValidarBase(q) {
    if !(q is Map) || !q.Has("query") || !q.Has("sort")
        return "sin query/sort"
    qq := q["query"]
    if (Get(qq, "status", "option") !== "securable")
        return "status no es securable"
    if !(qq.Has("stats") && qq["stats"] is Array && qq["stats"].Length >= 1 && qq["stats"][1]["type"] = "and")
        return "stats no es array con un grupo and"
    for g in qq["stats"] {
        if !(g is Map && g.Has("type") && g.Has("filters") && g["filters"] is Array)
            return "grupo de stats mal formado"
        if (g["type"] = "count" && !(Get(g, "value", "min") >= 1 && g["filters"].Length >= 2))
            return "grupo count mal formado"
        if !(g["type"] = "and" || g["type"] = "count")
            return "tipo de grupo raro " g["type"]
        for f in g["filters"] {
            if !(f.Has("id") && RegExMatch(f["id"], "^(explicit|implicit|pseudo)\.[a-z0-9_]+$"))
                return "id de stat raro"
            if (f.Has("value") && !(f["value"] is Map && f["value"].Has("min") && IsNumber(f["value"]["min"])))
                return "value sin min numérico"
            if !(f.Has("disabled") && f["disabled"] = false)
                return "filtro sin disabled:false"
        }
    }
    fl := qq["filters"]
    if !(fl is Map)
        return "sin filters"
    for g, v in fl {
        if !(g = "type_filters" || g = "equipment_filters" || g = "req_filters")
            return "grupo de filtros raro " g
        if !(v is Map && v.Has("filters") && v["filters"] is Map && v["filters"].Count >= 1)
            return "grupo " g " sin filters"
        for k, x in v["filters"]
            if !(x is Map && (x.Has("min") || x.Has("max") || x.Has("option")))
                return "filtro " g "." k " vacío"
    }
    cg := Get(qq, "filters", "type_filters", "filters", "category", "option")
    if (cg != "" && !RegExMatch(cg, "^((weapon|armour|accessory|flask)\.[a-z]+|jewel|flask)$"))
        return "categoría rara " cg
    if (q["sort"]["price"] != "asc")
        return "sort raro"
    return ""
}
Cat(q) => Get(q, "query", "filters", "type_filters", "filters", "category", "option")
; Map id -> min ("" si sin mínimo) de los grupos and
AndStats(q) {
    m := Map()
    for f in q["query"]["stats"][1]["filters"]
        m[f["id"]] := f.Has("value") ? f["value"]["min"] : ""
    return m
}
BaseQ(tl, b, nivel) {
    url := tl.UrlForBase(b, nivel)
    d := Decodificar(url)
    d["url"] := url
    return d
}
B(hueco, base, ilvl := 0, nvp := 0, stats := "") => Map("hueco", hueco, "base", base, "nivel_objeto", ilvl,
    "nivel_personaje", nvp, "stats", stats is Array ? stats : (stats = "" ? [] : StrSplit(stats, ",", " ")), "nota", "")

tlb := TradeLinks(appDir, Map("comercio", Map("liga", "Standard")))
tlb.Load()

; ---- ejemplo del SPEC: Crackling Quarterstaff, nivel 8
d := BaseQ(tlb, B("arma", "Crackling Quarterstaff", 10, 8, "dano_fisico, velocidad_ataque"), 8), q := d["q"]
Check("base Quarterstaff: estructura", ValidarBase(q) = "", ValidarBase(q) " " d["json"])
Check("base Quarterstaff: securable en el JSON", InStr(d["json"], '"status":{"option":"securable"}'))
Check("base Quarterstaff: type exacto", Get(q, "query", "type") == "Crackling Quarterstaff")
Check("base Quarterstaff: categoría weapon.warstaff", Cat(q) = "weapon.warstaff", Cat(q))
Check("base Quarterstaff: sin únicos", Get(q, "query", "filters", "type_filters", "filters", "rarity", "option") = "nonunique")
Check("base Quarterstaff: ilvl >= 10", Get(q, "query", "filters", "type_filters", "filters", "ilvl", "min") = 10)
Check("base Quarterstaff: requisito <= 8+2", Get(q, "query", "filters", "req_filters", "filters", "lvl", "max") = 10)
Check("base Quarterstaff: pdps (dos manos) >= 12", Get(q, "query", "filters", "equipment_filters", "filters", "pdps", "min") = 12, d["json"])
Check("base Quarterstaff: vel. ataque local >= 5", AndStats(q).Get("explicit.stat_210067635", "x") = 5)
ejemplos.Push(["UrlForBase arma Crackling Quarterstaff (ilvl 10, nivel 8)", d["url"], d["json"]])

; ---- botas del equipo final, nivel 50
d := BaseQ(tlb, B("botas", "Hunting Boots", 0, 0, "ms, vida, res_elem"), 50), q := d["q"]
st := AndStats(q)
Check("base botas: estructura + armour.boots", ValidarBase(q) = "" && Cat(q) = "armour.boots", ValidarBase(q))
Check("base botas: ms 25, vida 50, res_elem 40", st.Get("explicit.stat_2250533757", "") = 25 && st.Get("pseudo.pseudo_total_life", "") = 50
    && st.Get("pseudo.pseudo_total_elemental_resistance", "") = 40, d["json"])
Check("base botas: requisito <= 52 y sin ilvl", Get(q, "query", "filters", "req_filters", "filters", "lvl", "max") = 52
    && Get(q, "query", "filters", "type_filters", "filters", "ilvl") = "")
ejemplos.Push(["UrlForBase botas Hunting Boots (nivel 50)", d["url"], d["json"]])

; ---- UrlForBaseName = UrlForBase
u1 := tlb.UrlForBase(B("anillo2", "Sapphire Ring", 20, 18, "res_frio, mana"), 18)
u2 := tlb.UrlForBaseName("Sapphire Ring", "anillo2", 20, 18, ["res_frio", "mana"])
Check("UrlForBaseName = UrlForBase", u1 != "" && u1 == u2)
q := Decodificar(u1)["q"]
Check("anillo2 -> accessory.ring, res frío 15, maná 20", Cat(q) = "accessory.ring" && AndStats(q).Get("pseudo.pseudo_total_cold_resistance", "") = 15
    && AndStats(q).Get("explicit.stat_1050105434", "") = 20)
Check("stats como texto con comas", tlb.UrlForBaseName("Sapphire Ring", "anillo2", 20, 18, "res_frio, mana") == u1)

; ---- categoría por base
casos := [
    ["arma", "Crackling Quarterstaff", "weapon.warstaff"], ["arma", "Long Quarterstaff", "weapon.warstaff"],
    ["arma", "Ashen Staff", "weapon.staff"], ["arma", "Gelid Staff", "weapon.staff"],
    ["arma", "Makeshift Crossbow", "weapon.crossbow"], ["arma", "Crude Bow", "weapon.bow"], ["arma", "Shortbow", "weapon.bow"],
    ["arma", "Hunting Spear", "weapon.spear"], ["arma", "Wolf Talisman", "weapon.talisman"],
    ["arma", "Rattling Sceptre", "weapon.sceptre"], ["arma", "Withered Wand", "weapon.wand"],
    ["arma", "Wooden Club", "weapon.onemace"], ["arma", "Smithing Hammer", "weapon.onemace"], ["arma", "Slim Mace", "weapon.onemace"],
    ["arma", "Felled Greatclub", "weapon.twomace"], ["arma", "Forge Maul", "weapon.twomace"], ["arma", "Cultist Greathammer", "weapon.twomace"],
    ["arma", "Glass Shank", "weapon.dagger"], ["arma", "Simple Dagger", "weapon.dagger"],
    ["arma", "Shortsword", "weapon.onesword"], ["arma", "Iron Greatsword", "weapon.twosword"],
    ["arma", "Rusted Hatchet", "weapon.oneaxe"], ["arma", "Splitting Greataxe", "weapon.twoaxe"],
    ["arma", "Twin Claw", "weapon.claw"], ["arma", "Iron Flail", "weapon.flail"], ["arma", "Cosa Rara", ""],
    ["arma2", "Wooden Buckler", "armour.buckler"], ["arma2", "Splintered Tower Shield", "armour.shield"],
    ["arma2", "Hardwood Targe", "armour.shield"], ["arma2", "Twig Focus", "armour.focus"],
    ["arma2", "Broadhead Quiver", "armour.quiver"], ["arma2", "Simple Dagger", "weapon.dagger"],
    ["casco", "Rusted Greathelm", "armour.helmet"], ["pechera", "Rusted Cuirass", "armour.chest"],
    ["guantes", "Stocky Mitts", "armour.gloves"], ["botas", "Hunting Shoes", "armour.boots"],
    ["cinturon", "Heavy Belt", "accessory.belt"], ["cinturón", "Heavy Belt", "accessory.belt"],
    ["amuleto", "Solar Amulet", "accessory.amulet"], ["anillo", "Iron Ring", "accessory.ring"], ["anillo2", "Ruby Ring", "accessory.ring"],
    ["joya", "Sapphire", "jewel"], ["frasco", "Lesser Life Flask", "flask.life"], ["frasco", "Lesser Mana Flask", "flask.mana"],
    ["frasco", "Raro", "flask"], ["charm", "Thawing Charm", ""], ["boots", "Hunting Shoes", "armour.boots"],
    ["Ring2", "Ruby Ring", "accessory.ring"], ["offhand", "Twig Focus", "armour.focus"]]
mal := ""
for c in casos {
    got := tlb.Categoria(c[1], c[2])
    if (got != c[3])
        mal .= " [" c[1] "/" c[2] " -> " got " (esperado " c[3] ")]"
    q := Decodificar(tlb.UrlForBaseName(c[2], c[1], 5, 10, ["vida"]))["q"]
    if (Cat(q) != c[3] || Get(q, "query", "type") != c[2] || ValidarBase(q) != "")
        mal .= " [URL " c[1] "/" c[2] ": " Cat(q) " " ValidarBase(q) "]"
}
Check("categoría por base y hueco (" casos.Length " casos)", mal = "", mal)

; ---- stats según el hueco
Check("es en pechera -> mod local de ES (flat o %)", tlb.StatFiltro("es", "pechera", "Silk Robe") = "explicit.stat_4052037485|explicit.stat_4015621042")
Check("es en amuleto -> +max ES", tlb.StatFiltro("es", "amuleto", "Lapis Amulet") = "explicit.stat_3489782002")
Check("armadura en casco -> mod local", InStr(tlb.StatFiltro("armadura", "casco", "Rusted Greathelm"), "explicit.stat_3484657501|"))
Check("dano_fisico arma -> pdps, anillo -> añade físico", tlb.StatFiltro("dano_fisico", "arma", "Ashen Staff") = "filtro:equipment_filters.pdps"
    && tlb.StatFiltro("dano_fisico", "anillo", "Iron Ring") = "explicit.stat_3032590688")
Check("espiritu en cetro -> propiedad spirit", tlb.StatFiltro("espiritu", "arma", "Rattling Sceptre") = "filtro:equipment_filters.spirit"
    && tlb.StatFiltro("espiritu", "amuleto", "Solar Amulet") = "explicit.stat_3981240776")
Check("pdps una mano < dos manos (nivel 40)", tlb.Minimo("dano_fisico", 40, "arma", "Slim Mace") = 50 && tlb.Minimo("dano_fisico", 40, "arma", "Forge Maul") = 80)
Check("nivel_hechizos staff 55 -> 3, varita -> 1", tlb.Minimo("nivel_hechizos", 55, "arma", "Ashen Staff") = 3 && tlb.Minimo("nivel_hechizos", 55, "arma", "Withered Wand") = 1)
Check("sin mínimo por debajo del primer tramo / sin nivel", tlb.Minimo("vida", 0, "botas") = "" && tlb.Minimo("vida_al_matar", 50, "anillo") = "")

d := BaseQ(tlb, B("pechera", "Silk Robe", 30, 28, "es, vida, res_fuego, res_rayo, nivel_hechizos"), 28), q := d["q"]
cnt := Get(q, "query", "stats", 2)
Check("pechera ES: grupo count sin mínimo + vida 20 + res", ValidarBase(q) = "" && cnt is Map && cnt["type"] = "count"
    && cnt["filters"].Length = 2 && !cnt["filters"][1].Has("value") && AndStats(q).Get("pseudo.pseudo_total_life", "") = 20
    && AndStats(q).Get("pseudo.pseudo_total_fire_resistance", "") = 20, d["json"])

; ---- alias raros: desconocidos, con mínimo, repetidos, con tildes
d := BaseQ(tlb, B("botas", "Hunting Shoes", 5, 5, ["ms", "vel", "vida:77", "no_existe", "Daño_Físico", "", "res_ELEM 33"]), 5), q := d["q"]
st := AndStats(q)
Check("alias: desconocido ignorado, repetido una vez, mínimo explícito", ValidarBase(q) = "" && st.Count = 4
    && st.Get("pseudo.pseudo_total_life", "") = 77 && st.Get("explicit.stat_2250533757", "") = 10
    && st.Get("pseudo.pseudo_total_elemental_resistance", "") = 33 && st.Has("explicit.stat_3032590688"), d["json"])

; ---- sin nivel del personaje: usa nivel_personaje de la base
q := Decodificar(tlb.UrlForBase(B("guantes", "Stocky Mitts", 12, 14, "velocidad_ataque"), 0))["q"]
Check("nivelPj 0 -> requisito <= nivel_personaje + 2", Get(q, "query", "filters", "req_filters", "filters", "lvl", "max") = 16
    && AndStats(q).Get("explicit.stat_681332047", "") = 5)
q := Decodificar(tlb.UrlForBase(B("guantes", "Stocky Mitts"), Map("nivel", 0)))["q"]
Check("sin ningún nivel -> sin requisito ni mínimos", Get(q, "query", "filters").Has("req_filters") = false && ValidarBase(q) = "")
Check("entradas malas -> vacío", tlb.UrlForBase("", 10) = "" && tlb.UrlForBase(Map(), 10) = "" && tlb.UrlForBaseName("", "", 0, 0) = "")
Check("hueco solo (sin base) -> búsqueda por categoría", InStr(tlb.UrlForBaseName("", "botas", 0, 20, ["ms"]), "?q=") > 0)

; ---- todas las URLs: alias x huecos x niveles
alias := tlb.Alias()
huecos := [["arma", "Crackling Quarterstaff"], ["arma", "Withered Wand"], ["arma", "Makeshift Crossbow"], ["arma", "Rattling Sceptre"],
    ["arma2", "Twig Focus"], ["arma2", "Wooden Buckler"], ["arma2", "Broadhead Quiver"], ["casco", "Rusted Greathelm"],
    ["pechera", "Silk Robe"], ["guantes", "Stocky Mitts"], ["botas", "Hunting Shoes"], ["cinturon", "Heavy Belt"],
    ["amuleto", "Solar Amulet"], ["anillo", "Iron Ring"], ["anillo2", "Ruby Ring"], ["frasco", "Lesser Life Flask"],
    ["charm", "Thawing Charm"], ["joya", "Ruby"]]
total := 0, malos := 0, primero := ""
for h in huecos {
    for nivel in [0, 1, 12, 33, 60, 100] {
        url := tlb.UrlForBase(B(h[1], h[2], nivel, nivel, alias), nivel)
        total++
        try {
            d := Decodificar(url)
            r := ValidarBase(d["q"])
            if (r = "" && !InStr(d["json"], '"status":{"option":"securable"}'))
                r := "sin securable literal"
            if (r = "" && Get(d["q"], "query", "type") != h[2])
                r := "type distinto"
            if (r = "" && Cat(d["q"]) != tlb.Categoria(h[1], h[2]))
                r := "categoría distinta"
            if (r = "" && StrLen(url) > 8000)
                r := "URL demasiado larga " StrLen(url)
            if (r != "")
                malos++, primero := primero ? primero : h[2] "/" nivel ": " r
        } catch as e {
            malos++, primero := primero ? primero : h[2] "/" nivel ": " e.Message
        }
        for a in alias {        ; y una URL por alias suelto
            url := tlb.UrlForBase(B(h[1], h[2], nivel, nivel, [a]), nivel)
            total++
            try {
                r := ValidarBase(Decodificar(url)["q"])
                if (r != "")
                    malos++, primero := primero ? primero : h[2] "/" a "/" nivel ": " r
            } catch as e {
                malos++, primero := primero ? primero : h[2] "/" a "/" nivel ": " e.Message
            }
        }
    }
}
Check("bases: " total " URLs válidas (JSON, securable, type, categoría)", malos = 0 && total > 3000, primero)

; ---- data\comercio_alias.md documenta todos los alias (y solo esos)
md := FileExist(appDir "\data\comercio_alias.md") ? FileRead(appDir "\data\comercio_alias.md", "UTF-8") : ""
enMd := Map()
pos := 1
while (pos := RegExMatch(md, "m)^\|\s*``([a-z0-9_]+)``\s*\|", &mm, pos)) {
    enMd[mm[1]] := true
    pos += mm.Len
}
faltan := "", sobran := ""
for a in alias
    if !enMd.Has(a)
        faltan .= " " a
for a in enMd
    if !tlb.stats.Has(a)
        sobran .= " " a
Check("comercio_alias.md: " enMd.Count " alias, todos en [stats]", md != "" && faltan = "" && sobran = "", "faltan:" faltan " sobran:" sobran)
faltan := ""
for a in ["vida", "es", "armadura", "evasion", "res_fuego", "res_frio", "res_rayo", "res_caos", "res_elem", "ms", "dano_fisico",
    "velocidad_ataque", "crit", "nivel_hechizos", "nivel_proyectiles", "nivel_cuerpo_a_cuerpo", "espiritu", "mana", "regen_mana",
    "destreza", "fuerza", "inteligencia", "velocidad_lanzamiento", "dano_elemental_ataques", "dano_hechizos", "huecos_runa"]
    if !tlb.stats.Has(a)
        faltan .= " " a
Check("alias pedidos para builds presentes", faltan = "", faltan)

; ---------------------------------------------------------------- Open (sin abrir nada real)
Check("Open rechaza URLs ajenas", !tl.Open("https://example.com/x") && !tl.Open("") && !tl.Open("http://www.pathofexile.com/trade2/x"))

for e in ejemplos {
    Out("EJEMPLO " e[1])
    Out("URL " e[2])
    Out("JSON " e[3])
}
Out("")
Out("RESULTADO: " gPass " PASS, " gFail " FAIL")
ExitApp(gFail ? 1 : 0)
