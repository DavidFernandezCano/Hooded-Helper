#Requires AutoHotkey v2.0
; FirmaRelease.ahk — comprueba la firma RSA de SHA256SUMS.txt de las releases del programa (CNG, bcrypt.dll).
;
;   FirmaRelease.Verificar(datos, firmaBase64 [, clavePublica]) → true / false
;     datos        : los BYTES EXACTOS de SHA256SUMS.txt tal como se descargaron: un Buffer
;                    (FileRead(ruta, "RAW")). Si se pasa un String se firma su UTF-8 sin BOM (solo para pruebas:
;                    con un archivo hay que pasar el Buffer; CRLF/LF, BOM o un espacio cambian la firma).
;     firmaBase64  : el texto de SHA256SUMS.txt.sig (base64 en una línea; se ignoran BOM, espacios y saltos).
;     clavePublica : por defecto FirmaRelease.CLAVE (la embebida en el programa).
;   No lanza excepciones: con false deja el motivo en FirmaRelease.error ("" si ha ido bien).
;
;   FirmaRelease.Configurada() → true si CLAVE es una clave válida (no "PENDIENTE").
;
; Esquema: RSA-3072, PKCS#1 v1.5, SHA-256 sobre los bytes del archivo (lo mismo que
; RSA.SignData(bytes, SHA256, Pkcs1) de .NET, que es lo que usa tools\firmar_release.ps1).
;
; Formato de CLAVE: base64 de un BCRYPT_RSAPUBLIC_BLOB (lo que BCryptImportKeyPair acepta tal cual):
;   cabecera BCRYPT_RSAKEY_BLOB de 24 bytes, little-endian: Magic "RSA1" (0x31415352), BitLength,
;   cbPublicExp, cbModulus, cbPrime1 = 0, cbPrime2 = 0; detrás el exponente y el módulo en big-endian.
; La genera tools\generar_clave_firma.ps1 (-EscribirEnRepo la escribe aquí). La clave privada NUNCA va al repo:
; vive en %USERPROFILE%\.hooded-helper\clave_firma_privada.xml del PC de David. Ver ACTUALIZAR.md.

class FirmaRelease {
    ; Clave pública de firma de las releases. "PENDIENTE" = aún sin generar: Verificar devuelve siempre false.
    static CLAVE := "UlNBMQAMAAADAAAAgAEAAAAAAAAAAAAAAQABz0qd0L3Me4J99TIDIgV/NCY9Cz6Wq8fOIwaxSS9LqdtyigAXcs9oFaNXSS/l/q3fMF6OwVBkT25d0mboUbi3Lo5RSsePy3ZTUM1dRH+9jD07dsByzsmbosKNNLF6o6KyYpoCydp8Z2BdOG8pbT0naCizXBVNIi8RhqkA+JahYDlQejmaJJOupNhdhjgvUUP8KQSxgHuAlwNE7RCDluGEsqT4W4YsX2EcZDa307dP1os2EThzg1T2sj2I8K23Qo5rUbQzceLa7XQRy9ZO251l3n9pLXN1jAJagRCtg1D2PvNtLproJwVliDEK8GvxOuuuT8lX7hFuvV6bamCyXwq1wrQreEXBQsu3DlGcsg+tfQngzhlbTyjm7zmLYndbW/AcyfDqGHC1seTfpFHorQFjKgwruRHSfvmZDFxbB5s7Nw9axjEDwfJz7Xh0AcvVmWpHTn+iQ7z25PL1cjzAyPGfbEZ6GYpI3PyuM1n2/WCpx3kqA3WXz7uRJgzGPltSyHi9"

    static PENDIENTE := "PENDIENTE"
    static NombreFirma := "SHA256SUMS.txt.sig"   ; asset de la release con la firma de SHA256SUMS.txt
    static BitsMin := 3072
    static BitsMax := 8192
    static error := ""

    static Verificar(datos, firmaBase64, clavePublica?) {
        FirmaRelease.error := ""
        clave := IsSet(clavePublica) ? clavePublica : FirmaRelease.CLAVE
        try
            return FirmaRelease._Verificar(datos, firmaBase64, clave)
        catch as e {
            FirmaRelease.error := "Error inesperado al comprobar la firma: " e.Message
            return false
        }
    }

    static Configurada(clavePublica?) {
        clave := IsSet(clavePublica) ? clavePublica : FirmaRelease.CLAVE
        guardado := FirmaRelease.error
        try ok := FirmaRelease._Blob(clave) is Buffer
        catch
            ok := false
        FirmaRelease.error := guardado
        return ok
    }

    ; ---------------------------------------------------------------- interno
    static _Verificar(datos, firmaBase64, clave) {
        blob := FirmaRelease._Blob(clave)
        if !(blob is Buffer)
            return false
        cbMod := NumGet(blob, 12, "UInt")

        if datos is Buffer
            buf := datos
        else if !IsObject(datos)
            buf := FirmaRelease._Utf8(String(datos))
        else
            return FirmaRelease._Error("Los datos firmados tienen que ser un Buffer (FileRead RAW) o un texto.")

        firma := FirmaRelease._Base64(firmaBase64)
        if !(firma is Buffer)
            return FirmaRelease._Error("La firma no es base64 válido o está vacía.")
        if firma.Size != cbMod
            return FirmaRelease._Error("La firma mide " firma.Size " bytes y la clave pide " cbMod ".")

        hash := FirmaRelease._Sha256(buf)
        if !(hash is Buffer)
            return false

        hRsa := 0, hKey := 0
        try {
            st := DllCall("bcrypt\BCryptOpenAlgorithmProvider", "Ptr*", &hRsa, "WStr", "RSA", "Ptr", 0, "UInt", 0, "UInt")
            if st
                return FirmaRelease._Error("BCryptOpenAlgorithmProvider(RSA) ha fallado: " FirmaRelease._Hex(st))
            st := DllCall("bcrypt\BCryptImportKeyPair", "Ptr", hRsa, "Ptr", 0, "WStr", "RSAPUBLICBLOB"
                , "Ptr*", &hKey, "Ptr", blob, "UInt", blob.Size, "UInt", 0, "UInt")
            if st
                return FirmaRelease._Error("La clave pública no se puede importar: " FirmaRelease._Hex(st))
            ; BCRYPT_PKCS1_PADDING_INFO { LPCWSTR pszAlgId = "SHA256" }
            alg := Buffer(StrPut("SHA256", "UTF-16"))
            StrPut("SHA256", alg, "UTF-16")
            static BCRYPT_PAD_PKCS1 := 2
            pad := Buffer(A_PtrSize, 0)
            NumPut("Ptr", alg.Ptr, pad)
            st := DllCall("bcrypt\BCryptVerifySignature", "Ptr", hKey, "Ptr", pad, "Ptr", hash, "UInt", hash.Size
                , "Ptr", firma, "UInt", firma.Size, "UInt", BCRYPT_PAD_PKCS1, "UInt")
            if st = 0
                return true
            if st = 0xC000A000   ; STATUS_INVALID_SIGNATURE
                return FirmaRelease._Error("La firma no corresponde a este archivo o no es de la clave del programa.")
            return FirmaRelease._Error("BCryptVerifySignature ha fallado: " FirmaRelease._Hex(st))
        } finally {
            if hKey
                DllCall("bcrypt\BCryptDestroyKey", "Ptr", hKey)
            if hRsa
                DllCall("bcrypt\BCryptCloseAlgorithmProvider", "Ptr", hRsa, "UInt", 0)
        }
    }

    ; Clave (base64 de BCRYPT_RSAPUBLIC_BLOB) -> Buffer validado, o "" (y error)
    static _Blob(clave) {
        if !(clave is String) || Trim(clave) = "" || Trim(clave) == FirmaRelease.PENDIENTE
            return FirmaRelease._Error("La clave pública de firma no está configurada (" FirmaRelease.PENDIENTE
                "): no se puede comprobar la release.", "")
        b := FirmaRelease._Base64(clave)
        if !(b is Buffer) || b.Size < 24
            return FirmaRelease._Error("La clave pública de firma no es base64 válido.", "")
        magic := NumGet(b, 0, "UInt"), bits := NumGet(b, 4, "UInt"), cbExp := NumGet(b, 8, "UInt")
        cbMod := NumGet(b, 12, "UInt"), cbP1 := NumGet(b, 16, "UInt"), cbP2 := NumGet(b, 20, "UInt")
        if magic != 0x31415352 || cbP1 || cbP2 || cbExp < 1 || cbExp > 8 || b.Size != 24 + cbExp + cbMod
            return FirmaRelease._Error("La clave pública de firma no es un BCRYPT_RSAPUBLIC_BLOB válido.", "")
        if bits < FirmaRelease.BitsMin || bits > FirmaRelease.BitsMax || cbMod != (bits + 7) // 8
            return FirmaRelease._Error("La clave pública de firma tiene un tamaño no admitido (" bits " bits).", "")
        return b
    }

    ; Base64 estricto (sin espacios ni BOM, que se quitan antes) -> Buffer, o "" si no es válido o está vacío
    static _Base64(s) {
        if !(s is String)
            return ""
        s := RegExReplace(s, "[\s\x{FEFF}]+")
        if s = "" || Mod(StrLen(s), 4) || !RegExMatch(s, "^[A-Za-z0-9+/]+={0,2}$")
            return ""
        static CRYPT_STRING_BASE64 := 1
        n := 0
        if !DllCall("crypt32\CryptStringToBinaryW", "Str", s, "UInt", StrLen(s), "UInt", CRYPT_STRING_BASE64
                , "Ptr", 0, "UInt*", &n, "Ptr", 0, "Ptr", 0) || n = 0
            return ""
        b := Buffer(n)
        if !DllCall("crypt32\CryptStringToBinaryW", "Str", s, "UInt", StrLen(s), "UInt", CRYPT_STRING_BASE64
                , "Ptr", b, "UInt*", &n, "Ptr", 0, "Ptr", 0)
            return ""
        if n != b.Size
            b.Size := n
        return b
    }

    static _Utf8(s) {
        n := StrPut(s, "UTF-8") - 1
        b := Buffer(n)
        if n
            StrPut(s, b, n, "UTF-8")
        return b
    }

    static _Sha256(buf) {
        hAlg := 0, hHash := 0
        try {
            st := DllCall("bcrypt\BCryptOpenAlgorithmProvider", "Ptr*", &hAlg, "WStr", "SHA256", "Ptr", 0, "UInt", 0, "UInt")
            if !st
                st := DllCall("bcrypt\BCryptCreateHash", "Ptr", hAlg, "Ptr*", &hHash, "Ptr", 0, "UInt", 0
                    , "Ptr", 0, "UInt", 0, "UInt", 0, "UInt")
            if !st && buf.Size
                st := DllCall("bcrypt\BCryptHashData", "Ptr", hHash, "Ptr", buf, "UInt", buf.Size, "UInt", 0, "UInt")
            out := Buffer(32, 0)
            if !st
                st := DllCall("bcrypt\BCryptFinishHash", "Ptr", hHash, "Ptr", out, "UInt", 32, "UInt", 0, "UInt")
            if st
                return FirmaRelease._Error("No se pudo calcular el SHA-256: " FirmaRelease._Hex(st), "")
            return out
        } finally {
            if hHash
                DllCall("bcrypt\BCryptDestroyHash", "Ptr", hHash)
            if hAlg
                DllCall("bcrypt\BCryptCloseAlgorithmProvider", "Ptr", hAlg, "UInt", 0)
        }
    }

    static _Hex(st) => Format("0x{:08X}", st & 0xFFFFFFFF)

    static _Error(msg, valor := false) {
        FirmaRelease.error := msg
        return valor
    }
}
