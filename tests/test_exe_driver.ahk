#Requires AutoHotkey v2.0
; Driver de tests\integracion_exe.ps1: lanza el HoodedHelper.exe COMPILADO (no el .ahk), le va añadiendo
; líneas del log de ejemplo, vigila que no aparezcan diálogos de error de AutoHotkey y pide capturas.
; Carpeta de trabajo (la prepara integracion_exe.ps1): primer argumento o variable de entorno HH_IT_DIR.
; Uso: AutoHotkey64.exe /ErrorStdOut=UTF-8 test_exe_driver.ahk <carpeta>
DetectHiddenWindows true
it := RTrim(A_Args.Length ? A_Args[1] : EnvGet("HH_IT_DIR"), "\")
if (it = "" || !DirExist(it)) {
    FileAppend("FALLO: falta la carpeta de trabajo (argumento o HH_IT_DIR): '" it "'`n", "*", "UTF-8")
    ExitApp(1)
}
exe := it "\HoodedHelper\HoodedHelper.exe"
fallos := 0
Out(s) => FileAppend(s "`n", "*", "UTF-8")
Fallo(s) {
    global fallos, it
    fallos++
    Out("FALLO: " s)
    FileAppend(s "`n", it "\crash.txt", "UTF-8")
}
; Capturas: solo si AHKCAP_DIR apunta a una carpeta existente (un vigilante externo atiende req_/done_).
Cap(name) {
    dir := EnvGet("AHKCAP_DIR")
    if (dir = "" || !DirExist(dir))
        return Out("captura " name " (saltada: sin AHKCAP_DIR)")
    FileAppend("", dir "\req_" name)
    Loop 50 {
        if FileExist(dir "\done_" name)
            return Out("captura " name)
        Sleep 100
    }
    Out("captura " name " FALLÓ")
}
Feed(chunk) {
    global it
    txt := FileRead(it "\" chunk, "UTF-8-RAW")
    for line in StrSplit(txt, "`n", "`r") {
        if (line = "")
            continue
        FileAppend(line "`r`n", it "\logs\Client.txt", "UTF-8-RAW")
        Sleep 15
    }
}
; Un error de AutoHotkey en un exe compilado sale como diálogo (#32770) del propio proceso.
Dialogos(pid, cuando) {
    for hwnd in WinGetList("ahk_pid " pid " ahk_class #32770") {
        txt := WinGetTitle(hwnd) " | " StrReplace(WinGetText(hwnd), "`r`n", " / ")
        Fallo("diálogo (" cuando "): " SubStr(txt, 1, 600))
    }
}

; --- metadatos del exe (recursos que mete tools/compilar.ahk)
v := FileGetVersion(exe)
Out("versión del exe: " v)
; la versión esperada sale de ;@Ahk2Exe-SetVersion del HoodedHelper.ahk del repo (única fuente)
esperada := ""
try Loop Read, A_ScriptDir "\..\HoodedHelper.ahk" {
    if RegExMatch(A_LoopReadLine, "i)^\s*;@Ahk2Exe-SetVersion\s+(\S+)", &m) {
        esperada := m[1]
        break
    }
}
while (esperada != "" && StrSplit(esperada, ".").Length < 4)
    esperada .= ".0"
if (esperada = "" || v != esperada)
    Fallo("versión inesperada: " v " (esperada " esperada ")")
n := DllCall("Shell32\ExtractIconExW", "str", exe, "int", -1, "ptr", 0, "ptr", 0, "uint", 0, "uint")
Out("grupos de iconos: " n)
hIcon := 0
DllCall("Shell32\ExtractIconExW", "str", exe, "int", 0, "ptr*", &hIcon, "ptr", 0, "uint", 1, "uint")
Out("icono principal: " (hIcon ? "ok" : "NO"))
if !hIcon
    Fallo("el exe no tiene icono principal")
; El icono principal debe ser el del encapuchado (el de AutoHotkey es verde): mira el píxel central del de 32 px.
if hIcon {
    hdc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
    bi := Buffer(40, 0), NumPut("UInt", 40, "Int", 32, "Int", -32, "UShort", 1, "UShort", 32, bi)
    hbm := DllCall("CreateDIBSection", "ptr", hdc, "ptr", bi, "uint", 0, "ptr*", &bits := 0, "ptr", 0, "uint", 0, "ptr")
    old := DllCall("SelectObject", "ptr", hdc, "ptr", hbm, "ptr")
    DllCall("DrawIconEx", "ptr", hdc, "int", 0, "int", 0, "ptr", hIcon, "int", 32, "int", 32, "uint", 0, "ptr", 0, "uint", 3)
    azul := 0, verde := 0
    Loop 32 * 32 {
        px := NumGet(bits, (A_Index - 1) * 4, "UInt")
        b := px & 0xFF, g := (px >> 8) & 0xFF, r := (px >> 16) & 0xFF
        if (b > 180 && b > r + 60)
            azul++
        if (g > 150 && g > r + 40 && g > b + 40)
            verde++
    }
    Out("icono 32 px: píxeles azules " azul ", verdes " verde)
    if (azul < 20 || verde > 50)
        Fallo("el icono no parece el del encapuchado (azul " azul ", verde " verde ")")
    DllCall("SelectObject", "ptr", hdc, "ptr", old), DllCall("DeleteObject", "ptr", hbm), DllCall("DeleteDC", "ptr", hdc)
    DllCall("DestroyIcon", "ptr", hIcon)
}

; --- arranque del exe
Run('"' exe '"', it "\HoodedHelper", , &pid)
Out("lanzado pid " pid)
Sleep 6000
vivo := ProcessExist(pid)
Out("vivo: " (vivo ? "sí" : "NO"))
if !vivo
    Fallo("el exe se cerró al arrancar")
Dialogos(pid, "arranque")
Out("ventanas del exe: " WinGetList("ahk_pid " pid).Length)
for hwnd in WinGetList("ahk_pid " pid) {
    t := WinGetTitle(hwnd), c := WinGetClass(hwnd)
    if (t != "" || c = "AutoHotkeyGUI")
        Out("  " c " · " t (DllCall("IsWindowVisible", "ptr", hwnd) ? " (visible)" : ""))
    ; Un título como "ajustes.titulo" es una clave de lang\*.ini sin traducir (falta lang\ junto al exe).
    if (c = "AutoHotkeyGUI" && RegExMatch(t, "^[a-z0-9_]+(\.[a-z0-9_]+)+$"))
        Fallo("ventana con texto sin traducir: '" t "' (¿falta lang\ junto al exe?)")
}
Cap("1_arranque")
Feed("chunk1.txt")
Sleep 2500
Dialogos(pid, "zona 1")
Cap("2_entra_deshar")
Feed("chunk2.txt")
Sleep 2500
Dialogos(pid, "zona 2")
Cap("3_spires")
Feed("chunk3.txt")
Sleep 2500
Dialogos(pid, "zona 3")
Cap("4_caravana")
Out("vivo al final: " (ProcessExist(pid) ? "sí" : "NO"))
if !ProcessExist(pid)
    Fallo("el exe se cerró durante la partida")
; Cierra SOLO el proceso que lanzó este driver (por pid).
if ProcessExist(pid) {
    ProcessClose(pid)
    ProcessWaitClose(pid, 5)
}
Out(fallos ? "RESULTADO: " fallos " fallo(s)" : "RESULTADO: OK")
ExitApp(fallos ? 1 : 0)
