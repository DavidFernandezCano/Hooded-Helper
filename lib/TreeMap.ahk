#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\Json.ahk
#Include %A_LineFile%\..\I18n.ahk
; TreeMap.ahk — minimapa del árbol de pasivas dibujado por nosotros (nada de arte de GGG).
;
;   mapa := TreeMap(ruta)                 ; data\arbol_pasivas.json (formato "hooded-helper-arbol" v1)
;   mapa.Load() → bool                    ; carga perezosa (una vez); si falla: mapa.error
;   mapa.Preload(ms := 50)                ; carga en diferido con SetTimer (para no frenar el arranque)
;   mapa.loaded, mapa.juego, mapa.loadMs, mapa.Count
;   mapa.Find(nombre, claseBase := "") → id | ""      ; sin distinguir mayúsculas; N/K antes que J y s
;   mapa.Path(desdeId, hastaId) → [ids]               ; BFS por "c"; [] si no hay camino
;   mapa.Inicio(claseBase) → id | ""
;   mapa.Node(id) → Map(n, x, y, t) | ""
;   mapa.RenderBitmap(nombre, claseBase, w, h, escala := 1.0, nota := "") → HBITMAP | 0   (nota: 2ª línea del pie)
;       DIB de 32 bpp de arriba abajo, alfa PREMULTIPLICADO (listo para UpdateLayeredWindow).
;       Quien lo recibe lo libera con TreeMap.FreeBitmap(hbm). mapa.lastInfo: datos del último dibujo.
;   TreeMap.FreeBitmap(hbm) · TreeMap.Shutdown()     ; Shutdown se registra solo con OnExit
;
; Textos: I18n.T("treemap.*") (lang\es_arbol.ini / lang\en_arbol.ini).

class TreeMap {
    static _gdipToken := 0, _gdipModulo := 0, _onExit := ""

    ; colores (ARGB)
    static C_FONDO := 0xF6101012, C_BORDE := 0xFF2C2C30, C_ARISTA := 0xFF26262B, C_NODO := 0xFF55555C
    static C_ORO := 0xFFE0B56A, C_HALO := 0x50E0B56A, C_HALO2 := 0x28E0B56A, C_TITULO := 0xFFF2D9A8
    static C_PIE := 0xFF8A8A90, C_INICIO := 0xFF8FC4D9

    __New(ruta) {
        this.ruta := ruta
        this.loaded := false, this.error := "", this.juego := "", this.loadMs := 0
        this.lastInfo := ""
        this._fallo := ""                       ; fecha del archivo que falló (no reintentar el mismo)
        this._id := [], this._idx := Map(), this._x := [], this._y := [], this._tipo := [], this._n := [], this._c := []
        this._porNombre := Map(), this._inicios := Map()
        this._inicios.CaseSense := false
    }

    Count => this._id.Length

    ; ---------------------------------------------------------------- carga
    Load() {
        if this.loaded
            return true
        if !FileExist(this.ruta) {
            this.error := I18n.T("treemap.err.noExiste", this.ruta)
            return false
        }
        fecha := FileGetTime(this.ruta, "M") FileGetSize(this.ruta)
        if (this._fallo != "" && this._fallo = fecha)
            return false
        t0 := TreeMap._Ms()
        try {
            d := Json.Load(FileRead(this.ruta, "UTF-8"))
            if !(d is Map) || !d.Has("formato") || d["formato"] != "hooded-helper-arbol"
                throw Error(I18n.T("treemap.err.formato"))
            if !d.Has("nodos") || !(d["nodos"] is Map) || !d["nodos"].Count
                throw Error(I18n.T("treemap.err.sinNodos"))
            this._Importar(d)
        } catch as e {
            this.error := I18n.T("treemap.err.leer", e.Message)
            this._fallo := fecha
            this._id := [], this._idx := Map()
            return false
        }
        this.loadMs := Round(TreeMap._Ms() - t0)
        this.loaded := true, this.error := "", this._fallo := ""
        return true
    }

    Preload(ms := 50) {
        if !this.loaded
            SetTimer(ObjBindMethod(this, "Load"), -Abs(ms))
    }

    _Importar(d) {
        nodos := d["nodos"]
        ids := [], idx := Map(), xs := [], ys := [], tipos := [], nombres := []
        ids.Capacity := xs.Capacity := ys.Capacity := tipos.Capacity := nombres.Capacity := nodos.Count
        for id, nd in nodos {
            id := String(id)
            ids.Push(id), idx[id] := ids.Length
            xs.Push(nd.Has("x") && IsNumber(nd["x"]) ? nd["x"] + 0 : 0)
            ys.Push(nd.Has("y") && IsNumber(nd["y"]) ? nd["y"] + 0 : 0)
            tipos.Push(nd.Has("t") ? String(nd["t"]) : "s")
            nombres.Push(nd.Has("n") ? String(nd["n"]) : "")
        }
        cs := [], cs.Capacity := ids.Length
        porNombre := Map()
        for id, nd in nodos {
            i := idx[String(id)]
            vec := []
            if nd.Has("c") && (nd["c"] is Array)
                for v in nd["c"]
                    if idx.Has(String(v)) {
                        j := idx[String(v)]
                        if (j != i)
                            vec.Push(j)
                    }
            cs.Push(vec)
            if (nombres[i] != "") {
                clave := TreeMap._Clave(nombres[i])
                if porNombre.Has(clave)
                    porNombre[clave].Push(i)
                else
                    porNombre[clave] := [i]
            }
        }
        ; "c" debería venir en los dos sentidos; por si acaso, se completa
        for i, vec in cs
            for j in vec {
                hay := false
                for k in cs[j]
                    if (k = i) {
                        hay := true
                        break
                    }
                if !hay
                    cs[j].Push(i)
            }
        inicios := Map(), inicios.CaseSense := false
        if d.Has("inicios") && (d["inicios"] is Map)
            for clase, id in d["inicios"]
                if idx.Has(String(id))
                    inicios[clase] := idx[String(id)]
        this._id := ids, this._idx := idx, this._x := xs, this._y := ys, this._tipo := tipos
        this._n := nombres, this._c := cs, this._porNombre := porNombre, this._inicios := inicios
        this.juego := d.Has("juego") ? String(d["juego"]) : ""
    }

    static _Clave(nombre) => StrLower(Trim(StrReplace(StrReplace(String(nombre), "’", "'"), "‘", "'")))

    ; ---------------------------------------------------------------- consultas
    Find(nombre, claseBase := "") {
        i := this._Buscar(nombre, claseBase)
        return i ? this._id[i] : ""
    }

    _Buscar(nombre, claseBase := "") {
        if !this.Load()
            return 0
        clave := TreeMap._Clave(nombre)
        if (clave = "" || !this._porNombre.Has(clave))
            return 0
        ini := this._IniIdx(claseBase)
        mejor := 0, mejorP := 99, mejorD := 0
        for i in this._porNombre[clave] {
            tp := this._tipo[i]
            p := (tp == "N" || tp == "K") ? 0 : (tp == "J") ? 1 : (tp == "I") ? 3 : 2
            dist := ini ? (this._x[i] - this._x[ini]) ** 2 + (this._y[i] - this._y[ini]) ** 2 : 0
            if (p < mejorP || (p = mejorP && dist < mejorD))
                mejor := i, mejorP := p, mejorD := dist
        }
        return mejor
    }

    Inicio(claseBase) {
        i := this._IniIdx(claseBase)
        return i ? this._id[i] : ""
    }

    _IniIdx(claseBase) {
        claseBase := Trim(String(claseBase))
        if (claseBase = "" || !this.Load())
            return 0
        return this._inicios.Has(claseBase) ? this._inicios[claseBase] : 0
    }

    Node(id) {
        if !this.Load() || !this._idx.Has(String(id))
            return ""
        i := this._idx[String(id)]
        return Map("n", this._n[i], "x", this._x[i], "y", this._y[i], "t", this._tipo[i])
    }

    Path(desdeId, hastaId) {
        if !this.Load() || !this._idx.Has(String(desdeId)) || !this._idx.Has(String(hastaId))
            return []
        r := []
        for i in this._Bfs(this._idx[String(desdeId)], this._idx[String(hastaId)])
            r.Push(this._id[i])
        return r
    }

    ; camino en índices (incluye los dos extremos) o []
    _Bfs(a, b) {
        if (a = b)
            return [a]
        previo := Map(), previo[a] := 0
        cola := [a], k := 1
        while (k <= cola.Length) {
            u := cola[k++]
            for v in this._c[u] {
                if previo.Has(v)
                    continue
                previo[v] := u
                if (v = b) {
                    r := [b], p := u
                    while p {
                        r.InsertAt(1, p)
                        p := previo[p]
                    }
                    return r
                }
                cola.Push(v)
            }
        }
        return []
    }

    ; ---------------------------------------------------------------- dibujo
    RenderBitmap(nombre, claseBase, w, h, escala := 1.0, nota := "") {
        this.lastInfo := ""
        t0 := TreeMap._Ms()
        w := Max(80, Round(w)), h := Max(80, Round(h))
        ke := (IsNumber(escala) && escala > 0) ? escala + 0 : 1.0
        if !this.Load()
            return 0
        ti := this._Buscar(nombre, claseBase)
        if !ti {
            this.error := I18n.T("treemap.err.noNodo", nombre)
            return 0
        }
        si := this._IniIdx(claseBase)
        camino := si ? this._Bfs(si, ti) : []

        ; zonas: cabecera (nombre), mapa, pie (versión del árbol)
        cabH := Round(28 * ke), linH := Round(20 * ke), pieH := nota != "" ? 2 * linH - Round(4 * ke) : linH   ; 2ª línea para la nota
        mx0 := 1, my0 := cabH, mw := w - 2, mh := h - cabH - pieH
        cx := mx0 + mw / 2, cy := my0 + mh / 2
        lado := Min(mw, mh)
        margen := 16 * ke

        ; encuadre: centrado en el objetivo; zoom que deje ver el inicio (y el camino) si cabe razonablemente
        tx := this._x[ti], ty := this._y[ti]
        zMax := lado / 2400                 ; como mucho ~2400 unidades de árbol en el lado corto
        zMin := lado / 7000                 ; más lejos de ~7000 unidades ya no se distingue el nodo:
        zLocal := lado / 4000               ; entonces zoom local alrededor del objetivo + flecha al inicio
        flecha := false
        if si {
            dx := 1, dy := 1
            for i in (camino.Length ? camino : [si]) {
                dx := Max(dx, Abs(this._x[i] - tx)), dy := Max(dy, Abs(this._y[i] - ty))
            }
            z := Min((mw / 2 - margen) / dx, (mh / 2 - margen) / dy, zMax)
            if (z < zMin)
                z := zLocal, flecha := true
        } else
            z := zLocal

        ; DIB de arriba abajo + Bitmap de GDI+ sobre sus bits (PARGB: queda premultiplicado)
        TreeMap._GdipIniciar()
        bi := Buffer(40, 0)
        NumPut("UInt", 40, "Int", w, "Int", -h, "UShort", 1, "UShort", 32, "UInt", 0, bi)
        bits := 0
        hbm := DllCall("gdi32\CreateDIBSection", "Ptr", 0, "Ptr", bi, "UInt", 0, "Ptr*", &bits, "Ptr", 0, "UInt", 0, "Ptr")
        if !hbm || !bits {
            this.error := "CreateDIBSection"
            return 0
        }
        bmp := 0, g := 0
        DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", w, "Int", h, "Int", w * 4, "Int", 0xE200B, "Ptr", bits, "Ptr*", &bmp)
        if bmp
            DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &g)
        if !g {
            if bmp
                DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
            DllCall("gdi32\DeleteObject", "Ptr", hbm)
            this.error := "GDI+"
            return 0
        }
        res := []                                       ; [función de borrado, puntero]
        Pen(argb, ancho) {
            hPen := 0
            DllCall("gdiplus\GdipCreatePen1", "UInt", argb, "Float", ancho, "Int", 2, "Ptr*", &hPen)
            DllCall("gdiplus\GdipSetPenStartCap", "Ptr", hPen, "Int", 2)
            DllCall("gdiplus\GdipSetPenEndCap", "Ptr", hPen, "Int", 2)
            res.Push(["GdipDeletePen", hPen])
            return hPen
        }
        Brocha(argb) {
            hBr := 0
            DllCall("gdiplus\GdipCreateSolidFill", "UInt", argb, "Ptr*", &hBr)
            res.Push(["GdipDeleteBrush", hBr])
            return hBr
        }
        Fuente(familia, pt, estilo := 0) {
            fam := 0, f := 0
            if DllCall("gdiplus\GdipCreateFontFamilyFromName", "WStr", familia, "Ptr", 0, "Ptr*", &fam) || !fam {
                DllCall("gdiplus\GdipCreateFontFamilyFromName", "WStr", "Segoe UI", "Ptr", 0, "Ptr*", &fam)
                if (familia != "Segoe UI")
                    estilo |= 1                         ; sin "Semibold": negrita
            }
            DllCall("gdiplus\GdipCreateFont", "Ptr", fam, "Float", pt * 96 / 72 * ke, "Int", estilo, "Int", 2, "Ptr*", &f)
            res.Push(["GdipDeleteFontFamily", fam]), res.Push(["GdipDeleteFont", f])
            return f
        }
        Formato(alinH) {
            fm := 0
            DllCall("gdiplus\GdipCreateStringFormat", "Int", 0x1000, "UShort", 0, "Ptr*", &fm)   ; NoWrap
            DllCall("gdiplus\GdipSetStringFormatAlign", "Ptr", fm, "Int", alinH)
            DllCall("gdiplus\GdipSetStringFormatLineAlign", "Ptr", fm, "Int", 1)
            DllCall("gdiplus\GdipSetStringFormatTrimming", "Ptr", fm, "Int", 3)                  ; "…"
            res.Push(["GdipDeleteStringFormat", fm])
            return fm
        }
        Texto(txt, f, fm, brocha, rx, ry, rw, rh, fondo := 0) {
            rc := Buffer(16)
            NumPut("Float", rx, "Float", ry, "Float", rw, "Float", rh, rc)
            if fondo {                                  ; caja oscura detrás (para que se lea sobre las líneas)
                bb := Buffer(16, 0)
                DllCall("gdiplus\GdipMeasureString", "Ptr", g, "WStr", txt, "Int", -1, "Ptr", f, "Ptr", rc, "Ptr", fm
                    , "Ptr", bb, "Int*", 0, "Int*", 0)
                DllCall("gdiplus\GdipFillRectangle", "Ptr", g, "Ptr", fondo, "Float", NumGet(bb, 0, "Float") - 2
                    , "Float", NumGet(bb, 4, "Float"), "Float", NumGet(bb, 8, "Float") + 4, "Float", NumGet(bb, 12, "Float"))
            }
            DllCall("gdiplus\GdipDrawString", "Ptr", g, "WStr", txt, "Int", -1, "Ptr", f, "Ptr", rc, "Ptr", fm, "Ptr", brocha)
        }
        Circulo(brocha, px, py, r) => DllCall("gdiplus\GdipFillEllipse", "Ptr", g, "Ptr", brocha, "Float", px - r, "Float", py - r, "Float", 2 * r, "Float", 2 * r)
        Anillo(pluma, px, py, r) => DllCall("gdiplus\GdipDrawEllipse", "Ptr", g, "Ptr", pluma, "Float", px - r, "Float", py - r, "Float", 2 * r, "Float", 2 * r)
        Poligono(brocha, pts*) {
            pf := Buffer(pts.Length * 4)
            for kp, vp in pts
                NumPut("Float", vp, pf, (kp - 1) * 4)
            DllCall("gdiplus\GdipFillPolygon", "Ptr", g, "Ptr", brocha, "Ptr", pf, "Int", pts.Length // 2, "Int", 0)
        }

        try {
            DllCall("gdiplus\GdipSetTextRenderingHint", "Ptr", g, "Int", 4)        ; AntiAlias
            DllCall("gdiplus\GdipGraphicsClear", "Ptr", g, "UInt", TreeMap.C_FONDO)
            ; borde de 1 px nítido
            DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", g, "Int", 3)
            pBorde := Pen(TreeMap.C_BORDE, 1)
            DllCall("gdiplus\GdipDrawRectangle", "Ptr", g, "Ptr", pBorde, "Float", 0, "Float", 0, "Float", w - 1, "Float", h - 1)
            DllCall("gdiplus\GdipDrawLine", "Ptr", g, "Ptr", pBorde, "Float", 8 * ke, "Float", my0 - 1, "Float", w - 8 * ke, "Float", my0 - 1)
            DllCall("gdiplus\GdipDrawLine", "Ptr", g, "Ptr", pBorde, "Float", 8 * ke, "Float", my0 + mh, "Float", w - 8 * ke, "Float", my0 + mh)
            DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", g, "Int", 4)            ; AntiAlias
            DllCall("gdiplus\GdipSetClipRect", "Ptr", g, "Float", mx0, "Float", my0, "Float", mw, "Float", mh, "Int", 0)

            ; parte visible del árbol (con un poco de margen para las aristas que entran)
            ext := 20 * ke / z
            vx0 := tx - (mw / 2) / z - ext, vx1 := tx + (mw / 2) / z + ext
            vy0 := ty - (mh / 2) / z - ext, vy1 := ty + (mh / 2) / z + ext
            xs := this._x, ys := this._y, tipos := this._tipo
            vis := [], esVis := Map()
            loop xs.Length {
                if (xs[A_Index] >= vx0 && xs[A_Index] <= vx1 && ys[A_Index] >= vy0 && ys[A_Index] <= vy1)
                    vis.Push(A_Index), esVis[A_Index] := true
            }
            ; aristas tenues (cada una una vez)
            pArista := Pen(TreeMap.C_ARISTA, Max(1, 1 * ke))
            for i in vis {
                px := cx + (xs[i] - tx) * z, py := cy + (ys[i] - ty) * z
                for j in this._c[i]
                    if (j > i || !esVis.Has(j))
                        DllCall("gdiplus\GdipDrawLine", "Ptr", g, "Ptr", pArista, "Float", px, "Float", py
                            , "Float", cx + (xs[j] - tx) * z, "Float", cy + (ys[j] - ty) * z)
            }
            ; nodos
            ; con poco zoom (mucho árbol a la vista) los puntos se encogen para que no se emborrone
            kn := ke * Max(0.5, Min(1, z / 0.06))
            bNodo := Brocha(TreeMap.C_NODO), pNodo := Pen(TreeMap.C_NODO, 1.2 * ke)
            for i in vis {
                px := cx + (xs[i] - tx) * z, py := cy + (ys[i] - ty) * z
                switch tipos[i], true {
                    case "N": Circulo(bNodo, px, py, 3 * kn)
                    case "K": Circulo(bNodo, px, py, 4 * kn)
                    case "J":
                        r := 3.5 * kn
                        Poligono(bNodo, px, py - r, px + r, py, px, py + r, px - r, py)
                    case "I": Anillo(pNodo, px, py, 4 * kn)
                    default: Circulo(bNodo, px, py, Max(0.8 * ke, 1.5 * kn))
                }
            }
            ; camino resaltado
            if (camino.Length > 1) {
                pOro := Pen(TreeMap.C_ORO, 2 * ke), bOro := Brocha(TreeMap.C_ORO)
                loop camino.Length - 1 {
                    a := camino[A_Index], b := camino[A_Index + 1]
                    DllCall("gdiplus\GdipDrawLine", "Ptr", g, "Ptr", pOro
                        , "Float", cx + (xs[a] - tx) * z, "Float", cy + (ys[a] - ty) * z
                        , "Float", cx + (xs[b] - tx) * z, "Float", cy + (ys[b] - ty) * z)
                }
                for i in camino {
                    tp := tipos[i]
                    Circulo(bOro, cx + (xs[i] - tx) * z, cy + (ys[i] - ty) * z, (tp == "N" || tp == "K") ? 3 * ke : 2.2 * ke)
                }
            }
            ; inicio de la clase
            fPeq := Fuente("Segoe UI", 8), bIni := Brocha(TreeMap.C_INICIO), bCaja := Brocha(0xD8101012)
            sx := "", sy := ""
            if si {
                sx := cx + (xs[si] - tx) * z, sy := cy + (ys[si] - ty) * z
                if !flecha {
                    pIni := Pen(TreeMap.C_INICIO, 1.6 * ke)
                    Anillo(pIni, sx, sy, 6 * ke)
                    Circulo(bIni, sx, sy, 2.6 * ke)
                    fmIni := Formato(sx > cx ? 2 : 0)
                    ew := 110 * ke, eh := 16 * ke
                    ex := sx > cx ? sx - 9 * ke - ew : sx + 9 * ke
                    Texto(claseBase, fPeq, fmIni, bIni, ex, sy - eh / 2, ew, eh, bCaja)
                } else {
                    ; flecha en el borde del mapa apuntando hacia el inicio
                    ux := xs[si] - tx, uy := ys[si] - ty, n := Sqrt(ux * ux + uy * uy)
                    ux /= n, uy /= n
                    borde := 14 * ke
                    d := Min(Abs(ux) > 0.001 ? (mw / 2 - borde) / Abs(ux) : 1e9, Abs(uy) > 0.001 ? (mh / 2 - borde) / Abs(uy) : 1e9)
                    fx := cx + ux * d, fy := cy + uy * d
                    lg := 12 * ke, an := 5 * ke, cola := 26 * ke
                    DllCall("gdiplus\GdipDrawLine", "Ptr", g, "Ptr", Pen(TreeMap.C_INICIO, 2 * ke)
                        , "Float", fx - ux * cola, "Float", fy - uy * cola, "Float", fx - ux * lg * 0.8, "Float", fy - uy * lg * 0.8)
                    Poligono(bIni, fx, fy, fx - ux * lg - uy * an, fy - uy * lg + ux * an, fx - ux * lg + uy * an, fy - uy * lg - ux * an)
                    ew := 120 * ke, eh := 16 * ke
                    ex := fx - ux * (cola + 4 * ke) - (ux > 0.3 ? ew : ux < -0.3 ? 0 : ew / 2)
                    ey := fy - uy * (cola + 4 * ke) - (uy > 0.3 ? eh : uy < -0.3 ? 0 : eh / 2)
                    ex := Max(mx0 + 2, Min(mx0 + mw - ew - 2, ex)), ey := Max(my0 + 2, Min(my0 + mh - eh - 2, ey))
                    Texto(I18n.T("treemap.inicio", claseBase), fPeq, Formato(ux > 0.3 ? 2 : ux < -0.3 ? 0 : 1), bIni, ex, ey, ew, eh, bCaja)
                    sx := fx, sy := fy
                }
            }
            ; objetivo: halo + círculo dorado
            Circulo(Brocha(TreeMap.C_HALO2), cx, cy, 14 * ke)
            Circulo(Brocha(TreeMap.C_HALO), cx, cy, 10 * ke)
            Anillo(Pen(TreeMap.C_ORO, 2 * ke), cx, cy, 7 * ke)
            Circulo(Brocha(TreeMap.C_ORO), cx, cy, 3.5 * ke)

            ; textos
            DllCall("gdiplus\GdipResetClip", "Ptr", g)
            pad := 10 * ke
            Texto(this._n[ti], Fuente("Segoe UI Semibold", 12), Formato(1), Brocha(TreeMap.C_TITULO), pad, 0, w - 2 * pad, cabH)
            bPie := Brocha(TreeMap.C_PIE)
            Texto(I18n.T("treemap.pie", this.juego != "" ? this.juego : "?"), fPeq, Formato(0), bPie, pad, my0 + mh, w / 2, linH)
            if (nota != "")
                Texto(nota, fPeq, Formato(0), Brocha(TreeMap.C_TITULO), pad, my0 + mh + linH - Round(6 * ke), w - 2 * pad, linH)
            der := !si ? "" : camino.Length ? I18n.T("treemap.puntos", camino.Length - 1) : I18n.T("treemap.sinCamino")
            if (der != "")
                Texto(der, fPeq, Formato(2), bPie, w / 2, my0 + mh, w / 2 - pad, linH)
            DllCall("gdiplus\GdipFlush", "Ptr", g, "Int", 1)
        } finally {
            loop res.Length {
                it := res[res.Length - A_Index + 1]
                if it[2]
                    DllCall("gdiplus\" it[1], "Ptr", it[2])
            }
            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", g)
            DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
        }
        this.lastInfo := {tx: Round(cx), ty: Round(cy), sx: sx, sy: sy, flecha: flecha, zoom: z
            , camino: camino.Length, nodos: vis.Length, id: this._id[ti], w: w, h: h, ms: Round(TreeMap._Ms() - t0, 1)}
        return hbm
    }

    ; ---------------------------------------------------------------- GDI / GDI+
    static _Ms() {
        static f := 0
        if !f
            DllCall("QueryPerformanceFrequency", "Int64*", &f)
        c := 0
        DllCall("QueryPerformanceCounter", "Int64*", &c)
        return c * 1000 / f
    }

    static FreeBitmap(hbm) {
        if hbm
            DllCall("gdi32\DeleteObject", "Ptr", hbm)
    }

    static _GdipIniciar() {
        if TreeMap._gdipToken
            return
        if !TreeMap._gdipModulo
            TreeMap._gdipModulo := DllCall("kernel32\LoadLibrary", "Str", "gdiplus", "Ptr")
        si := Buffer(24, 0)                              ; GdiplusStartupInput (x64)
        NumPut("UInt", 1, si)
        tok := 0
        DllCall("gdiplus\GdiplusStartup", "UPtr*", &tok, "Ptr", si, "Ptr", 0)
        TreeMap._gdipToken := tok
        if !TreeMap._onExit {
            TreeMap._onExit := ObjBindMethod(TreeMap, "Shutdown")
            OnExit(TreeMap._onExit)
        }
    }

    static Shutdown(*) {
        if TreeMap._gdipToken
            DllCall("gdiplus\GdiplusShutdown", "UPtr", TreeMap._gdipToken)
        TreeMap._gdipToken := 0
    }
}
