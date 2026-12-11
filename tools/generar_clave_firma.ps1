<#
.SYNOPSIS
    Genera el par de claves RSA-3072 con el que se firman las releases del programa (SHA256SUMS.txt.sig).

.DESCRIPTION
    Se hace UNA vez. La clave PRIVADA se guarda fuera del repo, en
    %USERPROFILE%\.hooded-helper\clave_firma_privada.xml (formato XML de .NET; la carpeta queda con permisos
    solo para tu usuario). Si ya existe, no se toca salvo con -Forzar (y entonces la vieja se renombra a
    clave_firma_privada_<fecha>.xml.old, no se borra).

    La clave PÚBLICA (base64 de un BCRYPT_RSAPUBLIC_BLOB) se guarda al lado en clave_firma_publica.txt y se
    imprime la línea  static CLAVE := "..."  para pegarla en lib\FirmaRelease.ahk. Con -EscribirEnRepo la
    escribe el script en lib\FirmaRelease.ahk.

    Después, tools\compilar.bat firma dist\SHA256SUMS.txt él solo (tools\firmar_release.ps1).

.PARAMETER Destino
    Carpeta de la clave privada (por defecto %USERPROFILE%\.hooded-helper).

.PARAMETER Forzar
    Genera una clave nueva aunque ya exista una. OJO: las instalaciones con la clave pública vieja no
    aceptarán las releases firmadas con la nueva (tendrán que actualizar a mano una vez).

.PARAMETER EscribirEnRepo
    Escribe la clave pública en lib\FirmaRelease.ahk (o en -ArchivoAhk).

.PARAMETER ArchivoAhk
    Archivo donde escribe -EscribirEnRepo (por defecto lib\FirmaRelease.ahk del repo).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\generar_clave_firma.ps1 -EscribirEnRepo
#>
[CmdletBinding()]
param(
    [string]$Destino = (Join-Path $env:USERPROFILE '.hooded-helper'),
    [switch]$Forzar,
    [switch]$EscribirEnRepo,
    [string]$ArchivoAhk = ''
)

$ErrorActionPreference = 'Stop'
# ($PSScriptRoot no está disponible en los valores por defecto de param en PowerShell 5.1)
$repo = Split-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) -Parent
if (-not $ArchivoAhk) { $ArchivoAhk = Join-Path $repo 'lib\FirmaRelease.ahk' }
$bits = 3072

# Clave pública -> base64 de BCRYPT_RSAPUBLIC_BLOB (cabecera little-endian + exponente + módulo big-endian)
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

$privada = Join-Path $Destino 'clave_firma_privada.xml'
$publica = Join-Path $Destino 'clave_firma_publica.txt'

if (Test-Path -LiteralPath $privada) {
    if (-not $Forzar) {
        Write-Host "Ya existe una clave privada en $privada" -ForegroundColor Yellow
        Write-Host 'No la sobrescribo. Si de verdad quieres otra (las instalaciones actuales no aceptarán las releases'
        Write-Host 'firmadas con la nueva), vuelve a lanzarlo con -Forzar.'
        exit 1
    }
    $vieja = Join-Path $Destino ('clave_firma_privada_{0}.xml.old' -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
    Move-Item -LiteralPath $privada -Destination $vieja
    Write-Host "La clave vieja se ha renombrado a $vieja" -ForegroundColor Yellow
}

if (-not (Test-Path -LiteralPath $Destino)) {
    New-Item -ItemType Directory -Path $Destino -Force | Out-Null
}
# Permisos de la carpeta: solo el usuario actual (sin herencia). Si falla, se avisa y se sigue.
try {
    $yo = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    & icacls.exe $Destino /inheritance:r /grant:r "${yo}:(OI)(CI)F" 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "icacls código $LASTEXITCODE" }
} catch {
    Write-Host "AVISO: no he podido limitar los permisos de $Destino ($($_.Exception.Message))." -ForegroundColor Yellow
}

# Proveedor 24 = PROV_RSA_AES (admite SHA-256); clave efímera, no se guarda en el almacén de Windows
$csp = New-Object System.Security.Cryptography.CspParameters 24
$rsa = New-Object System.Security.Cryptography.RSACryptoServiceProvider $bits, $csp
$rsa.PersistKeyInCsp = $false
try {
    $xml = $rsa.ToXmlString($true)
    $blob = ConvertTo-BlobPublico ($rsa.ExportParameters($false))
} finally {
    $rsa.Dispose()
}
$utf8 = New-Object System.Text.UTF8Encoding $false
[IO.File]::WriteAllText($privada, $xml, $utf8)
[IO.File]::WriteAllText($publica, $blob + "`n", $utf8)

$linea = 'static CLAVE := "' + $blob + '"'
Write-Host ''
Write-Host "Clave privada: $privada" -ForegroundColor Green
Write-Host "Clave pública: $publica"
Write-Host ''

if ($EscribirEnRepo) {
    if (-not (Test-Path -LiteralPath $ArchivoAhk)) { throw "No existe $ArchivoAhk" }
    $txt = [IO.File]::ReadAllText($ArchivoAhk)
    $re = New-Object System.Text.RegularExpressions.Regex '(?m)^([ \t]*)static CLAVE := "[^"\r\n]*"'
    if (-not $re.IsMatch($txt)) { throw "No encuentro la línea 'static CLAVE := ""...""' en $ArchivoAhk" }
    $evaluador = [System.Text.RegularExpressions.MatchEvaluator] { param($m) $m.Groups[1].Value + $linea }
    $txt = $re.Replace($txt, $evaluador, 1)
    [IO.File]::WriteAllText($ArchivoAhk, $txt, (New-Object System.Text.UTF8Encoding $true))
    Write-Host "Clave pública escrita en $ArchivoAhk" -ForegroundColor Green
} else {
    Write-Host 'Pega esta línea en lib\FirmaRelease.ahk en lugar de  static CLAVE := "PENDIENTE":'
    Write-Host ''
    Write-Host "    $linea"
}
Write-Host ''
Write-Host 'IMPORTANTE: haz AHORA una copia de seguridad de la clave privada (USB, gestor de contraseñas...).' -ForegroundColor Yellow
Write-Host '  - No la subas nunca al repo ni a la release, ni la compartas.' -ForegroundColor Yellow
Write-Host '  - Si se pierde, las versiones instaladas no aceptarán las releases firmadas con una clave nueva:' -ForegroundColor Yellow
Write-Host '    los usuarios tendrán que actualizar a mano una vez (bajar el zip de la release).' -ForegroundColor Yellow
Write-Host '  - Si te la roban, quien la tenga puede firmar releases: genera otra con -Forzar y avisa.' -ForegroundColor Yellow
exit 0
