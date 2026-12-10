#Requires AutoHotkey v2.0
; =============================================================================
; LogTail.ahk — lectura en vivo de Client.txt (PoE2 Consejero)
;
; Reglas antibaneo: SOLO lectura. El archivo se abre en modo "r" (lectura) y
; con el modo de compartición por defecto de AHK (compartir lectura, escritura
; y borrado), así el juego puede seguir escribiendo y rotando el log.
; Nunca se escribe en el archivo.
;
; Uso:
;   tail := LogTail(ruta, (linea) => Procesar(linea), 250)
;   tail.Start()        ; empieza al final del archivo
;   ...
;   tail.Stop()
;
;   lineas := LogTail.ReadLastLines(ruta, 2*1024*1024, &finPos)  ; recuperar estado
;   tail.SetPos(finPos), tail.Start()                           ; seguir justo detrás
; =============================================================================

class LogTail {
    ; path: ruta de Client.txt; callback: función (linea) => ...; intervalMs: periodo del sondeo
    __New(path, callback, intervalMs := 250) {
        this.path := path
        this.callback := callback
        this.intervalMs := intervalMs
        this.pos := -1                      ; posición en bytes ya consumida (-1 = sin decidir)
        this.pendingBytes := 0              ; bytes de una línea parcial (aún sin salto de línea)
        this.maxChunk := 4 * 1024 * 1024    ; máximo a leer por tick (no bloquear la GUI)
        this.maxLine := 1024 * 1024         ; una "línea" sin \n más larga que esto se consume igual
        this.running := false
        this.busy := false
        this.resets := 0                    ; nº de truncados/rotaciones detectados
        this.lastError := ""
        this.OnReset := ""                  ; callback opcional () => ... al detectar truncado/rotación
        this._timer := ObjBindMethod(this, "Tick")
    }

    ; Empieza a vigilar. fromEnd=true: ignora lo que ya hay en el archivo.
    ; Si se llamó antes a SetPos(), se respeta esa posición.
    Start(fromEnd := true) {
        if this.running
            return this
        if (this.pos < 0)
            this.pos := fromEnd ? LogTail.GetSize(this.path) : 0
        this.running := true
        SetTimer(this._timer, this.intervalMs)
        return this
    }

    Stop() {
        if this.running
            SetTimer(this._timer, 0)
        this.running := false
        return this
    }

    ; Fija la posición (en bytes) desde la que seguir leyendo.
    SetPos(bytePos) {
        this.pos := Max(0, Integer(bytePos))
        this.pendingBytes := 0
        return this
    }

    ; Cambia de archivo (p. ej. el usuario elige otra ruta). Empieza al final.
    SetPath(path, fromEnd := true) {
        this.path := path
        this.pos := fromEnd ? LogTail.GetSize(path) : 0
        this.pendingBytes := 0
        return this
    }

    ; Un sondeo. Lo llama el temporizador; también se puede llamar a mano (tests).
    Tick() {
        if this.busy
            return
        this.busy := true
        try {
            this._ReadNew()
        } catch as e {
            this.lastError := e.Message
        }
        this.busy := false
    }

    _ReadNew() {
        if !FileExist(this.path)
            return
        f := FileOpen(this.path, "r", "UTF-8-RAW")   ; lectura compartida, nunca escritura
        if !f
            return
        got := 0
        try {
            len := f.Length
            if (this.pos < 0)
                this.pos := len
            if (len < this.pos) {
                ; Truncado o rotado (el juego/usuario vació o reemplazó el archivo): volver a 0
                this.pos := 0
                this.pendingBytes := 0
                this.resets += 1
                if HasMethod(this.OnReset)
                    try this.OnReset.Call()
            }
            if (len > this.pos) {
                toRead := Min(len - this.pos, this.maxChunk)
                buf := Buffer(toRead, 0)
                f.Pos := this.pos
                got := f.RawRead(buf, toRead)
            }
        } finally {
            f.Close()
        }
        if (got <= 0)
            return

        ; Buscar el último salto de línea (byte 0x0A). Lo que haya detrás es una línea
        ; parcial: no se consume (se releerá entera cuando el juego termine de escribirla).
        ; Así nunca se corta un carácter UTF-8 multibyte por la mitad.
        lastNl := -1
        i := got - 1
        while (i >= 0) {
            if (NumGet(buf, i, "UChar") = 10) {
                lastNl := i
                break
            }
            i -= 1
        }
        if (lastNl < 0) {
            if (got < this.maxLine) {
                this.pendingBytes := got
                return
            }
            lastNl := got - 1       ; línea absurdamente larga: consumir tal cual
        }
        consumed := lastNl + 1
        this.pendingBytes := got - consumed
        text := StrGet(buf, consumed, "UTF-8")
        this.pos += consumed

        for line in StrSplit(text, "`n", "`r") {
            if (line = "")
                continue
            try {
                this.callback.Call(line)
            } catch as e {
                this.lastError := e.Message   ; un fallo del consumidor no detiene la lectura
            }
        }
    }

    ; Tamaño del archivo en bytes (0 si no existe o no se puede leer).
    static GetSize(path) {
        try {
            if FileExist(path)
                return FileGetSize(path)
        }
        return 0
    }

    ; Devuelve un Array con las líneas de los últimos `bytes` del archivo (por defecto 2 MB),
    ; para recuperar el estado al arrancar. La primera línea (posiblemente cortada) se descarta.
    ; endPos (opcional, por referencia) recibe el tamaño leído, para seguir con SetPos(endPos).
    static ReadLastLines(path, bytes := 2 * 1024 * 1024, &endPos := 0) {
        lines := []
        endPos := 0
        if !FileExist(path)
            return lines
        f := FileOpen(path, "r", "UTF-8-RAW")
        if !f
            return lines
        got := 0
        start := 0
        try {
            len := f.Length
            endPos := len
            start := Max(0, len - bytes)
            n := len - start
            if (n > 0) {
                buf := Buffer(n, 0)
                f.Pos := start
                got := f.RawRead(buf, n)
            }
        } finally {
            f.Close()
        }
        if (got <= 0)
            return lines
        endPos := start + got
        off := 0
        if (start > 0) {
            ; saltar hasta después del primer salto de línea (línea cortada)
            while (off < got && NumGet(buf, off, "UChar") != 10)
                off += 1
            off += 1
        }
        if (off >= got)
            return lines
        text := StrGet(buf.Ptr + off, got - off, "UTF-8")
        for line in StrSplit(text, "`n", "`r") {
            if (line != "")
                lines.Push(line)
        }
        return lines
    }
}
