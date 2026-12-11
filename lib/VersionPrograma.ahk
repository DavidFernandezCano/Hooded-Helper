#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\Json.ahk
; =============================================================================
; VersionPrograma.ahk — aviso de versión nueva del PROGRAMA (exe y código) de Hooded Helper
;
; El actualizador (Updater.ahk) solo trae datos; el programa nuevo llega con el zip de la release.
; Esto solo consulta la última release de GitHub y compara versiones (nunca descarga): con
; [actualizacion] programa=auto, lib\AutoUpdate.ahk descarga e instala el zip de la release (lista de
; assets en r["assets"]); con "avisar", el usuario abre la página de la release en el navegador.
;
;   v := VersionPrograma.Local(dir)       ; versión del programa: la del .exe (FileGetVersion) o, sin
;                                         ; compilar, la de ";@Ahk2Exe-SetVersion" de dir\HoodedHelper.ahk
;                                         ; (ÚNICA fuente de la versión). "1.1.0" o "" si no se sabe.
;   VersionPrograma.Comprobar(cb)         ; ASÍNCRONO (WinHttp + SetTimer, máx. TimeoutMs): llama a
;       cb(r) con r = Map(ok, version, tag, url, nombre, error, silencioso, assets). Devuelve false si ya hay
;       una comprobación en curso (entonces no llama a cb). silencioso = fallo de red, tiempo agotado
;       o límite de la API (403/429): no merece entrar en errores.txt.
;   VersionPrograma.ParseRelease(texto)   ; JSON de /releases/latest -> mismo Map que arriba (sin red);
;                                         ; assets = Array de Map(nombre, url, tam) (browser_download_url)
;   VersionPrograma.ApiUrl()              ; UrlApi o, SOLO para pruebas, HH_PRUEBAS_URL_RELEASES si es
;                                         ; http://127.0.0.1 o http://localhost (servidor de releases local)
;                                         ; y existe el marcador <dirPrograma>\.hh_pruebas (ModoPruebas)
;   VersionPrograma.Normalizar("v1.2")    ; "1.2"; "" si no es una versión final (1.2-beta, rc, ...)
;   VersionPrograma.Comparar(a, b)        ; >0 si a es más nueva que b (numérica por partes; 1.1 = 1.1.0)
;   VersionPrograma.Corta("1.1.0.0")      ; "1.1" (para enseñar)
;   VersionPrograma.Evaluar(remota, local, avisada) ; Map(nueva, avisar): avisar = nueva y no avisada aún
;   VersionPrograma.LeerEstado(dir) / GuardarEstado(dir, m)   ; estado\version_programa.txt (UTF-8,
;       clave=valor): avisada (última versión avisada con un aviso), remota, url, comprobado
;
; Solo se habla con api.github.com (permitido por las reglas del proyecto). La URL que se abre en el
; navegador solo se acepta si es del repositorio oficial en github.com; si no, la de releases/latest.
; =============================================================================

class VersionPrograma {
    static UrlApi := "https://api.github.com/repos/DavidFernandezCano/Hooded-Helper/releases/latest"
    static UrlReleases := "https://github.com/DavidFernandezCano/Hooded-Helper/releases/latest"
    static PrefijoUrl := "https://github.com/DavidFernandezCano/Hooded-Helper/"
    static EstadoNombre := "version_programa.txt"
    static TimeoutMs := 15000
    static MaxTam := 4 * 1024 * 1024
    static _enCurso := ""

    ; URL de la API de la última release. Pruebas: variable de entorno HH_PRUEBAS_URL_RELEASES con la URL
    ; completa de un "releases/latest" falso; solo se acepta en 127.0.0.1 / localhost (nunca otro host)
    ; y con el marcador de pruebas (ModoPruebas).
    static ApiUrl() {
        p := VersionPrograma.UrlPruebas()
        return p != "" ? p : VersionPrograma.UrlApi
    }

    ; Modo de pruebas: los ganchos HH_PRUEBAS_URL_RELEASES, HH_PRUEBAS_SIN_FIRMA (AutoUpdate) y
    ; HH_PRUEBAS_RUTA_JUEGO (GameWatch) solo se aceptan si existe el ARCHIVO marcador <carpeta del
    ; programa>\.hh_pruebas. El zip de la release nunca lo trae (tools\compilar.bat solo copia lib, lang,
    ; data... y unos pocos archivos con nombre fijo; AutoUpdate.Clasificar lo protege) y las pruebas lo
    ; crean en sus copias temporales. Así una variable de entorno puesta por otro programa no basta.
    static MarcadorPruebas := ".hh_pruebas"
    static DirPruebas := A_ScriptDir        ; carpeta del programa (las pruebas .ahk lo cambian)

    static ModoPruebas(dir := "") {
        a := FileExist(RTrim(dir != "" ? dir : VersionPrograma.DirPruebas, "\") "\" VersionPrograma.MarcadorPruebas)
        return a != "" && !InStr(a, "D")
    }

    static UrlPruebas() {
        if !VersionPrograma.ModoPruebas()
            return ""
        p := Trim(EnvGet("HH_PRUEBAS_URL_RELEASES"))
        return RegExMatch(p, "i)^http://(127\.0\.0\.1|localhost)(:\d{1,5})?/[^\s`"'<>]*$") ? p : ""
    }

    ; ---------------------------------------------------------------- versiones
    ; "1.1" / "v1.2" / "V 1.2.1" / " 01.2 " -> "1.1" / "1.2" / "1.2.1" / "1.2". Pre-releases y
    ; cualquier otra cosa ("1.2-beta", "1.2rc1", "1.2.0+x", "", "latest") -> "". Hasta 4 partes.
    static Normalizar(tag) {
        t := Trim(String(tag), " `t`r`n")
        t := RegExReplace(t, "i)^v\s*", "")
        if !RegExMatch(t, "^\d{1,9}(\.\d{1,9}){0,3}$")
            return ""
        out := ""
        for p in StrSplit(t, ".")
            out .= (A_Index > 1 ? "." : "") Integer(p)
        return out
    }

    ; >0 si a es más nueva que b, <0 si es más vieja, 0 si son iguales o alguna no es válida
    ; (una versión que no se entiende nunca provoca un aviso)
    static Comparar(a, b) {
        na := VersionPrograma.Normalizar(a), nb := VersionPrograma.Normalizar(b)
        if na = "" || nb = ""
            return 0
        pa := StrSplit(na, "."), pb := StrSplit(nb, ".")
        loop Max(pa.Length, pb.Length) {
            x := A_Index <= pa.Length ? Integer(pa[A_Index]) : 0
            y := A_Index <= pb.Length ? Integer(pb[A_Index]) : 0
            if x != y
                return x > y ? 1 : -1
        }
        return 0
    }

    ; "1.1.0.0" -> "1.1"; "1.2.1.0" -> "1.2.1"; "2" -> "2.0"; inválida -> tal cual
    static Corta(v) {
        n := VersionPrograma.Normalizar(v)
        if n = ""
            return String(v)
        while RegExMatch(n, "^\d+\.\d+(\.\d+)*\.0$")
            n := SubStr(n, 1, InStr(n, ".", , -1) - 1)
        return InStr(n, ".") ? n : n ".0"
    }

    ; nueva = remota > local; avisar = nueva y todavía no se avisó de esa versión (ni de una mayor)
    static Evaluar(remota, actual, avisada := "") {
        nueva := VersionPrograma.Comparar(remota, actual) > 0
        avisar := nueva && (VersionPrograma.Normalizar(avisada) = ""
            || VersionPrograma.Comparar(remota, avisada) > 0)
        return Map("nueva", nueva, "avisar", avisar)
    }

    ; Versión del programa en marcha ("" si no se puede saber: entonces no se avisa de nada)
    static Local(dir := A_ScriptDir) {
        if A_IsCompiled {
            try {
                n := VersionPrograma.Normalizar(FileGetVersion(A_ScriptFullPath))
                if n != ""
                    return n
            }
        }
        f := RTrim(StrReplace(dir, "/", "\"), "\") "\HoodedHelper.ahk"
        try {
            loop read f {
                if RegExMatch(A_LoopReadLine, "i)^\s*;@Ahk2Exe-SetVersion\s+(\S+)", &m)
                    return VersionPrograma.Normalizar(m[1])
                if A_Index > 80
                    break
            }
        }
        return ""
    }

    ; ---------------------------------------------------------------- JSON de la release
    static ParseRelease(texto) {
        r := VersionPrograma._Resultado()
        try {
            o := Json.Load(texto)
        } catch as e {
            r["error"] := "Respuesta de GitHub no válida (" e.Message ")."
            return r
        }
        if !(o is Map) {
            r["error"] := "Respuesta de GitHub no válida (no es un objeto)."
            return r
        }
        tag := o.Has("tag_name") ? Trim(String(o["tag_name"])) : ""
        r["tag"] := tag
        r["nombre"] := o.Has("name") ? String(o["name"]) : ""
        if tag = "" {
            r["error"] := "La release no tiene tag_name."
            return r
        }
        if (o.Has("draft") && o["draft"] = 1) || (o.Has("prerelease") && o["prerelease"] = 1) {
            r["error"] := "La última release es un borrador o una versión de prueba (" tag ")."
            return r
        }
        v := VersionPrograma.Normalizar(tag)
        if v = "" {
            r["error"] := "Versión de la release no reconocida (" tag ")."
            return r
        }
        r["version"] := v
        r["url"] := VersionPrograma.UrlSegura(o.Has("html_url") ? o["html_url"] : "")
        if o.Has("assets") && (o["assets"] is Array) {
            for a in o["assets"] {
                if !(a is Map) || !a.Has("name") || !a.Has("browser_download_url")
                    continue
                tam := a.Has("size") && IsNumber(a["size"]) ? Integer(a["size"]) : -1
                r["assets"].Push(Map("nombre", String(a["name"]), "url", String(a["browser_download_url"]), "tam", tam))
            }
        }
        r["ok"] := true
        return r
    }

    ; Solo páginas del repositorio oficial en github.com (https, sin espacios ni comillas)
    static UrlSegura(u) {
        u := Trim(String(u))
        if InStr(u, VersionPrograma.PrefijoUrl, true) = 1 && !RegExMatch(u, "[\s`"'<>``]")
            && StrLen(u) < 300
            return u
        return VersionPrograma.UrlReleases
    }

    static _Resultado() => Map("ok", false, "version", "", "tag", "", "url", "", "nombre", "",
        "error", "", "silencioso", false, "assets", [])

    ; ---------------------------------------------------------------- red (asíncrona)
    static Comprobar(alAcabar) {
        if IsObject(VersionPrograma._enCurso)
            return false
        try {
            req := ComObject("WinHttp.WinHttpRequest.5.1")
            req.Open("GET", VersionPrograma.ApiUrl(), true)
            req.SetRequestHeader("User-Agent", "HoodedHelper")
            req.SetRequestHeader("Accept", "application/vnd.github+json")
            req.SetTimeouts(5000, 5000, 5000, 10000)
            req.Send()
        } catch as e {
            r := VersionPrograma._Resultado()
            r["error"] := "No se pudo conectar con GitHub (" Trim(e.Message, " `r`n") ")."
            r["silencioso"] := true
            alAcabar(r)
            return true
        }
        st := {req: req, cb: alAcabar, t0: A_TickCount, fn: ""}
        st.fn := ObjBindMethod(VersionPrograma, "_Sondear")
        VersionPrograma._enCurso := st
        SetTimer(st.fn, 250)
        return true
    }

    static _Sondear() {
        st := VersionPrograma._enCurso
        if !IsObject(st)
            return
        r := VersionPrograma._Resultado()
        listo := false
        try {
            listo := st.req.WaitForResponse(0)
        } catch as e {
            r["error"] := "No se pudo conectar con GitHub (" Trim(e.Message, " `r`n") ")."
            r["silencioso"] := true
            return VersionPrograma._Acabar(st, r)
        }
        if !listo {
            if A_TickCount - st.t0 > VersionPrograma.TimeoutMs {
                try st.req.Abort()
                r["error"] := "GitHub no contesta (tiempo agotado)."
                r["silencioso"] := true
                return VersionPrograma._Acabar(st, r)
            }
            return
        }
        try {
            status := st.req.Status
            if status != 200 {
                r["error"] := "GitHub ha contestado HTTP " status "."
                r["silencioso"] := (status = 403 || status = 429 || status >= 500)
                return VersionPrograma._Acabar(st, r)
            }
            texto := st.req.ResponseText
            if StrLen(texto) > VersionPrograma.MaxTam {
                r["error"] := "Respuesta de GitHub demasiado grande."
                return VersionPrograma._Acabar(st, r)
            }
            r := VersionPrograma.ParseRelease(texto)
        } catch as e {
            r["error"] := "Error al leer la respuesta de GitHub (" Trim(e.Message, " `r`n") ")."
            r["silencioso"] := true
        }
        VersionPrograma._Acabar(st, r)
    }

    static _Acabar(st, r) {
        SetTimer(st.fn, 0)
        VersionPrograma._enCurso := ""
        cb := st.cb
        try cb(r)
    }

    ; ---------------------------------------------------------------- estado
    static RutaEstado(dir) => RTrim(StrReplace(dir, "/", "\"), "\") "\estado\" VersionPrograma.EstadoNombre

    static LeerEstado(dir) {
        m := Map("avisada", "", "remota", "", "url", "", "comprobado", "")
        try {
            loop parse FileRead(VersionPrograma.RutaEstado(dir), "UTF-8"), "`n", "`r" {
                p := InStr(A_LoopField, "=")
                if !p
                    continue
                k := Trim(SubStr(A_LoopField, 1, p - 1), " `t" Chr(0xFEFF))
                if m.Has(k)
                    m[k] := Trim(SubStr(A_LoopField, p + 1))
            }
        }
        if m["url"] != ""
            m["url"] := VersionPrograma.UrlSegura(m["url"])
        return m
    }

    static GuardarEstado(dir, m) {
        f := VersionPrograma.RutaEstado(dir)
        SplitPath(f, , &d)
        if !FileExist(d)
            DirCreate(d)
        txt := "# Hooded Helper: última versión del programa vista en GitHub (solo para no repetir el aviso)`n"
        for k in ["avisada", "remota", "url", "comprobado"]
            txt .= k "=" (m.Has(k) ? StrReplace(StrReplace(String(m[k]), "`r"), "`n") : "") "`n"
        tmp := f ".tmp"
        try FileDelete(tmp)
        FileAppend(txt, tmp, "UTF-8-RAW")
        FileMove(tmp, f, 1)
    }
}
