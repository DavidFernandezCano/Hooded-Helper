#Requires AutoHotkey v2.0
#Include ..\lib\Json.ahk
; Test de Json.ahk — imprime PASS/FAIL por stdout. Uso: tests\ejecutar_pruebas.ps1 -Solo test_json

global gPass := 0, gFail := 0

Out(s) {
    FileAppend(s "`n", "*", "UTF-8")
}

Check(nombre, got, esperado) {
    global gPass, gFail
    if (Type(got) == Type(esperado) && got == esperado) {
        gPass += 1
        Out("PASS " nombre)
    } else {
        gFail += 1
        Out("FAIL " nombre "`n     esperado: [" esperado "] (" Type(esperado) ")`n     obtenido: [" got "] (" Type(got) ")")
    }
}

ExpectError(nombre, texto, debeContener) {
    global gPass, gFail
    try {
        Json.Load(texto)
        gFail += 1
        Out("FAIL " nombre " (no lanzó error)")
    } catch Error as e {
        if InStr(e.Message, debeContener, true) && InStr(e.Message, "JSON: ") = 1 {
            gPass += 1
            Out("PASS " nombre "  → " e.Message)
        } else {
            gFail += 1
            Out("FAIL " nombre "`n     esperado contener: [" debeContener "]`n     obtenido: [" e.Message "]")
        }
    }
}

Now() {
    static f := 0
    if !f
        DllCall("QueryPerformanceFrequency", "Int64*", &f)
    DllCall("QueryPerformanceCounter", "Int64*", &c := 0)
    return c * 1000 / f
}

; --- normales
o := Json.Load('{"nombre": "Ice Strike", "Nombre": "otro", "nivel": 12, "activo": true, "x": false, "nada": null, "lista": [1, 2.5, "tres"]}')
Check("es Map", o is Map, true)
Check("es Json.Obj", o is Json.Obj, true)
Check("cadena", o["nombre"], "Ice Strike")
Check("mayúsculas distintas", o["Nombre"], "otro")
Check("Count", o.Count, 7)
Check("entero", o["nivel"], 12)
Check("true→1", o["activo"], 1)
Check("false→0", o["x"], 0)
Check("null→''", o["nada"], "")
Check("array", o["lista"] is Array, true)
Check("array len", o["lista"].Length, 3)
Check("float", o["lista"][2], 2.5)
Check("Has", o.Has("lista") && !o.Has("LISTA"), true)
ks := ""
for k in o
    ks .= k ","
Check("orden de inserción (Load)", ks, "nombre,Nombre,nivel,activo,x,nada,lista,")
ks := ""
for k, v in o
    ks .= k "=" (IsObject(v) ? "[]" : v) ","
Check("enum k,v", ks, "nombre=Ice Strike,Nombre=otro,nivel=12,activo=1,x=0,nada=,lista=[],")
Check("raíz array", Json.Load(" [ ] ").Length, 0)
Check("raíz objeto vacío", Json.Load("{}").Count, 0)
Check("raíz string", Json.Load('"hola"'), "hola")
Check("raíz número", Json.Load(" 42 "), 42)
Check("raíz true", Json.Load("true"), 1)
Check("raíz null", Json.Load("null"), "")
Check("BOM inicial", Json.Load(Chr(0xFEFF) '{"a":1}')["a"], 1)
Check("espacios y CRLF", Json.Load("{`r`n`t" '"a"' " :`r`n [ 1 ,2 ] }")["a"][2], 2)
Check("clave duplicada: gana la última", Json.Load('{"a":1,"a":2}')["a"], 2)

; --- números
Check("negativo", Json.Load("-17"), -17)
Check("cero", Json.Load("0"), 0)
Check("-0", Json.Load("-0"), 0)
Check("decimal", Json.Load("3.25"), 3.25)
Check("neg decimal", Json.Load("-0.5"), -0.5)
Check("exponente", Json.Load("1e3"), 1000.0)
Check("exponente E+", Json.Load("2.5E+2"), 250.0)
Check("exponente neg", Json.Load("5e-1"), 0.5)
Check("entero grande", Json.Load("9007199254740993"), 9007199254740993)
Check("entero enorme → float", Json.Load("123456789012345678901234") is Float, true)
Check("tipo entero", Type(Json.Load("[7]")[1]), "Integer")
Check("tipo float", Type(Json.Load("[7.0]")[1]), "Float")

; --- unicode y escapes
Check("ñ literal", Json.Load('"España ñandú"'), "España ñandú")
Check("emoji literal", Json.Load('"a😀b"'), "a😀b")
Check("ñ", Json.Load('"ñ"'), "ñ")
Check("\u par sustituto 😀", Json.Load('"😀"'), "😀")
Check("\u mayúsculas", Json.Load('"Ñ"'), "Ñ")
Check("escapes básicos", Json.Load('"a\"b\\c\/d\ne\tf\rg"'), 'a"b\c/d' "`n" "e`tf`rg")
Check("\b \f", Json.Load('"\b\f"'), Chr(8) Chr(12))
Check("clave con escape", Json.Load('{"cláve":1}').Has("cláve"), true)

; --- anidados profundos
N := 2000
deep := ""
loop N
    deep .= '{"a":['
deep .= '"fondo"'
loop N
    deep .= ']}'
d := Json.Load(deep)
loop N
    d := d["a"][1]
Check("anidado " N " niveles (Load)", d, "fondo")
dd := Json.Load(deep)
Check("anidado " N " niveles (Dump compacto)", Json.Dump(dd, 0), deep)

; --- Dump
o2 := Json.Obj("z", 1, "a", "dos", "m", [1, 2, 3], "vacío", Json.Obj(), "lv", [])
Check("Dump orden + compacto", Json.Dump(o2, 0), '{"z":1,"a":"dos","m":[1,2,3],"vacío":{},"lv":[]}')
Check("Dump indent 2", Json.Dump(Json.Obj("a", 1, "b", Json.Obj("c", [Json.Obj("d", 2)]), "s", ["x", "y"])),
    '{`n  "a": 1,`n  "b": {`n    "c": [`n      {`n        "d": 2`n      }`n    ]`n  },`n  "s": ["x", "y"]`n}')
Check("Dump indent tab", Json.Dump(Json.Obj("a", [1]), "`t"), '{`n`t"a": [1]`n}')
Check("Dump escapes", Json.Dump('a"b\c' "`n`t`r" Chr(1) "/"), '"a\"b\\c\n\t\r\u0001/"')
Check("Dump acentos/emoji sin escapar", Json.Dump("ñÁ€😀"), '"ñÁ€😀"')
Check("Dump float", Json.Dump([1.5, 2.0, -0.25]), '[1.5, 2.0, -0.25]')
Check("Dump string numérico sigue string", Json.Dump(["12"]), '["12"]')
Check("Dump bool/null conservado", Json.Dump(Json.Load('{"p":true,"q":false,"n":1,"z":null,"s":""}'), 0), '{"p":true,"q":false,"n":1,"z":null,"s":""}')
ob := Json.Load('{"p":true}')
ob["p"] := 1
Check("Dump bool tras reasignar → número", Json.Dump(ob, 0), '{"p":1}')
Check("Dump Map normal (orden alfabético)", Json.Dump(Map("b", 1, "a", 2), 0), '{"a":2,"b":1}')
od := Json.Obj("a", 1, "b", 2, "c", 3)
od.Delete("b"), od["d"] := 4, od["a"] := 9
Check("Obj Delete/reasignar mantiene orden", Json.Dump(od, 0), '{"a":9,"c":3,"d":4}')
oc := od.Clone()
oc["e"] := 5
Check("Obj Clone independiente", Json.Dump(od, 0) "|" Json.Dump(oc, 0), '{"a":9,"c":3,"d":4}|{"a":9,"c":3,"d":4,"e":5}')
Check("Dump objeto genérico", Json.Dump({a: 1}, 0), '{"a":1}')
Check("Dump null para huecos", Json.Dump([1, , 3], 0), '[1,null,3]')
Check("Dump array largo multilínea", InStr(Json.Dump(["aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", "cccccccccccccccccccccc"]), "`n  ") > 0, true)

; --- ida y vuelta
src := '{"formato":"hooded-helper-build","version":1,"build":{"nombre":"Ice Strike Invoker","clase":"Monk","resumen":"Frío \"y\" cargas\nñ 😀 \u0007"},'
    . '"tramos":[{"desde":1,"hasta":12,"gemas":[{"habilidad":"Ice Strike","principal":true,"soportes":["Martial Tempo","Primal Armament"],"nota":""}],'
    . '"bases":[],"x":null,"f":-1.25e-3,"big":12345678901,"e":{}}]}'
a1 := Json.Load(src)
t1 := Json.Dump(a1)
a2 := Json.Load(t1)
t2 := Json.Dump(a2)
Check("ida y vuelta Dump(Load(Dump)) idéntico", t2, t1)
Check("ida y vuelta compacto == original salvo números", Json.Dump(a2, 0), StrReplace(StrReplace(src, "\u0007", "\u0007"), "-1.25e-3", Json._Num(-1.25e-3)))
Check("ida y vuelta valores", a2["build"]["resumen"], 'Frío "y" cargas' "`nñ 😀 " Chr(7))
Check("ida y vuelta bool", a2["tramos"][1]["gemas"][1]["principal"], 1)

; --- errores con línea/columna
ExpectError("coma final array", '[1, 2,]', "coma final no permitida antes de ']' (línea 1, col 7)")
ExpectError("coma final objeto", '{"a": 1,`n  }', "coma final no permitida antes de '}' (línea 2, col 3)")
ExpectError("comillas sin cerrar", '{"a": "hola}', "cadena sin cerrar (falta la comilla final) (línea 1, col 7)")
ExpectError("comillas sin cerrar con salto", '{"a": "hola`n, "b": 1}', "cadena sin cerrar (salto de línea dentro de la cadena) (línea 1, col 7)")
ExpectError("basura al final", '{"a": 1}`n`n  xyz', "contenido extra después del JSON ('x') (línea 3, col 3)")
ExpectError("dos raíces", '[1] [2]', "contenido extra después del JSON ('[') (línea 1, col 5)")
ExpectError("texto vacío", '   ', "fin inesperado del texto; se esperaba un valor (línea 1, col 4)")
ExpectError("cierre que falta", '{"a": [1, 2', "fin inesperado del texto; se esperaba ',' o ']' (línea 1, col 12)")
ExpectError("falta dos puntos", '{"a" 1}', "carácter inesperado '1'; se esperaba ':' (línea 1, col 6)")
ExpectError("clave sin comillas", '{a: 1}', "carácter inesperado 'a'; se esperaba una clave entre comillas o '}' (línea 1, col 2)")
ExpectError("falta coma", '[1 2]', "carácter inesperado '2'; se esperaba ',' o ']' (línea 1, col 4)")
ExpectError("cierre equivocado", '[1}', "carácter inesperado '}'; se esperaba ',' o ']' (línea 1, col 3)")
ExpectError("palabra rara", '[tru]', "carácter inesperado 't'; se esperaba un valor o ']' (línea 1, col 2)")
ExpectError("escape no válido", '["ab\x"]', "escape no válido '\x' (línea 1, col 5)")
ExpectError("\u corto", '["\u12"]', "escape \u no válido (se esperaban 4 cifras hexadecimales) (línea 1, col 3)")
ExpectError("número con cero inicial", '[01]', "carácter inesperado '1'; se esperaba ',' o ']' (línea 1, col 3)")
ExpectError("comillas simples", "{'a':1}", "carácter inesperado '''; se esperaba una clave entre comillas o '}' (línea 1, col 2)")
ExpectError("tabulador en cadena", '["a' "`t" 'b"]', "carácter de control no escapado dentro de la cadena (línea 1, col 4)")
try {
    Json.Load("[`n`n   ,]")
} catch Error as e {
    Check("e.JsonLine/JsonCol", e.JsonLine "," e.JsonCol, "3,4")
}

; --- rendimiento (~200 KB)
big := "{`n  " '"items": ['
i := 0
while (StrLen(big) < 205000) {
    i += 1
    big .= (i > 1 ? "," : "") "`n    " '{"id": ' i ', "nombre": "Objeto número ' i ' — ñandú 😀", "precio": ' (i * 1.25) ', "activo": ' (Mod(i, 2) ? "true" : "false")
        . ', "tags": ["arma", "anillo", "amuleto\n\"x\""], "stats": {"vida": ' i ', "maná": -' i ', "nulo": null}}'
}
big .= "`n  ]`n}"
t0 := Now()
bo := Json.Load(big)
tLoad := Now() - t0
t0 := Now()
bd := Json.Dump(bo)
tDump := Now() - t0
Out(Format("INFO tamaño={} KB, items={}, Load={} ms, Dump={} ms", Round(StrLen(big) / 1024), bo["items"].Length, Round(tLoad), Round(tDump)))
Check("rendimiento: items", bo["items"].Length, i)
Check("rendimiento: último item", bo["items"][i]["stats"]["maná"], -i)
Check("Load 200 KB < 1000 ms", tLoad < 1000, true)
Check("Dump 200 KB < 1000 ms", tDump < 1000, true)
Check("ida y vuelta 200 KB", Json.Dump(Json.Load(bd)), bd)

Out("`nRESUMEN: " gPass " PASS, " gFail " FAIL")
ExitApp(gFail ? 1 : 0)
