#Requires AutoHotkey v2.0
; =============================================================================
; GemColors.ahk — color (atributo) de cada gema de soporte, para teñir los chips del panel.
;   GemColors.Load(dir)          lee <dir>\data\gemas_soporte.txt (devuelve el nº de gemas; 0 si falta)
;   GemColors.For(nombre)        "fue" | "des" | "int" | ""  (sin distinguir mayúsculas; "" si no se conoce)
;   GemColors.ForList(nombres)   Array con el color de cada nombre
; Datos: data\gemas_soporte.txt  nombre_en|color  (UTF-8, "#" = comentario; color fue/des/int/nada)
; Nada lanza excepciones: sin archivo, todo sale "" y el panel pinta los chips en gris como antes.
; =============================================================================
class GemColors {
    static map := Map()
    static loaded := false

    static Load(dir) {
        GemColors.map := Map()
        GemColors.map.CaseSense := false
        GemColors.loaded := true
        ruta := dir "\data\gemas_soporte.txt"
        if !FileExist(ruta)
            return 0
        try texto := FileRead(ruta, "UTF-8")
        catch
            return 0
        for linea in StrSplit(texto, "`n", "`r") {
            linea := Trim(linea)
            if (linea = "" || SubStr(linea, 1, 1) = "#")
                continue
            p := StrSplit(linea, "|")
            if (p.Length < 2)
                continue
            nombre := Trim(p[1]), color := StrLower(Trim(p[2]))
            if (nombre != "" && (color = "fue" || color = "des" || color = "int"))
                GemColors.map[nombre] := color
        }
        return GemColors.map.Count
    }

    static For(nombre) {
        nombre := Trim(String(nombre))
        return GemColors.map.Has(nombre) ? GemColors.map[nombre] : ""
    }

    static ForList(nombres) {
        out := []
        if IsObject(nombres)
            for n in nombres
                out.Push(GemColors.For(n))
        return out
    }
}
