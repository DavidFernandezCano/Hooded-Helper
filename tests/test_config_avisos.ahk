#Requires AutoHotkey v2.0
#SingleInstance Off
#Include ..\lib\Config.ahk
; Test de Config.ahk v3: sección [avisos], migración de [posicion] avisosX/avisosY, [atajos] ocultarCon,
; NormBuild (.json) y config.ini del programa. Imprime PASS/FAIL. Usa archivos en %TEMP%.
;   Uso: tests\ejecutar_pruebas.ps1 -Solo test_config_avisos
global gPass := 0, gFail := 0
global PROG := A_ScriptDir "\.."
global TMP := A_Temp "\hh_test_config_avisos"
Out(s) => FileAppend(s "`n", "*", "UTF-8")
Check(nombre, got, esperado) {
    global gPass, gFail
    if (got == esperado)
        gPass += 1, Out("PASS " nombre)
    else
        gFail += 1, Out("FAIL " nombre "`n     esperado: [" esperado "]`n     obtenido: [" got "]")
}
Ser(cfg) {
    s := ""
    for sec, m in cfg
        for k, v in m
            s .= sec "." k "=" v "`n"
    return s
}
Av(c) => c["avisos"]["x"] "|" c["avisos"]["y"] "|" c["avisos"]["ancho"] "|" c["avisos"]["maxVisibles"] "|" c["avisos"]["direccion"] "|" c["avisos"]["duracion"] "|" c["avisos"]["duracionImportante"]
try DirDelete(TMP, true)
DirCreate(TMP)

; --- valores por defecto
d := Config.Defaults()
Check("defecto [avisos]", Av(d), "||340|3|abajo|8|15")
Check("defecto ocultarCon", d["atajos"]["ocultarCon"], "M")
Check("defecto liga auto", d["comercio"]["liga"], "auto")
Check("posicion.avisosX/avisosY siguen en Defaults (vacías)", d["posicion"].Has("avisosX") "|" d["posicion"]["avisosX"] "|" d["posicion"]["avisosY"], "1||")
Check("Load sin archivo = Defaults", Ser(Config.Load(TMP "\no.ini")), Ser(d))

; --- config.ini del programa
ini0 := PROG "\config.ini"
Check("config.ini del programa = Defaults", Ser(Config.Load(ini0)), Ser(d))
Check("config.ini del programa en UTF-16", Config._EsUtf16(ini0), true)
t0 := FileRead(ini0)
Check("config.ini del programa = DefaultText (CRLF)", t0 == Config.DefaultText() ? 1 : 0, 1)
Check("config.ini: [avisos] con sus claves", (InStr(t0, "`r`n[avisos]`r`n") && InStr(t0, "`r`nancho=340`r`n") && InStr(t0, "`r`nmaxVisibles=3`r`n")
    && InStr(t0, "`r`ndireccion=abajo`r`n") && InStr(t0, "`r`nduracion=8`r`n") && InStr(t0, "`r`nduracionImportante=15`r`n")) ? 1 : 0, 1)
Check("config.ini: ocultarCon=M y sin avisosX", (InStr(t0, "`r`nocultarCon=M`r`n") && !InStr(t0, "avisosX")) ? 1 : 0, 1)
Check("config.ini: [regex] comentada", InStr(t0, "`r`n[regex]`r`n") ? 1 : 0, 1)

; --- ida y vuelta
ini := TMP "\config.ini"
c := Config.Defaults()
c["avisos"]["x"] := 1500, c["avisos"]["y"] := -20, c["avisos"]["ancho"] := 420, c["avisos"]["maxVisibles"] := 5
c["avisos"]["direccion"] := "arriba", c["avisos"]["duracion"] := 12, c["avisos"]["duracionImportante"] := 30
c["atajos"]["ocultarCon"] := "M,I"
Check("Save", Config.Save(ini, c), true)
c2 := Config.Load(ini)
Check("ida y vuelta Save/Load", Ser(c2), Ser(c))
Check("x, y Integer", Type(c2["avisos"]["x"]) "/" Type(c2["avisos"]["y"]), "Integer/Integer")
Check("ida y vuelta [avisos]", Av(c2), "1500|-20|420|5|arriba|12|30")
Check("Save no escribe avisosX", InStr(FileRead(ini), "avisosX") ? 1 : 0, 0)
c2["avisos"]["x"] := "", c2["avisos"]["y"] := ""
Config.Save(ini, c2)
Check("x, y vacíos = automático", Config.Load(ini)["avisos"]["x"] "|" Config.Load(ini)["avisos"]["y"], "|")

; --- migración desde [posicion] avisosX/avisosY (config.ini de la versión anterior)
iniV := TMP "\config_v2.ini"
Config._EscribirUtf16(iniV, "[general]`nopacidadPanel=70`n[atajos]`nmostrar=F5`n[posicion]`npanelX=10`npanelY=20`navisosX=900`navisosY=140`n")
cv := Config.Load(iniV)
Check("migra avisosX/avisosY a [avisos] x, y", cv["avisos"]["x"] "|" cv["avisos"]["y"], "900|140")
Check("tras migrar, posicion.avisosX/Y vacías", cv["posicion"]["avisosX"] "|" cv["posicion"]["avisosY"], "|")
Check("conserva el resto", cv["posicion"]["panelX"] "|" cv["general"]["opacidadPanel"] "|" cv["atajos"]["mostrar"], "10|70|F5")
Check("ocultarCon por defecto en un config viejo", cv["atajos"]["ocultarCon"], "M")
Config.Save(iniV, cv)
tv := FileRead(iniV)
Check("Save borra avisosX/avisosY del archivo", (InStr(tv, "avisosX") || InStr(tv, "avisosY")) ? 1 : 0, 0)
Check("Save añade [avisos] con comentarios y x=900", (InStr(tv, "`r`n[avisos]`r`n") && InStr(tv, "`r`nx=900`r`n") && InStr(tv, "`r`ny=140`r`n")
    && InStr(tv, "Colocar avisos") && InStr(tv, "`r`nancho=340`r`n")) ? 1 : 0, 1)
Check("Save añade ocultarCon con su comentario", (InStr(tv, "`r`nocultarCon=M`r`n") && InStr(tv, "nunca se envía nada al juego")) ? 1 : 0, 1)
Check("ida y vuelta tras migrar", Ser(Config.Load(iniV)), Ser(cv))
; avisosX con [avisos] ya presente: gana la clave antigua (la escribe ahora código antiguo)
iniW := TMP "\config_mixto.ini"
Config._EscribirUtf16(iniW, "[posicion]`navisosX=5`navisosY=6`n[avisos]`nx=100`ny=200`n")
Check("avisosX con valor gana a [avisos] x", Av(Config.Load(iniW)), "5|6|340|3|abajo|8|15")
Config._EscribirUtf16(iniW, "[posicion]`navisosX=`navisosY=`n[avisos]`nx=100`ny=200`n")
Check("avisosX vacía no pisa [avisos] x", Av(Config.Load(iniW)), "100|200|340|3|abajo|8|15")
; Map hecho por código antiguo (Wizard)
nw := Config.Normalize(Map("posicion", Map("panelX", 1, "panelY", 2, "avisosX", 700, "avisosY", 80)))
Check("Normalize Map con posicion.avisosX -> [avisos]", nw["avisos"]["x"] "|" nw["avisos"]["y"] "|" nw["posicion"]["avisosX"], "700|80|")
Check("Normalize: solo avisosX (sin avisosY) no migra", Config.Normalize(Map("posicion", Map("avisosX", 700)))["avisos"]["x"], "")

; --- rangos y valores raros
n := Config.Normalize(Map("avisos", Map("x", "12a", "y", " 30 ", "ancho", 100, "maxVisibles", 0, "direccion", "UP",
    "duracion", "abc", "duracionImportante", 500)))
Check("Normalize [avisos] (x malo, y con espacios, ancho 260, max 1, up, dur 8, imp 120)", Av(n), "|30|260|1|arriba|8|120")
n := Config.Normalize(Map("avisos", Map("ancho", 999, "maxVisibles", 9, "direccion", "lado", "duracion", 1, "duracionImportante", "20")))
Check("Normalize [avisos] (ancho 460, max 6, abajo, dur 3, imp 20)", Av(n), "||460|6|abajo|3|20")
Check("NormDireccion", Config.NormDireccion("Arriba") Config.NormDireccion("↑") Config.NormDireccion("") Config.NormDireccion("down"), "arribaarribaabajoabajo")
Check("RangosAvisos", Config.RangosAvisos["ancho"][1] "-" Config.RangosAvisos["ancho"][2], "260-460")
Check("Normalize ocultarCon ' m, i ,,' -> 'm,i'", Config.Normalize(Map("atajos", Map("ocultarCon", " m, i ,,")))["atajos"]["ocultarCon"], "m,i")
Check("Normalize ocultarCon vacío = no ocultar", Config.Normalize(Map("atajos", Map("ocultarCon", " ")))["atajos"]["ocultarCon"], "")

; --- builds .json
Check("NormBuild sin extensión -> .json", Config.NormBuild("builds\Mi build"), "Mi build.json")
Check("NormBuild .txt antiguo -> .json", Config.NormBuild('"Invoker.TXT"'), "Invoker.json")
Check("NormBuild .json se queda", Config.NormBuild("Ice Strike.JSON"), "Ice Strike.JSON")
Check("NormBuild (ninguna)", Config.NormBuild("(ninguna)"), "")

try DirDelete(TMP, true)
Out(Format("RESULTADO: {} PASS, {} FAIL", gPass, gFail))
ExitApp(gFail ? 1 : 0)
