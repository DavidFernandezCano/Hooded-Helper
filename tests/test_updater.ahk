#Requires AutoHotkey v2.0
; =============================================================================
; test_updater.ahk — prueba de lib\Updater.ahk
;   AutoHotkey64.exe test_updater.ahk [urlBase] [carpetaRepo] [carpetaTrabajo]
;   - Sin argumentos: repositorio local (urlBase = carpeta), en %TEMP%\hh_test_updater.
;   - Con argumentos (lo hace tests\test_updater.ps1): urlBase = http://127.0.0.1:PUERTO servido
;     con `python -m http.server` sobre carpetaRepo. El test rellena carpetaRepo él mismo.
; Al terminar deja en carpetaRepo el manifest2.txt bueno (test_updater.ps1 lo compara con el de
; tools/generar_manifest.py). Imprime PASS/FAIL; código de salida 0 = todo OK, 1 = algún fallo.
; =============================================================================
#NoTrayIcon
#SingleInstance Off
FileEncoding("UTF-8")
#Include %A_ScriptDir%\..\lib\Updater.ahk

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
; rutas de Linux (/home/...) → unidad Z: de Wine; en Windows solo quita la \ final
WinPath(p) => SubStr(p, 1, 1) = "/" ? "Z:" StrReplace(p, "/", "\") : RTrim(p, "\")
Escribir(ruta, texto, enc := "UTF-8-RAW") {
    SplitPath(ruta, , &d)
    DirCreate(d)
    if FileExist(ruta)
        FileDelete(ruta)
    FileAppend(texto, ruta, enc)
}
EscribirBin(ruta, reps) {
    SplitPath(ruta, , &d)
    DirCreate(d)
    b := Buffer(256 * reps)
    loop 256 * reps
        NumPut("UChar", Mod(A_Index - 1, 256), b, A_Index - 1)
    f := FileOpen(ruta, "w", "UTF-8-RAW")   ; sin BOM (FileEncoding es UTF-8)
    f.RawWrite(b)
    f.Close()
}
; Foto de una carpeta: "ruta=sha" de todos los archivos, ordenado
Foto(dir) {
    s := ""
    loop files dir "\*", "FR"
        s .= SubStr(A_LoopFileFullPath, StrLen(dir) + 2) "=" Updater.Sha256File(A_LoopFileFullPath) "`n"
    return Sort(s)
}
Join(arr, sep := ", ") {
    s := ""
    for x in arr
        s .= (A_Index > 1 ? sep : "") x
    return s
}
NumBackups(prog) {
    n := 0
    loop files prog "\backup\*", "D"
        n += 1
    return n
}
TempsHuerfanos() {
    n := 0
    loop files A_Temp "\HoodedHelper_upd_*", "D"
        n += 1
    return n
}

; ----------------------------------------------------------------- preparación
urlArg := A_Args.Length >= 1 ? A_Args[1] : ""
repo := A_Args.Length >= 2 ? WinPath(A_Args[2]) : A_Temp "\hh_test_updater\repo"
work := A_Args.Length >= 3 ? WinPath(A_Args[3]) : A_Temp "\hh_test_updater\work"
urlBase := urlArg != "" ? urlArg : repo
prog := work "\prog"
modoHttp := RegExMatch(urlBase, "i)^http")
Out("urlBase=" urlBase "  repo=" repo "  prog=" prog)

; repositorio (versión nueva 2026.12.11-1)
loop files repo "\*", "D"
    DirDelete(A_LoopFileFullPath, 1)
loop files repo "\*", "F"
    FileDelete(A_LoopFileFullPath)
DirCreate(repo)
Escribir(repo "\consejos\acto5.txt", "[acto 5]`nHAZ: Habla con el ñandú del campamento.`n")
Escribir(repo "\consejos\acto1.txt", "[acto 1]`nHAZ: Versión NUEVA del acto 1.`n")
Escribir(repo "\consejos\acto2.txt", "[acto 2]`nHAZ: Igual en las dos versiones.`n")
Escribir(repo "\data\zonas.txt", "G5_1|5|Zona nueva|Zona nueva ñ|60|`n", "UTF-8")   ; con BOM
Escribir(repo "\builds\Nueva Build.txt", "# build: Nueva`n[siempre]`nINFO: con espacio en el nombre`n")
EscribirBin(repo "\assets\mascota\x.png", 3)
; cosas que nunca deben entrar en el manifest (para comparar con generar_manifest.py)
Escribir(repo "\lib\Evil.ahk", "MsgBox('mal')")
Escribir(repo "\config.ini", "[general]`nmalo=1`n")
Escribir(repo "\mis_notas.txt", "MALO`n")
Escribir(repo "\estado\pj.ini", "[x]`nmalo=1`n")
Escribir(repo "\consejos\malo.exe", "MZ")
Escribir(repo "\data\version.txt", "2026.12.11-1`n")

buenos := ["assets/mascota/x.png", "builds/Nueva Build.txt", "consejos/acto1.txt",
    "consejos/acto2.txt", "consejos/acto5.txt", "data/zonas.txt"]
LineaArchivo(rel, sha := "", tam := "") {
    global repo
    f := repo "\" StrReplace(rel, "/", "\")
    return "archivo=" rel "|" (tam != "" ? tam : FileGetSize(f)) "|" (sha != "" ? sha : Updater.Sha256File(f))
}
cabecera := "# manifest de prueba`nversion=2026.12.11-1`nnotas=Actos 5 y 6 de la 1.0`n"
manifestBueno := cabecera
for rel in buenos
    manifestBueno .= LineaArchivo(rel) "`n"
PonerManifest(texto) {
    global repo
    Escribir(repo "\manifest2.txt", texto)
}

; programa instalado (versión 2026.12.10-1)
if FileExist(work)
    DirDelete(work, 1)
Escribir(prog "\consejos\acto1.txt", "[acto 1]`nHAZ: Versión vieja del acto 1.`n")
Escribir(prog "\consejos\acto2.txt", "[acto 2]`nHAZ: Igual en las dos versiones.`n")
Escribir(prog "\data\zonas.txt", "G1_1|1|The Riverbank|La Ribera|1|`n", "UTF-8")
Escribir(prog "\config.ini", "[general]`nbuild=`n[actualizacion]`nurl=`n", "UTF-16")
Escribir(prog "\mis_notas.txt", "[siempre]`nINFO: mi nota`n")
Escribir(prog "\estado\Pepe.ini", "[hecho]`na=1`n")
Escribir(prog "\data\version.txt", "2026.12.10-1`n")
protegidos := ["config.ini", "mis_notas.txt", "estado\Pepe.ini"]
FotoProtegidos() {
    global prog, protegidos
    s := ""
    for p in protegidos
        s .= p "=" Updater.Sha256File(prog "\" p) "`n"
    return s
}
fotoProt0 := FotoProtegidos()

; ----------------------------------------------------------------- 1. SHA-256 (bcrypt)
Escribir(work "\h_abc.txt", "abc")
Check("sha256 'abc'", Updater.Sha256File(work "\h_abc.txt")
    = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
Escribir(work "\h_vacio.txt", "")
Check("sha256 vacío", Updater.Sha256File(work "\h_vacio.txt")
    = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
Escribir(work "\h_bom.txt", "abc", "UTF-8")
Check("sha256 con BOM (incluye los 3 bytes)", Updater.Sha256File(work "\h_bom.txt")
    = "1c28dc3f1f804a1ad9c9b4b4cf5e2658d16ad4ed08e3020d04a8d2865018947c")
Check("sha256 binario", Updater.Sha256File(repo "\assets\mascota\x.png")
    = "f3a25aa93aa2fbba28d79260535bbd6a5eb0fc1c24a8b0f04e12b484c1dfe363")

; ----------------------------------------------------------------- 2. rutas
validas := Map("consejos/acto5.txt", "consejos/acto5.txt", "Consejos/x.txt", "consejos/x.txt",
    "assets/mascota/a.png", "assets/mascota/a.png", "builds/Mi build ñ.txt", "builds/Mi build ñ.txt",
    "data/tablas.ini", "data/tablas.ini", "assets/mascota/info.ini", "assets/mascota/info.ini")
for r, esperado in validas {
    got := Updater.RutaValida(r, &mot)
    Check("ruta válida " r, got = esperado, got " / " mot)
}
malas := ["../config.ini", "consejos/../config.ini", "consejos/./x.txt", "/etc/x.txt", "C:/Windows/x.txt",
    "consejos\x.txt", "consejos/..\..\x.txt", "lib/Tips.ahk", "consejos/x.ahk", "data/x.exe",
    "assets/x.dll", "builds/x.bat", "data/x.ps1", "consejos/x.vbs", "consejos/x.lnk", "config.ini",
    "mis_notas.txt", "estado/pj.ini", "consejos/estado/x.txt", "data/backup/x.txt", "data/config.ini",
    "consejos/mis_notas.txt", "consejos/x.txt:ads", "consejos/CON.txt", "consejos/nul", "consejos/.oculto.txt",
    "consejos//x.txt", "consejos/x.txt.", "consejos/x", "consejos/x.zip", "PoE2Consejero.ahk",
    "HoodedHelper.exe", "~/x.txt", "consejos/ x.txt", "", "consejos/x?.txt", "consejos/x*.txt"]
for r in malas {
    got := Updater.RutaValida(r, &mot)
    Check("ruta rechazada «" r "» (" mot ")", got = "" && mot != "", got)
}

; ----------------------------------------------------------------- 3. versiones
Check("versión 11-1 > 10-1", Updater.CompareVersions("2026.12.11-1", "2026.12.10-1") > 0)
Check("versión 10-2 > 10-1", Updater.CompareVersions("2026.12.10-2", "2026.12.10-1") > 0)
Check("versión 10-10 > 10-9", Updater.CompareVersions("2026.12.10-10", "2026.12.10-9") > 0)
Check("versión igual", Updater.CompareVersions("2026.12.10-1", "2026.12.10-1") = 0)
Check("versión vieja < nueva", Updater.CompareVersions("2026.12.9-1", "2026.12.10-1") < 0)
Check("versión local vacía", Updater.CompareVersions("2026.12.10-1", "") > 0)
Check("LocalVersion", Updater.LocalVersion(prog) = "2026.12.10-1", Updater.LocalVersion(prog))

; ----------------------------------------------------------------- 4. URLs
r := Updater(prog, "").Check()
Check("url vacía = desactivado", !r["ok"] && InStr(r["error"], "desactivad"), r["error"])
r := Updater(prog, "http://example.com/repo").Check()
Check("http:// externo rechazado", !r["ok"] && InStr(r["error"], "https"), r["error"])
r := Updater(prog, "ftp://example.com/repo").Check()
Check("ftp:// rechazado", !r["ok"] && r["error"] != "", r["error"])
r := Updater(prog, "http://127.0.0.1:1").Check()
Check("servidor caído: error sin excepción", !r["ok"] && r["error"] != "", r["error"])
Check("Check fallido no toca nada", FotoProtegidos() = fotoProt0 && !FileExist(prog "\backup"))

; ----------------------------------------------------------------- 5. sin cambios
PonerManifest(manifestBueno)
Escribir(prog "\data\version.txt", "2026.12.11-1`n")
up := Updater(prog, urlBase)
r := up.Check()
Check("Check sin cambios: ok", r["ok"], r["error"])
Check("Check sin cambios: disponible=0", !r["disponible"])
Check("Check sin cambios: versiones", r["versionLocal"] = "2026.12.11-1" && r["versionRemota"] = "2026.12.11-1",
    r["versionLocal"] " / " r["versionRemota"])
foto0 := Foto(prog)
a := up.Apply()
Check("Apply sin cambios: ok y nada actualizado", a["ok"] && a["actualizados"].Length = 0, a["error"])
Check("Apply sin cambios: carpeta intacta", Foto(prog) = foto0)
Escribir(prog "\data\version.txt", "2026.12.10-1`n")

; ----------------------------------------------------------------- 6. versión nueva
up := Updater(prog, urlBase "/manifest.txt")   ; también vale la URL del manifest
r := up.Check()
Check("Check nueva: ok", r["ok"], r["error"])
Check("Check nueva: disponible=1", r["disponible"])
Check("Check nueva: versiones", r["versionLocal"] = "2026.12.10-1" && r["versionRemota"] = "2026.12.11-1",
    r["versionLocal"] " / " r["versionRemota"])
Check("Check nueva: notas", r["notas"] = "Actos 5 y 6 de la 1.0", r["notas"])
Check("Check nueva: 6 archivos", r["archivos"] = 6, r["archivos"])

; ----------------------------------------------------------------- 7. hash malo
foto0 := Foto(prog)
malo := StrReplace(manifestBueno, LineaArchivo("consejos/acto5.txt"),
    LineaArchivo("consejos/acto5.txt", "0000000000000000000000000000000000000000000000000000000000000000"))
Check("(manifest con hash malo preparado)", malo != manifestBueno)
PonerManifest(malo)
up := Updater(prog, urlBase)
r := up.Check()
Check("hash malo: Check ok (el hash se verifica al descargar)", r["ok"] && r["disponible"], r["error"])
a := up.Apply()
Check("hash malo: Apply rechazado", !a["ok"] && InStr(a["error"], "SHA-256"), a["error"])
Check("hash malo: carpeta intacta", Foto(prog) = foto0)
Check("hash malo: sin backup", !FileExist(prog "\backup"))
Check("hash malo: versión local sin cambiar", Updater.LocalVersion(prog) = "2026.12.10-1")

; tamaño malo
f5 := repo "\consejos\acto5.txt"
malo := StrReplace(manifestBueno, LineaArchivo("consejos/acto5.txt"),
    LineaArchivo("consejos/acto5.txt", , FileGetSize(f5) + 1))
PonerManifest(malo)
a := Updater(prog, urlBase).Apply()
Check("tamaño malo: Apply rechazado", !a["ok"] && InStr(a["error"], "tamaño"), a["error"])
Check("tamaño malo: carpeta intacta", Foto(prog) = foto0 && !FileExist(prog "\backup"))

; archivo que falta en el repositorio (404 en http / no existe en local)
PonerManifest(manifestBueno "archivo=consejos/no_existe.txt|10|" Format("{:064}", 0) "`n")
a := Updater(prog, urlBase).Apply()
Check("archivo inexistente: Apply rechazado", !a["ok"] && a["error"] != "", a["error"])
Check("archivo inexistente: carpeta intacta", Foto(prog) = foto0 && !FileExist(prog "\backup"))

; ----------------------------------------------------------------- 8. rutas maliciosas en el manifest
sha0 := Format("{:064}", 0)
maliciosas := ["../config.ini", "consejos/../config.ini", "lib/Tips.ahk", "consejos/evil.exe",
    "C:/Windows/evil.txt", "/abs.txt", "consejos\..\..\evil.txt", "mis_notas.txt", "estado/Pepe.ini",
    "PoE2Consejero.ahk", "data/../../evil.txt", "assets/evil.dll"]
for rm in maliciosas {
    PonerManifest(manifestBueno "archivo=" rm "|3|" sha0 "`n")
    up := Updater(prog, urlBase)
    r := up.Check()
    a := up.Apply()
    Check("ruta maliciosa «" rm "» rechazada", !r["ok"] && InStr(r["error"], "rechazado") && !a["ok"],
        r["error"] " | " a["error"])
}
Check("rutas maliciosas: carpeta intacta", Foto(prog) = foto0 && !FileExist(prog "\backup"))
Check("rutas maliciosas: protegidos intactos", FotoProtegidos() = fotoProt0)

; otros manifests inválidos
PonerManifest("<html><body>404: Not Found</body></html>`n")
r := Updater(prog, urlBase).Check()
Check("página 404 en vez de manifest", !r["ok"] && InStr(r["error"], "manifest"), r["error"])
PonerManifest(cabecera "archivo=consejos/a.txt|12`n")
r := Updater(prog, urlBase).Check()
Check("línea archivo incompleta", !r["ok"] && InStr(r["error"], "rechazado"), r["error"])
PonerManifest(cabecera "archivo=consejos/a.txt|12|xyz`n")
r := Updater(prog, urlBase).Check()
Check("sha no hexadecimal", !r["ok"] && InStr(r["error"], "SHA"), r["error"])
PonerManifest(StrReplace(manifestBueno, "version=2026.12.11-1", "version=../../x"))
r := Updater(prog, urlBase).Check()
Check("versión con caracteres raros", !r["ok"], r["error"])
PonerManifest(manifestBueno LineaArchivo("consejos/acto5.txt") "`n")
r := Updater(prog, urlBase).Check()
Check("ruta repetida", !r["ok"] && InStr(r["error"], "repetida"), r["error"])
Check("manifests inválidos: carpeta intacta", Foto(prog) = foto0 && !FileExist(prog "\backup"))

; ----------------------------------------------------------------- 9. Apply bueno
PonerManifest(manifestBueno)
fotoRepoArchivos := Map()
for rel in buenos
    fotoRepoArchivos[rel] := Updater.Sha256File(repo "\" StrReplace(rel, "/", "\"))
viejoActo1 := Updater.Sha256File(prog "\consejos\acto1.txt")
viejoZonas := Updater.Sha256File(prog "\data\zonas.txt")
acto2Antes := FileGetTime(prog "\consejos\acto2.txt")
up := Updater(prog, urlBase)
r := up.Check()
a := up.Apply()
Check("Apply: ok", a["ok"], a["error"])
esperados := "assets/mascota/x.png, builds/Nueva Build.txt, consejos/acto1.txt, consejos/acto5.txt, data/zonas.txt"
Check("Apply: actualizados (acto2 no cambia)", Join(a["actualizados"]) = esperados, Join(a["actualizados"]))
todosIguales := true, detalle := ""
for rel, sha in fotoRepoArchivos {
    f := prog "\" StrReplace(rel, "/", "\")
    if !FileExist(f) || Updater.Sha256File(f) != sha
        todosIguales := false, detalle .= rel " "
}
Check("Apply: archivos sustituidos = repositorio", todosIguales, detalle)
Check("Apply: acto2 sin reescribir", FileGetTime(prog "\consejos\acto2.txt") = acto2Antes)
Check("Apply: data\version.txt = 2026.12.11-1", Updater.LocalVersion(prog) = "2026.12.11-1",
    Updater.LocalVersion(prog))
Check("Apply: carpeta de backup devuelta", a["backup"] != "" && InStr(FileExist(a["backup"]), "D"), a["backup"])
Check("Apply: backup bajo backup\AAAAMMDD_HHMMSS", RegExMatch(a["backup"], "\\backup\\\d{8}_\d{6}$"), a["backup"])
b := a["backup"]
Check("Apply: backup tiene acto1 viejo", FileExist(b "\consejos\acto1.txt")
    && Updater.Sha256File(b "\consejos\acto1.txt") = viejoActo1)
Check("Apply: backup tiene zonas viejo", FileExist(b "\data\zonas.txt")
    && Updater.Sha256File(b "\data\zonas.txt") = viejoZonas)
Check("Apply: backup tiene version.txt viejo", FileExist(b "\data\version.txt")
    && Trim(FileRead(b "\data\version.txt"), "`r`n ") = "2026.12.10-1")
Check("Apply: backup sin archivos nuevos ni intactos", !FileExist(b "\consejos\acto5.txt")
    && !FileExist(b "\consejos\acto2.txt"))
Check("Apply: config.ini, mis_notas.txt y estado\ intactos", FotoProtegidos() = fotoProt0)
Check("Apply: no copia lib\, config.ini ni .exe del repo", !FileExist(prog "\lib") && !FileExist(prog "\consejos\malo.exe"))
hh := 0
loop files prog "\*.hhnew", "FR"
    hh += 1
Check("Apply: sin restos .hhnew", hh = 0)
Check("Apply: sin carpetas temporales", TempsHuerfanos() = 0, TempsHuerfanos())
r := Updater(prog, urlBase).Check()
Check("Check tras Apply: disponible=0", r["ok"] && !r["disponible"], r["error"])

; ----------------------------------------------------------------- 10. forzar + poda de backups
loop 6
    DirCreate(prog "\backup\2020010" A_Index "_000000")
a := Updater(prog, urlBase).Apply(true)
Check("Apply(forzar) sin diferencias: ok, nada actualizado", a["ok"] && a["actualizados"].Length = 0, a["error"])
Check("poda: quedan 5 backups", NumBackups(prog) = 5, NumBackups(prog))
Check("poda: se borran los más viejos", !FileExist(prog "\backup\20200101_000000")
    && FileExist(b) && FileExist(a["backup"]))

; ----------------------------------------------------------------- 11. modo local / file:///
if modoHttp {
    Escribir(prog "\data\version.txt", "2026.12.10-1`n")
    r := Updater(prog, repo).Check()
    Check("modo carpeta local: Check", r["ok"] && r["disponible"], r["error"])
    r := Updater(prog, "file:///" StrReplace(repo, "\", "/")).Check()
    Check("modo file:///: Check", r["ok"] && r["disponible"], r["error"])
    Escribir(prog "\data\version.txt", "2026.12.11-1`n")
}

PonerManifest(manifestBueno)
Out("")
Out(gFail = 0 ? "ALL OK (" gPass " pruebas)" : gFail " FALLOS de " (gPass + gFail))
ExitApp(gFail = 0 ? 0 : 1)
