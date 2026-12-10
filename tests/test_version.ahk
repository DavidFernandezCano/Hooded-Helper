#Requires AutoHotkey v2.0
#Include ..\lib\VersionPrograma.ahk
; Test de VersionPrograma.ahk (aviso de versión nueva del programa) — sin red.
; Imprime PASS/FAIL por stdout. Uso: tests\ejecutar_pruebas.ps1 -Solo test_version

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

; --- Normalizar
for c in [["1.1", "1.1"], ["v1.2", "1.2"], ["V1.2.1", "1.2.1"], [" v 1.3 ", "1.3"], ["01.02", "1.2"],
    ["2", "2"], ["1.1.0.0", "1.1.0.0"], ["1.2-beta", ""], ["1.2rc1", ""], ["1.2.0+build", ""],
    ["", ""], ["latest", ""], ["v", ""], ["1..2", ""], [".1", ""], ["1.2.", ""], ["1.2.3.4.5", ""],
    ["vv1.2", ""], ["1.2 beta", ""]]
    Check("Normalizar «" c[1] "»", VersionPrograma.Normalizar(c[1]), c[2])

; --- Comparar
for c in [["1.2", "1.1", 1], ["1.1", "1.2", -1], ["1.1", "1.1.0", 0], ["1.1.0.0", "1.1", 0],
    ["v1.2", "1.1.0", 1], ["1.10", "1.9", 1], ["1.2.1", "1.2", 1], ["1.2", "1.2.1", -1],
    ["2.0", "1.99.99", 1], ["1.1", "v1.1", 0], ["1.2-beta", "1.1", 0], ["1.2", "", 0],
    ["10.0", "9.9", 1], ["1.01", "1.1", 0]]
    Check("Comparar " c[1] " vs " c[2], VersionPrograma.Comparar(c[1], c[2]), c[3])

; --- Corta
for c in [["1.1.0.0", "1.1"], ["1.1.0", "1.1"], ["1.2.1.0", "1.2.1"], ["1.2.1", "1.2.1"], ["2", "2.0"],
    ["1.0.0", "1.0"], ["v1.3", "1.3"], ["raro", "raro"]]
    Check("Corta " c[1], VersionPrograma.Corta(c[1]), c[2])

; --- Evaluar (aviso una vez por versión)
e := VersionPrograma.Evaluar("1.2", "1.1.0", "")
Check("Evaluar nueva sin avisar antes: nueva", e["nueva"], true)
Check("Evaluar nueva sin avisar antes: avisar", e["avisar"], true)
e := VersionPrograma.Evaluar("1.2", "1.1.0", "1.2")
Check("Evaluar ya avisada: nueva", e["nueva"], true)
Check("Evaluar ya avisada: no avisar", e["avisar"], false)
e := VersionPrograma.Evaluar("1.3", "1.1.0", "1.2")
Check("Evaluar otra más nueva: avisar", e["avisar"], true)
e := VersionPrograma.Evaluar("1.1", "1.1.0", "")
Check("Evaluar misma versión: nueva", e["nueva"], false)
Check("Evaluar misma versión: avisar", e["avisar"], false)
e := VersionPrograma.Evaluar("1.0", "1.1.0", "")
Check("Evaluar más vieja: avisar", e["avisar"], false)
e := VersionPrograma.Evaluar("1.2", "", "")
Check("Evaluar sin versión local: avisar", e["avisar"], false)

; --- ParseRelease (ejemplo recortado de /releases/latest)
ejemplo := '
(
{
  "url": "https://api.github.com/repos/DavidFernandezCano/Hooded-Helper/releases/1",
  "html_url": "https://github.com/DavidFernandezCano/Hooded-Helper/releases/tag/1.2",
  "id": 123456,
  "author": {"login": "DavidFernandezCano", "id": 1, "site_admin": false},
  "tag_name": "1.2",
  "target_commitish": "main",
  "name": "Hooded Helper 1.2 — más cosas",
  "draft": false,
  "prerelease": false,
  "created_at": "2026-12-20T10:00:00Z",
  "published_at": "2026-12-20T10:05:00Z",
  "assets": [{"name": "HoodedHelper_v1.2.zip", "size": 1234567, "browser_download_url": "https://github.com/DavidFernandezCano/Hooded-Helper/releases/download/1.2/HoodedHelper_v1.2.zip"}],
  "body": "Novedades:\r\n- Aviso de versión nueva\r\n- \"comillas\" y \\ barras"
}
)'
r := VersionPrograma.ParseRelease(ejemplo)
Check("Release ok", r["ok"], true)
Check("Release version", r["version"], "1.2")
Check("Release tag", r["tag"], "1.2")
Check("Release url", r["url"], "https://github.com/DavidFernandezCano/Hooded-Helper/releases/tag/1.2")
Check("Release nombre", r["nombre"], "Hooded Helper 1.2 — más cosas")
Check("Release error vacío", r["error"], "")
Check("Release es nueva frente a 1.1.0", VersionPrograma.Comparar(r["version"], "1.1.0") > 0, true)

r := VersionPrograma.ParseRelease('{"tag_name":"v1.2.1","html_url":"https://github.com/DavidFernandezCano/Hooded-Helper/releases/tag/v1.2.1","draft":false,"prerelease":false}')
Check("Release v1.2.1 ok", r["ok"], true)
Check("Release v1.2.1 version", r["version"], "1.2.1")

r := VersionPrograma.ParseRelease('{"tag_name":"1.3","html_url":"https://evil.example.com/descarga.exe"}')
Check("Release url ajena: ok", r["ok"], true)
Check("Release url ajena -> releases/latest", r["url"], VersionPrograma.UrlReleases)
r := VersionPrograma.ParseRelease('{"tag_name":"1.3","html_url":"https://github.com/OtroUsuario/Hooded-Helper/releases/tag/1.3"}')
Check("Release url de otro repo -> releases/latest", r["url"], VersionPrograma.UrlReleases)
r := VersionPrograma.ParseRelease('{"tag_name":"1.3"}')
Check("Release sin html_url -> releases/latest", r["url"], VersionPrograma.UrlReleases)

r := VersionPrograma.ParseRelease('{"tag_name":"1.3","prerelease":true}')
Check("Release prerelease: no ok", r["ok"], false)
Check("Release prerelease: sin versión", r["version"], "")
r := VersionPrograma.ParseRelease('{"tag_name":"1.3","draft":true}')
Check("Release borrador: no ok", r["ok"], false)
r := VersionPrograma.ParseRelease('{"tag_name":"1.3-beta.1"}')
Check("Release tag beta: no ok", r["ok"], false)
Check("Release tag beta: error dice el tag", InStr(r["error"], "1.3-beta.1") > 0, true)
r := VersionPrograma.ParseRelease('{"name":"sin tag"}')
Check("Release sin tag_name: no ok", r["ok"], false)
r := VersionPrograma.ParseRelease('{"message":"Not Found","documentation_url":"https://docs.github.com/rest"}')
Check("Release 404 JSON: no ok", r["ok"], false)
r := VersionPrograma.ParseRelease('[1, 2]')
Check("Release array: no ok", r["ok"], false)
r := VersionPrograma.ParseRelease('<html>rate limit</html>')
Check("Release no JSON: no ok", r["ok"], false)
Check("Release no JSON: error", InStr(r["error"], "no válida") > 0, true)
r := VersionPrograma.ParseRelease('')
Check("Release vacío: no ok", r["ok"], false)

; --- UrlSegura
Check("UrlSegura comillas", VersionPrograma.UrlSegura('https://github.com/DavidFernandezCano/Hooded-Helper/" & calc'), VersionPrograma.UrlReleases)
Check("UrlSegura http", VersionPrograma.UrlSegura("http://github.com/DavidFernandezCano/Hooded-Helper/releases"), VersionPrograma.UrlReleases)

; --- versión local (de la directiva ;@Ahk2Exe-SetVersion de HoodedHelper.ahk)
raiz := RegExReplace(A_ScriptDir, "\\tests$", "")
vl := VersionPrograma.Local(raiz)
Check("Local no vacía", vl != "", true)
dirRaiz := raiz
loop read dirRaiz "\HoodedHelper.ahk"
    if RegExMatch(A_LoopReadLine, "i)^;@Ahk2Exe-SetVersion\s+(\S+)", &m) {
        Check("Local = directiva SetVersion", vl, VersionPrograma.Normalizar(m[1]))
        break
    }
Check("Local carpeta sin programa", VersionPrograma.Local(A_Temp "\no_existe_hh_" A_TickCount), "")

; --- estado (en una carpeta temporal)
tmp := A_Temp "\hh_test_version_" A_TickCount
DirCreate(tmp)
est := VersionPrograma.LeerEstado(tmp)
Check("Estado vacío: avisada", est["avisada"], "")
VersionPrograma.GuardarEstado(tmp, Map("avisada", "1.2", "remota", "1.2",
    "url", "https://github.com/DavidFernandezCano/Hooded-Helper/releases/tag/1.2", "comprobado", "2026-12-10 12:00"))
Check("Estado en estado\", FileExist(tmp "\estado\version_programa.txt") != "", true)
est := VersionPrograma.LeerEstado(tmp)
Check("Estado avisada", est["avisada"], "1.2")
Check("Estado remota", est["remota"], "1.2")
Check("Estado url", est["url"], "https://github.com/DavidFernandezCano/Hooded-Helper/releases/tag/1.2")
Check("Estado comprobado", est["comprobado"], "2026-12-10 12:00")
FileDelete(tmp "\estado\version_programa.txt")
FileAppend("avisada=1.3`nurl=https://malo.example.com/x`n", tmp "\estado\version_programa.txt", "UTF-8")
est := VersionPrograma.LeerEstado(tmp)
Check("Estado con BOM: avisada", est["avisada"], "1.3")
Check("Estado url ajena se corrige", est["url"], VersionPrograma.UrlReleases)
try DirDelete(tmp, 1)

Out("")
Out("RESUMEN test_version: " gPass " PASS, " gFail " FAIL")
ExitApp(gFail ? 1 : 0)
