#Requires AutoHotkey v2.0
; =============================================================================
; I18n.ahk — textos de la interfaz en varios idiomas (español / inglés)
;
;   I18n.Load(dirLang)        ; lee dirLang\es.ini + dirLang\es_*.ini y dirLang\en.ini + dirLang\en_*.ini
;                             ; (cada módulo puede tener su archivo: es_panel.ini, en_panel.ini...)
;   I18n.SetLang("en")        ; "es" | "en" (otro valor = "es")
;   I18n.Lang                 ; idioma activo ("es" por defecto)
;   I18n.T("wizard.siguiente")           ; texto del idioma activo
;   I18n.T("wizard.paso", 2, 6)          ; "{1}", "{2}"... se sustituyen por los argumentos
;   I18n.Has(clave)           ; true si la clave existe en algún idioma
;
; Búsqueda: idioma activo -> español -> la propia clave (así un texto que falta se ve y no rompe).
; Si se llama a T() sin haber llamado antes a Load(), carga sola la carpeta lang junto a lib
; (lib\..\lang) o, si no existe, A_ScriptDir\lang.
;
; Formato de lang\xx.ini (UTF-8, con o sin BOM; no es un .ini de Windows: no se usa IniRead):
;   ; comentario            (también "#" al principio de línea)
;   clave=texto             (se recortan los espacios alrededor de la clave; el texto se deja tal cual
;                            salvo el retorno de carro final)
;   \n = salto de línea, \\ = barra invertida; cualquier otra "\x" se deja igual (rutas como C:\Users).
;   Las líneas "[sección]" se ignoran (sirven solo para ordenar el archivo).
; =============================================================================

class I18n {
    static Lang := "es"
    static Textos := Map()           ; idioma -> Map(clave -> texto)
    static Dir := ""                 ; carpeta cargada ("" = aún no se ha cargado nada)
    static Idiomas := ["es", "en"]

    static SetLang(lang) {
        lang := StrLower(Trim(String(lang)))
        I18n.Lang := (lang = "en") ? "en" : "es"
        return I18n.Lang
    }

    static Load(dirLang := "") {
        if (dirLang = "")
            dirLang := I18n._DirPorDefecto()
        dirLang := RTrim(String(dirLang), "\/")
        I18n.Dir := dirLang
        I18n.Textos := Map()
        I18n.Textos.CaseSense := false
        for lang in I18n.Idiomas {
            m := I18n.LeerArchivo(dirLang "\" lang ".ini")
            ; más archivos del mismo idioma (lang\es_panel.ini, lang\en_ajustes.ini...): se suman en orden
            ; alfabético; si una clave se repite, gana el último archivo leído
            lista := ""
            Loop Files dirLang "\" lang "_*.ini", "F"
                lista .= A_LoopFileFullPath "`n"
            if (lista != "")
                for ruta in StrSplit(Sort(Trim(lista, "`n"), "CL"), "`n")
                    for k, v in I18n.LeerArchivo(ruta)
                        m[k] := v
            I18n.Textos[lang] := m
        }
        return I18n.Textos["es"].Count + I18n.Textos["en"].Count
    }

    static T(clave, args*) {
        if (I18n.Dir = "")
            I18n.Load()
        txt := ""
        if (I18n.Textos.Has(I18n.Lang) && I18n.Textos[I18n.Lang].Has(clave))
            txt := I18n.Textos[I18n.Lang][clave]
        else if (I18n.Textos.Has("es") && I18n.Textos["es"].Has(clave))
            txt := I18n.Textos["es"][clave]
        else
            txt := clave
        for i, a in args
            txt := StrReplace(txt, "{" i "}", String(a))
        return txt
    }

    static Has(clave) {
        if (I18n.Dir = "")
            I18n.Load()
        for lang, m in I18n.Textos
            if m.Has(clave)
                return true
        return false
    }

    ; Map(clave -> texto) de un archivo; Map vacío si no existe o no se puede leer
    static LeerArchivo(ruta) {
        m := Map()
        m.CaseSense := false
        if !FileExist(ruta)
            return m
        try txt := FileRead(ruta, "UTF-8")
        catch
            return m
        if (SubStr(txt, 1, 1) = Chr(0xFEFF))
            txt := SubStr(txt, 2)
        for linea in StrSplit(txt, "`n", "`r") {
            l := LTrim(linea, " `t")
            if (l = "" || SubStr(l, 1, 1) = ";" || SubStr(l, 1, 1) = "#" || SubStr(l, 1, 1) = "[")
                continue
            p := InStr(l, "=")
            if (p < 2)
                continue
            clave := Trim(SubStr(l, 1, p - 1), " `t")
            if (clave != "")
                m[clave] := I18n._Desescapar(SubStr(l, p + 1))
        }
        return m
    }

    static _Desescapar(s) {
        if !InStr(s, "\")
            return s
        out := "", i := 1, n := StrLen(s)
        while (i <= n) {
            c := SubStr(s, i, 1)
            if (c = "\" && i < n) {
                d := SubStr(s, i + 1, 1)
                if (d == "n") {
                    out .= "`n", i += 2
                    continue
                }
                if (d = "\") {
                    out .= "\", i += 2
                    continue
                }
            }
            out .= c, i += 1
        }
        return out
    }

    static _DirPorDefecto() {
        ; compilado: A_LineFile es el .exe, así que se mira primero junto al ejecutable
        cands := A_IsCompiled ? [A_ScriptDir "\lang"] : [A_LineFile "\..\..\lang", A_ScriptDir "\lang", A_ScriptDir "\..\lang"]
        for d in cands {
            full := I18n._Completa(d)
            if DirExist(full)
                return full
        }
        return I18n._Completa(A_ScriptDir "\lang")
    }

    static _Completa(ruta) {
        buf := Buffer(2048 * 2, 0)
        if DllCall("GetFullPathNameW", "str", ruta, "uint", 2048, "ptr", buf, "ptr", 0, "uint")
            return StrGet(buf)
        return ruta
    }
}
