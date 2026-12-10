#Requires AutoHotkey v2.0
; =============================================================================
; Autostart.ahk — arrancar Hooded Helper con Windows y acceso directo "Jugar"
;
;   Autostart.IsEnabled(carpeta := "")                    -> true si existe el acceso directo de inicio
;   Autostart.Enable(rutaObjetivo, args := "", carpeta := "") -> ruta del .lnk creado, o "" si falla
;   Autostart.Disable(carpeta := "")                      -> true si ya no existe el acceso directo
;   Autostart.CreatePlayShortcut(rutaPrograma, carpeta := "") -> ruta del .lnk del Escritorio, o ""
;   Autostart.LaunchGame()                                -> abre Path of Exile 2 por Steam (true/false)
;   Autostart.IsPlayArg(args := A_Args)                   -> true si entre los argumentos está /jugar
;   Autostart.ultimoError                                 -> texto del último fallo ("" si fue bien)
;
; carpeta: carpeta de destino del acceso directo (por defecto A_Startup para el inicio y
; A_Desktop para "Jugar"); se puede cambiar para pruebas.
; Si rutaObjetivo/rutaPrograma es un .ahk, el acceso directo lanza A_AhkPath con el script como
; argumento; si es un .exe, lanza el exe. Carpeta de trabajo = carpeta del programa. Icono:
; assets\icono.ico junto al programa si existe.
; El acceso directo "Jugar PoE2 + Hooded Helper.lnk" lanza el programa con /jugar; el main, al
; ver /jugar (Autostart.IsPlayArg()), llama a Autostart.LaunchGame() (steam://rungameid/2694490).
; =============================================================================

class Autostart {
    static LinkName := "Hooded Helper.lnk"
    static PlayLinkName := "Jugar PoE2 + Hooded Helper.lnk"
    static PlayArg := "/jugar"
    static SteamAppId := 2694490
    static PlayUrl := "steam://rungameid/2694490"
    static ultimoError := ""

    static LinkPath(carpeta := "") => Autostart._Dir(carpeta, A_Startup) "\" Autostart.LinkName

    static IsEnabled(carpeta := "") {
        p := Autostart.LinkPath(carpeta)
        return FileExist(p) != "" && !InStr(FileExist(p), "D")
    }

    static Enable(rutaObjetivo, args := "", carpeta := "") {
        dir := Autostart._Dir(carpeta, A_Startup)
        return Autostart._Create(rutaObjetivo, args, dir "\" Autostart.LinkName,
            "Hooded Helper (consejero de Path of Exile 2)")
    }

    static Disable(carpeta := "") {
        Autostart.ultimoError := ""
        p := Autostart.LinkPath(carpeta)
        if FileExist(p) {
            try FileDelete(p)
            catch as e
                Autostart.ultimoError := "No se pudo borrar " p ": " e.Message
        }
        return !FileExist(p)
    }

    static CreatePlayShortcut(rutaPrograma, carpeta := "") {
        dir := Autostart._Dir(carpeta, A_Desktop)
        return Autostart._Create(rutaPrograma, Autostart.PlayArg, dir "\" Autostart.PlayLinkName,
            "Abre Path of Exile 2 (Steam) y Hooded Helper")
    }

    static LaunchGame() {
        try {
            Run(Autostart.PlayUrl)
            return true
        } catch as e {
            Autostart.ultimoError := "No se pudo abrir Steam: " e.Message
            return false
        }
    }

    static IsPlayArg(args := "") {
        if !IsObject(args)
            args := A_Args
        for a in args
            if (a = Autostart.PlayArg || a = "-jugar" || a = "--jugar")
                return true
        return false
    }

    ; ---- internos -------------------------------------------------------------
    static _Dir(carpeta, def) => RTrim(carpeta = "" ? def : carpeta, "\/")

    static _Create(ruta, args, lnk, desc) {
        Autostart.ultimoError := ""
        ruta := StrReplace(ruta, "/", "\")
        if (ruta = "" || !FileExist(ruta)) {
            Autostart.ultimoError := "No existe el programa: " ruta
            return ""
        }
        SplitPath(ruta, , &progDir, &ext)
        if (ext = "ahk") {
            target := A_AhkPath
            fullArgs := '"' ruta '"' (args != "" ? " " args : "")
        } else {
            target := ruta
            fullArgs := args
        }
        icon := progDir "\assets\icono.ico"
        if !FileExist(icon)
            icon := ""
        SplitPath(lnk, , &lnkDir)
        try {
            if !DirExist(lnkDir)
                DirCreate(lnkDir)
            FileCreateShortcut(target, lnk, progDir, fullArgs, desc, icon)
        } catch as e {
            Autostart.ultimoError := "No se pudo crear " lnk ": " e.Message
            return ""
        }
        return FileExist(lnk) ? lnk : ""
    }
}
