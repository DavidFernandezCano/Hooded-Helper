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
        AnadirLinea(line "`r`n", it "\logs\Client.txt")
        Sleep 15
    }
}
; Otro proceso (el antivirus, el indexador...) puede tener Client.txt abierto un instante sin compartir la
; escritura y FileAppend falla con el error 32: se reintenta hasta 3 s. Si sigue sin poder, FALLO y fuera
; (sin el cuadro de error de AHK, que en el escritorio oculto de ejecutar_pruebas.ps1 nadie puede cerrar).
AnadirLinea(txt, ruta) {
    t0 := A_TickCount, n := 0
    loop {
        try {
            FileAppend(txt, ruta, "UTF-8-RAW")
            if n
                Out("aviso: Client.txt ocupado, escrito al reintento " n)
            return
        } catch as e {
            if (A_TickCount - t0 > 3000) {
                Out("FALLO: no se puede escribir en Client.txt tras " n " reintentos: " e.Message)
                ExitApp(1)
            }
            n++
            Sleep 50
        }
    }
}
OnError((e, *) => (Out("FALLO: error en el driver: " e.Message " (línea " e.Line ")"), ExitApp(1)))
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
