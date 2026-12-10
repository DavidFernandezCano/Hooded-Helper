#Requires AutoHotkey v2.0
; Lanza el programa real (HoodedHelper.ahk) y le va añadiendo líneas al log, pidiendo capturas.
; Lo usa tests\integracion.ps1, que prepara la carpeta HH_IT_DIR:
;   <HH_IT_DIR>\HoodedHelper\        copia del programa (config.ini de prueba)
;   <HH_IT_DIR>\logs\Client.txt      log inicial
;   <HH_IT_DIR>\chunk1..3.txt        trozos que se añaden mientras corre
; Capturas: solo si existe la carpeta AHKCAP_DIR (el vigilante de ejecutar_pruebas.ps1 -Capturas).
; Código de salida: 0 = el programa sigue vivo al final, 1 = se cerró o no arrancó.
DetectHiddenWindows true
it := EnvGet("HH_IT_DIR")
if (it = "" || !DirExist(it "\HoodedHelper")) {
    FileAppend("ERROR: falta HH_IT_DIR (ejecuta tests\integracion.ps1)`n", "*", "UTF-8")
    ExitApp(1)
}
Out(s) => FileAppend(s "`n", "*", "UTF-8")
Cap(name) {
    d := EnvGet("AHKCAP_DIR")
    if (d = "" || !DirExist(d))
        return
    FileAppend("", d "\req_" name)
    Loop 50 {
        if FileExist(d "\done_" name)
            return Out("captura " name)
        Sleep 100
    }
    Out("captura " name " FALLÓ")
}
Feed(chunk) {
    global it
    if !FileExist(it "\" chunk)
        return
    txt := FileRead(it "\" chunk, "UTF-8-RAW")
    for line in StrSplit(txt, "`n", "`r") {
        if (line = "")
            continue
        FileAppend(line "`r`n", it "\logs\Client.txt", "UTF-8-RAW")
        Sleep 15
    }
}
Run('"' A_AhkPath '" /ErrorStdOut=UTF-8 /include "' A_ScriptDir '\it_prelude.ahk" "' it '\HoodedHelper\HoodedHelper.ahk"', it "\HoodedHelper", , &pid)
Out("lanzado pid " pid)
Sleep 6000
Out("vivo: " (ProcessExist(pid) ? "sí" : "NO"))
Cap("1_arranque")
Feed("chunk1.txt")
Sleep 2500
Cap("2_entra_deshar")
Feed("chunk2.txt")
Sleep 2500
Cap("3_spires")
Feed("chunk3.txt")
Sleep 2500
Cap("4_resist_rayo")
Sleep 11000
Cap("5_atenuado")
vivo := ProcessExist(pid)
Out("vivo al final: " (vivo ? "sí" : "NO"))
if vivo {
    ; cierre ordenado (WM_CLOSE a su ventana principal oculta) para que guarde el estado en OnExit
    try WinClose("ahk_class AutoHotkey ahk_pid " pid)
    if ProcessWaitClose(pid, 8)
        ProcessClose(pid)
    Out("cerrado " (ProcessExist(pid) ? "a la fuerza" : "ordenadamente"))
}
ExitApp(vivo ? 0 : 1)
