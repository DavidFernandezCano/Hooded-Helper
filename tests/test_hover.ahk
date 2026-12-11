#Requires AutoHotkey v2.0
#Include ..\lib\PassiveHover.ahk
; Test de PassiveHover.Decidir (minimapa del árbol al dejar el ratón sobre una pasiva clave): sin ratón
; real, se inyectan la posición, la pasiva bajo el cursor, el tiempo y los botones.
; Imprime PASS/FAIL por stdout. Uso: tests\ejecutar_pruebas.ps1 -Solo test_hover

global gPass := 0, gFail := 0

Out(s) {
    FileAppend(s "`n", "*", "UTF-8")
}

Check(nombre, got, esperado) {
    global gPass, gFail
    if (Type(got) == Type(esperado) && got == esperado) {
        gPass += 1
        Out("PASS " nombre)
    } else {
        gFail += 1
        Out("FAIL " nombre "`n     esperado: [" esperado "] (" Type(esperado) ")`n     obtenido: [" got "] (" Type(got) ")")
    }
}

; Simula el sondeo cada 100 ms de t0 a t1 (incluidos) con el mismo estado del cursor; devuelve las
; acciones distintas de "" como "t:acción" separadas por espacios
Sondeo(st, t0, t1, x, y, hit, sobreMapa := false, botones := false) {
    r := ""
    t := t0
    while (t <= t1) {
        a := PassiveHover.Decidir(st, x, y, hit, sobreMapa, t, botones)
        if (a != "")
            r .= (r = "" ? "" : " ") t ":" a
        t += 100
    }
    return r
}

Check("constantes 3 px / 500 ms / 300 ms", PassiveHover.QUIETO_PX "/" PassiveHover.ESPERA_MS "/" PassiveHover.MARGEN_MS, "3/500/300")

; --- se abre tras 500 ms quieto encima del nombre (no antes)
st := PassiveHover()
Check("fuera de todo: nada", Sondeo(st, 1000, 2000, 50, 50, ""), "")
Check("sin nada a la espera: no pendiente", st.Pendiente(), false)
Check("quieto 400 ms: aún nada", Sondeo(st, 3000, 3400, 100, 200, "Ice Breaker"), "")
Check("a la espera: pendiente", st.Pendiente(), true)
Check("a los 500 ms: mostrar", Sondeo(st, 3500, 3500, 100, 200, "Ice Breaker"), "3500:mostrar")
Check("abierto = Ice Breaker", st.abierto, "Ice Breaker")
Check("abierto y encima: no pendiente", st.Pendiente(), false)
Check("sigue quieto: no se repite", Sondeo(st, 3600, 6000, 100, 200, "Ice Breaker"), "")

; --- temblor de ±3 px no reinicia la espera; 4 px sí
st := PassiveHover()
PassiveHover.Decidir(st, 100, 200, "Ice Breaker", false, 1000, false)
PassiveHover.Decidir(st, 103, 197, "Ice Breaker", false, 1200, false)
PassiveHover.Decidir(st, 98, 202, "Ice Breaker", false, 1400, false)
Check("±3 px: se abre a los 500 ms del primer punto", PassiveHover.Decidir(st, 101, 200, "Ice Breaker", false, 1500, false), "mostrar")
st := PassiveHover()
PassiveHover.Decidir(st, 100, 200, "Ice Breaker", false, 1000, false)
PassiveHover.Decidir(st, 104, 200, "Ice Breaker", false, 1300, false)      ; se ha movido 4 px: espera nueva
Check("4 px: a los 500 ms del primer punto aún no", PassiveHover.Decidir(st, 104, 200, "Ice Breaker", false, 1500, false), "")
Check("4 px: a los 500 ms del nuevo punto sí", PassiveHover.Decidir(st, 104, 200, "Ice Breaker", false, 1800, false), "mostrar")

; --- moviéndose por encima del nombre no se abre
st := PassiveHover()
r := ""
loop 10
    r .= PassiveHover.Decidir(st, 100 + A_Index * 10, 200, "Ice Breaker", false, 1000 + A_Index * 100, false)
Check("cruzando el nombre sin parar: nada", r, "")

; --- con un botón pulsado no se abre; al soltar, espera completa
st := PassiveHover()
Check("LButton pulsado 1 s: nada", Sondeo(st, 1000, 2000, 100, 200, "Ice Breaker", false, true), "")
Check("al soltar: 400 ms aún nada", Sondeo(st, 2100, 2400, 100, 200, "Ice Breaker"), "")
Check("al soltar: a los 500 ms de la última vez pulsado, sí", Sondeo(st, 2500, 2500, 100, 200, "Ice Breaker"), "2500:mostrar")

; --- se cierra tras 300 ms fuera del nombre y del minimapa; volver dentro del margen lo mantiene
st := PassiveHover()
Sondeo(st, 1000, 1500, 100, 200, "Ice Breaker")
Check("sale: a los 200 ms sigue abierto", Sondeo(st, 1600, 1800, 400, 400, ""), "")
Check("fuera: pendiente (cuenta el margen)", st.Pendiente(), true)
Check("vuelve antes de 300 ms: sigue", Sondeo(st, 1850, 1850, 100, 200, "Ice Breaker") st.abierto, "Ice Breaker")
Check("sale otra vez: cierra a los 300 ms", Sondeo(st, 2000, 2400, 400, 400, ""), "2300:ocultar")
Check("cerrado: abierto vacío", st.abierto, "")
Check("cerrado y fuera: no pendiente", st.Pendiente(), false)

; --- encima del minimapa no se cierra
st := PassiveHover()
Sondeo(st, 1000, 1500, 100, 200, "Ice Breaker")
Check("sobre el minimapa 2 s: sigue abierto", Sondeo(st, 1600, 3600, 500, 300, "", true), "")
Check("deja el minimapa: cierra a los 300 ms", Sondeo(st, 3700, 4100, 900, 900, ""), "4000:ocultar")

; --- pasa a otra pasiva: cambia tras la espera y sin cerrar entre medias (no parpadea)
st := PassiveHover()
Sondeo(st, 1000, 1500, 100, 200, "Ice Breaker")
Check("otra pasiva: 400 ms sin cerrar ni cambiar", Sondeo(st, 1600, 2000, 100, 217, "Falling Rain"), "")
Check("otra pasiva: a los 500 ms cambia", Sondeo(st, 2100, 2100, 100, 217, "Falling Rain"), "2100:mostrar")
Check("abierto = Falling Rain", st.abierto, "Falling Rain")
; hueco entre filas (sin pasiva) más corto que el margen: no se cierra
Check("hueco de 200 ms entre filas: no cierra", Sondeo(st, 2200, 2300, 100, 230, ""), "")
Check("y en la 3ª tras 500 ms cambia", Sondeo(st, 2400, 2900, 100, 234, "Whirling Assault"), "2900:mostrar")

; --- botón pulsado con el minimapa abierto: no se abre otro, pero tampoco se cierra mientras esté encima
st := PassiveHover()
Sondeo(st, 1000, 1500, 100, 200, "Ice Breaker")
Check("botón pulsado encima de otra pasiva: nada", Sondeo(st, 1600, 2600, 100, 217, "Falling Rain", false, true), "")
Check("…y el abierto sigue siendo el primero", st.abierto, "Ice Breaker")

; --- bloqueo (tras un clic o tras cerrarse por otra vía): no reabre hasta salir de la pasiva
st := PassiveHover()
st.Bloquear("Ice Breaker")
Check("bloqueada: quieto 2 s encima, nada", Sondeo(st, 1000, 3000, 100, 200, "Ice Breaker"), "")
Check("bloqueada y encima: no pendiente", st.Pendiente(), false)
PassiveHover.Decidir(st, 400, 400, "", false, 3100, false)
Check("al salir se desbloquea", st.bloqueado, "")
Check("vuelve: se abre tras la espera", Sondeo(st, 3200, 3700, 100, 200, "Ice Breaker"), "3700:mostrar")
st := PassiveHover()
st.Bloquear("Ice Breaker")
Check("bloqueada una; otra sí se abre", Sondeo(st, 1000, 1500, 100, 217, "Falling Rain"), "1500:mostrar")

; --- Reset
st.Reset()
Check("Reset: estado limpio", st.abierto "|" st.cand "|" st.fuera "|" st.bloqueado, "|||")

Out(gFail ? "FALLOS: " gFail " de " (gPass + gFail) : "ALL OK (" gPass ")")
ExitApp(gFail ? 1 : 0)
