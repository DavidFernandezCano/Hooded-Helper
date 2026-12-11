<#
.SYNOPSIS
    Firma dist\SHA256SUMS.txt con la clave privada de releases y escribe dist\SHA256SUMS.txt.sig.

.DESCRIPTION
    Firma RSA PKCS#1 v1.5 + SHA-256 de los BYTES EXACTOS del archivo (no se reescribe ni se normaliza nada) y
    guarda la firma en base64, en una sola línea (ASCII, sin salto final), en <Archivo>.sig. El programa la
    comprueba con lib\FirmaRelease.ahk antes de instalar una versión nueva.

    Antes de terminar comprueba la firma con la parte pública y que esa clave pública es la de
    lib\FirmaRelease.ahk (static CLAVE): si no coincide, sale con error, porque los programas instalados
    rechazarían la release. Si en el repo sigue "PENDIENTE", solo avisa.

    tools\compilar.bat lo lanza solo al final si existe la clave privada.

.PARAMETER Archivo
    Archivo a firmar (por defecto dist\SHA256SUMS.txt del repo).

.PARAMETER Clave
    Clave privada (por defecto %USERPROFILE%\.hooded-helper\clave_firma_privada.xml).

.PARAMETER Salida
    Archivo de firma (por defecto <Archivo>.sig).

.PARAMETER SinComprobarRepo
    No compara la clave con la de lib\FirmaRelease.ahk (para pruebas con claves de prueba).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\firmar_release.ps1
#>
[CmdletBinding()]
param(
    [string]$Archivo = '',
    [string]$Clave = (Join-Path $env:USERPROFILE '.hooded-helper\clave_firma_privada.xml'),
    [string]$Salida = '',
    [switch]$SinComprobarRepo
)

$ErrorActionPreference = 'Stop'
# ($PSScriptRoot no está disponible en los valores por defecto de param en PowerShell 5.1)
$repo = Split-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) -Parent
if (-not $Archivo) { $Archivo = Join-Path $repo 'dist\SHA256SUMS.txt' }

function ConvertTo-BlobPublico([System.Security.Cryptography.RSAParameters]$p) {
    $ms = New-Object System.IO.MemoryStream
    foreach ($v in @(0x31415352, ($p.Modulus.Length * 8), $p.Exponent.Length, $p.Modulus.Length, 0, 0)) {
        $b = [BitConverter]::GetBytes([uint32]$v)
        $ms.Write($b, 0, 4)
    }
    $ms.Write($p.Exponent, 0, $p.Exponent.Length)
    $ms.Write($p.Modulus, 0, $p.Modulus.Length)
    return [Convert]::ToBase64String($ms.ToArray())
}

try {
    if (-not (Test-Path -LiteralPath $Archivo -PathType Leaf)) { throw "No existe el archivo a firmar: $Archivo" }
    if (-not (Test-Path -LiteralPath $Clave -PathType Leaf)) {
        throw "No existe la clave privada: $Clave (genérala una vez con tools\generar_clave_firma.ps1)"
    }
    $Archivo = (Resolve-Path -LiteralPath $Archivo).Path
    if (-not $Salida) { $Salida = "$Archivo.sig" }
    if (Test-Path -LiteralPath $Salida) { Remove-Item -LiteralPath $Salida -Force }   # nunca dejar una firma vieja

    $datos = [IO.File]::ReadAllBytes($Archivo)
    $csp = New-Object System.Security.Cryptography.CspParameters 24   # PROV_RSA_AES (SHA-256)
    $rsa = New-Object System.Security.Cryptography.RSACryptoServiceProvider $csp
    $rsa.PersistKeyInCsp = $false
    try {
        $rsa.FromXmlString([IO.File]::ReadAllText($Clave))
        if ($rsa.PublicOnly) { throw "$Clave no tiene la parte privada" }
        if ($rsa.KeySize -lt 3072) { throw "La clave mide $($rsa.KeySize) bits (mínimo 3072)" }
        $firma = $rsa.SignData($datos, [System.Security.Cryptography.HashAlgorithmName]::SHA256,
            [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
        $blob = ConvertTo-BlobPublico ($rsa.ExportParameters($false))
        $pub = New-Object System.Security.Cryptography.RSACryptoServiceProvider $csp
        $pub.PersistKeyInCsp = $false
        try {
            $pub.ImportParameters($rsa.ExportParameters($false))
            if (-not $pub.VerifyData($datos, $firma, [System.Security.Cryptography.HashAlgorithmName]::SHA256,
                    [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)) {
                throw 'La firma recién hecha no se verifica (¿clave dañada?)'
            }
        } finally { $pub.Dispose() }
    } finally {
        $rsa.Dispose()
    }

    if (-not $SinComprobarRepo) {
        $ahk = Join-Path $repo 'lib\FirmaRelease.ahk'
        $enRepo = ''
        if (Test-Path -LiteralPath $ahk) {
            $m = [regex]::Match([IO.File]::ReadAllText($ahk), '(?m)^[ \t]*static CLAVE := "([^"\r\n]*)"')
            if ($m.Success) { $enRepo = $m.Groups[1].Value }
        }
        if ($enRepo -eq 'PENDIENTE' -or $enRepo -eq '') {
            Write-Host "AVISO: lib\FirmaRelease.ahk no tiene la clave pública (static CLAVE := ""PENDIENTE"")." -ForegroundColor Yellow
            Write-Host '       Los programas compilados así no pueden comprobar firmas: pega la clave (tools\generar_clave_firma.ps1).' -ForegroundColor Yellow
        } elseif ($enRepo -ne $blob) {
            throw 'La clave privada no corresponde a la clave pública de lib\FirmaRelease.ahk: los programas instalados rechazarían esta release.'
        }
    }

    [IO.File]::WriteAllText($Salida, [Convert]::ToBase64String($firma), (New-Object System.Text.ASCIIEncoding))
    Write-Host "Firmado: $Salida" -ForegroundColor Green
    exit 0
} catch {
    Write-Host "ERROR al firmar: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
