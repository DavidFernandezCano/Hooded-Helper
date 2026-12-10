#Requires AutoHotkey v2.0
; =============================================================================
; GamePaths.ahk — localizar Client.txt de Path of Exile 2
;
;   ruta := FindClientLog(A_ScriptDir "\config.ini")   ; "" si no se encuentra
;
; Orden: 1) ruta de config.ini   2) proceso del juego en ejecución (ruta del exe)
;        3) bibliotecas de Steam (registro + libraryfolders.vdf)   4) rutas por defecto.
; Solo consulta rutas de archivos y la ruta del ejecutable del proceso (nada de memoria,
; ventanas ni red del juego).
; =============================================================================

FindClientLog(configPath := "") {
    ; 1) config.ini
    p := _GP_FromConfig(configPath)
    if (p != "")
        return p
    ; 2) proceso en ejecución
    p := _GP_FromProcess()
    if (p != "")
        return p
    ; 3) Steam
    p := _GP_FromSteam()
    if (p != "")
        return p
    ; 4) rutas por defecto
    return _GP_FromDefaults()
}

; Nombres de log posibles dentro de <carpeta del juego>\logs\
_GP_LogNames(kakaoFirst := false) {
    if kakaoFirst
        return ["KakaoClient.txt", "Client.txt", "LatestClient.txt"]
    return ["Client.txt", "LatestClient.txt", "KakaoClient.txt"]
}

; Dada la carpeta del juego, devuelve el primer log existente o "".
_GP_LogInGameDir(dir, kakaoFirst := false) {
    dir := RTrim(StrReplace(dir, "/", "\"), "\")
    if (dir = "")
        return ""
    for name in _GP_LogNames(kakaoFirst) {
        p := dir "\logs\" name
        if FileExist(p) && !InStr(FileExist(p), "D")
            return p
    }
    return ""
}

; ---- 1) config.ini ----------------------------------------------------------
; Acepta la ruta del log directamente o la carpeta del juego. Busca la clave en cualquier
; sección; nombres aceptados: RutaLog, Ruta_Log, LogPath, ClientLog, Log, Ruta.
_GP_FromConfig(configPath) {
    if (configPath = "" || !FileExist(configPath))
        return ""
    keyRe := "i)^(?:ruta_?log|log_?path|client_?log|ruta_?client|log|ruta)$"
    text := ""
    try text := FileRead(configPath, "UTF-8")
    for line in StrSplit(text, "`n", "`r") {
        line := Trim(line)
        if (line = "" || SubStr(line, 1, 1) = ";" || SubStr(line, 1, 1) = "#" || SubStr(line, 1, 1) = "[")
            continue
        eq := InStr(line, "=")
        if !eq
            continue
        key := Trim(SubStr(line, 1, eq - 1))
        if !RegExMatch(key, keyRe)
            continue
        val := Trim(SubStr(line, eq + 1), " `t`"")
        if (val = "")
            continue
        val := StrReplace(val, "/", "\")
        attr := FileExist(val)
        if (attr = "")
            continue
        if !InStr(attr, "D")
            return val                         ; ruta del log
        p := _GP_LogInGameDir(val)             ; carpeta del juego
        if (p != "")
            return p
        p := _GP_LogInGameDir(RegExReplace(val, "i)\\logs\\?$", ""))
        if (p != "")
            return p
    }
    return ""
}

; ---- 2) proceso en ejecución ------------------------------------------------
_GP_FromProcess() {
    exes := ["PathOfExileSteam.exe", "PathOfExile.exe", "PathOfExile_KG.exe",
             "PathOfExileSteam_x64.exe", "PathOfExile_x64.exe"]
    for exe in exes {
        for path in _GP_ProcessPaths(exe) {
            if !InStr(path, "Path of Exile 2")     ; PoE1 usa los mismos nombres de exe
                continue
            SplitPath(path, , &dir)
            p := _GP_LogInGameDir(dir, InStr(exe, "_KG") > 0)
            if (p != "")
                return p
        }
    }
    return ""
}

; Todas las rutas de ejecutable de los procesos con ese nombre (puede haber PoE1 y PoE2 a la vez).
_GP_ProcessPaths(exe) {
    paths := []
    if !ProcessExist(exe)
        return paths
    try {
        wmi := ComObjGet("winmgmts:{impersonationLevel=impersonate}!\\.\root\cimv2")
        for proc in wmi.ExecQuery("SELECT ExecutablePath FROM Win32_Process WHERE Name='" exe "'") {
            p := proc.ExecutablePath
            if (p != "")
                paths.Push(p)
        }
    }
    if (paths.Length = 0) {
        try {
            p := ProcessGetPath(exe)
            if (p != "")
                paths.Push(p)
        }
    }
    return paths
}

; ---- 3) Steam -----------------------------------------------------------------
_GP_FromSteam() {
    for lib in _GP_SteamLibraries() {
        p := _GP_LogInGameDir(lib "\steamapps\common\Path of Exile 2")
        if (p != "")
            return p
    }
    return ""
}

; Raíz de Steam y todas las bibliotecas de libraryfolders.vdf (sin duplicados).
_GP_SteamLibraries() {
    libs := []
    seen := Map()
    seen.CaseSense := false
    roots := []
    try roots.Push(RegRead("HKCU\Software\Valve\Steam", "SteamPath"))
    try roots.Push(RegRead("HKLM\SOFTWARE\WOW6432Node\Valve\Steam", "InstallPath"))
    try roots.Push(RegRead("HKLM\SOFTWARE\Valve\Steam", "InstallPath"))
    for root in roots {
        root := RTrim(StrReplace(root, "/", "\"), "\")
        if (root = "")
            continue
        _GP_AddUnique(libs, seen, root)
        for vdf in [root "\steamapps\libraryfolders.vdf", root "\config\libraryfolders.vdf"] {
            if !FileExist(vdf)
                continue
            text := ""
            try text := FileRead(vdf, "UTF-8")
            pos := 1
            ; formato nuevo:  "path"   "D:\\SteamLibrary"
            ; formato antiguo: "1"     "D:\\SteamLibrary"
            while (pos := RegExMatch(text, "m)^\s*`"(?:path|\d+)`"\s+`"([^`"]+)`"", &m, pos)) {
                pos += m.Len[0]
                lib := StrReplace(m[1], "\\", "\")
                lib := RTrim(StrReplace(lib, "/", "\"), "\")
                if RegExMatch(lib, "i)^[a-z]:\\")
                    _GP_AddUnique(libs, seen, lib)
            }
        }
    }
    return libs
}

_GP_AddUnique(arr, seen, val) {
    if (val = "" || seen.Has(val))
        return
    seen[val] := true
    arr.Push(val)
}

; ---- 4) rutas por defecto -------------------------------------------------------
_GP_FromDefaults() {
    pf86 := EnvGet("ProgramFiles(x86)")
    pf := EnvGet("ProgramW6432")
    if (pf = "")
        pf := EnvGet("ProgramFiles")
    if (pf86 = "")
        pf86 := "C:\Program Files (x86)"
    if (pf = "")
        pf := "C:\Program Files"
    dirs := [
        pf86 "\Steam\steamapps\common\Path of Exile 2",
        pf "\Steam\steamapps\common\Path of Exile 2",
        pf86 "\Grinding Gear Games\Path of Exile 2",
        pf "\Grinding Gear Games\Path of Exile 2",
        pf "\Epic Games\PathOfExile2",
        pf "\Epic Games\Path of Exile 2",
        pf86 "\Epic Games\PathOfExile2",
        pf86 "\Daum Games\Path of Exile 2",
        pf86 "\Kakao Games\Path of Exile 2"
    ]
    for d in dirs {
        p := _GP_LogInGameDir(d, InStr(d, "Kakao") || InStr(d, "Daum"))
        if (p != "")
            return p
    }
    ; Otras unidades fijas: ubicaciones habituales de bibliotecas
    drives := ""
    try drives := DriveGetList("FIXED")
    Loop Parse, drives {
        dl := A_LoopField ":"
        for sub in ["\SteamLibrary\steamapps\common\Path of Exile 2",
                    "\Steam\steamapps\common\Path of Exile 2",
                    "\Games\Steam\steamapps\common\Path of Exile 2",
                    "\Games\Path of Exile 2",
                    "\Grinding Gear Games\Path of Exile 2",
                    "\Epic Games\PathOfExile2"] {
            p := _GP_LogInGameDir(dl sub)
            if (p != "")
                return p
        }
    }
    return ""
}
