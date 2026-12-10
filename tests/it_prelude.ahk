#Requires AutoHotkey v2.0
; Se incluye (/include) al lanzar el programa en la prueba de integración: cualquier error sin capturar
; se apunta en <HH_IT_DIR>\crash.txt y el programa termina con código 2.
OnError(_ItCrash)
_ItCrash(e, mode) {
    dir := EnvGet("HH_IT_DIR") != "" ? EnvGet("HH_IT_DIR") : A_Temp
    FileAppend("ERROR: " e.Message "`n  " e.What " | " e.Extra "`n  " e.File " (" e.Line ")`n" e.Stack "`n", dir "\crash.txt", "UTF-8")
    ExitApp(2)
}
