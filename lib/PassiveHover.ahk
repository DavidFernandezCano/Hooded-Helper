#Requires AutoHotkey v2.0
; =============================================================================
; PassiveHover.ahk — cuándo abrir o cerrar el minimapa del árbol al pasar el ratón sobre una pasiva clave
;
; Solo la decisión (sin ratón, ventanas ni temporizadores), para poder probarla inyectando la posición.
; El sondeo del cursor (GetCursorPos cada ~100 ms; el panel es click-through y no recibe WM_MOUSEMOVE)
; está en App.HoverTick (HoodedHelper.ahk), que llama a:
;
;   st := PassiveHover()                    ; estado
;   acc := PassiveHover.Decidir(st, x, y, hit, sobreMapa, ahora, botones)   ; "mostrar" | "ocultar" | ""
;     x, y      cursor en pantalla
;     hit       nombre de la pasiva clave cuyo NOMBRE está bajo el cursor (BuildPanel.PassiveAt) o ""
;     sobreMapa true si el cursor está encima del minimapa abierto
;     ahora     A_TickCount (ms)
;     botones   true si hay un botón del ratón pulsado (no se abre nada en mitad de un combate)
;   "mostrar" -> abrir (o cambiar) el minimapa con st.abierto; "ocultar" -> cerrarlo.
;   st.Pendiente() -> false si con el cursor quieto no puede cambiar nada (el sondeo se ahorra el trabajo).
;   st.Bloquear(nombre) -> no volver a abrir esa pasiva hasta que el cursor salga de ella (tras un clic o
;   tras cerrarse el minimapa por otra vía: Esc, clic en él, salir del modo interactivo).
;
; Reglas: se abre si el cursor se queda QUIETO (±QUIETO_PX) ESPERA_MS encima del nombre y sin botones
; pulsados; si pasa a otra pasiva, cambia tras la misma espera (mientras, sigue el minimapa anterior:
; sin parpadeo); se cierra cuando el cursor lleva MARGEN_MS fuera del nombre y fuera del minimapa.
; =============================================================================

class PassiveHover {
    static QUIETO_PX := 3, ESPERA_MS := 500, MARGEN_MS := 300

    __New() {
        this.Reset()
    }

    Reset() {
        this.cand := ""        ; pasiva bajo el cursor
        this.cx := 0, this.cy := 0
        this.desde := 0        ; desde cuándo está quieto sobre cand
        this.abierto := ""     ; pasiva del minimapa abierto por el hover ("" = ninguno)
        this.fuera := ""       ; desde cuándo está fuera del nombre y del minimapa ("" = no está fuera)
        this.bloqueado := ""   ; no abrir esta pasiva hasta salir de ella
    }

    Bloquear(nombre) {
        this.bloqueado := nombre
    }

    Pendiente() => (this.fuera != "") || (this.cand != "" && this.cand != this.abierto && this.cand != this.bloqueado)

    static Decidir(st, x, y, hit, sobreMapa, ahora, botones) {
        if (st.bloqueado != "" && hit != st.bloqueado)
            st.bloqueado := ""
        ; quietud: se reinicia al cambiar de pasiva, al moverse más de QUIETO_PX o con un botón pulsado
        if (botones || hit = "" || hit != st.cand
                || Abs(x - st.cx) > PassiveHover.QUIETO_PX || Abs(y - st.cy) > PassiveHover.QUIETO_PX)
            st.cand := hit, st.cx := x, st.cy := y, st.desde := ahora
        if (st.abierto != "") {
            if (hit != "" || sobreMapa)
                st.fuera := ""
            else if (st.fuera = "")
                st.fuera := ahora
            else if (ahora - st.fuera >= PassiveHover.MARGEN_MS) {
                st.abierto := "", st.fuera := ""
                return "ocultar"
            }
        }
        if (hit != "" && hit != st.abierto && hit != st.bloqueado && !botones
                && ahora - st.desde >= PassiveHover.ESPERA_MS) {
            st.abierto := hit, st.fuera := ""
            return "mostrar"
        }
        return ""
    }
}
