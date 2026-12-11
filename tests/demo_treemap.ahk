#Requires AutoHotkey v2.0
#Include ..\lib\TreeMapPopup.ahk
; Demo/prueba de TreeMap + TreeMapPopup (minimapa del árbol de pasivas) con tests\fixtures\arbol_mini.json.
; Si existe data\arbol_pasivas.json (el real), prueba también Find("Flow Like Water") y un dibujo con él.
;   tests\ejecutar_pruebas.ps1 -Solo demo_treemap [-Capturas]
; Sin -Capturas (AHKCAP_DIR sin definir) solo comprueba. Con -Capturas guarda además los dibujos tal cual
; (con su alfa) en tests\capturas\demo_treemap\render_*.png.

Out(s) => FileAppend(s "`n", "*", "UTF-8")

Snap(nombre, ms := 500) {
    Sleep(ms)
    dir := EnvGet("AHKCAP_DIR")
    if !DirExist(dir)
        return
    FileAppend("", dir "\req_" nombre)
    t0 := A_TickCount
    while (!FileExist(dir "\done_" nombre) && A_TickCount - t0 < 8000)
        Sleep(100)
    Out("captura " nombre (FileExist(dir "\done_" nombre) ? " ok" : " SIN RESPUESTA"))
}

fallos := 0
Check(nombre, ok, detalle := "") {
    global fallos
    Out((ok ? "PASS " : "FAIL ") nombre (!ok && detalle != "" ? "  -> " detalle : ""))
    if !ok
        fallos++
}

; {w, h, bpp, bits} de un HBITMAP DIB (DIBSECTION: BITMAP de 32 bytes en x64, bmBits en +24)
InfoDib(hbm) {
    bm := Buffer(32, 0)
    if !DllCall("gdi32\GetObjectW", "Ptr", hbm, "Int", 32, "Ptr", bm)
        return {w: 0, h: 0, bpp: 0, bits: 0}
    return {w: NumGet(bm, 4, "Int"), h: NumGet(bm, 8, "Int"), bpp: NumGet(bm, 18, "UShort"), bits: NumGet(bm, 24, "Ptr")}
}
; píxel (x, y) → {a, r, g, b} (premultiplicado, tal como lo verá UpdateLayeredWindow)
Pixel(hbm, x, y) {
    i := InfoDib(hbm)
    v := NumGet(i.bits, (y * i.w + x) * 4, "UInt")
    return {a: v >> 24, r: (v >> 16) & 0xFF, g: (v >> 8) & 0xFF, b: v & 0xFF}
}
Cerca(p, r, g, b, tol := 24) => Abs(p.r - r) <= tol && Abs(p.g - g) <= tol && Abs(p.b - b) <= tol
PixStr(p) => Format("a{:02X} r{:02X} g{:02X} b{:02X}", p.a, p.r, p.g, p.b)

; Guarda el HBITMAP (PARGB) como PNG si se piden capturas
GuardarPng(hbm, nombre) {
    if !DirExist(EnvGet("AHKCAP_DIR"))
        return
    dir := A_ScriptDir "\capturas\demo_treemap"
    DirCreate(dir)
    i := InfoDib(hbm)
    bmp := 0
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", i.w, "Int", i.h, "Int", i.w * 4, "Int", 0xE200B, "Ptr", i.bits, "Ptr*", &bmp)
    clsid := Buffer(16)
    DllCall("ole32\CLSIDFromString", "WStr", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "Ptr", clsid)
    r := DllCall("gdiplus\GdipSaveImageToFile", "Ptr", bmp, "WStr", dir "\" nombre ".png", "Ptr", clsid, "Ptr", 0)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
    Out("png " nombre (r = 0 ? " ok" : " ERROR " r))
}

ExStyle(hwnd) => WinGetExStyle("ahk_id " hwnd)

fixture := A_ScriptDir "\fixtures\arbol_mini.json"
real := A_ScriptDir "\..\data\arbol_pasivas.json"

; ------------------------------------------------------------------ carga
mapa := TreeMap(fixture)
Check("sin cargar al crear (perezoso)", !mapa.loaded)
Check("Load() con el fixture", mapa.Load(), mapa.error)
Check("loaded", mapa.loaded)
Check("50 nodos", mapa.Count = 50, mapa.Count)
Check("juego", mapa.juego = "0.5.0-prueba", mapa.juego)
Out("carga del fixture: " mapa.loadMs " ms")
Check("Load() otra vez no relee", mapa.Load() && mapa.loadMs >= 0)

malo := TreeMap(A_ScriptDir "\fixtures\no_existe_arbol.json")
Check("Load() de un archivo que no existe → false", !malo.Load())
Check("  con error", InStr(malo.error, "no_existe_arbol"), malo.error)
otro := TreeMap(A_ScriptDir "\fixtures\Ejemplo_Monk_Invoker.json")
Check("Load() de un JSON que no es un árbol → false", !otro.Load() && otro.error != "", otro.error)

; ------------------------------------------------------------------ Find / Inicio / Node
Check("Find notable", mapa.Find("Prueba Notable Uno") = "1011", mapa.Find("Prueba Notable Uno"))
Check("Find sin mayúsculas (y prefiere N a s)", mapa.Find("PRUEBA NOTABLE UNO") = "1011")
Check("Find con espacios", mapa.Find("  prueba notable dos ") = "1023")
Check("Find keystone", mapa.Find("piedra angular de prueba") = "1015")
Check("Find inexistente", mapa.Find("Flow Like Nothing") = "")
Check("Find vacío", mapa.Find("") = "")
Check("Inicio(Monk)", mapa.Inicio("Monk") = "1001")
Check("Inicio(shadow) sin mayúsculas", mapa.Inicio("shadow") = "1002")
Check("Inicio(Witch) no está", mapa.Inicio("Witch") = "")
Check("Inicio('')", mapa.Inicio("") = "")
nd := mapa.Node("1047")
Check("Node(1047)", nd is Map && nd["n"] = "Flujo De Prueba" && nd["t"] == "N" && nd["x"] = 11500 && nd["y"] = -9500)

; ------------------------------------------------------------------ Path
p := mapa.Path("1001", "1011")
Check("Path Monk → Notable Uno: 5 nodos", p.Length = 5, p.Length)
Check("  empieza en el inicio", p.Length && p[1] = "1001")
Check("  acaba en el notable", p.Length && p[p.Length] = "1011")
p := mapa.Path("1002", "1023")
Check("Path Shadow → Notable Dos: 6 nodos", p.Length = 6, p.Length)
p := mapa.Path("1001", "1047")
Check("Path Monk → Flujo De Prueba: 27 nodos", p.Length = 27, p.Length)
Check("Path sin camino (isla) → []", mapa.Path("1001", "1050").Length = 0)
Check("Path id inexistente → []", mapa.Path("1001", "999999").Length = 0)
p := mapa.Path("1001", "1001")
Check("Path a sí mismo → [id]", p.Length = 1 && p[1] = "1001")
t0 := TreeMap._Ms()
loop 50
    mapa.Path("1002", "1047")
Out("Path (33 nodos) x50: " Round(TreeMap._Ms() - t0, 1) " ms")

; ------------------------------------------------------------------ RenderBitmap
hbm := mapa.RenderBitmap("Prueba Notable Uno", "Monk", 300, 300)
inf := mapa.lastInfo
Check("RenderBitmap devuelve bitmap", hbm != 0, mapa.error)
if hbm {
    di := InfoDib(hbm)
    Check("  300x300 de 32 bpp", di.w = 300 && di.h = 300 && di.bpp = 32, di.w "x" di.h " " di.bpp)
    Out("  render: " inf.ms " ms, zoom " Round(inf.zoom, 4) ", nodos " inf.nodos ", objetivo " inf.tx "," inf.ty ", inicio " inf.sx "," inf.sy)
    px := Pixel(hbm, inf.tx, inf.ty)
    Check("  el objetivo es dorado", px.a = 255 && Cerca(px, 0xE0, 0xB5, 0x6A), PixStr(px))
    px := Pixel(hbm, 4, 4)
    Check("  el fondo es oscuro y casi opaco", px.a >= 0xE0 && px.r < 0x20 && px.g < 0x20 && px.b < 0x20, PixStr(px))
    px := Pixel(hbm, 0, 150)
    Check("  borde gris", Cerca(px, 0x2C, 0x2C, 0x30, 6), PixStr(px))
    Check("  se ve el inicio (sin flecha)", !inf.flecha && inf.sx != "" && inf.sx > 0 && inf.sx < 300 && inf.sy > 28 && inf.sy < 280)
    Check("  camino de 5", inf.camino = 5)
    px := Pixel(hbm, Round(inf.sx), Round(inf.sy))
    Check("  el inicio está marcado", Cerca(px, 0x8F, 0xC4, 0xD9, 40), PixStr(px))
    ; un punto del camino a medio trazo entre objetivo e inicio
    mx := Round((inf.tx + inf.sx) / 2), my := Round((inf.ty + inf.sy) / 2)
    hay := false
    loop 5 {
        dy := A_Index - 3
        loop 5 {
            q := Pixel(hbm, mx + A_Index - 3, my + dy)
            if Cerca(q, 0xE0, 0xB5, 0x6A, 50)
                hay := true
        }
    }
    Check("  línea dorada del camino", hay)
    GuardarPng(hbm, "render_1_notable_monk")
    TreeMap.FreeBitmap(hbm)
}

hbm := mapa.RenderBitmap("Flujo De Prueba", "Monk", 300, 300)
inf := mapa.lastInfo
Check("Render lejano: bitmap", hbm != 0, mapa.error)
if hbm {
    Check("  zoom local con flecha hacia el inicio", inf.flecha, "zoom " inf.zoom)
    Check("  la flecha queda dentro", inf.sx >= 0 && inf.sx < 300 && inf.sy >= 28 && inf.sy < 280, inf.sx "," inf.sy)
    px := Pixel(hbm, inf.tx, inf.ty)
    Check("  objetivo dorado", Cerca(px, 0xE0, 0xB5, 0x6A), PixStr(px))
    GuardarPng(hbm, "render_2_lejano_flecha")
    TreeMap.FreeBitmap(hbm)
}

hbm := mapa.RenderBitmap("Piedra Angular De Prueba", "", 260, 200)
inf := mapa.lastInfo
Check("Render sin clase", hbm != 0 && inf.sx = "" && inf.camino = 0 && InfoDib(hbm).w = 260 && InfoDib(hbm).h = 200)
GuardarPng(hbm, "render_3_sin_clase")
TreeMap.FreeBitmap(hbm)

hbm := mapa.RenderBitmap("Notable Aislado", "Shadow", 300, 300)
Check("Render sin camino (isla) sigue dibujando", hbm != 0 && mapa.lastInfo.camino = 0)
TreeMap.FreeBitmap(hbm)

hbm := mapa.RenderBitmap("Prueba Notable Dos", "Shadow", 450, 450, 1.5)
Check("Render a escala 1.5 → 450x450", hbm != 0 && InfoDib(hbm).w = 450 && InfoDib(hbm).h = 450)
GuardarPng(hbm, "render_4_escala15")
TreeMap.FreeBitmap(hbm)

Check("Render de un nombre que no existe → 0", mapa.RenderBitmap("No Existe", "Monk", 300, 300) = 0)
Check("  con error", InStr(mapa.error, "No Existe"), mapa.error)

t0 := TreeMap._Ms()
loop 10 {
    hbm := mapa.RenderBitmap("Prueba Notable Uno", "Monk", 300, 300)
    TreeMap.FreeBitmap(hbm)
}
Out("render fixture x10: " Round(TreeMap._Ms() - t0, 1) " ms")

; ------------------------------------------------------------------ popup
foco := Gui("+AlwaysOnTop", "demo_treemap foco")
foco.Add("Text", "w220", "ventana con el foco")
foco.Show("x40 y40 w240 h60")
WinActivate("ahk_id " foco.Hwnd)
Sleep(200)

pop := TreeMapPopup(fixture)
Check("popup comparte el TreeMap por ruta", pop.mapa == TreeMapPopup(fixture).mapa)
antes := WinExist("A")
x0 := A_ScreenWidth // 2 - 150, y0 := A_ScreenHeight // 2 - 150
Check("Show()", pop.Show("Prueba Notable Uno", "Monk", x0, y0), pop.error)
Sleep(250)
Check("no roba el foco", WinExist("A") = antes, Format("antes {:X} después {:X}", antes, WinExist("A")))
Check("IsVisible", pop.IsVisible() && DllCall("IsWindowVisible", "Ptr", pop.Hwnd))
es := ExStyle(pop.Hwnd)
Check("estilos: layered + noactivate + topmost + click-through", (es & 0x80000) && (es & 0x08000000) && (es & 0x8) && (es & 0x20), Format("{:X}", es))
WinGetPos(&wx, &wy, &ww, &wh, "ahk_id " pop.Hwnd)
Out("popup: x" wx " y" wy " w" ww " h" wh)
Check("posición y tamaño", wx = x0 && wy = y0 && ww = 300 && wh = 300, wx "," wy " " ww "x" wh)
Snap("treemap_1")

Check("Toggle mismo nombre → oculta", !pop.Toggle("prueba notable uno", "Monk", x0, y0) && !pop.IsVisible())
Check("  ventana oculta", !DllCall("IsWindowVisible", "Ptr", pop.Hwnd))
Check("Toggle otra vez → muestra", pop.Toggle("Prueba Notable Uno", "Monk", x0, y0) && pop.IsVisible())
Check("Toggle con otro nombre → cambia", pop.Toggle("Flujo De Prueba", "Monk", x0, y0) && pop.IsVisible() && pop.nombre = "Flujo De Prueba")
Check("  sigue sin robar el foco", WinExist("A") = antes)
Snap("treemap_2_flecha")
Check("Show de un nombre inexistente → false", !pop.Show("No Existe", "Monk", x0, y0) && pop.error != "")

; recolocar dentro del monitor
m := TreeMapPopup._Monitor(x0, y0)
pop.Show("Prueba Notable Dos", "Shadow", m.r - 50, m.b - 20, 300, 300, 1.25)
WinGetPos(&wx, &wy, &ww, &wh, "ahk_id " pop.Hwnd)
Check("se recoloca dentro del monitor (y escala 1.25)", ww = 375 && wh = 375 && wx + ww <= m.r && wy + wh <= m.b && wx >= m.l && wy >= m.t, wx "," wy " " ww "x" wh)
pop.Hide()
Check("Hide", !pop.IsVisible() && !DllCall("IsWindowVisible", "Ptr", pop.Hwnd))

; interactiva: sin click-through, se cierra con un clic
pop2 := TreeMapPopup(fixture, true)
pop2.Show("Prueba Notable Uno", "Monk", x0, y0)
Sleep(150)
Check("interactiva: sin click-through", !(ExStyle(pop2.Hwnd) & 0x20) && pop2.IsVisible())
Check("  no roba el foco", WinExist("A") = antes)
SendMessage(0x201, 1, (150 << 16) | 150, , "ahk_id " pop2.Hwnd)
Sleep(50)
Check("  clic → se cierra", !pop2.IsVisible())
pop2.Destroy()
pop.Destroy()

; ------------------------------------------------------------------ árbol real (si ya existe)
if FileExist(real) {
    mr := TreeMap(real)
    ok := mr.Load()
    Check("árbol real: Load()", ok, mr.error)
    if ok {
        Out("árbol real: " mr.Count " nodos, juego " mr.juego ", carga " mr.loadMs " ms")
        id := mr.Find("Flow Like Water")
        Check("árbol real: Find('Flow Like Water')", id != "")
        clase := ""
        for c in ["Monk", "Shadow", "Ranger", "Warrior"]
            if (mr.Inicio(c) != "") {
                clase := c
                break
            }
        Check("árbol real: hay inicios de clase", clase != "")
        if id != "" {
            t0 := TreeMap._Ms()
            np := mr.Path(mr.Inicio(clase), id).Length
            Out("  Flow Like Water = " id ", camino desde " clase ": " np " nodos (" Round(TreeMap._Ms() - t0, 1) " ms)")
            ; el peor caso: todo el árbol visible (render a escala muy pequeña con zoom mínimo)
            lejos := "", dmax := 0
            for c in ["Monk", "Shadow", "Ranger", "Warrior", "Witch", "Sorceress", "Mercenary", "Huntress", "Druid"] {
                ini := mr.Inicio(c)
                if (ini = "")
                    continue
                n0 := mr.Node(ini), n1 := mr.Node(id)
                dd := (n0["x"] - n1["x"]) ** 2 + (n0["y"] - n1["y"]) ** 2
                if (dd > dmax)
                    dmax := dd, lejos := c
            }
            hbm := mr.RenderBitmap("Flow Like Water", lejos, 300, 300)
            inf := mr.lastInfo
            Out("  render real desde la clase más lejana (" lejos "): " inf.ms " ms, nodos visibles " inf.nodos ", flecha " inf.flecha ", camino " inf.camino)
            GuardarPng(hbm, "render_real_lejano_" lejos)
            TreeMap.FreeBitmap(hbm)
            ; build de Shadow con personaje de otra clase: camino desde Shadow y nota en la 2.ª línea del pie
            hbm := mr.RenderBitmap("Essence of the Storm", "Shadow", 300, 300, 1.0, I18n.T("treemap.otraClase", "Shadow", "Warrior"))
            Check("árbol real: render con nota de otra clase", hbm != 0, mr.error)
            Check("árbol real: Essence of the Storm cerca de Shadow (sin flecha)", hbm && !mr.lastInfo.flecha, mr.lastInfo.camino)
            GuardarPng(hbm, "render_real_nota_otra_clase")
            TreeMap.FreeBitmap(hbm)
            hbm := mr.RenderBitmap("Flow Like Water", clase, 300, 300)
            Check("árbol real: render", hbm != 0, mr.error)
            if hbm {
                inf := mr.lastInfo
                Out("  render real: " inf.ms " ms, nodos visibles " inf.nodos ", flecha " inf.flecha ", zoom " Round(inf.zoom, 4))
                px := Pixel(hbm, inf.tx, inf.ty)
                Check("árbol real: objetivo dorado", Cerca(px, 0xE0, 0xB5, 0x6A), PixStr(px))
                GuardarPng(hbm, "render_real_flow_like_water")
                TreeMap.FreeBitmap(hbm)
            }
            pr := TreeMapPopup(real)
            pr.Show("Flow Like Water", clase, x0, y0)
            Check("árbol real: popup sin robar el foco", WinExist("A") = antes)
            Snap("treemap_real")
            pr.Destroy()
        }
    }
} else
    Out("INFO no existe data\arbol_pasivas.json: se omiten las pruebas con el árbol real")

foco.Destroy()
Out(fallos ? "FALLOS: " fallos : "ALL OK")
ExitApp(fallos ? 1 : 0)
