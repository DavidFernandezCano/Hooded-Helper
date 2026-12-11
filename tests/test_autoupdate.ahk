#Requires AutoHotkey v2.0
#Include ..\lib\AutoUpdate.ahk
; Test de AutoUpdate.ahk (actualización automática del programa) — sin red.
; Elección de assets, SHA256SUMS.txt, URLs permitidas, decisión (ajuste / juego abierto / compilado /
; intentos), clasificación de archivos (proteger / saltar / sustituir / nuevo), plan, estado, poda de
; copias y Aplicar en local (sin relanzar) con éxito y con un fallo a medias (restaura). Revisión de
; seguridad: marcador .hh_pruebas, firma (clave de prueba), extracción segura (zip slip...), exe renombrado,
; viejo colgado, versión nueva sin marca de arranque, carpeta sin permisos.
; Imprime PASS/FAIL por stdout. Uso: tests\ejecutar_pruebas.ps1 -Solo test_autoupdate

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

Escribir(ruta, txt) {
    SplitPath(ruta, , &d)
    if !FileExist(d)
        DirCreate(d)
    try FileDelete(ruta)
    FileAppend(txt, ruta, "UTF-8-RAW")
}

Leer(ruta) {
    try return FileRead(ruta, "UTF-8")
    return "<no existe>"
}

EnvSet("HH_PRUEBAS_URL_RELEASES")
EnvSet("HH_PRUEBAS_SIN_FIRMA")
EnvSet("HH_PRUEBAS_CLAVE_FIRMA")
P := AutoUpdate.PrefijoDescarga
; marcador de pruebas (.hh_pruebas): en una carpeta temporal propia, no en tests\
dirMarca := A_Temp "\hh_test_au_marca_" A_TickCount
DirCreate(dirMarca)
VersionPrograma.DirPruebas := dirMarca
PonerMarca(si) {
    global dirMarca
    try FileDelete(dirMarca "\.hh_pruebas")
    if si
        FileAppend("", dirMarca "\.hh_pruebas")
}
PonerMarca(true)

; --- NormModo
for c in [["auto", "auto"], ["AVISAR", "avisar"], [" no ", "no"], ["", "auto"], ["si", "auto"], ['"no"', "no"]]
    Check("NormModo «" c[1] "»", AutoUpdate.NormModo(c[1]), c[2])

; --- Decidir
base := Map("modo", "auto", "conexiones", true, "compilado", true, "nueva", true, "juegoAbierto", false,
    "intentos", 0, "sinActualizar", false, "ocupado", false)
Dec(cambios*) {
    global base
    p := base.Clone()
    i := 1
    while i < cambios.Length {
        p[cambios[i]] := cambios[i + 1]
        i += 2
    }
    return AutoUpdate.Decidir(p)
}
Check("Decidir: todo bien -> instalar", Dec(), "instalar")
Check("Decidir: modo no -> nada", Dec("modo", "no"), "nada")
Check("Decidir: sin conexiones (auto=0 / url vacía) -> nada", Dec("conexiones", false), "nada")
Check("Decidir: no hay versión nueva -> nada", Dec("nueva", false), "nada")
Check("Decidir: modo avisar -> avisar", Dec("modo", "avisar"), "avisar")
Check("Decidir: sin compilar (.ahk) -> avisar, nunca instala", Dec("compilado", false), "avisar")
Check("Decidir: .ahk con el juego cerrado -> avisar", Dec("compilado", false, "juegoAbierto", false), "avisar")
Check("Decidir: juego abierto -> posponer", Dec("juegoAbierto", true), "posponer")
Check("Decidir: recién restaurado (/sin-actualizar) -> posponer", Dec("sinActualizar", true), "posponer")
Check("Decidir: ventana a medias -> esperar", Dec("ocupado", true), "esperar")
Check("Decidir: 2 intentos -> instalar", Dec("intentos", 2), "instalar")
Check("Decidir: 3 intentos -> solo avisar", Dec("intentos", 3), "avisar")
Check("Decidir: 5 intentos y juego abierto -> avisar", Dec("intentos", 5, "juegoAbierto", true), "avisar")
Check("Decidir: modo raro = auto", Dec("modo", "xyz"), "instalar")
Check("Decidir: Map vacío -> nada", AutoUpdate.Decidir(Map()), "nada")
Check("Decidir: con bloqueo (exe renombrado, sin permisos, sin firma) -> avisar", Dec("bloqueo", "motivo"), "avisar")
Check("Decidir: bloqueo vacío -> instalar", Dec("bloqueo", ""), "instalar")

; --- URLs
Check("URL oficial", AutoUpdate.UrlDescargaValida(P "1.2/HoodedHelper_v1.2.zip"), true)
Check("URL solo prefijo", AutoUpdate.UrlDescargaValida(P), false)
Check("URL otro repositorio", AutoUpdate.UrlDescargaValida("https://github.com/otro/Hooded-Helper/releases/download/1.2/x.zip"), false)
Check("URL http", AutoUpdate.UrlDescargaValida("http://github.com/DavidFernandezCano/Hooded-Helper/releases/download/1.2/x.zip"), false)
Check("URL api.github.com", AutoUpdate.UrlDescargaValida("https://api.github.com/repos/DavidFernandezCano/Hooded-Helper/releases/assets/1"), false)
Check("URL con ..", AutoUpdate.UrlDescargaValida(P "../../otro/x.zip"), false)
Check("URL con espacio", AutoUpdate.UrlDescargaValida(P "1.2/a b.zip"), false)
Check("URL mayúsculas distintas", AutoUpdate.UrlDescargaValida("https://github.com/davidfernandezcano/hooded-helper/releases/download/1.2/x.zip"), false)
Check("URL local sin variable de pruebas", AutoUpdate.UrlDescargaValida("http://127.0.0.1:8000/x.zip"), false)
EnvSet("HH_PRUEBAS_URL_RELEASES", "http://127.0.0.1:8000/api/releases/latest")
; punto 6: sin el archivo marcador .hh_pruebas la variable no vale
PonerMarca(false)
Check("Marcador: sin .hh_pruebas no hay modo pruebas", VersionPrograma.ModoPruebas(), false)
Check("Marcador: sin .hh_pruebas se ignora HH_PRUEBAS_URL_RELEASES", VersionPrograma.ApiUrl(), VersionPrograma.UrlApi)
Check("Marcador: sin .hh_pruebas no se aceptan descargas locales", AutoUpdate.UrlDescargaValida("http://127.0.0.1:8000/download/x.zip"), false)
DirCreate(dirMarca "\.hh_pruebas")
Check("Marcador: una CARPETA .hh_pruebas no vale", VersionPrograma.ModoPruebas(), false)
DirDelete(dirMarca "\.hh_pruebas")
PonerMarca(true)
Check("Marcador: con .hh_pruebas sí", VersionPrograma.ModoPruebas(), true)
Check("Pruebas: ApiUrl", VersionPrograma.ApiUrl(), "http://127.0.0.1:8000/api/releases/latest")
Check("Pruebas: mismo origen", AutoUpdate.UrlDescargaValida("http://127.0.0.1:8000/download/x.zip"), true)
Check("Pruebas: otro puerto", AutoUpdate.UrlDescargaValida("http://127.0.0.1:9000/download/x.zip"), false)
Check("Pruebas: la oficial sigue valiendo", AutoUpdate.UrlDescargaValida(P "1.2/x.zip"), true)
EnvSet("HH_PRUEBAS_URL_RELEASES", "http://malo.example.com/api")
Check("Pruebas: host no local se ignora (ApiUrl)", VersionPrograma.ApiUrl(), VersionPrograma.UrlApi)
Check("Pruebas: host no local se ignora (descarga)", AutoUpdate.UrlDescargaValida("http://malo.example.com/x.zip"), false)
EnvSet("HH_PRUEBAS_URL_RELEASES", "https://127.0.0.1/x")
Check("Pruebas: https local no vale (solo http local)", VersionPrograma.UrlPruebas(), "")
EnvSet("HH_PRUEBAS_URL_RELEASES")
Check("Sin variable: ApiUrl oficial", VersionPrograma.ApiUrl(), VersionPrograma.UrlApi)

Check("Host final github.com", AutoUpdate.HostFinalValido("https://github.com/x"), true)
Check("Host final objects.githubusercontent.com", AutoUpdate.HostFinalValido("https://objects.githubusercontent.com/a?b=c"), true)
Check("Host final release-assets.githubusercontent.com", AutoUpdate.HostFinalValido("https://release-assets.githubusercontent.com/a"), true)
Check("Host final githubusercontent.com.malo.com", AutoUpdate.HostFinalValido("https://githubusercontent.com.malo.com/a"), false)
Check("Host final malgithubusercontent.com", AutoUpdate.HostFinalValido("https://malgithubusercontent.com/a"), false)
Check("Host final http", AutoUpdate.HostFinalValido("http://objects.githubusercontent.com/a"), false)

; --- nombres del zip
n := AutoUpdate.NombresZip("1.2")
Check("NombresZip 1.2", n.Length " " n[1], "1 HoodedHelper_v1.2.zip")
n := AutoUpdate.NombresZip("1.2.0")
Check("NombresZip 1.2.0", n.Length " " n[1] " " n[2], "2 HoodedHelper_v1.2.zip HoodedHelper_v1.2.0.zip")
n := AutoUpdate.NombresZip("1.2.1")
Check("NombresZip 1.2.1", n[1], "HoodedHelper_v1.2.1.zip")

; --- ParseRelease + ElegirAssets
JsonRel(tag, assets) {
    s := '{"tag_name":"' tag '","name":"v' tag '","draft":false,"prerelease":false,'
        . '"html_url":"https://github.com/DavidFernandezCano/Hooded-Helper/releases/tag/' tag '","assets":['
    for i, a in assets
        s .= (i > 1 ? "," : "") '{"name":"' a[1] '","size":' a[2] ',"browser_download_url":"' a[3] '"}'
    return s "]}"
}
okZip := ["HoodedHelper_v1.3.zip", 6000000, P "1.3/HoodedHelper_v1.3.zip"]
okSums := ["SHA256SUMS.txt", 90, P "1.3/SHA256SUMS.txt"]
okSig := ["SHA256SUMS.txt.sig", 600, P "1.3/SHA256SUMS.txt.sig"]
otro := ["HoodedHelper_v1.2.zip", 6000000, P "1.2/HoodedHelper_v1.2.zip"]
rel := VersionPrograma.ParseRelease(JsonRel("1.3", [otro, okSums, okZip, okSig]))
Check("ParseRelease: ok", rel["ok"], true)
Check("ParseRelease: 4 assets", rel["assets"].Length, 4)
Check("ParseRelease: tamaño del asset", rel["assets"][1]["tam"], 6000000)
el := AutoUpdate.ElegirAssets(rel)
Check("ElegirAssets: ok", el["ok"], true)
Check("ElegirAssets: zip de la versión (no el de otra)", el["ok"] ? el["zip"]["nombre"] : "", "HoodedHelper_v1.3.zip")
Check("ElegirAssets: sums", el["ok"] ? el["sums"]["url"] : "", P "1.3/SHA256SUMS.txt")
Check("ElegirAssets: sig", el["ok"] ? el["sig"]["url"] : "", P "1.3/SHA256SUMS.txt.sig")
el := AutoUpdate.ElegirAssets(VersionPrograma.ParseRelease(JsonRel("1.3", [okZip, okSums])))
Check("ElegirAssets: sin SHA256SUMS.txt.sig -> no", el["ok"] " " (InStr(el["error"], "SHA256SUMS.txt.sig") > 0), "0 1")
EnvSet("HH_PRUEBAS_SIN_FIRMA", "1")
el := AutoUpdate.ElegirAssets(VersionPrograma.ParseRelease(JsonRel("1.3", [okZip, okSums])))
Check("ElegirAssets: sin .sig con HH_PRUEBAS_SIN_FIRMA=1 y marcador -> sí", el["ok"], true)
PonerMarca(false)
el := AutoUpdate.ElegirAssets(VersionPrograma.ParseRelease(JsonRel("1.3", [okZip, okSums])))
Check("ElegirAssets: HH_PRUEBAS_SIN_FIRMA=1 sin marcador no vale", el["ok"], false)
PonerMarca(true)
EnvSet("HH_PRUEBAS_SIN_FIRMA")
el := AutoUpdate.ElegirAssets(VersionPrograma.ParseRelease(JsonRel("1.3",
    [okZip, okSums, ["SHA256SUMS.txt.sig", 600, "https://malo.example.com/s.sig"]])))
Check("ElegirAssets: .sig fuera de GitHub -> no", el["ok"], false)
el := AutoUpdate.ElegirAssets(VersionPrograma.ParseRelease(JsonRel("1.3", [okZip, okSums, ["SHA256SUMS.txt.sig", 9000, okSig[3]]])))
Check("ElegirAssets: .sig de 9 KB -> no", el["ok"], false)
el := AutoUpdate.ElegirAssets(VersionPrograma.ParseRelease(JsonRel("v1.3.0", [["hoodedhelper_V1.3.zip", 10, P "x/y.zip"], ["sha256sums.txt", 10, P "x/s.txt"], ["sha256sums.TXT.sig", 10, P "x/s.sig"]])))
Check("ElegirAssets: tag v1.3.0 y nombres en minúsculas", el["ok"], true)
el := AutoUpdate.ElegirAssets(VersionPrograma.ParseRelease(JsonRel("1.3", [okZip])))
Check("ElegirAssets: sin SHA256SUMS.txt -> no", el["ok"], false)
Check("ElegirAssets: error menciona SHA256SUMS.txt", InStr(el["error"], "SHA256SUMS.txt") > 0, true)
el := AutoUpdate.ElegirAssets(VersionPrograma.ParseRelease(JsonRel("1.3", [otro, okSums])))
Check("ElegirAssets: sin el zip de la versión -> no", el["ok"], false)
el := AutoUpdate.ElegirAssets(VersionPrograma.ParseRelease(JsonRel("1.3",
    [["HoodedHelper_v1.3.zip", 10, "https://malo.example.com/HoodedHelper_v1.3.zip"], okSums, okSig])))
Check("ElegirAssets: zip fuera de GitHub -> no", el["ok"], false)
el := AutoUpdate.ElegirAssets(VersionPrograma.ParseRelease(JsonRel("1.3",
    [["HoodedHelper_v1.3.zip", 60 * 1024 * 1024, okZip[3]], okSums, okSig])))
Check("ElegirAssets: zip de 60 MB -> no", el["ok"], false)
el := AutoUpdate.ElegirAssets(VersionPrograma.ParseRelease('{"tag_name":"1.3","assets":"raro"}'))
Check("ElegirAssets: assets que no son lista -> no", el["ok"], false)

; --- SHA256SUMS.txt
h1 := "7770857e2274aa4c8aace8c249d4d98c6c1ca80a638a296ddd5bc41e5205fd76"
h2 := "ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789"
s := Chr(0xFEFF) "# hashes`r`n" h1 "  HoodedHelper_v1.2.zip`r`n" h2 " *dist/Otro.zip`n" "zzz  malo.zip`n" SubStr(h1, 1, 63) "  corto.zip`n"
m := AutoUpdate.ParseSums(s)
Check("ParseSums: 2 entradas válidas", m.Count, 2)
Check("ParseSums: hash del zip", m.Has("HoodedHelper_v1.2.zip") ? m["HoodedHelper_v1.2.zip"] : "", h1)
Check("ParseSums: sin distinguir mayúsculas en el nombre", m.Has("hoodedhelper_v1.2.ZIP"), true)
Check("ParseSums: '*' y ruta se quitan; hash en minúsculas", m.Has("Otro.zip") ? m["Otro.zip"] : "", StrLower(h2))
Check("ParseSums: vacío", AutoUpdate.ParseSums("").Count, 0)

; --- Clasificar
for c in [
    ["HoodedHelper.exe", true, false, "sustituir"], ["HoodedHelper.ahk", false, false, "nuevo"],
    ["lib\Json.ahk", true, false, "sustituir"], ["lang\es.ini", true, true, "sustituir"],
    ["config.ini", true, false, "proteger"], ["config.ini", false, false, "proteger"],
    ["CONFIG.INI", true, false, "proteger"], ["mis_notas.txt", true, false, "proteger"],
    ["mis_notas_en.txt", false, false, "proteger"], ["data\mis_notas.txt", true, false, "sustituir"],
    ["estado\juego.txt", true, false, "proteger"], ["backup\x\a.txt", false, false, "proteger"],
    ["errores.txt", true, false, "proteger"], ["data\zonas_desconocidas.txt", true, false, "proteger"],
    ["builds\Shadow.json", true, false, "sustituir"], ["builds\Nueva.json", false, false, "nuevo"],
    ["builds\Shadow.json", true, true, "saltar"], ["builds\Nueva.json", false, true, "nuevo"],
    ["data\version.txt", true, true, "saltar"], ["data\version.txt", true, false, "sustituir"],
    ["assets\icono.ico", true, true, "saltar"], ["consejos\a.txt", true, true, "saltar"],
    ["..\fuera.txt", false, false, "proteger"], ["lib\..\..\x", false, false, "proteger"],
    ["C:\Windows\x.dll", false, false, "proteger"], ["\raiz.txt", false, false, "proteger"],
    ["lib\a.hhnew", false, false, "proteger"], ["", false, false, "proteger"], ["lib/Json.ahk", true, false, "sustituir"]]
    Check("Clasificar " c[1] (c[2] ? " (existe)" : "") (c[3] ? " (datos locales más nuevos)" : ""),
        AutoUpdate.Clasificar(c[1], c[2], c[3]), c[4])

; --- Plan y RaizZip
tmp := A_Temp "\hh_test_autoupdate_" A_TickCount
nuevo := tmp "\extraido\HoodedHelper", prog := tmp "\programa"
for f in ["HoodedHelper.exe", "HoodedHelper.ahk", "lib\Json.ahk", "lib\Nuevo.ahk", "config.ini", "mis_notas.txt",
        "builds\Shadow.json", "data\zonas.txt", "estado\raro.txt", "LEEME.md"]
    Escribir(nuevo "\" f, "nuevo " f)
Escribir(nuevo "\data\version.txt", "2026.12.11-1`n")
for f in ["HoodedHelper.exe", "HoodedHelper.ahk", "lib\Json.ahk", "config.ini", "mis_notas.txt", "builds\Shadow.json",
        "builds\Mia.json", "data\zonas.txt", "estado\juego.txt", "LEEME.md", "lib\Viejo.ahk"]
    Escribir(prog "\" f, "viejo " f)
Escribir(prog "\data\version.txt", "2027.01.05-2`n")
Check("RaizZip: subcarpeta única", AutoUpdate.RaizZip(tmp "\extraido"), nuevo)
Check("RaizZip: la propia raíz", AutoUpdate.RaizZip(nuevo), nuevo)
Check("RaizZip: sin exe", AutoUpdate.RaizZip(prog "\lib"), "")
Acciones(pl) {
    m := Map()
    for a in pl["archivos"]
        m[a["rel"]] := a["accion"]
    return m
}
pl := AutoUpdate.Plan(nuevo, prog)
a := Acciones(pl)
Check("Plan: datos locales más nuevos", pl["datosLocalesMasNuevos"], true)
Check("Plan: 11 archivos del zip", pl["archivos"].Length, 11)
for c in [["HoodedHelper.exe", "sustituir"], ["lib\Json.ahk", "sustituir"], ["lib\Nuevo.ahk", "nuevo"],
        ["config.ini", "proteger"], ["mis_notas.txt", "proteger"], ["estado\raro.txt", "proteger"],
        ["builds\Shadow.json", "saltar"], ["data\zonas.txt", "saltar"], ["data\version.txt", "saltar"], ["LEEME.md", "sustituir"]]
    Check("Plan (datos locales nuevos): " c[1], a.Has(c[1]) ? a[c[1]] : "<falta>", c[2])
Check("Plan: lo que no viene en el zip no aparece (builds\Mia.json)", a.Has("builds\Mia.json"), false)
Escribir(prog "\data\version.txt", "2026.12.10-1`n")
a := Acciones(AutoUpdate.Plan(nuevo, prog))
Check("Plan (datos locales viejos): builds\Shadow.json", a["builds\Shadow.json"], "sustituir")
Check("Plan (datos locales viejos): data\version.txt", a["data\version.txt"], "sustituir")

; --- estado e intentos
est := AutoUpdate.LeerEstado(prog)
Check("Estado vacío: intentos", est["intentos"], "")
Check("Intentos sin estado", AutoUpdate.Intentos(est, "1.3"), 0)
AutoUpdate.AnotarIntento(prog, "1.3")
AutoUpdate.AnotarIntento(prog, "1.3.0")
est := AutoUpdate.LeerEstado(prog)
Check("Estado en estado\", FileExist(prog "\estado\actualizacion_programa.txt") != "", true)
Check("AnotarIntento x2 (1.3 = 1.3.0)", AutoUpdate.Intentos(est, "1.3"), 2)
Check("Intentos de otra versión = 0", AutoUpdate.Intentos(est, "1.4"), 0)
AutoUpdate.AnotarIntento(prog, "1.3", -1)
Check("AnotarIntento -1", AutoUpdate.Intentos(AutoUpdate.LeerEstado(prog), "1.3"), 1)
AutoUpdate.AnotarIntento(prog, "1.4")
Check("Versión nueva reinicia la cuenta", AutoUpdate.Intentos(AutoUpdate.LeerEstado(prog), "1.4"), 1)
AutoUpdate.AnotarFallo(prog, "1.4", "prueba de fallo", true)
est := AutoUpdate.LeerEstado(prog)
Check("AnotarFallo: fallida", est["fallida"], "1.4")
Check("AnotarFallo: error", est["error"], "prueba de fallo")
Check("AnotarFallo: errores.txt", InStr(Leer(prog "\errores.txt"), "Actualizar programa: versión 1.4: prueba de fallo") > 0, true)
Check("Estado: no toca el de VersionPrograma", FileExist(prog "\estado\version_programa.txt"), "")

; --- poda de copias de programa
for d in ["programa_1.0_20261201_100000", "programa_1.1_20261210_100000", "programa_1.1_20261210_100000_2",
        "programa_1.2_20261211_090000", "programa_0.9_20261215_120000", "20261201_100000"]
    DirCreate(prog "\backup\" d)
AutoUpdate.PodarBackups(prog)
quedan := ""
loop files prog "\backup\*", "D"
    quedan .= A_LoopFileName ","
Check("PodarBackups: quedan 3 programa_* (las más recientes) y la de datos",
    Sort(RTrim(quedan, ","), "D,"), "20261201_100000,programa_0.9_20261215_120000,programa_1.1_20261210_100000_2,programa_1.2_20261211_090000")
try DirDelete(prog "\backup", 1)

; --- Aplicar en local (sin relanzar): el exe es una copia de AutoHotkey64.exe (tiene versión de archivo)
ahk := A_AhkPath
verAhk := VersionPrograma.Normalizar(FileGetVersion(ahk))
FileCopy(ahk, nuevo "\HoodedHelper.exe", 1)
FileCopy(ahk, prog "\HoodedHelper.exe", 1)
Escribir(prog "\data\version.txt", "2026.12.10-1`n")
r := AutoUpdate.Aplicar(prog, 0, nuevo, verAhk, false)
Check("Aplicar: ok", r["ok"], true)
if !r["ok"]
    Out("     error: " r["error"])
Check("Aplicar: lib\Json.ahk sustituido", Leer(prog "\lib\Json.ahk"), "nuevo lib\Json.ahk")
Check("Aplicar: lib\Nuevo.ahk creado", Leer(prog "\lib\Nuevo.ahk"), "nuevo lib\Nuevo.ahk")
Check("Aplicar: lib\Viejo.ahk (no viene en el zip) se queda", Leer(prog "\lib\Viejo.ahk"), "viejo lib\Viejo.ahk")
Check("Aplicar: config.ini intacto", Leer(prog "\config.ini"), "viejo config.ini")
Check("Aplicar: mis_notas.txt intacto", Leer(prog "\mis_notas.txt"), "viejo mis_notas.txt")
Check("Aplicar: estado\juego.txt intacto", Leer(prog "\estado\juego.txt"), "viejo estado\juego.txt")
Check("Aplicar: estado\raro.txt del zip no se crea", FileExist(prog "\estado\raro.txt"), "")
Check("Aplicar: build del usuario se queda", Leer(prog "\builds\Mia.json"), "viejo builds\Mia.json")
Check("Aplicar: build del zip se sustituye", Leer(prog "\builds\Shadow.json"), "nuevo builds\Shadow.json")
Check("Aplicar: data\version.txt del zip (local era más viejo)", Trim(Leer(prog "\data\version.txt"), "`n"), "2026.12.11-1")
bdir := r["backup"]
Check("Aplicar: copia en backup\programa_<versión>_<fecha>", RegExMatch(bdir, "\\backup\\programa_[\d.]+_\d{8}_\d{6}(_\d+)?$") > 0, true)
Check("Aplicar: la copia tiene el lib\Json.ahk viejo", Leer(bdir "\lib\Json.ahk"), "viejo lib\Json.ahk")
Check("Aplicar: la copia no tiene config.ini", FileExist(bdir "\config.ini"), "")
est := AutoUpdate.LeerEstado(prog)
Check("Aplicar: estado instalada", est["instalada"], verAhk)
Check("Aplicar: estado sin error ni fallida", est["error"] est["fallida"], "")
Check("Aplicar: no deja .hhnew", FileExist(prog "\lib\*.hhnew"), "")

; fallo a medias: lib\Nuevo.ahk bloqueado (solo lectura compartida) -> se restaura todo
for f in ["lib\Json.ahk", "lib\Nuevo.ahk", "LEEME.md", "HoodedHelper.ahk"]
    Escribir(nuevo "\" f, "v3 " f)
Escribir(nuevo "\lib\Otro3.ahk", "v3 nuevo")
antes := Map()
for f in ["lib\Json.ahk", "lib\Nuevo.ahk", "LEEME.md", "HoodedHelper.ahk", "config.ini"]
    antes[f] := Leer(prog "\" f)
bloqueo := FileOpen(prog "\lib\Nuevo.ahk", "r -wd")   ; se puede leer (copia) pero no sustituir
r := AutoUpdate.Aplicar(prog, 0, nuevo, verAhk, false)
bloqueo.Close()
Check("Aplicar con archivo bloqueado: no ok", r["ok"], false)
Check("Aplicar con archivo bloqueado: restaurado", r["restaurado"], true)
for f, t in antes
    Check("Restaurado " f, Leer(prog "\" f), t)
Check("Restaurado: el archivo nuevo del zip se borra", FileExist(prog "\lib\Otro3.ahk"), "")
est := AutoUpdate.LeerEstado(prog)
Check("Fallo: estado fallida", est["fallida"], verAhk)
Check("Fallo: errores.txt", InStr(Leer(prog "\errores.txt"), "se ha restaurado la copia de seguridad") > 0, true)

; versión del exe distinta de la anunciada -> se restaura
r := AutoUpdate.Aplicar(prog, 0, nuevo, "9.9.9", false)
Check("Aplicar con versión del exe distinta: no ok y restaurado", r["ok"] " " r["restaurado"], "0 1")
Check("Versión distinta: lib\Json.ahk restaurado", Leer(prog "\lib\Json.ahk"), antes["lib\Json.ahk"])
r := AutoUpdate.Aplicar(prog, 0, tmp "\no_existe", verAhk, false)
Check("Aplicar sin carpeta nueva: no ok, nada que restaurar", r["ok"] " " r["restaurado"], "0 0")
Check("Modo instalador: argumento", AutoUpdate.EsModoAplicar(["/aplicar-actualizacion", "x"]), true)
Check("Modo instalador: sin argumento", AutoUpdate.EsModoAplicar([]), false)
Check("TieneArg /sin-actualizar", AutoUpdate.TieneArg("/sin-actualizar", ["/jugar", "/SIN-ACTUALIZAR"]), true)

; ======================================================= revisión de seguridad (puntos 1, 2, 3, 5, 6, firma)
; --- MotivoNoInstalar / ComprobarEscritura (puntos 1A y 5)
Check("MotivoNoInstalar: todo bien", AutoUpdate.MotivoNoInstalar(prog, "HoodedHelper.exe"), "")
Check("MotivoNoInstalar: nombre en minúsculas vale", AutoUpdate.MotivoNoInstalar(prog, "hoodedhelper.EXE"), "")
Check("MotivoNoInstalar: exe renombrado «HoodedHelper (1).exe»",
    InStr(AutoUpdate.MotivoNoInstalar(prog, "HoodedHelper (1).exe"), "se llama") > 0, true)
Check("MotivoNoInstalar: falta dir\HoodedHelper.exe", InStr(AutoUpdate.MotivoNoInstalar(tmp "\no_existe", "HoodedHelper.exe"), "No existe") > 0, true)
prog2 := tmp "\programa_sin_backup"
DirCreate(prog2)
FileCopy(A_AhkPath, prog2 "\HoodedHelper.exe")
Escribir(prog2 "\backup", "soy un archivo, no una carpeta")
Check("MotivoNoInstalar: no se puede escribir en backup\", InStr(AutoUpdate.MotivoNoInstalar(prog2, "HoodedHelper.exe"), "No se puede escribir") > 0, true)
FileDelete(prog2 "\backup")
Check("ComprobarEscritura: carpeta escribible", AutoUpdate.ComprobarEscritura(prog2), "")
Check("ComprobarEscritura: crea backup\", InStr(FileExist(prog2 "\backup"), "D") > 0, true)
quedanTmp := 0
loop files prog2 "\*.tmp", "FR"
    quedanTmp++
Check("ComprobarEscritura: no deja archivos de prueba", quedanTmp, 0)
Check("Clasificar: .hh_pruebas del zip nunca se copia", AutoUpdate.Clasificar(".hh_pruebas", false), "proteger")
est := AutoUpdate.LeerEstado(prog2)
Check("AnotarUnaVez: la primera vez anota", AutoUpdate.AnotarUnaVez(prog2, "1.5", "motivo repetido"), true)
Check("AnotarUnaVez: la segunda no", AutoUpdate.AnotarUnaVez(prog2, "1.5", "motivo repetido"), false)
n := 0, p0 := 1, txtErr := Leer(prog2 "\errores.txt")
while p0 := InStr(txtErr, "motivo repetido", , p0)
    n++, p0++
Check("AnotarUnaVez: una sola línea en errores.txt", n, 1)

; --- firma (FirmaRelease + clave de prueba solo con el marcador)
clavePrueba := Trim(Leer(A_ScriptDir "\fixtures\firma_prueba\clave_publica_SOLO_PRUEBA.txt"), " `t`r`n" Chr(0xFEFF))
EnvSet("HH_PRUEBAS_CLAVE_FIRMA", clavePrueba)
Check("Firma: con marcador, ClaveFirma = HH_PRUEBAS_CLAVE_FIRMA", AutoUpdate.ClaveFirma(), clavePrueba)
Check("Firma: con la clave de prueba se puede comprobar", AutoUpdate.MotivoSinFirma(), "")
PonerMarca(false)
Check("Firma: sin marcador, la CLAVE del programa", AutoUpdate.ClaveFirma(), FirmaRelease.CLAVE)
Check("Firma: CLAVE «PENDIENTE» = nunca instala (solo avisa)", AutoUpdate.MotivoSinFirma() != "", !FirmaRelease.Configurada())
PonerMarca(true)
dirF := tmp "\firma"
Escribir(dirF "\SHA256SUMS.txt", h1 "  HoodedHelper_v1.3.zip`n")
RunWait('powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' A_ScriptDir '\..\tools\firmar_release.ps1" -Archivo "'
    dirF '\SHA256SUMS.txt" -Clave "' A_ScriptDir '\fixtures\firma_prueba\clave_privada_SOLO_PRUEBA.xml" -SinComprobarRepo', dirF, "Hide")
Check("Firma: firmar_release.ps1 genera el .sig", FileExist(dirF "\SHA256SUMS.txt.sig") != "", true)
au := AutoUpdate(prog)
au.fSums := dirF "\SHA256SUMS.txt", au.fSig := dirF "\SHA256SUMS.txt.sig"
Check("Firma: SHA256SUMS.txt bien firmado", au._ComprobarFirma(), "")
Escribir(dirF "\SHA256SUMS.txt", h2 "  HoodedHelper_v1.3.zip`n")
Check("Firma: SHA256SUMS.txt cambiado -> no válida", InStr(au._ComprobarFirma(), "no válida") > 0, true)
EnvSet("HH_PRUEBAS_CLAVE_FIRMA", Trim(Leer(A_ScriptDir "\fixtures\firma_prueba\clave_publica_SOLO_PRUEBA_otra.txt"), " `t`r`n" Chr(0xFEFF)))
Escribir(dirF "\SHA256SUMS.txt", h1 "  HoodedHelper_v1.3.zip`n")
Check("Firma: firmado con otra clave -> no válida", InStr(au._ComprobarFirma(), "no válida") > 0, true)
EnvSet("HH_PRUEBAS_SIN_FIRMA", "1")
Check("Firma: HH_PRUEBAS_SIN_FIRMA=1 con marcador la salta", au._ComprobarFirma(), "")
EnvSet("HH_PRUEBAS_SIN_FIRMA")
EnvSet("HH_PRUEBAS_CLAVE_FIRMA")

; --- extracción segura (punto 3): zips hechos a mano con System.IO.Compression
dirZ := tmp "\zips"
DirCreate(dirZ)
Escribir(dirZ "\hacer.ps1", "
(
param([string]$Dir, [string]$Exe)
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
function Z([string]$nombre, [string[]]$entradas) {
    $z = [IO.Compression.ZipFile]::Open((Join-Path $Dir $nombre), 'Create')
    foreach ($e in $entradas) {
        if ($e -eq 'EXE') { [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, $Exe, 'HoodedHelper/HoodedHelper.exe') }
        else { $w = New-Object IO.StreamWriter($z.CreateEntry($e).Open()); $w.Write('x'); $w.Close() }
    }
    $z.Dispose()
}
Z 'bueno.zip' @('EXE', 'HoodedHelper/lib/a.ahk', 'HoodedHelper\data\b.txt', 'HoodedHelper/vacia/')
Z 'slip.zip' @('EXE', 'HoodedHelper/../../fuera.txt')
Z 'absoluta.zip' @('EXE', 'C:/Windows/x.txt')
Z 'raiz.zip' @('EXE', '/raiz.txt')
Z 'punto.zip' @('EXE', 'HoodedHelper/lib/a.ahk.')
Z 'espacio.zip' @('EXE', 'HoodedHelper/lib/a.ahk ')
Z 'corto.zip' @('EXE', 'HOODED~1/x.txt')
Z 'ads.zip' @('EXE', 'HoodedHelper/a.txt:secreto')
Z 'reservado.zip' @('EXE', 'HoodedHelper/con.txt')
Z 'repetido.zip' @('EXE', 'HoodedHelper/a.txt', 'hoodedhelper/A.TXT')
[IO.File]::WriteAllText((Join-Path $Dir 'roto.zip'), 'esto no es un zip')
)")
RunWait('powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' dirZ '\hacer.ps1" -Dir "' dirZ '" -Exe "' A_AhkPath '"', dirZ, "Hide")
Extraer(zip) {
    d := tmp "\ex_" StrReplace(zip, ".zip")
    DirCreate(d)
    au := AutoUpdate(prog)
    au.trabajo := d, au.fZip := dirZ "\" zip, au.rel := Map("version", verAhk)
    caja := Map()
    au.cb := (x) => (caja["r"] := x)
    au._Extraer()
    t0 := A_TickCount
    while !caja.Has("r") && A_TickCount - t0 < 60000
        Sleep(100)
    return caja.Has("r") ? caja["r"] : Map("ok", false, "error", "sin respuesta")
}
r := Extraer("bueno.zip")
Check("Extraer: zip bueno -> ok", r["ok"], true)
if !r["ok"]
    Out("     error: " r["error"])
Check("Extraer: raíz HoodedHelper", r["ok"] ? SubStr(r["dirNuevo"], -13) : "", "\HoodedHelper")
nEx := 0
loop files tmp "\ex_bueno\nuevo\*", "FR"
    nEx++
Check("Extraer: 3 archivos (también el de ruta con \)", nEx, 3)
Check("Extraer: data\b.txt", Leer(tmp "\ex_bueno\nuevo\HoodedHelper\data\b.txt"), "x")
for c in ["slip", "absoluta", "raiz", "punto", "espacio", "corto", "ads", "reservado", "repetido", "roto"] {
    r := Extraer(c ".zip")
    Check("Extraer: " c ".zip -> no se instala", r["ok"] " " (InStr(r["error"], "de forma segura") > 0), "0 1")
    nEx := 0
    loop files tmp "\ex_" c "\nuevo\*", "FR"
        nEx++
    Check("Extraer: " c ".zip -> no extrae nada", nEx, 0)
}
Check("Extraer: zip slip no escribe fuera", FileExist(tmp "\fuera.txt") FileExist(tmp "\ex_slip\fuera.txt"), "")

; --- Aplicar: toda salida reabre el programa viejo (punto 1) y espera la marca de arranque (punto 2)
Escribir(tmp "\espera.ahk", "#Requires AutoHotkey v2.0`n#SingleInstance Off`n#NoTrayIcon`nSleep(60000)`n")
Escribir(tmp "\sale.ahk", "#Requires AutoHotkey v2.0`n#SingleInstance Off`n#NoTrayIcon`nExitApp`n")
Dummy(script) {
    Run('"' A_AhkPath '" "' tmp "\" script '"', tmp, "Hide", &pid)
    return pid
}
global llamadas := [], pidsDummy := []
; modo: "marca" (arranca bien), "sinMarca" (vivo sin marca: error al cargar), "sale" (se cierra solo)
Relanzador(modo) {
    return Abrir
    Abrir(exe, arg) {
        llamadas.Push(arg " " exe)
        if arg != AutoUpdate.ArgActualizado
            return 4242                     ; reabrir la vieja: no se abre nada de verdad
        pid := Dummy(modo = "sale" ? "sale.ahk" : "espera.ahk")
        pidsDummy.Push(pid)
        if modo = "marca"
            AutoUpdate.MarcarArrancada(prog, pid)
        return pid
    }
}
UltimaLlamada() => llamadas.Length ? llamadas[llamadas.Length] : ""
NBackups() {
    n := 0
    loop files prog "\backup\programa_*", "D"
        n++
    return n
}
AutoUpdate.EsperaArranqueMs := 2500
AutoUpdate.EsperaViejoMs := 1500
for f in ["lib\Json.ahk", "lib\Nuevo.ahk", "LEEME.md", "HoodedHelper.ahk", "config.ini"]
    antes[f] := Leer(prog "\" f)
for d in ["programa_0.1_20200101_000000", "programa_0.2_20200102_000000", "programa_0.3_20200103_000000", "programa_0.4_20200104_000000"]
    DirCreate(prog "\backup\" d)
nb := NBackups()

; 2) la versión nueva sigue viva pero nunca escribe arrancada=<pid> (diálogo de error de carga)
r := AutoUpdate.Aplicar(prog, 0, nuevo, verAhk, Relanzador("sinMarca"))
Check("Sin marca de arranque: no ok y restaurado", r["ok"] " " r["restaurado"], "0 1")
Check("Sin marca: se cierra ESE proceso", pidsDummy.Length ? ProcessExist(pidsDummy[pidsDummy.Length]) : -1, 0)
Check("Sin marca: reabre la vieja con /sin-actualizar", UltimaLlamada(), AutoUpdate.ArgSinActualizar " " prog "\HoodedHelper.exe")
Check("Sin marca: lib\Json.ahk restaurado", Leer(prog "\lib\Json.ahk"), antes["lib\Json.ahk"])
Check("Sin marca: errores.txt", InStr(Leer(prog "\errores.txt"), "no ha terminado de arrancar") > 0, true)
Check("Sin marca: fallida anotada", AutoUpdate.LeerEstado(prog)["fallida"], verAhk)
Check("Sin marca: no se podan copias (hay una más)", NBackups(), nb + 1)

; la nueva se cierra sola al arrancar
r := AutoUpdate.Aplicar(prog, 0, nuevo, verAhk, Relanzador("sale"))
Check("Se cierra sola: no ok y restaurado", r["ok"] " " r["restaurado"], "0 1")
Check("Se cierra sola: errores.txt", InStr(Leer(prog "\errores.txt"), "se ha cerrado sola") > 0, true)
Check("Se cierra sola: reabre la vieja", UltimaLlamada(), AutoUpdate.ArgSinActualizar " " prog "\HoodedHelper.exe")

; la nueva arranca bien (escribe la marca) -> ok y se podan las copias
llamadas.Length := 0
r := AutoUpdate.Aplicar(prog, 0, nuevo, verAhk, Relanzador("marca"))
Check("Con marca: ok", r["ok"], true)
if !r["ok"]
    Out("     error: " r["error"])
Check("Con marca: solo se abre la nueva con /actualizado", llamadas.Length = 1 && InStr(llamadas[1], AutoUpdate.ArgActualizado) = 1, true)
Check("Con marca: lib\Json.ahk nuevo", Leer(prog "\lib\Json.ahk"), "v3 lib\Json.ahk")
Check("Con marca: se podan las copias (quedan " AutoUpdate.BackupsGuardados ")", NBackups(), AutoUpdate.BackupsGuardados)
Check("Con marca: estado arrancada = pid", AutoUpdate.LeerEstado(prog)["arrancada"], String(pidsDummy[pidsDummy.Length]))
for pid in pidsDummy
    try ProcessClose(pid)

; 1A) falta dir\HoodedHelper.exe (renombrado): no toca nada y reabre el exe que estaba abierto
for f in ["lib\Json.ahk", "LEEME.md"]
    antes[f] := Leer(prog "\" f)
FileMove(prog "\HoodedHelper.exe", prog "\HoodedHelper (1).exe")
r := AutoUpdate.Aplicar(prog, 0, nuevo, verAhk, Relanzador("marca"), prog "\HoodedHelper (1).exe")
Check("Exe renombrado: no ok, nada que restaurar", r["ok"] " " r["restaurado"], "0 0")
Check("Exe renombrado: reabre el exe que estaba abierto", UltimaLlamada(), AutoUpdate.ArgSinActualizar " " prog "\HoodedHelper (1).exe")
Check("Exe renombrado: no cambia nada", Leer(prog "\lib\Json.ahk") Leer(prog "\LEEME.md"), antes["lib\Json.ahk"] antes["LEEME.md"])
Check("Exe renombrado: no crea HoodedHelper.exe", FileExist(prog "\HoodedHelper.exe"), "")
Check("Exe renombrado: anotado (fallida)", InStr(AutoUpdate.LeerEstado(prog)["error"], "No existe") = 1
    && AutoUpdate.LeerEstado(prog)["fallida"] = verAhk, true)
FileMove(prog "\HoodedHelper (1).exe", prog "\HoodedHelper.exe")

; 1B) el viejo no se cierra en EsperaViejoMs: no toca nada, reabre y anota
pidViejo := Dummy("espera.ahk")
r := AutoUpdate.Aplicar(prog, pidViejo, nuevo, verAhk, Relanzador("marca"))
Check("Viejo colgado: no ok", r["ok"], false)
Check("Viejo colgado: reabre la vieja", UltimaLlamada(), AutoUpdate.ArgSinActualizar " " prog "\HoodedHelper.exe")
Check("Viejo colgado: no cambia nada", Leer(prog "\lib\Json.ahk"), antes["lib\Json.ahk"])
Check("Viejo colgado: errores.txt", InStr(Leer(prog "\errores.txt"), "no se ha cerrado en") > 0, true)
Check("Viejo colgado: fallida anotada", AutoUpdate.LeerEstado(prog)["fallida"], verAhk)
try ProcessClose(pidViejo)

; argumentos malos con relanzar: también reabre
llamadas.Length := 0
r := AutoUpdate.Aplicar(prog, 0, tmp "\no_existe", verAhk, Relanzador("marca"))
Check("Argumentos malos: reabre la vieja", UltimaLlamada(), AutoUpdate.ArgSinActualizar " " prog "\HoodedHelper.exe")
Check("ModoAplicar con pocos argumentos: código 2", AutoUpdate.ModoAplicar(["/aplicar-actualizacion"]), 2)
A_IconHidden := false
try DirDelete(dirMarca, 1)

try DirDelete(tmp, 1)
Out("")
Out("RESUMEN test_autoupdate: " gPass " PASS, " gFail " FAIL")
ExitApp(gFail ? 1 : 0)
