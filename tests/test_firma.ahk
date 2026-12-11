#Requires AutoHotkey v2.0
#Include ..\lib\FirmaRelease.ahk
; Test de FirmaRelease.ahk (firma de SHA256SUMS.txt) — imprime PASS/FAIL por stdout.
; Uso: tests\ejecutar_pruebas.ps1 -Solo test_firma
;
; Firma con tools\firmar_release.ps1 (el mismo que usa compilar.bat) y las claves SOLO DE PRUEBA de
; tests\fixtures\firma_prueba\ (no son la clave real de las releases; esa no está nunca en el repo).

global gPass := 0, gFail := 0
NOCORRESP := "no corresponde"

Out(s) {
    FileAppend(s "`n", "*", "UTF-8")
}

Check(nombre, cond, detalle := "") {
    global gPass, gFail
    if cond {
        gPass += 1
        Out("PASS " nombre)
    } else {
        gFail += 1
        Out("FAIL " nombre (detalle != "" ? "`n     " detalle : ""))
    }
}

; Verificar debe devolver exactamente true/false sin lanzar; esperado = true/false
; motivo: si se da, el error tiene que contenerlo (p. ej. NOCORRESP = se ha comprobado la firma de verdad con RSA)
CheckV(nombre, esperado, datos, firma, clave?, motivo := "") {
    try
        r := IsSet(clave) ? FirmaRelease.Verificar(datos, firma, clave) : FirmaRelease.Verificar(datos, firma)
    catch as e {
        Check(nombre, false, "lanzó: " e.Message)
        return
    }
    Check(nombre, r == esperado && (esperado ? FirmaRelease.error = "" : FirmaRelease.error != "")
        && (motivo = "" || InStr(FirmaRelease.error, motivo))
        , "esperado " esperado ", obtenido " r " (error: " FirmaRelease.error ")")
    if !esperado && r == esperado
        Out("     motivo: " FirmaRelease.error)
}

EscribirBytes(ruta, texto) {
    f := FileOpen(ruta, "w", "UTF-8-RAW")   ; sin BOM, tal cual (sin traducir saltos)
    f.Write(texto)
    f.Close()
}

Firmar(archivo, clavePriv, salida) {
    ps := A_ScriptDir "\..\tools\firmar_release.ps1"
    try FileDelete(salida)
    rc := RunWait('powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' ps '" -Archivo "' archivo
        '" -Clave "' clavePriv '" -Salida "' salida '" -SinComprobarRepo', , "Hide")
    return rc = 0 && FileExist(salida)
}

fx := A_ScriptDir "\fixtures\firma_prueba"
privA := fx "\clave_privada_SOLO_PRUEBA.xml", privB := fx "\clave_privada_SOLO_PRUEBA_otra.xml"
pubA := Trim(FileRead(fx "\clave_publica_SOLO_PRUEBA.txt", "UTF-8"), " `t`r`n")
pubB := Trim(FileRead(fx "\clave_publica_SOLO_PRUEBA_otra.txt", "UTF-8"), " `t`r`n")

dir := A_Temp "\hh_test_firma_" A_TickCount
DirCreate(dir)
try {
    textoLF := "3f2a9c0e5b7d4a1f8e6c2b0a9d8f7e6c5b4a3928170605f4e3d2c1b0a9f8e7d6  HoodedHelper_v1.2.zip`n"
    textoCRLF := StrReplace(textoLF, "`n", "`r`n")
    fLF := dir "\SHA256SUMS.txt", fCRLF := dir "\SHA256SUMS_crlf.txt"
    EscribirBytes(fLF, textoLF)
    EscribirBytes(fCRLF, textoCRLF)

    ; --- claves de prueba
    Check("clave de prueba A válida", FirmaRelease.Configurada(pubA), FirmaRelease.error)
    Check("clave de prueba B válida", FirmaRelease.Configurada(pubB), FirmaRelease.error)
    Check("claves A y B distintas", pubA != pubB)

    ; --- firmar con tools\firmar_release.ps1
    sigLF := fLF ".sig", sigCRLF := fCRLF ".sig", sigOtra := dir "\otra.sig"
    Check("firmar_release.ps1 firma (LF)", Firmar(fLF, privA, sigLF))
    Check("firmar_release.ps1 firma (CRLF)", Firmar(fCRLF, privA, sigCRLF))
    Check("firmar_release.ps1 firma con la otra clave", Firmar(fLF, privB, sigOtra))
    txtSig := FileExist(sigLF) ? FileRead(sigLF, "UTF-8") : ""
    Check(".sig: una línea base64 de 512 caracteres (3072 bits)"
        , RegExMatch(txtSig, "^[A-Za-z0-9+/]{510}==$|^[A-Za-z0-9+/]{512}$"), "[" txtSig "]")
    Check("firmar_release.ps1 no toca el archivo firmado", FileRead(fLF, "RAW").Size = StrPut(textoLF, "UTF-8") - 1)
    Check("firmar_release.ps1 falla sin clave privada"
        , RunWait('powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' A_ScriptDir
            '\..\tools\firmar_release.ps1" -Archivo "' fLF '" -Clave "' dir '\no_existe.xml" -Salida "' dir
            '\no.sig" -SinComprobarRepo', , "Hide") != 0 && !FileExist(dir "\no.sig"))

    bLF := FileRead(fLF, "RAW"), bCRLF := FileRead(fCRLF, "RAW")
    sLF := FileExist(sigLF) ? FileRead(sigLF, "UTF-8") : "", sCRLF := FileExist(sigCRLF) ? FileRead(sigCRLF, "UTF-8") : ""
    sOtra := FileExist(sigOtra) ? FileRead(sigOtra, "UTF-8") : ""

    ; --- firma buena
    CheckV("firma buena (Buffer) → true", true, bLF, sLF, pubA)
    CheckV("firma buena (texto) → true", true, textoLF, sLF, pubA)
    CheckV("firma buena CRLF → true", true, bCRLF, sCRLF, pubA)
    CheckV("firma con salto final, espacios y BOM → true", true, bLF, Chr(0xFEFF) " " sLF "`r`n", pubA)
    CheckV("firma partida en varias líneas → true", true, bLF, SubStr(sLF, 1, 64) "`r`n" SubStr(sLF, 65), pubA)

    ; --- se firman los bytes exactos
    CheckV("archivo CRLF con la firma del LF → false", false, bCRLF, sLF, pubA, NOCORRESP)
    CheckV("archivo LF con la firma del CRLF → false", false, bLF, sCRLF, pubA, NOCORRESP)
    CheckV("texto sin salto final → false", false, RTrim(textoLF, "`n"), sLF, pubA, NOCORRESP)
    bBom := Buffer(bLF.Size + 3)
    NumPut("UChar", 0xEF, "UChar", 0xBB, "UChar", 0xBF, bBom)
    DllCall("RtlMoveMemory", "Ptr", bBom.Ptr + 3, "Ptr", bLF, "UPtr", bLF.Size)
    CheckV("archivo con BOM añadido → false", false, bBom, sLF, pubA, NOCORRESP)
    for pos in [0, 10, bLF.Size - 1] {
        bMal := Buffer(bLF.Size)
        DllCall("RtlMoveMemory", "Ptr", bMal, "Ptr", bLF, "UPtr", bLF.Size)
        NumPut("UChar", NumGet(bMal, pos, "UChar") ^ 0x01, bMal, pos)
        CheckV("un byte cambiado (posición " pos ") → false", false, bMal, sLF, pubA, NOCORRESP)
    }
    CheckV("hash del zip cambiado en el texto → false", false, StrReplace(textoLF, "3f2a", "3f2b"), sLF, pubA, NOCORRESP)

    ; --- firma de otra clave
    CheckV("firma de otra clave → false", false, bLF, sOtra, pubA, NOCORRESP)
    CheckV("firma de otra clave con su clave → true", true, bLF, sOtra, pubB)
    CheckV("firma buena con la otra clave pública → false", false, bLF, sLF, pubB, NOCORRESP)

    ; --- firmas corruptas
    c := SubStr(sLF, 100, 1), c2 := (c = "A" ? "B" : "A")
    CheckV("firma con un carácter cambiado → false", false, bLF, SubStr(sLF, 1, 99) c2 SubStr(sLF, 101), pubA, NOCORRESP)
    CheckV("firma vacía → false", false, bLF, "", pubA)
    CheckV("firma solo espacios → false", false, bLF, " `r`n ", pubA)
    CheckV("firma con base64 malo → false", false, bLF, "esto no es base64!!", pubA)
    CheckV("firma con carácter no base64 en medio → false", false, bLF, SubStr(sLF, 1, 50) "*" SubStr(sLF, 52), pubA)
    CheckV("firma recortada → false", false, bLF, SubStr(sLF, 1, StrLen(sLF) - 4), pubA)
    CheckV("firma con bytes de más → false", false, bLF, sLF "AAAA", pubA)
    relleno := ""
    loop 512
        relleno .= "A"
    CheckV("firma de ceros del tamaño correcto → false", false, bLF, relleno, pubA, NOCORRESP)
    CheckV("firma que no es texto (Map) → false", false, bLF, Map(), pubA)
    CheckV("datos que no son texto ni Buffer (Map) → false", false, Map(), sLF, pubA)

    ; --- claves no válidas
    CheckV("clave PENDIENTE → false", false, bLF, sLF, "PENDIENTE")
    Check("clave PENDIENTE: el motivo lo dice", InStr(FirmaRelease.error, "PENDIENTE"), FirmaRelease.error)
    CheckV("clave vacía → false", false, bLF, sLF, "")
    CheckV("clave base64 basura → false", false, bLF, sLF, "QUJDREVGR0g=")
    CheckV("clave recortada → false", false, bLF, sLF, SubStr(pubA, 1, StrLen(pubA) - 8))
    CheckV("clave con magic de privada (RSA2) → false", false, bLF, sLF, "UlNBMg" SubStr(pubA, 7))
    Check("Configurada(PENDIENTE) → false", !FirmaRelease.Configurada("PENDIENTE"))
    Check("Configurada no cambia FirmaRelease.error", (FirmaRelease.error := "x", FirmaRelease.Configurada("basura"), FirmaRelease.error = "x"))

    ; --- clave embebida (FirmaRelease.CLAVE)
    if FirmaRelease.CLAVE == FirmaRelease.PENDIENTE {
        CheckV("CLAVE embebida PENDIENTE → false con firma buena", false, bLF, sLF)
        Check("Configurada() → false mientras sea PENDIENTE", !FirmaRelease.Configurada())
    } else {
        Check("CLAVE embebida es una clave válida", FirmaRelease.Configurada(), FirmaRelease.error)
        CheckV("CLAVE embebida no acepta firmas de la clave de prueba", false, bLF, sLF)
    }
    Check("nombre del asset de firma", FirmaRelease.NombreFirma == "SHA256SUMS.txt.sig")
} finally {
    try DirDelete(dir, true)
}

Out("")
Out("Resultado: " gPass " PASS, " gFail " FAIL")
ExitApp(gFail ? 1 : 0)
