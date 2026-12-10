#Requires AutoHotkey v2.0
; Json.ahk — lector/escritor JSON sin dependencias (AutoHotkey v2).
;
;   Json.Load(texto)          → Map (Json.Obj) / Array / String / Integer / Float / 1 (true) / 0 (false) / "" (null)
;   Json.Dump(obj, indent:=2) → texto JSON (UTF-8 sin escapar acentos ni emoji)
;
; - Los objetos se devuelven como Json.Obj, que ES un Map (`x is Map` → true, claves con mayúsculas distinguidas)
;   pero recuerda el orden de inserción (un Map normal se recorre en orden alfabético) y qué claves eran
;   true/false/null, para que Load → Dump conserve el orden y escriba true/false/null en vez de 1/0/"".
;   (Dentro de arrays, true/false/null se escriben como 1/0/"".) Reasignar una clave borra esa marca.
;   Puedes crear objetos ordenados con Json.Obj("clave", valor, ...). Un Map normal se escribe en su orden (alfabético).
; - Errores: throw Error("JSON: <motivo> (línea L, col C)"); el Error lleva además .JsonLine y .JsonCol.
; - Analizador iterativo (sin recursión): admite anidamiento profundo. Lee por tokens con RegExMatch anclado (\G)
;   desde una posición, sin recorrer carácter a carácter.

class Json {
    ; Token: espacios + (cadena | número | puntuación | true | false | null). La marca dice qué se ha leído.
    static _TOK := 'S)\G[ \t\r\n]*+(?:"((?:[^"\\\x00-\x1F]++|\\.)*+)"(*MARK:s)|(-?(?:0|[1-9][0-9]*+)(?:\.[0-9]++)?(?:[eE][+-]?[0-9]++)?)(*MARK:n)|([\[\]{},:])(*MARK:p)|true(*MARK:t)|false(*MARK:f)|null(*MARK:z))'

    ; ------------------------------------------------------------------ Load
    static Load(text) {
        text := String(text)
        if (SubStr(text, 1, 1) == Chr(0xFEFF))
            text := SubStr(text, 2)
        tok := Json._TOK
        pos := 1
        stack := []                 ; contexto del padre: [cur, isObj, key]
        cur := "", isObj := false, key := ""
        state := 0                  ; 0 valor · 1 valor o ']' · 2 clave o '}' · 3 clave · 4 ':' · 5 ',' o cierre
        afterComma := false
        root := ""
        loop {
            prev := pos
            if !RegExMatch(text, tok, &m, pos)
                Json._FailToken(text, prev, state, isObj, afterComma)
            pos := m.Pos + m.Len
            mk := m.Mark
            if (mk == "s") {
                str := m[1]
                if InStr(str, "\")
                    str := Json._Unescape(str, text, m.Pos[1])
                if (state = 2 || state = 3) {
                    key := str, state := 4, afterComma := false
                    continue
                }
                if (state > 1)
                    Json._FailToken(text, prev, state, isObj, afterComma, true)
                v := str
            } else if (mk == "p") {
                c := m[3]
                if (c == ",") {
                    if (state != 5)
                        Json._FailToken(text, prev, state, isObj, afterComma, true)
                    state := isObj ? 3 : 0, afterComma := true
                    continue
                }
                if (c == ":") {
                    if (state != 4)
                        Json._FailToken(text, prev, state, isObj, afterComma, true)
                    state := 0, afterComma := false
                    continue
                }
                if (c == "[" || c == "{") {
                    if (state > 1)
                        Json._FailToken(text, prev, state, isObj, afterComma, true)
                    v := (c == "[") ? [] : Json.Obj()
                    if (stack.Length = 0 && cur == "")
                        root := v
                    else if isObj
                        cur[key] := v
                    else
                        cur.Push(v)
                    stack.Push([cur, isObj, key])
                    cur := v, isObj := (c == "{"), key := ""
                    state := isObj ? 2 : 1, afterComma := false
                    continue
                }
                ; ']' o '}'
                ok := (c == "]") ? (state = 1 || (state = 5 && !isObj)) : (state = 2 || (state = 5 && isObj))
                if !ok
                    Json._FailToken(text, prev, state, isObj, afterComma, true)
                fr := stack.Pop()
                cur := fr[1], isObj := fr[2], key := fr[3]
                if (stack.Length = 0)
                    break
                state := 5, afterComma := false
                continue
            } else if (mk == "n") {
                if (state > 1)
                    Json._FailToken(text, prev, state, isObj, afterComma, true)
                ns := m[2]
                if (InStr(ns, ".") || InStr(ns, "e") || InStr(ns, "E"))
                    v := Json._Float(ns)
                else if (StrLen(ns) > 18)
                    v := Json._Float(ns)
                else
                    v := Integer(ns)
            } else {    ; t / f / z
                if (state > 1)
                    Json._FailToken(text, prev, state, isObj, afterComma, true)
                v := (mk == "t") ? 1 : (mk == "f") ? 0 : ""
            }
            ; colocar un valor escalar
            if (stack.Length = 0) {
                root := v
                break
            }
            if isObj {
                cur[key] := v
                if (mk != "s" && mk != "n")
                    cur._b[key] := mk     ; recuerda true/false/null literales para Dump
            } else
                cur.Push(v)
            state := 5, afterComma := false
        }
        RegExMatch(text, "\G[ \t\r\n]*+", &w, pos)
        p := pos + w.Len
        if (p <= StrLen(text))
            Json._Fail(text, p, "contenido extra después del JSON ('" Json._Show(SubStr(text, p, 1)) "')")
        return root
    }

    static _Float(ns) {
        ; AHK v2 no acepta "1e5" como número: necesita el punto decimal.
        if !InStr(ns, ".") {
            ep := RegExMatch(ns, "[eE]")
            ns := ep ? SubStr(ns, 1, ep - 1) ".0" SubStr(ns, ep) : ns ".0"
        }
        return Float(ns)
    }

    static _Unescape(s, text, basePos) {
        out := "", i := 1
        while (j := InStr(s, "\", true, i)) {
            if (j > i)
                out .= SubStr(s, i, j - i)
            c := SubStr(s, j + 1, 1)
            switch c, true {
                case '"': out .= '"'
                case "\": out .= "\"
                case "/": out .= "/"
                case "b": out .= Chr(8)
                case "f": out .= Chr(12)
                case "n": out .= "`n"
                case "r": out .= "`r"
                case "t": out .= "`t"
                case "u":
                    h := SubStr(s, j + 2, 4)
                    if !RegExMatch(h, "^[0-9A-Fa-f]{4}$")
                        Json._Fail(text, basePos + j - 1, "escape \u no válido (se esperaban 4 cifras hexadecimales)")
                    code := Integer("0x" h), adv := 6
                    if (code >= 0xD800 && code <= 0xDBFF && SubStr(s, j + 6, 2) == "\u") {
                        h2 := SubStr(s, j + 8, 4)
                        if RegExMatch(h2, "^[0-9A-Fa-f]{4}$") {
                            lo := Integer("0x" h2)
                            if (lo >= 0xDC00 && lo <= 0xDFFF)
                                code := 0x10000 + ((code - 0xD800) << 10) + (lo - 0xDC00), adv := 12
                        }
                    }
                    out .= Chr(code)
                    i := j + adv
                    continue
                default:
                    Json._Fail(text, basePos + j - 1, "escape no válido '\" Json._Show(c) "'")
            }
            i := j + 2
        }
        return out . SubStr(s, i)
    }

    static _Expect(state, isObj) {
        switch state {
            case 0: return "se esperaba un valor"
            case 1: return "se esperaba un valor o ']'"
            case 2: return "se esperaba una clave entre comillas o '}'"
            case 3: return "se esperaba una clave entre comillas"
            case 4: return "se esperaba ':'"
            default: return isObj ? "se esperaba ',' o '}'" : "se esperaba ',' o ']'"
        }
    }

    ; Error en el token que empieza tras los espacios desde `from`. matched = el token era válido pero no tocaba.
    static _FailToken(text, from, state, isObj, afterComma, matched := false) {
        RegExMatch(text, "\G[ \t\r\n]*+", &w, from)
        p := from + w.Len
        ch := SubStr(text, p, 1)
        if (ch == "")
            Json._Fail(text, p, "fin inesperado del texto; " Json._Expect(state, isObj))
        if (afterComma && (ch == "]" || ch == "}"))
            Json._Fail(text, p, "coma final no permitida antes de '" ch "'")
        if (!matched && ch == '"') {
            RegExMatch(text, '\G"(?:[^"\\\x00-\x1F]++|\\.)*+', &q, p)
            p2 := p + q.Len
            c2 := SubStr(text, p2, 1)
            if (c2 == "")
                Json._Fail(text, p, "cadena sin cerrar (falta la comilla final)")
            if (c2 == "\")
                Json._Fail(text, p2, "escape no válido al final de la cadena")
            if (c2 == "`n" || c2 == "`r")
                Json._Fail(text, p, "cadena sin cerrar (salto de línea dentro de la cadena)")
            Json._Fail(text, p2, "carácter de control no escapado dentro de la cadena")
        }
        Json._Fail(text, p, "carácter inesperado '" Json._Show(ch) "'; " Json._Expect(state, isObj))
    }

    static _Show(ch) {
        o := Ord(ch)
        return (o < 32) ? Format("\u{:04X}", o) : ch
    }

    static _Fail(text, p, msg) {
        before := SubStr(text, 1, p - 1)
        StrReplace(before, "`n", "`n", true, &n)
        lastNl := InStr(before, "`n", true, -1)
        line := n + 1, col := p - lastNl
        e := Error("JSON: " msg " (línea " line ", col " col ")", -1)
        e.JsonLine := line, e.JsonCol := col
        throw e
    }

    ; ------------------------------------------------------------------ Dump
    static Dump(obj, indent := 2) {
        if IsInteger(indent)
            ind := (indent > 0) ? Format("{:" indent "}", "") : ""
        else
            ind := String(indent)
        pretty := (ind != "")
        sep := pretty ? ": " : ":"
        out := ""
        stack := []     ; marcos: {t: "m" (Map/objeto) | "a" (Array), en, v, i, n, nl, nl2, first, bm}
        v := obj, nl := "`n"
        loop {
            ; --- escribir v
            if !IsObject(v) {
                out .= Json._Scalar(v)
            } else if (v is Array) {
                n := v.Length
                if (n = 0)
                    out .= "[]"
                else if (pretty && n <= 12 && (s := Json._Inline(v)) != "")
                    out .= s
                else {
                    out .= "["
                    stack.Push({t: "a", v: v, i: 0, n: n, nl: nl, nl2: pretty ? nl . ind : ""})
                }
            } else {
                isMap := (v is Map)
                if (isMap && v.Count = 0)
                    out .= "{}"
                else {
                    out .= "{"
                    en := isMap ? v.__Enum(2) : v.OwnProps()
                    stack.Push({t: "m", en: en, nl: nl, nl2: pretty ? nl . ind : "", first: true
                        , bm: (v is Json.Obj) ? v._b : ""})
                }
            }
            ; --- buscar el siguiente valor a escribir
            loop {
                if (stack.Length = 0)
                    return out
                fr := stack[stack.Length]
                if (fr.t == "a") {
                    if (fr.i < fr.n) {
                        fr.i += 1
                        out .= (fr.i > 1 ? "," : "") . fr.nl2
                        if !fr.v.Has(fr.i) {
                            out .= "null"
                            continue
                        }
                        v := fr.v[fr.i], nl := fr.nl2
                        break
                    }
                    out .= (pretty ? fr.nl : "") . "]"
                    stack.Pop()
                    continue
                }
                k := "", x := ""
                if fr.en.Call(&k, &x) {
                    out .= (fr.first ? "" : ",") . fr.nl2 . Json._Str(String(k)) . sep
                    fr.first := false
                    if (fr.bm && !IsObject(x) && fr.bm.Has(k)) {
                        lit := fr.bm[k]
                        if (lit == "z" && x == "") {
                            out .= "null"
                            continue
                        }
                        if (lit != "z" && (x is Integer) && (x = 0 || x = 1)) {
                            out .= x ? "true" : "false"
                            continue
                        }
                    }
                    v := x, nl := fr.nl2
                    break
                }
                out .= (fr.first || !pretty ? "" : fr.nl) . "}"
                stack.Pop()
            }
        }
    }

    static _Scalar(v) {
        if (v is Integer)
            return String(v)
        if (v is Float)
            return Json._Num(v)
        return Json._Str(v)
    }

    ; Lista corta de escalares en una línea (["a", "b"]); "" si no cabe o tiene objetos.
    static _Inline(v) {
        s := ""
        loop v.Length {
            if !v.Has(A_Index)
                x := "null"
            else if IsObject(x := v[A_Index])
                return ""
            else
                x := Json._Scalar(x)
            s .= (A_Index > 1 ? ", " : "") . x
            if (StrLen(s) > 80)
                return ""
        }
        return "[" s "]"
    }

    static _Num(f) {
        if (f != f || f > 1.7976931348623157e308 || f < -1.7976931348623157e308)
            return "null"   ; NaN / infinito no existen en JSON
        s := String(f)
        if !RegExMatch(s, "[.eE]")
            s .= ".0"
        return s
    }

    static _Str(s) {
        if RegExMatch(s, '["\\\x00-\x1F]') {
            s := StrReplace(s, "\", "\\", true)
            s := StrReplace(s, '"', '\"', true)
            s := StrReplace(s, "`n", "\n", true)
            s := StrReplace(s, "`r", "\r", true)
            s := StrReplace(s, "`t", "\t", true)
            s := StrReplace(s, Chr(8), "\b", true)
            s := StrReplace(s, Chr(12), "\f", true)
            while RegExMatch(s, "[\x01-\x1F]", &m)
                s := StrReplace(s, m[0], Format("\u{:04x}", Ord(m[0])), true)
        }
        return '"' s '"'
    }

    ; ------------------------------------------------------------------ Obj: Map con orden de inserción
    class Obj extends Map {
        __New(p*) {
            this._k := [], this._b := Map()
            i := 1
            while (i < p.Length) {
                this[p[i]] := p[i + 1]
                i += 2
            }
        }
        __Item[key] {
            get => super[key]
            set {
                if !super.Has(key)
                    this._k.Push(key)
                else if this._b.Has(key)
                    this._b.Delete(key)
                super[key] := value
            }
        }
        Set(p*) {
            i := 1
            while (i < p.Length) {
                this[p[i]] := p[i + 1]
                i += 2
            }
            return this
        }
        Delete(key) {
            v := super.Delete(key)
            for i, k in this._k {
                if (k == key && Type(k) == Type(key)) {
                    this._k.RemoveAt(i)
                    break
                }
            }
            if this._b.Has(key)
                this._b.Delete(key)
            return v
        }
        Clear() {
            super.Clear()
            this._k := [], this._b := Map()
        }
        Clone() {
            c := super.Clone()
            c._k := this._k.Clone(), c._b := this._b.Clone()
            return c
        }
        Keys() => this._k.Clone()
        __Enum(n := 1) {
            keys := this._k, i := 0, self := this
            if (n = 1)
                return (&k) => (++i <= keys.Length ? (k := keys[i], true) : false)
            return (&k, &v) => (++i <= keys.Length ? (k := keys[i], v := self[k], true) : false)
        }
    }
}
