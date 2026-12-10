#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\I18n.ahk
; =============================================================================
; Diagnostico.ahk — genera un .zip de diagnóstico para enviar al autor
;
;   ruta := Diagnostico.Crear(A_ScriptDir, rutaClientTxt, textoEstado)
;       -> "C:\Users\X\Desktop\HoodedHelper_diagnostico_AAAAMMDD_HHMM.zip"
;          (si no se pudo comprimir: ruta de una CARPETA con los mismos archivos; "" si todo falla)
;   Diagnostico.Crear(dir, log, estado, destino, abrir, metodo)   ; parámetros opcionales:
;       destino  carpeta donde dejar el resultado (por defecto el Escritorio, A_Desktop)
;       abrir    true = abre el Explorador con el resultado seleccionado (explorer /select,)
;       metodo   "auto" (PowerShell y, si falla, Shell.Application) | "powershell" | "shell"
;                | "carpeta" (no comprime: deja la carpeta en destino; útil para pruebas)
;   Diagnostico.ultimoError   texto del último fallo ("" si fue bien)
;   Diagnostico.metodoUsado   "powershell" | "shell" | "carpeta"
;
;   Diagnostico.FiltrarLog(rutaLog, maxLineas := 3000)  -> texto con las últimas líneas sin chat
;   Diagnostico.EsPrivada(linea)                        -> true si la línea es chat/diálogo
;   Diagnostico.InfoSistema(dir, logPath, estadoTexto)  -> texto de sistema.txt
;
; Contenido del zip: errores.txt, zonas_desconocidas.txt, frases_desconocidas.txt, config.ini,
; estado\*.ini, sistema.txt y log_filtrado.txt (los que existan; sistema.txt dice cuáles faltan).
; Privacidad: log_filtrado.txt quita los mensajes de canales (#global, $comercio, %grupo, &gremio,
; @susurros), las líneas "Nombre: texto" de chat local (nombre de una sola palabra, con o sin
; <GREMIO>) y las líneas sueltas sin prefijo (continuaciones de diálogos). La ruta del perfil
; de usuario se sustituye por %USERPROFILE% en config.ini, sistema.txt y el log.
; Solo lee Client.txt (abierto compartido, sin escribir). No conecta a internet.
; Textos (ultimoError, cabecera de log_filtrado.txt y etiquetas de sistema.txt): I18n.T("diag.*") en el
; idioma activo. Los nombres de los archivos del zip y las [secciones] de sistema.txt no se traducen.
; =============================================================================

class Diagnostico {
    static ultimoError := ""
    static metodoUsado := ""
    static ArchivosRaiz := ["errores.txt", "zonas_desconocidas.txt", "frases_desconocidas.txt", "config.ini"]
    static PrefixRe := "^\d{4}/\d{2}/\d{2} \d{2}:\d{2}:\d{2} \d+ [0-9a-fA-F]+ \[[A-Z]+ Client \d+\] ?(.*)$"
    static OpenRe := "^\d{4}/\d{2}/\d{2} \d{2}:\d{2}:\d{2} \*+ LOG FILE OPENING \*+"

    static Crear(dir, logPath, estadoTexto := "", destino := "", abrir := true, metodo := "auto") {
        Diagnostico.ultimoError := ""
        Diagnostico.metodoUsado := ""
        dir := RTrim(dir, "\/")
        destino := RTrim(destino = "" ? A_Desktop : destino, "\/")
        nombre := "HoodedHelper_diagnostico_" FormatTime(, "yyyyMMdd_HHmm")
        stage := A_Temp "\" nombre "_" A_TickCount
        try {
            if !DirExist(destino)
                DirCreate(destino)
            DirCreate(stage)
            Diagnostico._Preparar(stage, dir, logPath, estadoTexto)
        } catch as e {
            Diagnostico.ultimoError := I18n.T("diag.errPreparar", e.Message)
            try DirDelete(stage, true)
            return ""
        }

        res := ""
        if (metodo != "carpeta") {
            zip := Diagnostico._NombreLibre(destino "\" nombre, ".zip")
            if (metodo = "auto" || metodo = "powershell") && Diagnostico._ZipPowerShell(stage, zip)
                res := zip, Diagnostico.metodoUsado := "powershell"
            else if (metodo = "auto" || metodo = "shell") && Diagnostico._ZipShell(stage, zip)
                res := zip, Diagnostico.metodoUsado := "shell"
            else
                try FileDelete(zip)
        }
        if (res = "") {
            ; sin zip: deja la carpeta en destino para que se pueda enviar a mano
            carpeta := Diagnostico._NombreLibre(destino "\" nombre, "")
            try {
                DirCopy(stage, carpeta)
                res := carpeta, Diagnostico.metodoUsado := "carpeta"
            } catch as e {
                Diagnostico.ultimoError .= (Diagnostico.ultimoError = "" ? "" : " · ")
                    . I18n.T("diag.errCopiar", e.Message)
            }
        }
        Diagnostico._Borrar(stage)
        if (res != "" && abrir)
            try Run('explorer.exe /select,"' res '"')
        return res
    }

    ; ------------------------------------------------------------------ preparación
    static _Preparar(stage, dir, logPath, estadoTexto) {
        for f in Diagnostico.ArchivosRaiz {
            src := dir "\" f
            if !FileExist(src)
                continue
            if (f = "config.ini") {
                ; config.ini puede estar en UTF-16 (Config.ahk): lo copio en texto con la ruta enmascarada
                try {
                    txt := FileRead(src)             ; detecta BOM UTF-8/UTF-16
                    Diagnostico._Escribir(stage "\" f, Diagnostico._Enmascarar(txt))
                    continue
                }
            }
            try FileCopy(src, stage "\" f, true)
        }
        if DirExist(dir "\estado") {
            hay := false
            loop files dir "\estado\*.ini" {
                if !hay
                    DirCreate(stage "\estado"), hay := true
                try FileCopy(A_LoopFileFullPath, stage "\estado\" A_LoopFileName, true)
            }
        }
        Diagnostico._Escribir(stage "\sistema.txt", Diagnostico.InfoSistema(dir, logPath, estadoTexto))
        if (logPath != "" && FileExist(logPath)) {
            try txt := Diagnostico.FiltrarLog(logPath)
            catch as e
                txt := I18n.T("diag.logErrLeer", e.Message) "`n"
        } else
            txt := I18n.T("diag.logNoEncontrado", logPath = "" ? I18n.T("diag.sinRuta") : Diagnostico._Enmascarar(logPath)) "`n"
        Diagnostico._Escribir(stage "\log_filtrado.txt", txt)
    }

    static _Escribir(path, txt) {
        f := FileOpen(path, "w", "UTF-8")       ; con BOM: el Bloc de notas lo abre bien
        f.Write(txt)
        f.Close()
    }

    static _Borrar(carpeta) {
        loop 10 {
            try DirDelete(carpeta, true)
            if !DirExist(carpeta)
                return
            Sleep(200)
        }
    }

    static _NombreLibre(base, ext) {
        p := base ext, n := 2
        while FileExist(p)
            p := base "_" n ext, n += 1
        return p
    }

    static _Enmascarar(txt) {
        up := EnvGet("USERPROFILE")
        if (StrLen(up) > 3)
            txt := StrReplace(txt, up, "%USERPROFILE%")
        return txt
    }

    ; ------------------------------------------------------------------ log filtrado
    ; Lee el final del log hacia atrás por bloques (FileOpen + Pos), sin cargar el archivo entero.
    ; Devuelve las últimas maxLineas líneas que NO son privadas (lee como mucho maxBytes del final).
    static FiltrarLog(logPath, maxLineas := 3000, maxBytes := 33554432) {
        f := FileOpen(logPath, "r")              ; lectura compartida, nunca escritura
        size := f.Length
        limite := size                           ; bytes [limite, size) ya procesados
        bloque := 524288
        guardadas := []                          ; en orden inverso
        descartadas := 0
        while (limite > 0 && guardadas.Length < maxLineas && size - limite < maxBytes) {
            ini := Max(0, limite - bloque)
            len := limite - ini
            buf := Buffer(len)
            f.Pos := ini
            f.RawRead(buf, len)
            off := 0
            if (ini > 0) {
                ; empezar justo después del primer salto de línea (la línea cortada se lee en la vuelta siguiente)
                off := -1
                loop len {
                    if (NumGet(buf, A_Index - 1, "UChar") = 10) {
                        off := A_Index
                        break
                    }
                }
                if (off < 0) {                   ; línea más larga que el bloque: bloque mayor
                    if (bloque >= 8388608)
                        break
                    bloque *= 2
                    continue
                }
            }
            txt := StrGet(buf.Ptr + off, len - off, "UTF-8")
            if (ini = 0 && SubStr(txt, 1, 1) = Chr(0xFEFF))
                txt := SubStr(txt, 2)
            lineas := StrSplit(txt, "`n", "`r")
            i := lineas.Length
            while (i >= 1 && guardadas.Length < maxLineas) {
                lin := lineas[i], i -= 1
                if (lin = "")
                    continue
                if Diagnostico.EsPrivada(lin)
                    descartadas += 1
                else
                    guardadas.Push(lin)
            }
            limite := ini + off
        }
        f.Close()
        out := I18n.T("diag.logCabecera", guardadas.Length, descartadas, Round(size / 1048576, 1)) "`n"
        i := guardadas.Length
        while (i >= 1)
            out .= guardadas[i] "`n", i -= 1
        return Diagnostico._Enmascarar(out)
    }

    ; true = chat o diálogo (no se incluye). Se conservan: "LOG FILE OPENING", mensajes de sistema
    ; ": ...", etiquetas "[SCENE]"/"[JOB]"..., "Generating level ...", "Successfully allocated...",
    ; diálogos de PNJ con nombre de varias palabras ("Jacob, the Town Crier: ...") y avisos del motor.
    static EsPrivada(linea) {
        if !RegExMatch(linea, Diagnostico.PrefixRe, &m)
            return !RegExMatch(linea, Diagnostico.OpenRe)    ; texto suelto = continuación de diálogo
        msg := m[1]
        if (msg = "")
            return false
        c := SubStr(msg, 1, 1)
        if InStr("#$%&@", c)
            return true                                       ; canales y susurros
        if (c = ":" || c = "[")
            return false                                      ; sistema / etiquetas
        ; chat local: "Nombre: texto" o "<GREMIO> Nombre: texto" (los nombres no llevan espacios)
        if RegExMatch(msg, "^(?:<[^>]*>\s*)?[^\s:<>\[\]]+:(?:\s|$)")
            return true
        return false
    }

    ; ------------------------------------------------------------------ sistema.txt
    static InfoSistema(dir, logPath, estadoTexto := "") {
        L := (k) => I18n.T("diag.s." k) ": "        ; etiqueta "Texto: "
        s := I18n.T("diag.s.titulo") "`r`n"
        s .= L("fecha") FormatTime(, "yyyy-MM-dd HH:mm:ss") "`r`n`r`n"

        s .= "[programa]`r`n"
        ver := I18n.T("diag.s.sinVersion")
        if FileExist(dir "\data\version.txt")
            try ver := Trim(StrSplit(FileRead(dir "\data\version.txt", "UTF-8"), "`n", "`r")[1], " `t" Chr(0xFEFF))
        s .= L("version") ver "`r`n"
        s .= L("ejecutable") I18n.T(A_IsCompiled ? "diag.s.exeSi" : "diag.s.exeNo") "`r`n"
        if A_IsCompiled
            try s .= L("versionExe") FileGetVersion(A_ScriptFullPath) "`r`n"
        s .= L("script") A_ScriptFullPath "`r`n"
        s .= L("carpeta") dir "`r`n"
        s .= L("autohotkey") A_AhkVersion " (" A_PtrSize * 8 " bits) · " A_AhkPath "`r`n"
        s .= L("admin") I18n.T(A_IsAdmin ? "diag.s.si" : "diag.s.no") "`r`n"
        for f in Diagnostico.ArchivosRaiz
            s .= f ": " (FileExist(dir "\" f) ? FileGetSize(dir "\" f) " bytes" : I18n.T("diag.s.noExiste")) "`r`n"
        n := 0
        if DirExist(dir "\estado")
            loop files dir "\estado\*.ini"
                n += 1
        s .= "estado\*.ini: " n "`r`n`r`n"

        s .= "[log]`r`n"
        s .= "Client.txt: " (logPath = "" ? "(" I18n.T("diag.sinRuta") ")" : logPath) "`r`n"
        if (logPath != "" && FileExist(logPath)) {
            s .= L("tamano") Round(FileGetSize(logPath) / 1048576, 1) " MB`r`n"
            s .= L("modificado") FormatTime(FileGetTime(logPath, "M"), "yyyy-MM-dd HH:mm:ss") "`r`n"
        } else
            s .= L("existe") I18n.T("diag.s.no") "`r`n"
        juego := ""
        for p in ["PathOfExileSteam.exe", "PathOfExile_x64Steam.exe", "PathOfExile.exe", "PathOfExile_x64.exe",
                  "PathOfExile_KG.exe", "PathOfExile_x64_KG.exe"]
            if ProcessExist(p)
                juego .= (juego = "" ? "" : ", ") p
        s .= L("juego") (juego = "" ? I18n.T("diag.s.no") : juego) "`r`n`r`n"

        s .= "[windows]`r`n"
        s .= Diagnostico._InfoWindows()
        s .= L("idioma") A_Language "`r`n`r`n"

        s .= "[pantalla]`r`n"
        s .= L("resolucion") A_ScreenWidth "x" A_ScreenHeight "`r`n"
        s .= L("dpi") A_ScreenDPI " (" Round(A_ScreenDPI / 96 * 100) " %)`r`n"
        s .= Diagnostico._InfoMonitores() "`r`n"

        s .= "[estado del programa]`r`n"
        s .= (estadoTexto = "" ? I18n.T("diag.s.sinEstado") : StrReplace(StrReplace(estadoTexto, "`r`n", "`n"), "`n", "`r`n")) "`r`n"
        return Diagnostico._Enmascarar(s)
    }

    static _InfoWindows() {
        k := "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion"
        prod := "", disp := "", build := "", ubr := ""
        try prod := RegRead(k, "ProductName")
        try disp := RegRead(k, "DisplayVersion")
        if (disp = "")
            try disp := RegRead(k, "ReleaseId")
        try build := RegRead(k, "CurrentBuildNumber")
        try ubr := RegRead(k, "UBR")
        ; Windows 11 sigue diciendo "Windows 10" en ProductName: se deduce por la compilación
        if (build != "" && IsInteger(build) && build >= 22000)
            prod := RegExReplace(prod, "Windows 10", "Windows 11")
        s := "Windows: " (prod = "" ? "?" : prod) (disp = "" ? "" : " " disp)
            . " (" I18n.T("diag.s.compilacion") " " (build = "" ? "?" : build) (ubr = "" ? "" : "." ubr) ")`r`n"
        s .= "A_OSVersion: " A_OSVersion " · " (A_Is64bitOS ? "64" : "32") " bits`r`n"
        return s
    }

    static _InfoMonitores() {
        s := ""
        try {
            n := MonitorGetCount()
            prim := MonitorGetPrimary()
            s .= I18n.T("diag.s.monitores") ": " n " (" I18n.T("diag.s.principal") ": " prim ")`r`n"
            loop n {
                MonitorGet(A_Index, &l, &t, &r, &b)
                MonitorGetWorkArea(A_Index, &wl, &wt, &wr, &wb)
                nom := ""
                try nom := MonitorGetName(A_Index)
                dpi := Diagnostico._DpiMonitor(l + (r - l) // 2, t + (b - t) // 2)
                s .= "  " A_Index ": " (r - l) "x" (b - t) " " I18n.T("diag.s.en") " (" l "," t ")"
                    . " · " I18n.T("diag.s.areaUtil") " " (wr - wl) "x" (wb - wt)
                    . (dpi ? " · DPI " dpi " (" Round(dpi / 96 * 100) " %)" : "")
                    . (A_Index = prim ? " · " I18n.T("diag.s.principal") : "") (nom = "" ? "" : " · " nom) "`r`n"
            }
        } catch as e
            s .= I18n.T("diag.s.monitores") ": ? (" e.Message ")`r`n"
        return s
    }

    static _DpiMonitor(x, y) {
        try {
            hMon := DllCall("MonitorFromPoint", "Int64", (y << 32) | (x & 0xFFFFFFFF), "UInt", 2, "Ptr")
            dx := 0, dy := 0
            if (DllCall("shcore\GetDpiForMonitor", "Ptr", hMon, "Int", 0, "UInt*", &dx, "UInt*", &dy, "Int") = 0)
                return dx
        }
        return 0
    }

    ; ------------------------------------------------------------------ compresión
    static _PS(s) => StrReplace(s, "'", "''")

    static _ZipPowerShell(stage, zip, timeoutMs := 120000) {
        ps := "$ProgressPreference='SilentlyContinue'; $ErrorActionPreference='Stop'; try { "
            . "Get-ChildItem -LiteralPath '" Diagnostico._PS(stage) "' | Compress-Archive -DestinationPath '"
            . Diagnostico._PS(zip) "' -Force; if (-not (Test-Path -LiteralPath '" Diagnostico._PS(zip)
            . "')) { exit 2 } } catch { exit 1 }"
        cmd := 'powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -Command "'
            . StrReplace(ps, '"', '\"') '"'
        pid := 0
        try Run(cmd, A_Temp, "Hide", &pid)
        catch as e {
            Diagnostico.ultimoError := I18n.T("diag.errPsNo", e.Message)
            return false
        }
        t0 := A_TickCount
        while ProcessExist(pid) {
            if (A_TickCount - t0 > timeoutMs) {
                try ProcessClose(pid)
                Diagnostico.ultimoError := I18n.T("diag.errPsTiempo")
                return false
            }
            Sleep(100)
        }
        if (FileExist(zip) && FileGetSize(zip) > 22)
            return true
        Diagnostico.ultimoError := I18n.T("diag.errPsZip")
        return false
    }

    ; Shell.Application: zip vacío + CopyHere (asíncrono) y espera a que termine.
    static _ZipShell(stage, zip, timeoutMs := 120000) {
        try {
            vacio := Buffer(22, 0)
            NumPut("UInt", 0x06054B50, vacio)            ; "PK\5\6" fin de directorio central
            f := FileOpen(zip, "w")
            f.RawWrite(vacio, 22)
            f.Close()
            sh := ComObject("Shell.Application")
            dst := sh.NameSpace(zip)
            src := sh.NameSpace(stage)
            if !IsObject(dst) || !IsObject(src)
                throw Error(I18n.T("diag.errShellAbrir"))
            esperados := src.Items().Count
            dst.CopyHere(src.Items(), 4 | 16 | 1024)     ; sin progreso, sí a todo, sin errores en UI
            t0 := A_TickCount
            ; 1) que estén todos los elementos dentro del zip
            loop {
                try if (dst.Items().Count >= esperados)
                    break
                if (A_TickCount - t0 > timeoutMs)
                    throw Error(I18n.T("diag.errShellTiempo"))
                Sleep(200)
            }
            ; 2) que el Explorador haya soltado el archivo (apertura exclusiva) y el tamaño no cambie
            ultimo := -1
            loop {
                tam := FileGetSize(zip)
                libre := false
                try {
                    h := FileOpen(zip, "rw -rwd")
                    h.Close()
                    libre := true
                }
                if (libre && tam = ultimo && tam > 22)
                    break
                ultimo := tam
                if (A_TickCount - t0 > timeoutMs)
                    throw Error(I18n.T("diag.errShellEspera"))
                Sleep(300)
            }
            return true
        } catch as e {
            Diagnostico.ultimoError .= (Diagnostico.ultimoError = "" ? "" : " · ") "Shell.Application: " e.Message
            return false
        }
    }
}
