#Requires AutoHotkey v2.0
; =============================================================================
; LeagueRewards.ahk — recompensa garantizada de la mecánica de liga en cada zona de campaña
;
;   lr := LeagueRewards(A_ScriptDir)     ; dir = carpeta del programa (lee data\ y assets\iconos\)
;   n  := lr.Load()                      ; nº de IDs cargados (opcional: For() carga solo la primera vez)
;   r  := lr.For(areaId, lang := "es")   ; Map o "" si la zona no tiene recompensa (o el ID está vacío)
;
; Map devuelto por For():
;   texto   recompensa en el idioma pedido ("es" → recompensa_es; cualquier otro → recompensa_en)
;   icono   ruta absoluta de assets\iconos\<icono>.png (32x32); "" si el png no existe
;   icono2x ruta absoluta de <icono>_2x.png (64x64; para escala > 1); "" si no existe
;   valor   1..3 (3 = muy valioso: exaltado, caos, único, joyero superior; 2 = útil; 1 = el resto)
;   zona    nombre de la zona en ese idioma (data\zonas.txt; si falta, el inglés; si no, el ID)
;   id      ID normalizado (sin "C_", sin "_" finales, en mayúsculas)
;   es, en  la recompensa en los dos idiomas;  nombreIcono  p. ej. "orbe_exaltado"
;   solo05  true en los interludios (marca [0.5]: la 1.0 los elimina)
;   dudoso  true si la fuente lo marca con [?]
; IDs: sin distinguir mayúsculas, con o sin prefijo "C_" y "_" finales ("c_g1_2_" = "G1_2").
; Propiedades: lr.Count (IDs), lr.Zonas (zonas distintas, por nombre en inglés), lr.loaded, lr.error.
; Datos: data\mecanica_liga.txt  idZona|recompensa_es|recompensa_en|icono|valor[|marcas]  (UTF-8, "#" = comentario)
; Nada lanza excepciones: si falta el archivo, Load() devuelve 0 y deja lr.error.
; =============================================================================

class LeagueRewards {
    __New(dir := "") {
        this.dir := RTrim(dir != "" ? dir : A_ScriptDir, "\/")
        this.datos := this.dir "\data\mecanica_liga.txt"
        this.zonasTxt := this.dir "\data\zonas.txt"
        this.dirIconos := this.dir "\assets\iconos"
        this.map := Map()
        this.nombres := Map()
        this.loaded := false
        this.error := ""
        this.Zonas := 0
    }

    Count => this.map.Count

    static NormId(id) {
        id := Trim(String(id))
        id := RegExReplace(id, "i)^C_", "")
        id := RegExReplace(id, "_+$", "")
        return StrUpper(id)
    }

    Load() {
        this.map := Map()
        this.nombres := Map()
        this.loaded := true
        this.error := ""
        this.Zonas := 0
        ; nombres de zona (opcional)
        try {
            for ln in StrSplit(FileRead(this.zonasTxt, "UTF-8"), "`n", "`r") {
                if (ln = "" || SubStr(ln, 1, 1) = "#")
                    continue
                f := StrSplit(ln, "|")
                if (f.Length < 4)
                    continue
                this.nombres[LeagueRewards.NormId(f[1])] := Map("en", Trim(f[3]), "es", Trim(f[4]))
            }
        }
        try
            txt := FileRead(this.datos, "UTF-8")
        catch as e {
            this.error := "No se pudo leer " this.datos ": " e.Message
            return 0
        }
        vistas := Map()
        for ln in StrSplit(txt, "`n", "`r") {
            ln := Trim(ln)
            if (ln = "" || SubStr(ln, 1, 1) = "#")
                continue
            f := StrSplit(ln, "|")
            if (f.Length < 5)
                continue
            id := LeagueRewards.NormId(f[1])
            if (id = "")
                continue
            marcas := f.Length >= 6 ? f[6] : ""
            valor := Trim(f[5])
            valor := IsInteger(valor) ? Max(1, Min(3, Integer(valor))) : 1
            this.map[id] := Map("es", Trim(f[2]), "en", Trim(f[3]), "icono", Trim(f[4]), "valor", valor,
                "solo05", InStr(marcas, "[0.5]") > 0, "dudoso", InStr(marcas, "[?]") > 0)
            nom := this.nombres.Has(id) ? this.nombres[id]["en"] : id
            if !vistas.Has(nom)
                vistas[nom] := 1
        }
        this.Zonas := vistas.Count
        return this.map.Count
    }

    For(areaId, lang := "es") {
        if !this.loaded
            this.Load()
        id := LeagueRewards.NormId(areaId)
        if (id = "" || !this.map.Has(id))
            return ""
        d := this.map[id]
        es := (StrLower(Trim(lang)) = "es")
        zona := id
        if this.nombres.Has(id) {
            n := this.nombres[id]
            zona := (es && n["es"] != "") ? n["es"] : (n["en"] != "" ? n["en"] : id)
        }
        ico := this.dirIconos "\" d["icono"] ".png"
        ico2 := this.dirIconos "\" d["icono"] "_2x.png"
        return Map(
            "texto", es ? d["es"] : d["en"],
            "icono", (d["icono"] != "" && FileExist(ico)) ? ico : "",
            "icono2x", (d["icono"] != "" && FileExist(ico2)) ? ico2 : "",
            "valor", d["valor"],
            "zona", zona,
            "id", id,
            "es", d["es"], "en", d["en"],
            "nombreIcono", d["icono"],
            "solo05", d["solo05"],
            "dudoso", d["dudoso"])
    }
}
