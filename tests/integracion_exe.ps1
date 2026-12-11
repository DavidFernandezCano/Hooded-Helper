<#
.SYNOPSIS
  Prueba de integración del EXE compilado de Hooded Helper (Windows PowerShell 5.1).

.DESCRIPTION
  Copia dist\HoodedHelper a una carpeta temporal en %TEMP%, quita el .ahk y saca lib\ fuera (el exe no debe
  necesitarlos), prepara estado\aviso_aceptado.txt y un config.ini (UTF-16 LE con BOM y CRLF) que apunta a un
  logs\Client.txt propio, y lanza tests\test_exe_driver.ahk. El driver arranca HoodedHelper.exe, le va
  añadiendo los trozos del log de ejemplo (tests\fixtures\Client_ejemplo.txt), vigila los diálogos de error
  de AutoHotkey y comprueba la versión y el icono del exe. Al final imprime crash.txt y errores.txt.

  Capturas: si la variable de entorno AHKCAP_DIR apunta a una carpeta existente, el driver deja en ella
  peticiones req_<nombre> y espera done_<nombre> (las atiende un vigilante externo). Si no, se saltan.

.PARAMETER Compilar
  Compila antes con tools\compilar.bat (ZIPVER = versión de HoodedHelper.ahk).

.PARAMETER Timeout
  Segundos máximos para el driver (por defecto 120).

.PARAMETER Conservar
  No borra la carpeta temporal al terminar (para inspeccionarla).

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File tests\integracion_exe.ps1 -Compilar
#>
param(
    [switch]$Compilar,
    [int]$Timeout = 120,
    [switch]$Conservar
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8

$SRC = Split-Path -Parent $PSScriptRoot
$DIST = Join-Path $SRC 'dist\HoodedHelper'
$LOG = Join-Path $PSScriptRoot 'fixtures\Client_ejemplo.txt'
$DRIVER = Join-Path $PSScriptRoot 'test_exe_driver.ahk'
$AHK = if ($env:AHK_EXE) { $env:AHK_EXE } else { Join-Path $env:ProgramFiles 'AutoHotkey\v2\AutoHotkey64.exe' }
$IT = Join-Path $env:TEMP 'HoodedHelper_itexe'

if (-not (Test-Path $AHK)) { Write-Host "No encuentro AutoHotkey v2 en $AHK (o define AHK_EXE)"; exit 1 }

if ($Compilar) {
    # versión del zip = ;@Ahk2Exe-SetVersion de HoodedHelper.ahk sin el ".0" final (1.2.0 -> 1.2)
    $sv = Select-String -Path (Join-Path $SRC 'HoodedHelper.ahk') -Pattern '^\s*;@Ahk2Exe-SetVersion\s+(\S+)' | Select-Object -First 1
    $env:ZIPVER = if ($sv) { $sv.Matches[0].Groups[1].Value -replace '\.0$', '' } else { '1.2' }
    & cmd.exe /c "`"$SRC\tools\compilar.bat`""
    if ($LASTEXITCODE -ne 0) { Write-Host "ERROR: tools\compilar.bat ha fallado (código $LASTEXITCODE)"; exit 1 }
}
if (-not (Test-Path (Join-Path $DIST 'HoodedHelper.exe'))) {
    Write-Host "Falta $DIST\HoodedHelper.exe (ejecuta tools\compilar.bat o usa -Compilar)"
    exit 1
}

# --- carpeta temporal limpia
if (Test-Path $IT) { Remove-Item -Recurse -Force $IT }
New-Item -ItemType Directory -Force (Join-Path $IT 'logs') | Out-Null
$HH = Join-Path $IT 'HoodedHelper'
Copy-Item -Recurse $DIST $HH
Remove-Item -Force -ErrorAction SilentlyContinue (Join-Path $HH 'HoodedHelper.ahk')   # que no haya duda: solo el exe
Move-Item (Join-Path $HH 'lib') (Join-Path $IT 'lib_fuera_de_la_carpeta')             # el código va dentro del exe
New-Item -ItemType Directory -Force (Join-Path $HH 'estado') | Out-Null
Set-Content -Path (Join-Path $HH 'estado\aviso_aceptado.txt') -Value 'ok' -Encoding Ascii
$rutaLog = Join-Path $IT 'logs\Client.txt'
# config.ini en UTF-16 LE con BOM y CRLF (IniRead con acentos); sin asistente ni actualizador (no sale a internet)
$ini = @('[general]', "rutaLog=$rutaLog", 'soloConJuego=0', 'atenuarSeg=8', 'asistenteHecho=1',
         '[actualizacion]', 'url=', 'auto=0')
[IO.File]::WriteAllText((Join-Path $HH 'config.ini'), (($ini -join "`r`n") + "`r`n"), [Text.Encoding]::Unicode)
if (-not (Test-Path (Join-Path $HH 'lang'))) { Write-Host "AVISO: dist\HoodedHelper no tiene lang\ (tools\compilar.bat no la copia)" }

# --- log inicial (lo anterior a "==== trozo1 ====") y trozos (sin las líneas marcador)
$partes = @{ 0 = New-Object Collections.Generic.List[string] }
$n = 0
foreach ($l in [IO.File]::ReadAllLines($LOG)) {
    if ($l -match '^==== trozo(\d+) ====$') { $n = [int]$Matches[1]; $partes[$n] = New-Object Collections.Generic.List[string]; continue }
    $partes[$n].Add($l)
}
$sinBom = New-Object Text.UTF8Encoding $false
function Escribir-Lineas($ruta, $lineas) { [IO.File]::WriteAllText($ruta, (($lineas | ForEach-Object { "$_`r`n" }) -join ''), $sinBom) }
Escribir-Lineas $rutaLog $partes[0]
foreach ($k in 1..3) { Escribir-Lineas (Join-Path $IT "chunk$k.txt") $partes[$k] }

# --- driver
$out = Join-Path $IT 'driver_salida.txt'
$err = Join-Path $IT 'driver_error.txt'
$env:HH_IT_DIR = $IT
$p = Start-Process -FilePath $AHK -ArgumentList @('/ErrorStdOut=UTF-8', "`"$DRIVER`"", "`"$IT`"") `
    -RedirectStandardOutput $out -RedirectStandardError $err -NoNewWindow -PassThru
$null = $p.Handle   # sin esto, Windows PowerShell 5.1 puede devolver ExitCode vacío
if ($p.WaitForExit($Timeout * 1000)) {
    $rc = $p.ExitCode
} else {
    Write-Host "TIMEOUT: el driver no ha terminado en $Timeout s"
    try { $p.Kill() } catch {}
    $rc = 1
}
# Si el driver murió antes de cerrarlo, cierra el exe de la carpeta temporal (solo ese).
$exeIt = Join-Path $HH 'HoodedHelper.exe'
Get-CimInstance Win32_Process -Filter "Name='HoodedHelper.exe'" | Where-Object { $_.ExecutablePath -eq $exeIt } |
    ForEach-Object { Write-Host "Cerrando HoodedHelper.exe que seguía abierto (pid $($_.ProcessId))"; Stop-Process -Id $_.ProcessId -Force }

Write-Host '--- salida del driver:'
if (Test-Path $out) { Get-Content -Encoding UTF8 $out | Write-Host }
if ((Test-Path $err) -and (Get-Item $err).Length -gt 0) { Write-Host '--- errores del driver:'; Get-Content -Encoding UTF8 $err | Write-Host; $rc = 1 }
if ($null -eq $rc) { $rc = 1 }

Write-Host '--- crash.txt:'
$crash = Join-Path $IT 'crash.txt'
if (Test-Path $crash) { Get-Content -Encoding UTF8 $crash | Write-Host; $rc = 1 } else { Write-Host '(ninguno)' }
Write-Host '--- errores.txt:'
$errores = Join-Path $HH 'errores.txt'
if ((Test-Path $errores) -and (Get-Item $errores).Length -gt 0) { Get-Content -Encoding UTF8 $errores | Write-Host; $rc = 1 } else { Write-Host '(ninguno)' }
Write-Host '--- estado guardado por el exe:'
Get-ChildItem (Join-Path $HH 'estado') | ForEach-Object { Write-Host "  $($_.Name)" }

if ($Conservar) { Write-Host "Carpeta conservada: $IT" }
else { Start-Sleep -Milliseconds 500; Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $IT }

Write-Host "rc=$rc"
exit $(if ($rc -eq 0) { 0 } else { 1 })
