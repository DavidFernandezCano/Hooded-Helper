#Requires AutoHotkey v2.0
#NoTrayIcon
; =============================================================================
; compilar.ahk <HoodedHelper.exe> <plan.txt>
; Mete el script y los recursos en una copia de AutoHotkey64.exe, como hace Ahk2Exe con una base .exe:
;   script|archivo   -> RT_RCDATA #1 (texto UTF-8 sin BOM, el script ya unido con sus #Include)
;   version|archivo  -> RT_VERSION #1 (VS_VERSIONINFO ya construido por compilar.py)
;   icon|archivo.ico -> sustituye el grupo de iconos principal (159) por el .ico
; Usa BeginUpdateResource/UpdateResource/EndUpdateResource (Windows o Wine). Lo llama tools/compilar.sh.
; Salida por stdout; código de salida 0 = bien, 1 = error.
; =============================================================================

Compilador.Main()

class Compilador {
    static Out(s) => FileAppend(s "`n", "*", "UTF-8")

    static Main() {
        if (A_Args.Length < 2) {
            this.Out("uso: compilar.ahk <exe> <plan.txt>")
            ExitApp(1)
        }
        exe := A_Args[1], plan := A_Args[2]
        items := []
        for line in StrSplit(FileRead(plan, "UTF-8"), "`n", "`r") {
            if (line = "" || SubStr(line, 1, 1) = ";")
                continue
            p := StrSplit(line, "|", , 2)
            items.Push(p)
        }
        ; Lo que hay que leer del exe se lee ANTES de abrir la actualización.
        iconIds := this.GroupIconIds(exe, 159)
        maxIcon := this.MaxResId(exe, 3)
        verLangs := this.Langs(exe, 16, 1)

        h := DllCall("BeginUpdateResource", "str", exe, "int", 0, "ptr")
        if !h {
            this.Out("ERROR: BeginUpdateResource falló (" A_LastError ")")
            ExitApp(1)
        }
        ok := true
        for it in items {
            kind := it[1], file := it[2]
            if !FileExist(file) {
                this.Out("ERROR: no existe " file)
                ok := false
                break
            }
            data := FileRead(file, "RAW")
            switch kind {
                case "script":
                    ok := this.Put(h, 10, 1, 0x409, data)
                    this.Out("script: " data.Size " bytes" (ok ? "" : " ERROR"))
                case "version":
                    for lang in verLangs
                        this.Put(h, 16, 1, lang, 0)
                    ok := this.Put(h, 16, 1, 0x409, data)
                    this.Out("versión: " data.Size " bytes" (ok ? "" : " ERROR"))
                case "icon":
                    ok := this.ReplaceIcon(h, data, iconIds, maxIcon, 159)
                    this.Out("icono: " (ok ? "grupo 159 sustituido" : "ERROR"))
                default:
                    this.Out("aviso: tipo desconocido " kind)
            }
            if !ok
                break
        }
        if !DllCall("EndUpdateResource", "ptr", h, "int", ok ? 0 : 1) {
            this.Out("ERROR: EndUpdateResource falló (" A_LastError ")")
            ExitApp(1)
        }
        ExitApp(ok ? 0 : 1)
    }

    static Put(h, type, name, lang, data) {
        if (data = 0)
            return DllCall("UpdateResource", "ptr", h, "ptr", type, "ptr", name, "ushort", lang, "ptr", 0, "uint", 0)
        return DllCall("UpdateResource", "ptr", h, "ptr", type, "ptr", name, "ushort", lang, "ptr", data, "uint", data.Size)
    }

    ; .ico -> RT_ICON (3) + RT_GROUP_ICON (14). Reutiliza los ID de icono del grupo y añade nuevos si faltan.
    static ReplaceIcon(h, ico, oldIds, maxIcon, groupId) {
        if (NumGet(ico, 0, "UShort") != 0 || NumGet(ico, 2, "UShort") != 1) {
            this.Out("ERROR: el .ico no es válido")
            return false
        }
        n := NumGet(ico, 4, "UShort")
        for id in oldIds                      ; borrar las imágenes antiguas del grupo
            for lang in [0x409, 0]
                this.Put(h, 3, id, lang, 0)
        grp := Buffer(6 + n * 14, 0)
        NumPut("UShort", 0, "UShort", 1, "UShort", n, grp)
        Loop n {
            e := 6 + (A_Index - 1) * 16       ; ICONDIRENTRY (16 bytes)
            g := 6 + (A_Index - 1) * 14       ; GRPICONDIRENTRY (14 bytes)
            id := A_Index <= oldIds.Length ? oldIds[A_Index] : ++maxIcon
            DllCall("RtlMoveMemory", "ptr", grp.Ptr + g, "ptr", ico.Ptr + e, "uptr", 12)
            NumPut("UShort", id, grp, g + 12)
            size := NumGet(ico, e + 8, "UInt"), off := NumGet(ico, e + 12, "UInt")
            img := Buffer(size)
            DllCall("RtlMoveMemory", "ptr", img, "ptr", ico.Ptr + off, "uptr", size)
            if !this.Put(h, 3, id, 0x409, img)
                return false
        }
        for lang in [0]
            this.Put(h, 14, groupId, lang, 0)
        return this.Put(h, 14, groupId, 0x409, grp)
    }

    static Load(exe) => DllCall("LoadLibraryEx", "str", exe, "ptr", 0, "uint", 0x2, "ptr")  ; LOAD_LIBRARY_AS_DATAFILE

    static GroupIconIds(exe, groupId) {
        ids := []
        if !(hm := this.Load(exe))
            return ids
        if (hr := DllCall("FindResource", "ptr", hm, "ptr", groupId, "ptr", 14, "ptr")) {
            p := DllCall("LockResource", "ptr", DllCall("LoadResource", "ptr", hm, "ptr", hr, "ptr"), "ptr")
            Loop NumGet(p, 4, "UShort")
                ids.Push(NumGet(p, 6 + (A_Index - 1) * 14 + 12, "UShort"))
        }
        DllCall("FreeLibrary", "ptr", hm)
        return ids
    }

    static MaxResId(exe, type) {
        found := 0
        EnumName(hm, t, name, lp) {
            if (name < 0x10000 && name > found)
                found := name
            return 1
        }
        cb := CallbackCreate(EnumName, "F", 4)
        if (hm := this.Load(exe)) {
            DllCall("EnumResourceNames", "ptr", hm, "ptr", type, "ptr", cb, "ptr", 0)
            DllCall("FreeLibrary", "ptr", hm)
        }
        CallbackFree(cb)
        return found
    }

    static Langs(exe, type, name) {
        langs := []
        EnumLang(hm, t, n, lang, lp) {
            langs.Push(lang)
            return 1
        }
        cb := CallbackCreate(EnumLang, "F", 5)
        if (hm := this.Load(exe)) {
            DllCall("EnumResourceLanguages", "ptr", hm, "ptr", type, "ptr", name, "ptr", cb, "ptr", 0)
            DllCall("FreeLibrary", "ptr", hm)
        }
        CallbackFree(cb)
        if !langs.Length
            langs.Push(0x409)
        return langs
    }
}
