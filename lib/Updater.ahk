#Requires AutoHotkey v2.0
; =============================================================================
; Updater.ahk — actualizador de datos de Hooded Helper (consejos, data, builds, assets)
;
; Uso:
;   up := Updater(A_ScriptDir, cfg["actualizacion"]["url"])   ; url vacía = desactivado
;   r := up.Check()   ; Map: ok, disponible, versionLocal, versionRemota, notas, error, archivos
;   if r["ok"] && r["disponible"] {
;       a := up.Apply()   ; Map: ok, actualizados (Array de rutas "consejos/acto5.txt"), error,
;                         ;      version, backup (carpeta de la copia de seguridad o "")
;       ; tras a["ok"]: recargar consejos/datos (Tips.Load(), etc.)
;   }
;   Updater.LocalVersion(A_ScriptDir)   ; "2026.12.10-1" (data\version.txt) o "" si no existe
;   Updater.UrlOficial                  ; URL raw del repositorio oficial (valor sugerido para la clave)
;
; urlBase: carpeta remota que contiene manifest.txt, p. ej.
;   https://raw.githubusercontent.com/DavidFernandezCano/Hooded-Helper/main
;   (repositorio oficial https://github.com/DavidFernandezCano/Hooded-Helper; su raíz = carpeta
;   del programa, manifest.txt en la raíz; ver ACTUALIZAR.md)
;   (si se pega acabando en /manifest.txt, se quita). Solo https:// (http:// solo para
;   127.0.0.1/localhost, pruebas). También se acepta una carpeta local o file:///… (pruebas).
;
; Manifest (texto UTF-8, una clave por línea, # = comentario):
;   version=2026.12.11-1
;   notas=Actos 5 y 6 de la 1.0          (puede repetirse: se une con saltos de línea)
;   archivo=consejos/acto5.txt|1234|<sha256 en hex>
;
; Seguridad:
;   - Solo rutas relativas con "/" bajo consejos/, data/, builds/, assets/. Se rechazan "..",
;     ".", rutas absolutas, unidades (":"), "\", caracteres de control, nombres de dispositivo
;     de Windows, segmentos ocultos (".x"), carpetas estado/ backup/ lib/, config.ini,
;     mis_notas.txt y cualquier extensión que no esté en ExtPermitidas (las ejecutables, con
;     motivo explícito). Una sola línea mala invalida TODO el manifest.
;   - data/version.txt lo gestiona el actualizador: si el manifest lo trae, se ignora.
;   - Apply descarga todo a una carpeta temporal y verifica tamaño y SHA-256 (bcrypt) de cada
;     archivo ANTES de tocar nada. Si algo falla, no cambia nada.
;   - Copia de seguridad de lo que va a sustituir en backup\AAAAMMDD_HHMMSS\ (se guardan las
;     5 últimas). Sustitución: copia a "<destino>.hhnew" en la misma carpeta y MoveFileExW
;     (REPLACE_EXISTING | WRITE_THROUGH). Si falla a medias, restaura desde la copia.
;   - Nunca borra archivos locales que no estén en el manifest.
; Nunca lanza excepciones: los errores vuelven en r["error"] (texto en español).
; Download() es bloqueante: llamar desde un SetTimer o tras mostrar la UI.
; =============================================================================

class Updater {
    static Carpetas := ["consejos", "data", "builds", "assets"]
    ; v1.1+: manifest2.txt (los .exe v1.0 siguen leyendo manifest.txt, congelado con datos v1.0)
    static ManifestNombre := "manifest2.txt"
    static ExtPermitidas := ",txt,ini,md,csv,json,png,jpg,jpeg,gif,webp,bmp,ico,wav,mp3,ogg,ttf,otf,"
    static ExtEjecutables := ",ahk,ah2,ahk2,exe,dll,com,bat,cmd,ps1,psm1,psd1,vbs,vbe,js,jse,wsf,"
        . "wsh,wsc,msi,msp,scr,lnk,url,reg,hta,cpl,pif,jar,py,pyw,sys,drv,ocx,inf,chm,msc,"
        . "application,gadget,sct,xll,"
    static SegmentosProhibidos := ",estado,backup,lib,"
    static NombresProhibidos := ",config.ini,mis_notas.txt,desktop.ini,"
    static MaxTamArchivo := 50 * 1024 * 1024
    static MaxTamManifest := 1024 * 1024
    static MaxArchivos := 5000
    static BackupsGuardados := 5
    static UrlOficial := "https://raw.githubusercontent.com/DavidFernandezCano/Hooded-Helper/main"

    __New(dir, urlBase := "") {
        this.dir := RTrim(StrReplace(dir, "/", "\"), "\")
        this.urlBase := urlBase
        this.manifest := ""
        this.modo := ""        ; "http" | "local" | ""
        this.raiz := ""        ; URL (sin "/" final) o carpeta local (sin "\" final)
        this.errorUrl := ""
        this._ParseUrl(urlBase)
    }

    ; ---------------------------------------------------------------- API pública
    Check() {
        r := Map("ok", false, "disponible", false, "versionLocal", this.VersionLocal(),
            "versionRemota", "", "notas", "", "error", "", "archivos", 0)
        this.manifest := ""
        if this.modo = "" {
            r["error"] := this.errorUrl
            return r
        }
        tmp := ""
        try {
            tmp := Updater._TempDir()
            f := tmp "\" Updater.ManifestNombre
            this._Fetch(Updater.ManifestNombre, f)
            if FileGetSize(f) > Updater.MaxTamManifest
                throw Error("El manifest es demasiado grande.")
            m := Updater.ParseManifest(FileRead(f, "UTF-8"))
            this.manifest := m
            r["versionRemota"] := m["version"]
            r["notas"] := m["notas"]
            r["archivos"] := m["archivos"].Length
            r["disponible"] := Updater.CompareVersions(m["version"], r["versionLocal"]) > 0
            r["ok"] := true
        } catch as e {
            r["error"] := e.Message
        }
        Updater._Borrar(tmp)
        return r
    }

    ; forzar = true: aplica aunque la versión remota no sea más nueva (reparar archivos)
    Apply(forzar := false) {
        r := Map("ok", false, "actualizados", [], "error", "", "version", "", "backup", "")
        if !IsObject(this.manifest) {
            c := this.Check()
            if !c["ok"] {
                r["error"] := c["error"]
                return r
            }
        }
        m := this.manifest
        r["version"] := m["version"]
        local_ := this.VersionLocal()
        if !forzar && Updater.CompareVersions(m["version"], local_) <= 0 {
            r["ok"] := true
            return r
        }
        tmp := ""
        try {
            tmp := Updater._TempDir()
            ; 1) Descargar y verificar lo que cambia (sin tocar la carpeta del programa)
            pendientes := []
            for i, a in m["archivos"] {
                dest := this.dir "\" StrReplace(a["ruta"], "/", "\")
                at := FileExist(dest)
                if InStr(at, "D")
                    throw Error("No se puede actualizar " a["ruta"] ": existe una carpeta con ese nombre.")
                if at != "" && FileGetSize(dest) = a["tam"] && Updater.Sha256File(dest) = a["sha"]
                    continue
                parte := tmp "\f" i ".part"
                try this._Fetch(a["ruta"], parte)
                catch as e
                    throw Error("No se pudo descargar " a["ruta"] ": " e.Message)
                tam := FileGetSize(parte)
                if tam != a["tam"]
                    throw Error("Actualización cancelada, no se ha cambiado nada: " a["ruta"]
                        " no coincide con el manifest (tamaño " tam " en vez de " a["tam"] ").")
                if Updater.Sha256File(parte) != a["sha"]
                    throw Error("Actualización cancelada, no se ha cambiado nada: " a["ruta"]
                        " no coincide con el manifest (SHA-256 distinto).")
                pendientes.Push(Map("ruta", a["ruta"], "src", parte, "dest", dest, "existia", at != ""))
            }
            verFile := this.dir "\data\version.txt"
            verTmp := tmp "\version.txt"
            FileAppend(m["version"] "`n", verTmp, "UTF-8-RAW")
            pendientes.Push(Map("ruta", "", "src", verTmp, "dest", verFile, "existia", FileExist(verFile) != ""))

            ; 2) Copia de seguridad de lo que existe
            bdir := this._BackupDir()
            hayCopia := false
            for p in pendientes {
                if !p["existia"]
                    continue
                rel := SubStr(p["dest"], StrLen(this.dir) + 2)
                Updater._CrearPadre(bdir "\" rel)
                FileCopy(p["dest"], bdir "\" rel, 1)
                p["backup"] := bdir "\" rel
                hayCopia := true
            }
            if hayCopia
                r["backup"] := bdir

            ; 3) Sustituir (con vuelta atrás si algo falla)
            hechos := []
            try {
                for p in pendientes {
                    Updater._ReplaceAtomic(p["src"], p["dest"])
                    hechos.Push(p)
                }
            } catch as e {
                Updater._Rollback(hechos)
                throw Error("Error al sustituir archivos (se ha restaurado la copia de seguridad): " e.Message)
            }
            for p in pendientes
                if p["ruta"] != ""
                    r["actualizados"].Push(p["ruta"])
            r["ok"] := true
            this.manifest := ""
            this._PodarBackups()
        } catch as e {
            r["error"] := e.Message
        }
        Updater._Borrar(tmp)
        return r
    }

    VersionLocal() => Updater.LocalVersion(this.dir)

    static LocalVersion(dir) {
        f := RTrim(StrReplace(dir, "/", "\"), "\") "\data\version.txt"
        try {
            loop parse FileRead(f, "UTF-8"), "`n", "`r" {
                v := Trim(A_LoopField, " `t")
                if v != "" && SubStr(v, 1, 1) != "#"
                    return v
            }
        }
        return ""
    }

    ; ---------------------------------------------------------------- manifest
    ; Devuelve Map(version, notas, archivos: [Map(ruta, tam, sha)]) o lanza Error con el motivo.
    static ParseManifest(texto) {
        version := "", notas := "", archivos := [], vistos := Map()
        loop parse texto, "`n", "`r" {
            n := A_Index
            linea := Trim(A_LoopField, " `t")
            if n = 1 && SubStr(linea, 1, 1) = Chr(0xFEFF)
                linea := SubStr(linea, 2)
            if linea = "" || SubStr(linea, 1, 1) = "#"
                continue
            p := InStr(linea, "=")
            if !p
                continue
            k := StrLower(Trim(SubStr(linea, 1, p - 1)))
            v := SubStr(linea, p + 1)
            switch k {
                case "version":
                    v := Trim(v)
                    if !RegExMatch(v, "^[0-9A-Za-z][0-9A-Za-z._-]{0,39}$")
                        throw Error("Manifest rechazado (línea " n "): versión no válida.")
                    version := v
                case "notas":
                    notas .= (notas = "" ? "" : "`n") Trim(v)
                case "archivo":
                    partes := StrSplit(v, "|")
                    if partes.Length != 3
                        throw Error("Manifest rechazado (línea " n "): formato ruta|tamaño|sha256.")
                    motivo := ""
                    ruta := Updater.RutaValida(partes[1], &motivo)
                    if ruta = ""
                        throw Error("Manifest rechazado (línea " n "): ruta «" partes[1] "» no permitida: " motivo ".")
                    tam := Trim(partes[2]), sha := StrLower(Trim(partes[3]))
                    if !RegExMatch(tam, "^\d{1,10}$") || Integer(tam) > Updater.MaxTamArchivo
                        throw Error("Manifest rechazado (línea " n "): tamaño no válido.")
                    if !RegExMatch(sha, "^[0-9a-f]{64}$")
                        throw Error("Manifest rechazado (línea " n "): SHA-256 no válido.")
                    clave := StrLower(ruta)
                    if vistos.Has(clave)
                        throw Error("Manifest rechazado (línea " n "): ruta repetida " ruta ".")
                    vistos[clave] := 1
                    if clave = "data/version.txt"
                        continue
                    archivos.Push(Map("ruta", ruta, "tam", Integer(tam), "sha", sha))
                    if archivos.Length > Updater.MaxArchivos
                        throw Error("Manifest rechazado: demasiados archivos.")
            }
        }
        if version = ""
            throw Error("No es un manifest válido (falta version=). ¿Es correcta la URL de actualización?")
        return Map("version", version, "notas", notas, "archivos", archivos)
    }

    ; Ruta normalizada ("consejos/acto5.txt", carpeta raíz en minúsculas) o "" (motivo en &motivo).
    static RutaValida(ruta, &motivo := "") {
        motivo := ""
        if ruta = "" || StrLen(ruta) > 200
            return Updater._No(&motivo, "vacía o demasiado larga")
        if RegExMatch(ruta, "[\x00-\x1F\x7F<>:`"|?*\\]")
            return Updater._No(&motivo, "contiene caracteres no permitidos (\ : * ? `" < > | o de control)")
        if SubStr(ruta, 1, 1) = "/" || SubStr(ruta, 1, 1) = "~"
            return Updater._No(&motivo, "ruta absoluta")
        segs := StrSplit(ruta, "/")
        if segs.Length < 2
            return Updater._No(&motivo, "debe estar dentro de consejos/, data/, builds/ o assets/")
        for s in segs {
            if s = ""
                return Updater._No(&motivo, "segmento vacío (//)")
            if s = "." || s = ".."
                return Updater._No(&motivo, "contiene . o ..")
            if SubStr(s, 1, 1) = "."
                return Updater._No(&motivo, "archivo o carpeta oculta")
            if SubStr(s, -1) = "." || SubStr(s, -1) = " " || SubStr(s, 1, 1) = " "
                return Updater._No(&motivo, "nombre acabado en punto o con espacios en los extremos")
            if RegExMatch(s, "i)^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])(\..*)?$")
                return Updater._No(&motivo, "nombre reservado de Windows")
            if A_Index > 1 && InStr(Updater.SegmentosProhibidos, "," StrLower(s) ",")
                && A_Index < segs.Length
                return Updater._No(&motivo, "carpeta protegida (" s ")")
        }
        raiz := StrLower(segs[1])
        ok := false
        for c in Updater.Carpetas
            if raiz = c
                ok := true
        if !ok
            return Updater._No(&motivo, "solo se permiten consejos/, data/, builds/ y assets/")
        nombre := StrLower(segs[segs.Length])
        if InStr(Updater.NombresProhibidos, "," nombre ",")
            return Updater._No(&motivo, "archivo protegido (" nombre ")")
        if !RegExMatch(nombre, "\.([a-z0-9]+)$", &mx)
            return Updater._No(&motivo, "sin extensión")
        ext := mx[1]
        if InStr(Updater.ExtEjecutables, "," ext ",")
            return Updater._No(&motivo, "extensión ejecutable (." ext ")")
        if !InStr(Updater.ExtPermitidas, "," ext ",")
            return Updater._No(&motivo, "tipo de archivo no permitido (." ext ")")
        segs[1] := raiz
        out := ""
        for s in segs
            out .= (A_Index > 1 ? "/" : "") s
        return out
    }

    static _No(&motivo, texto) {
        motivo := texto
        return ""
    }

    ; >0 si a es más nueva que b. Compara los grupos de números en orden ("2026.12.11-1").
    static CompareVersions(a, b) {
        pa := Updater._Numeros(a), pb := Updater._Numeros(b)
        loop Max(pa.Length, pb.Length) {
            x := A_Index <= pa.Length ? pa[A_Index] : 0
            y := A_Index <= pb.Length ? pb[A_Index] : 0
            if x != y
                return x > y ? 1 : -1
        }
        return 0
    }

    static _Numeros(v) {
        out := [], pos := 1
        while pos := RegExMatch(v, "\d{1,15}", &m, pos) {
            out.Push(Integer(m[0]))
            pos += StrLen(m[0])
        }
        return out
    }

    ; ---------------------------------------------------------------- SHA-256 (bcrypt)
    static Sha256File(ruta) {
        f := FileOpen(ruta, "r")
        if !f
            throw OSError(A_LastError, , "No se puede abrir " ruta)
        f.Pos := 0   ; incluir la BOM si la hay (FileOpen la salta)
        hAlg := 0, hHash := 0
        try {
            if st := DllCall("bcrypt\BCryptOpenAlgorithmProvider", "Ptr*", &hAlg, "WStr", "SHA256",
                "Ptr", 0, "UInt", 0, "UInt")
                throw Error(Format("BCryptOpenAlgorithmProvider: 0x{:08X}", st))
            objLen := 0, cb := 0
            if st := DllCall("bcrypt\BCryptGetProperty", "Ptr", hAlg, "WStr", "ObjectLength",
                "UInt*", &objLen, "UInt", 4, "UInt*", &cb, "UInt", 0, "UInt")
                throw Error(Format("BCryptGetProperty: 0x{:08X}", st))
            obj := Buffer(objLen, 0)
            if st := DllCall("bcrypt\BCryptCreateHash", "Ptr", hAlg, "Ptr*", &hHash, "Ptr", obj,
                "UInt", objLen, "Ptr", 0, "UInt", 0, "UInt", 0, "UInt")
                throw Error(Format("BCryptCreateHash: 0x{:08X}", st))
            buf := Buffer(1 << 20)
            while (n := f.RawRead(buf, buf.Size)) > 0
                if st := DllCall("bcrypt\BCryptHashData", "Ptr", hHash, "Ptr", buf, "UInt", n,
                    "UInt", 0, "UInt")
                    throw Error(Format("BCryptHashData: 0x{:08X}", st))
            dig := Buffer(32, 0)
            if st := DllCall("bcrypt\BCryptFinishHash", "Ptr", hHash, "Ptr", dig, "UInt", 32,
                "UInt", 0, "UInt")
                throw Error(Format("BCryptFinishHash: 0x{:08X}", st))
            hex := ""
            loop 32
                hex .= Format("{:02x}", NumGet(dig, A_Index - 1, "UChar"))
            return hex
        } finally {
            f.Close()
            if hHash
                DllCall("bcrypt\BCryptDestroyHash", "Ptr", hHash)
            if hAlg
                DllCall("bcrypt\BCryptCloseAlgorithmProvider", "Ptr", hAlg, "UInt", 0)
        }
    }

    ; ---------------------------------------------------------------- internos
    _ParseUrl(u) {
        u := Trim(u, " `t`r`n`"'")
        if u = "" {
            this.errorUrl := "Actualizaciones desactivadas: falta la URL ([actualizacion] url en config.ini)."
            return
        }
        if RegExMatch(u, "i)/manifest2?\.txt$", &mm)
            u := SubStr(u, 1, -StrLen(mm[0]))
        if RegExMatch(u, "i)^(https?)://([^/:?#]+)", &m) {
            if StrLower(m[1]) = "http" && !RegExMatch(m[2], "i)^(127\.0\.0\.1|localhost)$") {
                this.errorUrl := "La URL de actualización debe empezar por https://"
                return
            }
            if RegExMatch(u, "[\s`"<>]") {
                this.errorUrl := "La URL de actualización no es válida."
                return
            }
            this.modo := "http", this.raiz := RTrim(u, "/")
            return
        }
        if RegExMatch(u, "i)^file:///(.+)$", &m)
            u := Updater._UrlDecode(m[1])
        if RegExMatch(u, "^([A-Za-z]:[\\/]|\\\\|/)") {
            this.modo := "local", this.raiz := RTrim(StrReplace(u, "/", "\"), "\")
            return
        }
        this.errorUrl := "La URL de actualización no es válida (debe empezar por https://)."
    }

    _Fetch(rel, destino) {
        if FileExist(destino)
            FileDelete(destino)
        if this.modo = "http" {
            Download(this.raiz "/" Updater._UrlEncodePath(rel), destino)
        } else {
            src := this.raiz "\" StrReplace(rel, "/", "\")
            if !FileExist(src) || InStr(FileExist(src), "D")
                throw Error("no existe " src)
            FileCopy(src, destino, 1)
        }
        if !FileExist(destino)
            throw Error("descarga vacía")
    }

    _BackupDir() {
        base := this.dir "\backup\" FormatTime(, "yyyyMMdd_HHmmss")
        d := base, i := 1
        while FileExist(d)
            d := base "_" (++i)
        DirCreate(d)
        return d
    }

    _PodarBackups() {
        try {
            lista := []
            loop files this.dir "\backup\*", "D"
                if RegExMatch(A_LoopFileName, "^\d{8}_\d{6}(_\d+)?$")
                    lista.Push(A_LoopFileName)
            if lista.Length <= Updater.BackupsGuardados
                return
            ; orden por nombre (= por fecha)
            s := ""
            for x in lista
                s .= x "`n"
            s := Sort(RTrim(s, "`n"))
            orden := StrSplit(s, "`n")
            loop orden.Length - Updater.BackupsGuardados
                try DirDelete(this.dir "\backup\" orden[A_Index], 1)
        }
    }

    static _ReplaceAtomic(src, dest) {
        Updater._CrearPadre(dest)
        nuevo := dest ".hhnew"
        FileCopy(src, nuevo, 1)
        if FileExist(dest)
            try FileSetAttrib("-R", dest)
        ; MOVEFILE_REPLACE_EXISTING (1) | MOVEFILE_WRITE_THROUGH (8)
        if !DllCall("MoveFileExW", "WStr", nuevo, "WStr", dest, "UInt", 0x9) {
            err := A_LastError
            try FileDelete(nuevo)
            throw OSError(err, , dest)
        }
    }

    static _Rollback(hechos) {
        i := hechos.Length
        while i >= 1 {
            p := hechos[i--]
            try {
                if p["existia"] && p.Has("backup")
                    Updater._ReplaceAtomic(p["backup"], p["dest"])
                else if !p["existia"]
                    FileDelete(p["dest"])
            }
        }
    }

    static _CrearPadre(ruta) {
        SplitPath(ruta, , &d)
        if d != "" && !FileExist(d)
            DirCreate(d)
    }

    static _TempDir() {
        d := A_Temp "\HoodedHelper_upd_" A_TickCount "_" Random(1000, 9999)
        DirCreate(d)
        return d
    }

    static _Borrar(d) {
        if d != "" && InStr(d, "\HoodedHelper_upd_")
            try DirDelete(d, 1)
    }

    static _UrlEncodePath(rel) {
        n := StrPut(rel, "UTF-8")
        b := Buffer(n)
        StrPut(rel, b, "UTF-8")
        out := ""
        loop n - 1 {
            c := NumGet(b, A_Index - 1, "UChar")
            if (c >= 0x30 && c <= 0x39) || (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A)
                || c = 0x2D || c = 0x2E || c = 0x5F || c = 0x7E || c = 0x2F
                out .= Chr(c)
            else
                out .= Format("%{:02X}", c)
        }
        return out
    }

    static _UrlDecode(s) {
        if !InStr(s, "%")
            return s
        b := Buffer(StrLen(s) * 3 + 1, 0), n := 0, i := 1
        while i <= StrLen(s) {
            ch := SubStr(s, i, 1)
            if ch = "%" && RegExMatch(SubStr(s, i + 1, 2), "^[0-9A-Fa-f]{2}$") {
                NumPut("UChar", Integer("0x" SubStr(s, i + 1, 2)), b, n++)
                i += 3
            } else {
                t := Buffer(8, 0)
                k := StrPut(ch, t, "UTF-8") - 1
                loop k
                    NumPut("UChar", NumGet(t, A_Index - 1, "UChar"), b, n++)
                i += 1
            }
        }
        return StrGet(b, n, "UTF-8")
    }
}
