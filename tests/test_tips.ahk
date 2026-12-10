#Requires AutoHotkey v2.0
#Include ..\lib\Tips.ahk
; Test de Tips.ahk — imprime PASS/FAIL por stdout (FileAppend a "*").
; Uso: AutoHotkey64.exe /ErrorStdOut test_tips.ahk [carpeta_consejos_reales]

global gPass := 0, gFail := 0

Out(s) {
    FileAppend(s "`n", "*", "UTF-8")
}

Texts(arr) {
    s := ""
    for _, c in arr
        s .= (s = "" ? "" : " || ") c["texto"]
    return s
}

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

St(nivel, clase, areaId, acto := "") {
    return Map("nivel", nivel, "clase", clase, "areaId", areaId, "acto", acto)
}

; ------------------------------------------------------------ preparación --
dir := A_Temp "\poe2tips_test_" A_TickCount
DirCreate(dir "\consejos")

general := "
(
# comentario de cabecera
HAZ: linea antes de cabecera (ignorada)
[siempre]
INFO: Siempre visible
[nivel 1-10]
HAZ: Nivel bajo
[nivel 20 - 30]
HAZ: Rango veinte
COMPRA: Botas con velocidad
!VIGILA: Resistencias al cap
[nivel 27]
INFO: Exacto 27
[zona G2_8]
HAZ: Zona G2_8
[zona g2_4_1, G2_8]
VIGILA: Varias zonas minúsculas
[acto 2]
HAZ: Acto dos
[acto I1]
HAZ: Interludio uno
[clase Monk nivel 1-20]
HAZ: Monk bajo
[clase monk nivel 21-40]
haz: Monk medio ñ áéí
[clase Gemling Legionnaire]
HAZ: Gemling
[clase Gemling Legionnaire nivel 1-30]
HAZ: Gemling combo
[cosa rara]
HAZ: bajo cabecera inválida
[nivel abc]
HAZ: nivel inválido
[evento subida nivel 27]
!HAZ: Evento subida 27
[evento muerte]
VIGILA: Has muerto
[evento zona G2_8]
INFO: Entraste en G2_8
[evento zona]
INFO: Entraste en zona cualquiera
[siempre]   # comentario tras cabecera
linea basura sin formato
HAZ:
FOO: no válido
[0.5] parece cabecera pero no
INFO: Siempre visible
HAZ: Zona G2_8
)"
FileAppend(general, dir "\consejos\a_general.txt", "UTF-8")          ; con BOM
FileAppend("[clase Monk]`r`n! HAZ: Monk con CRLF`r`n", dir "\consejos\b_crlf.txt", "UTF-8-RAW")

notas := "
(
[nivel 25-30]
HAZ: Nota usuario rango
[zona G2_8]
!VIGILA: Nota usuario importante zona
)"
FileAppend(notas, dir "\mis_notas.txt", "UTF-8-RAW")                  ; sin BOM

; ------------------------------------------------------------------ casos --
t := Tips(dir "\consejos", dir "\mis_notas.txt")
n := t.Load()
s := t.Stats()
Out("INFO stats: archivos=" s["archivos"] " bloques=" s["bloques"] " consejos=" s["consejos"] " ignoradas=" s["ignoradas"] " errores=" s["errores"])
Check("bloques cargados", n, 20)
Check("líneas ignoradas", s["ignoradas"], 9)

r := t.Get(St(27, "Monk", "G2_8", "2"))
Check("27 Monk G2_8 a2: haz", Texts(r["haz"]), "Nota usuario rango || Monk con CRLF || Zona G2_8 || Acto dos || Monk medio ñ áéí || Rango veinte")
Check("27 Monk G2_8 a2: compra", Texts(r["compra"]), "Botas con velocidad")
Check("27 Monk G2_8 a2: vigila", Texts(r["vigila"]), "Nota usuario importante zona || Resistencias al cap || Varias zonas minúsculas")
Check("27 Monk G2_8 a2: info", Texts(r["info"]), "Exacto 27 || Siempre visible")
Check("campos: fuente usuario", r["haz"][1]["fuente"], "usuario")
Check("campos: archivo", r["haz"][1]["archivo"], "mis_notas.txt")
Check("campos: importante", r["vigila"][1]["importante"], true)
Check("campos: no importante", r["haz"][3]["importante"], false)
Check("campos: fuente general", r["haz"][3]["fuente"], "general")

r := t.Get(St(5, "gemling legionnaire", "p1_1", "I1"))
Check("5 Gemling P1_1 I1: haz", Texts(r["haz"]), "Interludio uno || Gemling || Gemling combo || Nivel bajo || Zona G2_8")
Check("5 Gemling: info", Texts(r["info"]), "Siempre visible")

r := t.Get(St(15, "Monk", "G2_1", ""))
Check("acto deducido de areaId", Texts(r["haz"]), "Monk con CRLF || Acto dos || Monk bajo || Zona G2_8")
r := t.Get(St(15, "Ranger", "G3_1", 2))
Check("acto entero 2", Texts(r["haz"]), "Acto dos || Zona G2_8")
r := t.Get(Map("nivel", "33", "clase", "Invoker", "claseBase", "Monk", "areaId", "G1_1", "acto", "Acto 1"))
Check("claseBase casa [clase Monk]", Texts(r["haz"]), "Monk con CRLF || Monk medio ñ áéí || Zona G2_8")

Check("evento subida 27", Texts(t.Events("subida", St(27, "Monk", "G2_8"))), "Evento subida 27")
Check("evento subida 26", Texts(t.Events("subida", St(26, "Monk", "G2_8"))), "")
Check("evento muerte", Texts(t.Events("muerte", St(3, "Monk", "G1_1"))), "Has muerto")
Check("evento zona G2_8", Texts(t.Events("zona", St(27, "Monk", "g2_8"))), "Entraste en G2_8 || Entraste en zona cualquiera")
Check("evento zona otra", Texts(t.Events("zona", St(27, "Monk", "G1_1"))), "Entraste en zona cualquiera")
Check("evento desconocido", Texts(t.Events("bailar", St(27, "Monk", "G1_1"))), "")
ev := t.Events("subida", St(27, "Monk", "G2_8"))
Check("evento importante+tipo", (ev.Length ? ev[1]["importante"] " " ev[1]["tipo"] : ""), "1 haz")

; robustez
r := t.Get(Map())
Check("estado vacío", Texts(r["info"]), "Siempre visible")
r := t.Get("no es un map")
Check("estado no-Map (solo [siempre])", Texts(r["haz"]), "Zona G2_8")
t2 := Tips(dir "\no_existe", dir "\tampoco.txt")
Check("carpeta inexistente", t2.Load(), 0)
Check("carpeta inexistente Get", Texts(t2.Get(St(10, "Monk", "G1_1"))["haz"]), "")
Check("carpeta inexistente NeedsReload", t2.NeedsReload(), false)

; recarga automática
Check("NeedsReload tras Load", t.NeedsReload(), false)
FileAppend("`n[nivel 99]`nHAZ: nueva`n", dir "\mis_notas.txt", "UTF-8-RAW")
Check("NeedsReload tras editar notas", t.NeedsReload(), true)
t.Load()
Check("NeedsReload tras recargar", t.NeedsReload(), false)
FileAppend("[siempre]`nINFO: archivo nuevo`n", dir "\consejos\c_nuevo.txt", "UTF-8")
Check("NeedsReload archivo nuevo", t.NeedsReload(), true)
t.Load()
FileDelete(dir "\consejos\c_nuevo.txt")
Check("NeedsReload archivo borrado", t.NeedsReload(), true)

try DirDelete(dir, true)

; ------------------------------------------- consejos reales (opcional) --
real := A_Args.Length ? A_Args[1] : A_ScriptDir "\..\consejos"
if DirExist(real) {
    tr := Tips(real, real "\..\mis_notas.txt")
    tr.Load()
    s := tr.Stats()
    Out("INFO consejos reales: archivos=" s["archivos"] " bloques=" s["bloques"] " consejos=" s["consejos"] " ignoradas=" s["ignoradas"] " errores=" s["errores"])
    for _, l in tr.ignoradas
        Out("     ignorada " l)
    r := tr.Get(St(27, "Monk", "G2_8", "2"))
    Out("INFO reales 27 Monk G2_8: haz=" r["haz"].Length " compra=" r["compra"].Length " vigila=" r["vigila"].Length " info=" r["info"].Length)
}

Out("RESULT " gPass " PASS, " gFail " FAIL")
ExitApp(gFail ? 1 : 0)
