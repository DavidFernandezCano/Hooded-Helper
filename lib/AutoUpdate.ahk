#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\VersionPrograma.ahk
#Include %A_LineFile%\..\Updater.ahk
#Include %A_LineFile%\..\FirmaRelease.ahk
; =============================================================================
; AutoUpdate.ahk — instala sola la versión nueva del PROGRAMA (exe y código) desde las releases de GitHub
;
; Complementa a VersionPrograma.ahk (consulta /releases/latest y compara versiones) y a Updater.ahk
; (solo datos). Ajuste [actualizacion] programa = auto | avisar | no (Config.NormProgramaUpd).
;
; Cuándo (AutoUpdate.Decidir): solo con programa=auto, conexiones automáticas activas ([actualizacion]
; auto=1 y url no vacía), ejecutándose COMPILADO (con el .ahk nunca se reemplaza nada: solo avisa),
; con el juego CERRADO (si está abierto se pospone al próximo arranque) y como mucho MaxIntentos veces
; por versión (estado\actualizacion_programa.txt); después solo avisa.
;
; Cómo (en el programa, asíncrono, sin bloquear la interfaz):
;   au := AutoUpdate(dirPrograma)
;   au.Iniciar(rel, cb)     ; rel = resultado de VersionPrograma (ok, version, assets). cb(res) con
;                           ; res = Map(ok, error, version, dirNuevo, trabajo, firma)
;     1. ElegirAssets: HoodedHelper_v<ver>.zip, SHA256SUMS.txt y SHA256SUMS.txt.sig de la release (URLs
;        solo de https://github.com/DavidFernandezCano/Hooded-Helper/releases/download/; zip de 50 MB como
;        mucho). Si falta alguno no se instala: solo se avisa (el programa lo mira antes de decidir).
;     2. Descarga (WinHttp asíncrono) de SHA256SUMS.txt y SHA256SUMS.txt.sig a %TEMP%\hh_actualizacion\<fecha>\
;        y comprueba la firma de SHA256SUMS.txt (lib\FirmaRelease.ahk, punto «; FIRMA:» de _TrasSig) ANTES de
;        usar los hashes; sin firma válida (o sin clave en el programa: CLAVE = "PENDIENTE") no se instala y
;        esa versión pasa a solo avisar (res["firma"] = true). Después descarga el zip: sin su hash en
;        SHA256SUMS.txt o si no coincide, no se instala.
;     3. Descomprime con PowerShell + System.IO.Compression.ZipFile (ventana oculta, script extraer.ps1 en
;        la carpeta temporal): valida CADA entrada antes de extraer nada (sin «..», rutas absolutas, «:»,
;        nombres que acaben en punto o espacio, «~» de los nombres cortos 8.3, nombres reservados de Windows,
;        repetidos ni nada fuera de la carpeta: zip slip y normalización de rutas de Windows), comprueba el
;        código de salida y que el nº de archivos extraídos sea el de entradas del zip, y que el zip trae
;        HoodedHelper.exe con la versión de la release.
;   AutoUpdate.MotivoNoInstalar(dir)      ; "" o por qué no se puede instalar sola (exe renombrado, falta
;       dir\HoodedHelper.exe, no se puede escribir en dir o dir\backup): entonces solo se avisa, sin cerrar.
;   AutoUpdate.Lanzar(dirPrograma, res)   ; vuelve a mirar MotivoNoInstalar, copia el exe ACTUAL a la carpeta
;       temporal y lo lanza con /aplicar-actualizacion "<dirPrograma>" <pidViejo> "<dirNuevo>" <versión>
;       "<exe viejo>"; después el programa sale.
;   AutoUpdate.MarcarArrancada(dir)       ; la versión nueva, al terminar App.Start() (abierta con /actualizado),
;       escribe arrancada=<pid> en el estado: es la señal de que ha cargado bien.
;
; El instalador (la copia temporal, AutoUpdate.ModoAplicar → Aplicar): espera a que termine el programa
; viejo, copia de seguridad de lo que va a sustituir en backup\programa_<versión vieja>_<fecha>\ (se
; guardan BackupsGuardados), sustituye (FileCopy + MoveFileEx, con reintentos por el antivirus: hasta
; ReintentosExeMs con el .exe), comprueba la versión del exe instalado, abre el HoodedHelper.exe nuevo y
; espera EsperaArranqueMs la marca arrancada=<pid> (un error de carga de AutoHotkey deja el proceso vivo
; con un diálogo y sin marca). Si algo falla: cierra ese proceso (solo ese pid), restaura la copia, borra
; lo nuevo y abre la versión vieja con /sin-actualizar (ese arranque no vuelve a intentarlo). TODA salida
; con fallo vuelve a abrir el programa viejo (dir\HoodedHelper.exe o, si no existe, el exe que estaba
; abierto) y lo anota. Las copias viejas solo se podan tras confirmar que la nueva ha arrancado.
; Se usa el exe ACTUAL (no el nuevo) para instalar: la lógica de instalación es la ya instalada y probada,
; y no depende de los argumentos que entienda la versión nueva.
;
; Qué se toca (AutoUpdate.Clasificar): solo lo que trae el zip. Nunca: config.ini, mis_notas*.txt,
; estado\, backup\, errores.txt, zonas/frases_desconocidas.txt. Nunca se borra nada que el zip no traiga
; (las builds del usuario se quedan; las del zip con el mismo nombre sí se sustituyen). Si los datos
; locales (data\version.txt, actualizador de datos) son MÁS NUEVOS que los del zip, de data\ builds\
; assets\ consejos\ solo se añaden archivos que falten (no se vuelve a datos viejos).
;
; Estado (estado\actualizacion_programa.txt, UTF-8 clave=valor): version (la que se intenta), intentos,
; error, instalada (pendiente de avisar «actualizado a la X»), desde, fallida (pendiente de avisar «no
; se pudo»), fecha, decision (la última al arrancar, para diagnóstico), arrancada (pid de la versión
; nueva que ha cargado bien). Los fallos van a errores.txt («Actualizar programa: ...»).
;
; Pruebas (solo con el archivo marcador <dirPrograma>\.hh_pruebas, ver VersionPrograma.ModoPruebas; el zip
; de la release nunca lo trae): HH_PRUEBAS_URL_RELEASES (solo 127.0.0.1/localhost) cambia la URL de la API
; y permite descargas del mismo origen; HH_PRUEBAS_SIN_FIRMA=1 no pide SHA256SUMS.txt.sig ni comprueba la
; firma; HH_PRUEBAS_CLAVE_FIRMA = clave pública de prueba (tests\fixtures\firma_prueba) en vez de la CLAVE. Nunca lanza excepciones hacia fuera (salvo Lanzar, que avisa así de que no ha lanzado nada).
; =============================================================================

class AutoUpdate {
    static PrefijoDescarga := "https://github.com/DavidFernandezCano/Hooded-Helper/releases/download/"
    static NombreSums := "SHA256SUMS.txt"
    static NombreSig := "SHA256SUMS.txt.sig"
    static NombreExe := "HoodedHelper.exe"
    static MaxTamZip := 50 * 1024 * 1024
    static MaxTamSums := 64 * 1024
    static MaxTamSig := 4 * 1024
    static MaxIntentos := 3
    static BackupsGuardados := 3
    static EstadoNombre := "actualizacion_programa.txt"
    static ArgAplicar := "/aplicar-actualizacion"
    static ArgSinActualizar := "/sin-actualizar"
    static ArgActualizado := "/actualizado"
    static NombresProtegidos := ",config.ini,errores.txt,zonas_desconocidas.txt,frases_desconocidas.txt,desktop.ini,thumbs.db,.hh_pruebas,"
    static CarpetasProtegidas := ",estado,backup,"
    static CarpetasDatos := ",data,builds,assets,consejos,"
    static TimeoutDescargaMs := 300000
    static TimeoutExtraerMs := 180000
    static EsperaViejoMs := 30000
    static EsperaArranqueMs := 20000      ; la versión nueva tiene que escribir arrancada=<pid> en este tiempo
    static ReintentosExeMs := 15000       ; sustituir el .exe (antivirus que lo tiene abierto al escanearlo)
    static ReintentosMs := 3000           ; sustituir el resto de archivos
    static ClavesEstado := ["version", "intentos", "error", "instalada", "desde", "fallida", "fecha", "decision", "arrancada"]

    ; =========================================================== lógica pura (sin red)
    static DirTemp() => A_Temp "\hh_actualizacion"

    ; "auto" | "avisar" | "no" (cualquier otro valor -> "auto", como Config.NormProgramaUpd)
    static NormModo(v) {
        s := StrLower(Trim(String(v), " `t`""))
        return (s = "avisar" || s = "no") ? s : "auto"
    }

    ; p: Map con modo, conexiones, compilado, nueva, juegoAbierto, intentos, sinActualizar, ocupado y
    ; bloqueo ("" o el motivo por el que no se puede instalar sola: MotivoNoInstalar, release sin assets).
    ; -> "nada" | "avisar" (comportamiento de siempre: aviso una vez por versión) | "posponer" (al
    ;    próximo arranque) | "esperar" (reintentar en esta sesión: hay una ventana a medias o el
    ;    actualizador de datos está trabajando) | "instalar"
    static Decidir(p) {
        v(k, d := false) => p.Has(k) ? p[k] : d
        modo := AutoUpdate.NormModo(v("modo", "auto"))
        if !v("conexiones") || modo = "no" || !v("nueva")
            return "nada"
        if modo = "avisar" || !v("compilado") || Integer(v("intentos", 0)) >= AutoUpdate.MaxIntentos
            || String(v("bloqueo", "")) != ""
            return "avisar"
        if v("sinActualizar") || v("juegoAbierto")
            return "posponer"
        if v("ocupado")
            return "esperar"
        return "instalar"
    }

    ; URL de descarga permitida: assets de las releases del repositorio oficial (o, en pruebas, el mismo
    ; origen que HH_PRUEBAS_URL_RELEASES)
    static UrlDescargaValida(u) {
        u := Trim(String(u))
        if u = "" || StrLen(u) > 500 || RegExMatch(u, "[\s`"'<>``\\]") || RegExMatch(u, "/\.\.?(/|$)")
            return false
        if InStr(u, AutoUpdate.PrefijoDescarga, true) = 1 && StrLen(u) > StrLen(AutoUpdate.PrefijoDescarga)
            return true
        p := VersionPrograma.UrlPruebas()
        return p != "" && RegExMatch(p, "i)^http://[^/]+/", &m) && InStr(u, m[0]) = 1
    }

    ; Dirección final tras las redirecciones de GitHub (github.com -> *.githubusercontent.com)
    static HostFinalValido(u) {
        if RegExMatch(u, "i)^https://([^/:?#@]+)(:443)?(/|$)", &m) {
            h := StrLower(m[1])
            return h = "github.com" || RegExMatch(h, "^([a-z0-9-]+\.)*githubusercontent\.com$")
        }
        return AutoUpdate.UrlDescargaValida(u)
    }

    static NombresZip(version) {
        c := VersionPrograma.Corta(version), n := VersionPrograma.Normalizar(version)
        l := ["HoodedHelper_v" c ".zip"]
        if n != "" && n != c
            l.Push("HoodedHelper_v" n ".zip")
        return l
    }

    ; Pruebas: sin SHA256SUMS.txt.sig ni comprobación de firma (solo con el marcador .hh_pruebas)
    static SinFirmaPruebas() => VersionPrograma.ModoPruebas() && EnvGet("HH_PRUEBAS_SIN_FIRMA") = "1"

    ; Clave pública con la que se comprueba SHA256SUMS.txt: la de FirmaRelease.CLAVE o, solo en modo de
    ; pruebas (marcador .hh_pruebas), la de HH_PRUEBAS_CLAVE_FIRMA (base64 del blob, como CLAVE)
    static ClaveFirma() {
        if VersionPrograma.ModoPruebas() {
            c := Trim(EnvGet("HH_PRUEBAS_CLAVE_FIRMA"), " `t`r`n")
            if c != ""
                return c
        }
        return FirmaRelease.CLAVE
    }

    ; "" si se puede comprobar la firma; si no (CLAVE = "PENDIENTE" o no válida), el motivo: nunca se
    ; instala, solo se avisa
    static MotivoSinFirma() {
        if AutoUpdate.SinFirmaPruebas() || FirmaRelease.Configurada(AutoUpdate.ClaveFirma())
            return ""
        return "El programa no tiene la clave para comprobar la firma de las releases: no se instala solo."
    }

    ; rel = resultado de VersionPrograma.ParseRelease -> Map(ok, error, zip, sums, sig) (Map del asset; sig
    ; puede ser "" solo en pruebas con HH_PRUEBAS_SIN_FIRMA=1)
    static ElegirAssets(rel) {
        r := Map("ok", false, "error", "", "zip", "", "sums", "", "sig", "")
        ver := rel.Has("version") ? rel["version"] : ""
        if VersionPrograma.Normalizar(ver) = "" {
            r["error"] := "La release no tiene una versión válida."
            return r
        }
        nombres := AutoUpdate.NombresZip(ver)
        for a in (rel.Has("assets") ? rel["assets"] : []) {
            n := StrLower(a["nombre"])
            if !IsObject(r["zip"]) {
                for z in nombres
                    if n = StrLower(z) {
                        r["zip"] := a
                        break
                    }
            }
            if !IsObject(r["sums"]) && n = StrLower(AutoUpdate.NombreSums)
                r["sums"] := a
            if !IsObject(r["sig"]) && n = StrLower(AutoUpdate.NombreSig)
                r["sig"] := a
        }
        if !IsObject(r["zip"]) {
            r["error"] := "La release " ver " no trae " nombres[1] "."
            return r
        }
        if !IsObject(r["sums"]) {
            r["error"] := "La release " ver " no trae " AutoUpdate.NombreSums ": no se instala sin poder comprobar el zip."
            return r
        }
        if !IsObject(r["sig"]) && !AutoUpdate.SinFirmaPruebas() {
            r["error"] := "La release " ver " no trae " AutoUpdate.NombreSig ": no se instala sin la firma de " AutoUpdate.NombreSums "."
            return r
        }
        for k in ["zip", "sums", "sig"] {
            if IsObject(r[k]) && !AutoUpdate.UrlDescargaValida(r[k]["url"]) {
                r["error"] := "Dirección de descarga no permitida: " r[k]["url"]
                return r
            }
        }
        if r["zip"]["tam"] > AutoUpdate.MaxTamZip || r["sums"]["tam"] > AutoUpdate.MaxTamSums
            || (IsObject(r["sig"]) && r["sig"]["tam"] > AutoUpdate.MaxTamSig) {
            r["error"] := "Archivo de la release demasiado grande (" r["zip"]["tam"] " bytes)."
            return r
        }
        r["ok"] := true
        return r
    }

    ; "sha256  nombre" (o "sha256 *nombre", formato de sha256sum) -> Map nombre -> sha en minúsculas
    static ParseSums(texto) {
        m := Map()
        m.CaseSense := "Off"
        loop parse String(texto), "`n", "`r" {
            l := Trim(A_LoopField, " `t" Chr(0xFEFF))
            if l = "" || SubStr(l, 1, 1) = "#"
                continue
            if RegExMatch(l, "^([0-9A-Fa-f]{64})\s+\*?(.+)$", &x) {
                n := RegExReplace(Trim(x[2]), "^.*[\\/]")
                if n != ""
                    m[n] := StrLower(x[1])
            }
        }
        return m
    }

    ; rel: ruta relativa dentro del zip ("lib\Json.ahk"). -> "proteger" | "saltar" | "sustituir" | "nuevo"
    static Clasificar(rel, existe, datosLocalesMasNuevos := false) {
        r := StrReplace(String(rel), "/", "\")
        if r = "" || InStr(r, ":") || SubStr(r, 1, 1) = "\" || RegExMatch(r, "(^|\\)\.\.?(\\|$)")
            || RegExMatch(r, "[\x00-\x1f]")
            return "proteger"
        partes := StrSplit(r, "\")
        primera := StrLower(partes[1]), nombre := StrLower(partes[partes.Length])
        if partes.Length > 1 && InStr(AutoUpdate.CarpetasProtegidas, "," primera ",")
            return "proteger"
        if InStr(AutoUpdate.NombresProtegidos, "," nombre ",")
            return "proteger"
        if partes.Length = 1 && RegExMatch(nombre, "^mis_notas.*\.txt$")
            return "proteger"
        if RegExMatch(nombre, "\.(hhnew|part|tmp)$")
            return "proteger"
        if existe && datosLocalesMasNuevos && partes.Length > 1 && InStr(AutoUpdate.CarpetasDatos, "," primera ",")
            return "saltar"
        return existe ? "sustituir" : "nuevo"
    }

    ; Lista de archivos del zip descomprimido (dirNuevo) con su acción en dirPrograma.
    ; -> Map(archivos: [Map(rel, accion, src, dest)], datosLocalesMasNuevos)
    static Plan(dirNuevo, dirPrograma) {
        dirNuevo := RTrim(dirNuevo, "\"), dirPrograma := RTrim(dirPrograma, "\")
        vl := Updater.LocalVersion(dirPrograma), vn := Updater.LocalVersion(dirNuevo)
        mas := (vl != "" && vn != "" && Updater.CompareVersions(vl, vn) > 0)
        lista := []
        loop files dirNuevo "\*", "FR" {
            rel := SubStr(A_LoopFileFullPath, StrLen(dirNuevo) + 2)
            dest := dirPrograma "\" rel
            at := FileExist(dest)
            acc := InStr(at, "D") ? "proteger" : AutoUpdate.Clasificar(rel, at != "", mas)
            lista.Push(Map("rel", rel, "accion", acc, "src", A_LoopFileFullPath, "dest", dest))
        }
        return Map("archivos", lista, "datosLocalesMasNuevos", mas)
    }

    ; Carpeta del zip descomprimido que tiene HoodedHelper.exe (la raíz o su única subcarpeta), o ""
    static RaizZip(d) {
        d := RTrim(d, "\")
        if FileExist(d "\" AutoUpdate.NombreExe)
            return d
        subs := []
        loop files d "\*", "D"
            subs.Push(A_LoopFileFullPath)
        if subs.Length = 1 && FileExist(subs[1] "\" AutoUpdate.NombreExe)
            return subs[1]
        return ""
    }

    static TieneArg(arg, args := A_Args) {
        for a in args
            if a = arg
                return true
        return false
    }

    static EsModoAplicar(args := A_Args) => args.Length >= 1 && args[1] = AutoUpdate.ArgAplicar

    ; "" si se puede instalar sola en dir; si no, el motivo (entonces solo se avisa y nunca se cierra):
    ; el exe que corre no se llama HoodedHelper.exe (p. ej. «HoodedHelper (1).exe»: el instalador no lo
    ; encontraría), falta dir\HoodedHelper.exe, o no se puede escribir en dir o en dir\backup.
    static MotivoNoInstalar(dir, nombreExe := A_ScriptName) {
        dir := RTrim(StrReplace(dir, "/", "\"), "\")
        if StrLower(nombreExe) != StrLower(AutoUpdate.NombreExe)
            return "El programa se llama «" nombreExe "» y no " AutoUpdate.NombreExe ": no se instala solo (renómbralo o actualiza a mano)."
        a := FileExist(dir "\" AutoUpdate.NombreExe)
        if a = "" || InStr(a, "D")
            return "No existe " dir "\" AutoUpdate.NombreExe ": no se instala solo."
        return AutoUpdate.ComprobarEscritura(dir)
    }

    ; Crea y borra un archivo de prueba en dir y en dir\backup (crea backup\ si falta). "" o el motivo.
    static ComprobarEscritura(dir) {
        dir := RTrim(dir, "\")
        for d in [dir, dir "\backup"] {
            f := d "\.hh_escritura_" DllCall("GetCurrentProcessId", "UInt") ".tmp"
            try {
                a := FileExist(d)
                if a != "" && !InStr(a, "D")
                    throw Error("existe un archivo con ese nombre")
                if a = ""
                    DirCreate(d)
                FileAppend("x", f, "UTF-8-RAW")
                FileDelete(f)
            } catch as e {
                try FileDelete(f)
                return "No se puede escribir en " d " (" Trim(e.Message, " `r`n") "): no se instala solo."
            }
        }
        return ""
    }

    ; ---------------------------------------------------------------- estado
    static RutaEstado(dir) => RTrim(StrReplace(dir, "/", "\"), "\") "\estado\" AutoUpdate.EstadoNombre

    static LeerEstado(dir) {
        m := Map()
        for k in AutoUpdate.ClavesEstado
            m[k] := ""
        try {
            loop parse FileRead(AutoUpdate.RutaEstado(dir), "UTF-8"), "`n", "`r" {
                p := InStr(A_LoopField, "=")
                if !p
                    continue
                k := Trim(SubStr(A_LoopField, 1, p - 1), " `t" Chr(0xFEFF))
                if m.Has(k)
                    m[k] := Trim(SubStr(A_LoopField, p + 1))
            }
        }
        return m
    }

    static GuardarEstado(dir, m) {
        f := AutoUpdate.RutaEstado(dir)
        SplitPath(f, , &d)
        if !FileExist(d)
            DirCreate(d)
        txt := "# Hooded Helper: actualización automática del programa (intentos por versión y avisos pendientes)`n"
        for k in AutoUpdate.ClavesEstado
            txt .= k "=" (m.Has(k) ? StrReplace(StrReplace(String(m[k]), "`r"), "`n", " ") : "") "`n"
        tmp := f ".tmp"
        try FileDelete(tmp)
        FileAppend(txt, tmp, "UTF-8-RAW")
        FileMove(tmp, f, 1)
    }

    ; Intentos ya hechos con esta versión (0 si el estado es de otra)
    static Intentos(est, version) {
        if VersionPrograma.Normalizar(version) = "" || VersionPrograma.Normalizar(est["version"]) = ""
            || VersionPrograma.Comparar(est["version"], version) != 0
            return 0
        return IsInteger(est["intentos"]) ? Integer(est["intentos"]) : 0
    }

    ; Suma (o resta) un intento a la versión (se anota ANTES de empezar: un cierre a medias también cuenta)
    static AnotarIntento(dir, version, delta := 1) {
        try {
            est := AutoUpdate.LeerEstado(dir)
            n := AutoUpdate.Intentos(est, version)
            est["version"] := VersionPrograma.Normalizar(version)
            est["intentos"] := Max(0, n + delta)
            est["fecha"] := FormatTime(, "yyyy-MM-dd HH:mm")
            AutoUpdate.GuardarEstado(dir, est)
        }
    }

    static AnotarDecision(dir, dec) {
        try {
            est := AutoUpdate.LeerEstado(dir)
            est["decision"] := dec " " FormatTime(, "yyyy-MM-dd HH:mm:ss")
            AutoUpdate.GuardarEstado(dir, est)
        }
    }

    ; fallida = true cuando el programa se cerró para instalar y se ha vuelto a la versión vieja
    static AnotarFallo(dir, version, msg, fallida := false) {
        AutoUpdate.Log(dir, "versión " version ": " msg)
        try {
            est := AutoUpdate.LeerEstado(dir)
            est["error"] := msg
            if fallida
                est["fallida"] := VersionPrograma.Normalizar(version), est["instalada"] := ""
            est["fecha"] := FormatTime(, "yyyy-MM-dd HH:mm")
            AutoUpdate.GuardarEstado(dir, est)
        }
    }

    ; Como AnotarFallo (sin «fallida») pero solo si no es el mismo error que ya está anotado: para lo que se
    ; vuelve a comprobar en cada arranque (exe renombrado, carpeta sin permisos, release sin firma)
    static AnotarUnaVez(dir, version, msg) {
        try {
            if AutoUpdate.LeerEstado(dir)["error"] = StrReplace(StrReplace(msg, "`r"), "`n", " ")
                return false
        }
        AutoUpdate.AnotarFallo(dir, version, msg)
        return true
    }

    ; La versión nueva, abierta por el instalador con /actualizado, avisa de que ha cargado bien
    static MarcarArrancada(dir, pid := 0) {
        try {
            est := AutoUpdate.LeerEstado(dir)
            est["arrancada"] := pid ? pid : DllCall("GetCurrentProcessId", "UInt")
            AutoUpdate.GuardarEstado(dir, est)
            return true
        }
        return false
    }

    static Log(dir, msg) {
        try FileAppend(FormatTime(, "yyyy-MM-dd HH:mm:ss") " Actualizar programa: " msg "`n",
            RTrim(dir, "\") "\errores.txt", "UTF-8")
    }

    ; Borra restos de actualizaciones anteriores en %TEMP% (lo que esté en uso se queda)
    static Limpiar(excepto := "") {
        loop files AutoUpdate.DirTemp() "\*", "D" {
            if excepto != "" && A_LoopFileFullPath = excepto
                continue
            try DirDelete(A_LoopFileFullPath, 1)
        }
    }

    ; ======================================================= en el programa (asíncrono)
    __New(dirPrograma) {
        this.dir := RTrim(StrReplace(dirPrograma, "/", "\"), "\")
        this.cb := "", this.rel := "", this.assets := "", this.dl := "", this.timer := ""
        this.trabajo := "", this.fSums := "", this.fSig := "", this.fZip := "", this.sha := "", this.dirExtr := ""
        this.fRes := "", this.pidExtr := 0, this.hExtr := 0, this.t0 := 0, this.acabado := false
    }

    Iniciar(rel, alAcabar) {
        this.cb := alAcabar, this.rel := rel
        el := AutoUpdate.ElegirAssets(rel)
        if !el["ok"]
            return this._Fallar(el["error"])
        this.assets := el
        try {
            AutoUpdate.Limpiar()
            this.trabajo := AutoUpdate.DirTemp() "\" A_Now "_" Random(100, 999)
            DirCreate(this.trabajo)
        } catch as e
            return this._Fallar("No se pudo crear la carpeta temporal (" e.Message ").")
        this.fSums := this.trabajo "\" AutoUpdate.NombreSums
        this.fSig := this.trabajo "\" AutoUpdate.NombreSig
        this.fZip := this.trabajo "\" el["zip"]["nombre"]
        this._Descargar(el["sums"]["url"], this.fSums, AutoUpdate.MaxTamSums, "_TrasSums")
    }

    _Descargar(url, destino, maxTam, siguiente) {
        try {
            req := ComObject("WinHttp.WinHttpRequest.5.1")
            req.Open("GET", url, true)
            req.SetRequestHeader("User-Agent", "HoodedHelper")
            req.SetTimeouts(10000, 10000, 15000, 60000)
            req.Send()
        } catch as e
            return this._Fallar("No se pudo descargar " url " (" Trim(e.Message, " `r`n") ").")
        this.dl := {req: req, url: url, destino: destino, max: maxTam, sig: siguiente, t0: A_TickCount}
        this._Timer("_SondearDescarga", 250)
    }

    _SondearDescarga() {
        d := this.dl
        if !IsObject(d)
            return this._Timer("")
        listo := false
        try listo := d.req.WaitForResponse(0)
        catch as e {
            this._Timer("")
            return this._Fallar("Error al descargar " d.url " (" Trim(e.Message, " `r`n") ").")
        }
        if !listo {
            if A_TickCount - d.t0 > AutoUpdate.TimeoutDescargaMs {
                try d.req.Abort()
                this._Timer("")
                return this._Fallar("Tiempo agotado al descargar " d.url ".")
            }
            return
        }
        this._Timer("")
        this.dl := ""
        try {
            st := d.req.Status
            if st != 200
                throw Error("HTTP " st)
            final := ""
            try final := d.req.Option(1)
            if final != "" && !AutoUpdate.HostFinalValido(final)
                throw Error("redirección a un sitio no permitido: " final)
            cl := ""
            try cl := d.req.GetResponseHeader("Content-Length")
            if IsInteger(cl) && Integer(cl) > d.max
                throw Error("demasiado grande (" cl " bytes)")
            AutoUpdate._GuardarCuerpo(d.req.ResponseBody, d.destino)
            if FileGetSize(d.destino) > d.max
                throw Error("demasiado grande")
        } catch as e
            return this._Fallar("No se pudo descargar " d.url " (" Trim(e.Message, " `r`n") ").")
        m := d.sig
        this.%m%()
    }

    static _GuardarCuerpo(cuerpo, f) {
        if FileExist(f)
            FileDelete(f)
        s := ComObject("ADODB.Stream")
        s.Type := 1
        s.Open()
        s.Write(cuerpo)
        s.SaveToFile(f, 2)
        s.Close()
    }

    _TrasSums() {
        if IsObject(this.assets["sig"])
            return this._Descargar(this.assets["sig"]["url"], this.fSig, AutoUpdate.MaxTamSig, "_TrasSig")
        this._TrasSig()
    }

    _TrasSig() {
        ; FIRMA: antes de fiarse de los hashes, SHA256SUMS.txt tiene que estar firmado con la clave de las
        ; releases (lib\FirmaRelease.ahk). Todavía no se ha descargado el zip ni se ha cerrado nada.
        err := this._ComprobarFirma()
        if err != ""
            return this._Fallar(err, true)
        try txt := FileRead(this.fSums, "UTF-8")
        catch as e
            return this._Fallar("No se pudo leer " AutoUpdate.NombreSums " (" e.Message ").")
        sums := AutoUpdate.ParseSums(txt)
        nombre := this.assets["zip"]["nombre"]
        if !sums.Has(nombre)
            return this._Fallar(AutoUpdate.NombreSums " no trae el SHA-256 de " nombre ": no se instala.")
        this.sha := sums[nombre]
        this._Descargar(this.assets["zip"]["url"], this.fZip, AutoUpdate.MaxTamZip, "_TrasZip")
    }

    _TrasZip() {
        try sha := Updater.Sha256File(this.fZip)
        catch as e
            return this._Fallar("No se pudo calcular el SHA-256 del zip (" e.Message ").")
        if sha != this.sha
            return this._Fallar("El SHA-256 de " this.assets["zip"]["nombre"] " no coincide con " AutoUpdate.NombreSums
                " (" sha " en vez de " this.sha "): no se instala.")
        this._Extraer()
    }

    ; "" si la firma de SHA256SUMS.txt es buena; si no, el motivo (y no se instala).
    _ComprobarFirma() {
        if AutoUpdate.SinFirmaPruebas()
            return ""
        m := AutoUpdate.MotivoSinFirma()
        if m != ""
            return m
        try {
            bytesSums := FileRead(this.fSums, "RAW")       ; los bytes EXACTOS descargados
            textoSig := FileRead(this.fSig, "UTF-8")
        } catch as e
            return "No se pudo leer " AutoUpdate.NombreSig " (" e.Message "): no se instala."
        if !FirmaRelease.Verificar(bytesSums, textoSig, AutoUpdate.ClaveFirma())
            return "Firma de " AutoUpdate.NombreSums " no válida: " FirmaRelease.error
        return ""
    }

    ; Script de PowerShell que extrae el zip con System.IO.Compression.ZipFile validando CADA entrada antes de
    ; extraer nada. Salida: 0 = bien (escribe "ok <nº de archivos>" en -Resultado); 2 = entrada peligrosa;
    ; 3 = otro error (el motivo va en -Resultado).
    static ScriptExtraer() {
        return "
        (
param([string]$Zip, [string]$Destino, [string]$Resultado)
$ErrorActionPreference = 'Stop'
function Salir([int]$c, [string]$m) { [IO.File]::WriteAllText($Resultado, $m, (New-Object Text.UTF8Encoding($false))); exit $c }
try {
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $base = [IO.Path]::GetFullPath($Destino).TrimEnd('\') + '\'
    $reservados = '^(con|prn|aux|nul|clock\$|conin\$|conout\$|com[0-9¹²³]|lpt[0-9¹²³])(\..*)?$'
    $z = [IO.Compression.ZipFile]::OpenRead($Zip)
    $vistos = @{}
    $lista = New-Object System.Collections.ArrayList
    foreach ($e in $z.Entries) {
        $n = $e.FullName.Replace('/', '\')
        $esDir = $n.EndsWith('\')
        $r = $n.TrimEnd('\')
        if ($r -eq '') { $z.Dispose(); Salir 2 'entrada sin nombre' }
        if ($r.StartsWith('\') -or $r.Contains(':')) { $z.Dispose(); Salir 2 ('ruta absoluta o con dos puntos: ' + $n) }
        foreach ($s in $r.Split('\')) {
            $malo = ''
            if ($s -eq '' -or $s -eq '.' -or $s -eq '..') { $malo = 'ruta con . o ..' }
            elseif ($s.EndsWith('.') -or $s.EndsWith(' ') -or $s.StartsWith(' ')) { $malo = 'nombre que empieza o acaba en espacio o acaba en punto' }
            elseif ($s.Contains('~')) { $malo = 'nombre con ~ (nombre corto 8.3)' }
            elseif ($s -match '[\x00-\x1f\x22<>|?*]') { $malo = 'caracteres no validos' }
            elseif ($s -match $reservados) { $malo = 'nombre reservado de Windows' }
            if ($malo -ne '') { $z.Dispose(); Salir 2 ($malo + ': ' + $n) }
        }
        $dest = [IO.Path]::GetFullPath($base + $r)
        if (-not $dest.StartsWith($base, [StringComparison]::OrdinalIgnoreCase)) { $z.Dispose(); Salir 2 ('fuera de la carpeta: ' + $n) }
        if ($esDir) { continue }
        if ($vistos.ContainsKey($dest)) { $z.Dispose(); Salir 2 ('entrada repetida: ' + $n) }
        $vistos[$dest] = 1
        [void]$lista.Add(@($e, $dest))
    }
    foreach ($x in $lista) {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($x[1]))
        [IO.Compression.ZipFileExtensions]::ExtractToFile($x[0], $x[1], $false)
    }
    $z.Dispose()
    Salir 0 ('ok ' + $lista.Count)
} catch {
    Salir 3 ('error: ' + $_.Exception.Message)
}
        )"
    }

    _Extraer() {
        this.dirExtr := this.trabajo "\nuevo"
        ps1 := this.trabajo "\extraer.ps1", this.fRes := this.trabajo "\extraer_resultado.txt"
        try {
            DirCreate(this.dirExtr)
            FileAppend(StrReplace(AutoUpdate.ScriptExtraer(), "`n", "`r`n"), ps1, "UTF-8")   ; con BOM (PowerShell 5.1)
            Run('powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' ps1 '" -Zip "' this.fZip
                '" -Destino "' this.dirExtr '" -Resultado "' this.fRes '"', this.trabajo, "Hide", &pid)
        } catch as e
            return this._Fallar("No se pudo descomprimir el zip (" e.Message ").")
        this.pidExtr := pid, this.t0 := A_TickCount
        ; manija del proceso para leer su código de salida (PROCESS_QUERY_LIMITED_INFORMATION | SYNCHRONIZE)
        this.hExtr := DllCall("OpenProcess", "UInt", 0x101000, "Int", 0, "UInt", pid, "Ptr")
        this._Timer("_SondearExtraer", 300)
    }

    _CerrarManija() {
        if this.hExtr
            DllCall("CloseHandle", "Ptr", this.hExtr)
        this.hExtr := 0
    }

    _SondearExtraer() {
        codigo := ""
        if this.hExtr {
            c := 0
            if DllCall("GetExitCodeProcess", "Ptr", this.hExtr, "UInt*", &c) && c != 259   ; 259 = STILL_ACTIVE
                codigo := c
        } else if !ProcessExist(this.pidExtr) {
            codigo := -1          ; sin manija: no se sabe el código; vale el archivo de resultado
        }
        if codigo = "" {
            if A_TickCount - this.t0 < AutoUpdate.TimeoutExtraerMs
                return
            try ProcessClose(this.pidExtr)
            this._Timer("")
            this._CerrarManija()
            return this._Fallar("Tiempo agotado al descomprimir el zip.")
        }
        this._Timer("")
        this._CerrarManija()
        res := ""
        try res := Trim(FileRead(this.fRes, "UTF-8"), " `t`r`n" Chr(0xFEFF))
        if (codigo != 0 && codigo != -1) || !RegExMatch(res, "^ok (\d+)$", &m)
            return this._Fallar("No se pudo descomprimir el zip de forma segura (código " codigo
                (res != "" ? ": " res : "") "): no se instala.")
        n := 0
        loop files this.dirExtr "\*", "FR"
            n++
        if n != Integer(m[1]) || n = 0
            return this._Fallar("Descompresión incompleta del zip (" n " archivos de " m[1] "): no se instala.")
        raiz := AutoUpdate.RaizZip(this.dirExtr)
        if raiz = ""
            return this._Fallar("El zip no trae " AutoUpdate.NombreExe " (o no se pudo descomprimir).")
        vn := ""
        try vn := VersionPrograma.Normalizar(FileGetVersion(raiz "\" AutoUpdate.NombreExe))
        if vn = "" || VersionPrograma.Comparar(vn, this.rel["version"]) != 0
            return this._Fallar("El " AutoUpdate.NombreExe " del zip es la versión «" vn "» y la release es la "
                this.rel["version"] ": no se instala.")
        this._Acabar(Map("ok", true, "error", "", "version", this.rel["version"], "dirNuevo", raiz,
            "trabajo", this.trabajo, "firma", false))
    }

    _Timer(metodo, ms := 0) {
        if IsObject(this.timer)
            SetTimer(this.timer, 0)
        this.timer := ""
        if metodo != "" {
            this.timer := ObjBindMethod(this, metodo)
            SetTimer(this.timer, ms)
        }
    }

    ; firma = true: fallo de la firma (no se reintenta: el programa pasa a solo avisar de esa versión)
    _Fallar(msg, firma := false) => this._Acabar(Map("ok", false, "error", msg, "firma", firma,
        "version", IsObject(this.rel) && this.rel.Has("version") ? this.rel["version"] : "", "dirNuevo", "", "trabajo", this.trabajo))

    _Acabar(res) {
        if this.acabado
            return
        this.acabado := true
        this._CerrarManija()
        if !res["ok"] && this.trabajo != "" && InStr(this.trabajo, "\hh_actualizacion\")
            try DirDelete(this.trabajo, 1)
        cb := this.cb
        try cb(res)
    }

    ; Copia el exe actual a la carpeta temporal y lo lanza en modo instalador. Lanza excepción si no puede
    ; (entonces el programa NO se cierra): sin compilar, exe renombrado, falta dir\HoodedHelper.exe o no se
    ; puede escribir en dir o dir\backup (MotivoNoInstalar).
    static Lanzar(dirPrograma, res) {
        dirPrograma := RTrim(dirPrograma, "\")
        if !A_IsCompiled
            throw Error("solo se instala con el programa compilado")
        m := AutoUpdate.MotivoNoInstalar(dirPrograma)
        if m != ""
            throw Error(m)
        dirAp := res["trabajo"] "\aplicar"
        DirCreate(dirAp)
        exe := dirAp "\HoodedHelper_actualizador.exe"
        FileCopy(A_ScriptFullPath, exe, 1)
        pid := DllCall("GetCurrentProcessId", "UInt")
        Run('"' exe '" ' AutoUpdate.ArgAplicar ' "' dirPrograma '" ' pid ' "' RTrim(res["dirNuevo"], "\") '" ' res["version"]
            ' "' A_ScriptFullPath '"', dirAp)
    }

    ; ======================================================= instalador (copia temporal)
    ; /aplicar-actualizacion <dirPrograma> <pidViejo> <dirNuevo> <versión> [<exe viejo>]
    static ModoAplicar(args := A_Args) {
        A_IconHidden := true
        if args.Length < 5 {
            ; sin argumentos suficientes no se sabe qué reabrir; si al menos llega la carpeta, se reabre
            if args.Length >= 2 && FileExist(RTrim(args[2], "\") "\" AutoUpdate.NombreExe)
                try Run('"' RTrim(args[2], "\") "\" AutoUpdate.NombreExe '" ' AutoUpdate.ArgSinActualizar, RTrim(args[2], "\"))
            return 2
        }
        pid := IsInteger(args[3]) ? Integer(args[3]) : 0
        r := AutoUpdate.Aplicar(args[2], pid, args[4], args[5], true, args.Length >= 6 ? args[6] : "")
        return r["ok"] ? 0 : 1
    }

    ; relanzar: true (abre los exe con Run), false (no abre nada: pruebas de copia) o una función
    ; f(exe, argumento) -> pid (pruebas). exeViejo: el exe que estaba abierto (se reabre si falta
    ; dir\HoodedHelper.exe). TODA salida con fallo reabre el programa viejo y lo anota (_Fracaso).
    static Aplicar(dir, pidViejo, dirNuevo, version, relanzar := true, exeViejo := "") {
        dir := RTrim(StrReplace(dir, "/", "\"), "\"), dirNuevo := RTrim(StrReplace(dirNuevo, "/", "\"), "\")
        r := Map("ok", false, "error", "", "backup", "", "restaurado", false, "reabierto", "")
        if exeViejo = "" && pidViejo
            try exeViejo := ProcessGetPath(pidViejo)
        try
            return AutoUpdate._Aplicar(dir, pidViejo, dirNuevo, version, relanzar, exeViejo, r)
        catch as e {
            r["error"] := "Error inesperado al instalar (" e.Message ")."
            return AutoUpdate._Fracaso(dir, version, r, relanzar, exeViejo)
        }
    }

    static _Aplicar(dir, pidViejo, dirNuevo, version, relanzar, exeViejo, r) {
        exeProg := dir "\" AutoUpdate.NombreExe
        if VersionPrograma.Normalizar(version) = "" || !FileExist(dirNuevo "\" AutoUpdate.NombreExe) {
            r["error"] := "Argumentos no válidos para instalar (" dir " / " dirNuevo " / " version ")."
            return AutoUpdate._Fracaso(dir, version, r, relanzar, exeViejo, pidViejo)
        }
        ; 1) esperar a que se cierre el programa viejo
        if pidViejo && ProcessExist(pidViejo)
            ProcessWaitClose(pidViejo, AutoUpdate.EsperaViejoMs / 1000)
        if pidViejo && ProcessExist(pidViejo) {
            ; colgado: no se toca nada; al reabrirlo (#SingleInstance Force) se sustituye al colgado
            r["error"] := "El programa no se ha cerrado en " Round(AutoUpdate.EsperaViejoMs / 1000) " s: no se ha cambiado nada."
            return AutoUpdate._Fracaso(dir, version, r, relanzar, exeViejo)
        }
        if !FileExist(exeProg) {
            r["error"] := "No existe " exeProg ": no se ha cambiado nada."
            return AutoUpdate._Fracaso(dir, version, r, relanzar, exeViejo)
        }
        AutoUpdate._EsperarEscribible(exeProg, 10000)
        verVieja := ""
        try verVieja := VersionPrograma.Normalizar(FileGetVersion(exeProg))
        plan := AutoUpdate.Plan(dirNuevo, dir)

        ; 2) copia de seguridad de lo que se va a sustituir
        base := dir "\backup\programa_" (verVieja != "" ? VersionPrograma.Corta(verVieja) : "anterior") "_" FormatTime(, "yyyyMMdd_HHmmss")
        bdir := base, i := 1
        while FileExist(bdir)
            bdir := base "_" (++i)
        try {
            DirCreate(bdir)
            for p in plan["archivos"] {
                if p["accion"] != "sustituir"
                    continue
                b := bdir "\" p["rel"]
                Updater._CrearPadre(b)
                FileCopy(p["dest"], b, 1)
                p["backup"] := b
            }
        } catch as e {
            try DirDelete(bdir, 1)
            r["error"] := "No se pudo hacer la copia de seguridad (no se ha cambiado nada): " e.Message
            return AutoUpdate._Fracaso(dir, version, r, relanzar, exeViejo)
        }
        r["backup"] := bdir

        ; 3) sustituir y comprobar
        hechos := []
        try {
            for p in plan["archivos"] {
                if p["accion"] != "sustituir" && p["accion"] != "nuevo"
                    continue
                AutoUpdate._Sustituir(p["src"], p["dest"])
                hechos.Push(p)
            }
            vi := ""
            try vi := VersionPrograma.Normalizar(FileGetVersion(exeProg))
            if vi = "" || VersionPrograma.Comparar(vi, version) != 0
                throw Error("tras copiar, " AutoUpdate.NombreExe " es la versión «" vi "»")
        } catch as e {
            r["error"] := "Error al sustituir archivos (" e.Message "); se ha restaurado la copia de seguridad."
            AutoUpdate._Restaurar(dir, hechos)
            r["restaurado"] := true
            return AutoUpdate._Fracaso(dir, version, r, relanzar, exeViejo)
        }

        ; 4) estado ANTES de abrir la nueva (lee «instalada» al arrancar para avisar), abrirla y esperar a que
        ;    escriba arrancada=<pid> (App.Start terminado). Un error al cargar el script deja el proceso vivo
        ;    con el diálogo de AutoHotkey y sin marca: se cierra ESE proceso y se vuelve a la vieja.
        try {
            est := AutoUpdate.LeerEstado(dir)
            est["version"] := VersionPrograma.Normalizar(version)
            est["error"] := "", est["fallida"] := "", est["arrancada"] := ""   ; intentos se queda: si la nueva no arranca, cuenta
            est["instalada"] := VersionPrograma.Normalizar(version), est["desde"] := verVieja
            est["fecha"] := FormatTime(, "yyyy-MM-dd HH:mm")
            AutoUpdate.GuardarEstado(dir, est)
        }
        if relanzar {
            pidNuevo := AutoUpdate._Abrir(relanzar, exeProg, AutoUpdate.ArgActualizado, dir)
            q := pidNuevo ? AutoUpdate.EsperarArranque(dir, pidNuevo, AutoUpdate.EsperaArranqueMs) : "noAbre"
            if q != "ok" {
                r["error"] := (q = "noAbre" ? "La versión nueva no se ha podido abrir"
                    : q = "cerrado" ? "La versión nueva se ha cerrado sola al arrancar"
                    : "La versión nueva no ha terminado de arrancar en " Round(AutoUpdate.EsperaArranqueMs / 1000) " s (¿error al cargar?)")
                    . "; se ha restaurado la copia de seguridad."
                if pidNuevo && ProcessExist(pidNuevo) {
                    try ProcessClose(pidNuevo)
                    ProcessWaitClose(pidNuevo, 5)
                }
                AutoUpdate._Restaurar(dir, hechos)
                r["restaurado"] := true
                return AutoUpdate._Fracaso(dir, version, r, relanzar, exeViejo)
            }
        }
        AutoUpdate.PodarBackups(dir)       ; solo con la nueva confirmada
        r["ok"] := true
        return r
    }

    ; "ok" (la versión nueva ha escrito arrancada=<pid>) | "cerrado" (el proceso ha terminado sin marca) |
    ; "tiempo" (sigue vivo sin marca: p. ej. el diálogo de error de carga de AutoHotkey)
    static EsperarArranque(dir, pid, ms) {
        t0 := A_TickCount
        loop {
            if AutoUpdate.LeerEstado(dir)["arrancada"] = String(pid)
                return "ok"
            if !ProcessExist(pid)
                return AutoUpdate.LeerEstado(dir)["arrancada"] = String(pid) ? "ok" : "cerrado"
            if A_TickCount - t0 >= ms
                return "tiempo"
            Sleep(250)
        }
    }

    static _Abrir(relanzar, exe, arg, dir) {
        if HasMethod(relanzar)
            return relanzar(exe, arg)
        pid := 0
        try Run('"' exe '" ' arg, dir, , &pid)
        return pid
    }

    ; Anota el fallo (fallida) y vuelve a abrir el programa viejo con /sin-actualizar: dir\HoodedHelper.exe
    ; o, si no existe, el exe que estaba abierto (exeViejo, si es un .exe que existe).
    static _Fracaso(dir, version, r, relanzar, exeViejo := "", *) {
        if InStr(FileExist(dir), "D")
            AutoUpdate.AnotarFallo(dir, version, r["error"], true)
        if !relanzar
            return r
        exe := dir "\" AutoUpdate.NombreExe
        if !FileExist(exe)
            exe := (exeViejo != "" && RegExMatch(exeViejo, "i)\.exe$") && FileExist(exeViejo)) ? exeViejo : ""
        if exe = "" {
            if InStr(FileExist(dir), "D")
                AutoUpdate.Log(dir, "no se ha podido volver a abrir el programa (no se encuentra el exe).")
            return r
        }
        pid := 0
        try pid := AutoUpdate._Abrir(relanzar, exe, AutoUpdate.ArgSinActualizar, dir)
        r["reabierto"] := pid ? exe : ""
        return r
    }

    ; FileCopy a <dest>.hhnew + MoveFileEx, con reintentos (antivirus, indexador, exe recién cerrado):
    ; hasta ReintentosExeMs con los .exe y ReintentosMs con el resto
    static _Sustituir(src, dest) {
        err := "", t0 := A_TickCount
        limite := RegExMatch(dest, "i)\.exe$") ? AutoUpdate.ReintentosExeMs : AutoUpdate.ReintentosMs
        loop {
            try {
                Updater._ReplaceAtomic(src, dest)
                return
            } catch as e {
                err := e
                if A_TickCount - t0 >= limite
                    break
                Sleep(500)
            }
        }
        throw err
    }

    static _Restaurar(dir, hechos) {
        i := hechos.Length
        while i >= 1 {
            p := hechos[i--]
            try {
                if p.Has("backup")
                    AutoUpdate._Sustituir(p["backup"], p["dest"])
                else
                    FileDelete(p["dest"])
            } catch as e
                AutoUpdate.Log(dir, "no se pudo restaurar " p["rel"] " (" e.Message "); la copia está en backup\")
        }
    }

    static _EsperarEscribible(f, ms) {
        t0 := A_TickCount
        while A_TickCount - t0 < ms {
            try {
                h := FileOpen(f, "rw -rwd")
                if IsObject(h) {
                    h.Close()
                    return true
                }
            }
            Sleep(300)
        }
        return false
    }

    ; Guarda las BackupsGuardados copias más recientes de backup\programa_*
    static PodarBackups(dir) {
        try {
            lista := []
            loop files RTrim(dir, "\") "\backup\programa_*", "D"
                if RegExMatch(A_LoopFileName, "_(\d{8}_\d{6})(?:_(\d+))?$", &m)
                    lista.Push(m[1] "_" Format("{:04d}", m[2] = "" ? 1 : Integer(m[2])) "|" A_LoopFileFullPath)
            if lista.Length <= AutoUpdate.BackupsGuardados
                return
            s := ""
            for x in lista
                s .= x "`n"
            orden := StrSplit(Sort(RTrim(s, "`n")), "`n")
            loop orden.Length - AutoUpdate.BackupsGuardados
                try DirDelete(SubStr(orden[A_Index], InStr(orden[A_Index], "|") + 1), 1)
        }
    }
}
