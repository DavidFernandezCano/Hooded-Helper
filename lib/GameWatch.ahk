#Requires AutoHotkey v2.0
; =============================================================================
; GameWatch.ahk — detecta cuándo se abre y se cierra Path of Exile 2
;
;   gw := GameWatch(2000)                          ; intervalo de sondeo en ms (mín. 250)
;   gw.OnStart := (exePath) => ...                 ; solo en la transición cerrado -> abierto
;   gw.OnExit  := () => ...                        ; solo en la transición abierto -> cerrado
;   gw.Start(avisarSiYaAbierto := true)            ; comprueba al momento y luego cada intervalo
;   gw.Stop()
;   gw.IsRunning()  -> true/false                  ; último estado conocido (sin volver a mirar)
;   gw.GamePath()   -> ruta del exe de PoE2 en ejecución, o ""
;   gw.GamePid()    -> PID del proceso, o 0
;   gw.Check()      -> fuerza una comprobación ahora (dispara los callbacks si cambia el estado)
;
; Ejecutables reconocidos: PathOfExileSteam.exe, PathOfExile.exe, PathOfExile_KG.exe,
; PathOfExile_x64*.exe y PathOfExileSteam_x64.exe. PoE1 usa los mismos nombres, así que solo
; cuenta si la ruta del exe contiene "Path of Exile 2" (misma regla que lib/GamePaths.ahk).
; Con avisarSiYaAbierto = true, si el juego ya estaba abierto al llamar a Start() se dispara
; OnStart una vez (el estado inicial se considera "cerrado").
;
; Coste: con el juego abierto cada tick es un ProcessExist(pid) (casi nada). Con el juego
; cerrado, una instantánea de la lista de procesos (CreateToolhelp32Snapshot, ~1 ms); la ruta
; del exe solo se pide para procesos con nombre de PoE (QueryFullProcessImageName y, si falla,
; WMI) y se recuerda para los PID de PoE1 descartados.
; Pruebas: con la variable de entorno HH_PRUEBAS_RUTA_JUEGO (y el marcador .hh_pruebas junto al programa) solo cuentan los PoE2 cuya ruta empiece
; por ella (para que un juego real abierto en el PC no cambie el resultado de tests\test_autoupdate.ps1).
; Antibaneo: solo lista procesos y lee la ruta del ejecutable; nunca abre la memoria del juego.
; =============================================================================

class GameWatch {
    static NameRe := "i)^PathOfExile(?:Steam|_KG|_x64[^\\/]*|Steam_x64)?\.exe$"
    static MarkPoE2 := "Path of Exile 2"
    ; solo pruebas y solo con el archivo marcador <carpeta del programa>\.hh_pruebas (ver
    ; VersionPrograma.ModoPruebas; el zip de la release nunca lo trae); vacío = cualquier ruta
    static FiltroRuta := GameWatch._LeerFiltroRuta()

    static _LeerFiltroRuta() {
        a := FileExist(A_ScriptDir "\.hh_pruebas")
        return (a != "" && !InStr(a, "D")) ? EnvGet("HH_PRUEBAS_RUTA_JUEGO") : ""
    }

    OnStart := ""
    OnExit := ""

    __New(intervalMs := 2000) {
        this.interval := Max(250, Integer(intervalMs))
        this._running := false
        this._pid := 0
        this._path := ""
        this._ignored := Map()          ; pid -> ruta (procesos PoE que no son PoE2)
        this._timer := ObjBindMethod(this, "Check")
        this._active := false
    }

    Start(avisarSiYaAbierto := true) {
        if this._active
            return
        if !avisarSiYaAbierto {
            info := this._Find()
            if info {
                this._running := true
                this._pid := info.pid
                this._path := info.path
            }
        }
        this._active := true
        this.Check()
        SetTimer(this._timer, this.interval)
    }

    Stop() {
        if !this._active
            return
        SetTimer(this._timer, 0)
        this._active := false
    }

    IsRunning() => this._running
    GamePath() => this._running ? this._path : ""
    GamePid() => this._running ? this._pid : 0

    Check() {
        if this._running {
            if (this._pid && ProcessExist(this._pid))
                return true
            ; El proceso seguido terminó: ¿hay otro PoE2 abierto (p. ej. relanzado)?
            info := this._Find()
            if info {
                this._pid := info.pid
                this._path := info.path
                return true
            }
            this._running := false
            this._pid := 0
            this._path := ""
            this._Fire(this.OnExit)
            return false
        }
        info := this._Find()
        if !info
            return false
        this._running := true
        this._pid := info.pid
        this._path := info.path
        this._Fire(this.OnStart, info.path)
        return true
    }

    __Delete() {
        try this.Stop()
    }

    ; ---- internos -------------------------------------------------------------
    _Fire(cb, args*) {
        if !HasMethod(cb)
            return
        try cb(args*)
        catch as e {
            try FileAppend(FormatTime(, "yyyy-MM-dd HH:mm:ss") " GameWatch: error en callback: "
                . e.Message "`n", A_ScriptDir "\errores.txt", "UTF-8")
        }
    }

    ; Devuelve {pid, path} del primer PoE2 en ejecución, o "".
    _Find() {
        seen := Map()
        found := ""
        for p in GameWatch._PoEProcesses() {
            seen[p.pid] := true
            if found
                continue
            if this._ignored.Has(p.pid)
                continue
            path := GameWatch._ExePath(p.pid, p.name)
            if (path = "")
                continue                  ; aún arrancando o sin acceso: se reintenta en el próximo tick
            if InStr(path, GameWatch.MarkPoE2) && (GameWatch.FiltroRuta = "" || InStr(path, GameWatch.FiltroRuta) = 1)
                found := {pid: p.pid, path: path}
            else
                this._ignored[p.pid] := path
        }
        ; olvidar PID descartados que ya no existen (por si el sistema reutiliza el número)
        stale := []
        for pid in this._ignored
            if !seen.Has(pid)
                stale.Push(pid)
        for pid in stale
            this._ignored.Delete(pid)
        return found
    }

    ; Lista de procesos cuyo nombre es de PoE: [{pid, name}]
    static _PoEProcesses() {
        list := []
        TH32CS_SNAPPROCESS := 0x2
        hSnap := DllCall("CreateToolhelp32Snapshot", "UInt", TH32CS_SNAPPROCESS, "UInt", 0, "Ptr")
        if (hSnap = -1 || hSnap = 0)
            return GameWatch._PoEProcessesWmi()
        ; PROCESSENTRY32W (x64: 568 bytes; x86: 556)
        size := A_PtrSize = 8 ? 568 : 556
        pe := Buffer(size, 0)
        NumPut("UInt", size, pe, 0)
        offPid := 8
        offName := A_PtrSize = 8 ? 44 : 36
        ok := DllCall("Process32FirstW", "Ptr", hSnap, "Ptr", pe)
        while ok {
            name := StrGet(pe.Ptr + offName, 260, "UTF-16")
            if RegExMatch(name, GameWatch.NameRe)
                list.Push({pid: NumGet(pe, offPid, "UInt"), name: name})
            ok := DllCall("Process32NextW", "Ptr", hSnap, "Ptr", pe)
        }
        DllCall("CloseHandle", "Ptr", hSnap)
        return list
    }

    static _PoEProcessesWmi() {
        list := []
        try {
            wmi := ComObjGet("winmgmts:{impersonationLevel=impersonate}!\\.\root\cimv2")
            for proc in wmi.ExecQuery("SELECT ProcessId, Name FROM Win32_Process WHERE Name LIKE 'PathOfExile%'") {
                if RegExMatch(proc.Name, GameWatch.NameRe)
                    list.Push({pid: proc.ProcessId, name: proc.Name})
            }
        }
        return list
    }

    ; Ruta completa del ejecutable de un PID ("" si no se puede).
    static _ExePath(pid, name := "") {
        path := ""
        PROCESS_QUERY_LIMITED_INFORMATION := 0x1000
        h := DllCall("OpenProcess", "UInt", PROCESS_QUERY_LIMITED_INFORMATION, "Int", 0, "UInt", pid, "Ptr")
        if h {
            buf := Buffer(32767 * 2, 0)
            len := 32767
            if DllCall("QueryFullProcessImageNameW", "Ptr", h, "UInt", 0, "Ptr", buf, "UInt*", &len)
                path := StrGet(buf, len, "UTF-16")
            DllCall("CloseHandle", "Ptr", h)
        }
        if (path = "") {
            try {
                wmi := ComObjGet("winmgmts:{impersonationLevel=impersonate}!\\.\root\cimv2")
                for proc in wmi.ExecQuery("SELECT ExecutablePath FROM Win32_Process WHERE ProcessId=" Integer(pid)) {
                    path := proc.ExecutablePath
                    break
                }
            }
        }
        return path = "" ? "" : String(path)
    }
}
