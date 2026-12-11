<#
.SYNOPSIS
  Prueba de integración de Hooded Helper en Windows: arranca el programa real (HoodedHelper.ahk)
  sobre una copia en %TEMP% y le va añadiendo líneas de un log de partida mientras corre.

.DESCRIPTION
  Sustituye a integracion.sh, integracion_es.sh, integracion_full.sh e integracion_sinlog.sh (Wine).
  El log es sintético: tests\fixtures\Client_ejemplo.txt (lo genera generar_log_ejemplo.py). Lo anterior
  a «==== trozo1 ====» está en Client.txt al arrancar y cada trozo se añade después.

  Modos:
    normal   build Ejemplo_Monk_Invoker, idioma del sistema, log por trozos (Deshar, Spires, nivel 30)
    es       igual, con idioma=es
    en       igual, con idioma=en
    full     arranca con el log entero ya escrito y sin build elegida (recupera estado del final)
    sinlog   sin ruta de log ni Client.txt (no debe romper)
  Por defecto se ejecutan todos. Cada modo falla si el programa se cierra, si hay crash.txt o si
  escribe algo en errores.txt.

  No tocar el ratón ni el teclado mientras corre: el programa abre ventanas encima de todo.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tests\integracion.ps1
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tests\integracion.ps1 -Modo full,sinlog
#>
param(
    [ValidateSet('normal', 'es', 'en', 'full', 'sinlog')]
    [string[]]$Modo = @('normal', 'es', 'en', 'full', 'sinlog'),
    [string]$Ahk = ''
)
$ErrorActionPreference = 'Stop'
$tests = $PSScriptRoot
$raiz = Split-Path $tests -Parent
$log = Join-Path $tests 'fixtures\Client_ejemplo.txt'

if (-not $Ahk) {
    $Ahk = 'C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe'
    if (-not (Test-Path $Ahk)) {
        $c = Get-Command AutoHotkey64.exe -ErrorAction SilentlyContinue
        if ($c) { $Ahk = $c.Source }
    }
}
if (-not (Test-Path $Ahk)) { Write-Host 'FALLO: no encuentro AutoHotkey64.exe v2 (usa -Ahk <ruta>)'; exit 1 }
if (-not (Test-Path $log)) { Write-Host "FALLO: falta $log (python tests\fixtures\generar_log_ejemplo.py)"; exit 1 }

# Trozos del log: [0] = inicial, [1..3] = los que se añaden
$trozos = @(@(), @(), @(), @())
$i = 0
foreach ($l in [IO.File]::ReadAllLines($log, [Text.Encoding]::UTF8)) {
    if ($l -match '^==== trozo(\d) ====$') { $i = [int]$Matches[1]; continue }
    $trozos[$i] += $l
}

function Escribe-Lineas([string]$ruta, [string[]]$lineas) {
    $txt = if ($lineas.Count) { ($lineas -join "`r`n") + "`r`n" } else { '' }
    [IO.File]::WriteAllText($ruta, $txt, (New-Object Text.UTF8Encoding($false)))
}

function Prueba-Modo([string]$m) {
    $it = Join-Path $env:TEMP "hh_it_$m"
    if (Test-Path $it) { Remove-Item $it -Recurse -Force }
    $prog = Join-Path $it 'HoodedHelper'
    New-Item -ItemType Directory -Force (Join-Path $it 'logs'), (Join-Path $prog 'estado') | Out-Null

    # copia del programa (sin pruebas, git, dist ni documentación)
    Get-ChildItem $raiz -Force | Where-Object { $_.Name -notin @('.git', 'tests', 'dist', 'docs', 'estado', 'backup') } |
        ForEach-Object { Copy-Item $_.FullName (Join-Path $prog $_.Name) -Recurse -Force }
    foreach ($f in 'errores.txt', 'zonas_desconocidas.txt', 'frases_desconocidas.txt') {
        Remove-Item (Join-Path $prog $f) -ErrorAction SilentlyContinue
    }
    Set-Content (Join-Path $prog 'estado\aviso_aceptado.txt') 'ok'
    # marcador de pruebas: los ganchos HH_PRUEBAS_* (URL de releases, ruta del juego, firma) solo valen con él
    # (el zip de la release nunca lo trae; ver VersionPrograma.ModoPruebas)
    Set-Content (Join-Path $prog '.hh_pruebas') 'pruebas'

    $rutaLog = Join-Path $it 'logs\Client.txt'
    $general = @("rutaLog=$rutaLog", 'soloConJuego=0', 'atenuarSeg=8', 'asistenteHecho=1')
    switch ($m) {
        'full'   { }
        'sinlog' { $general[0] = 'rutaLog=' }
        default  { $general += 'build=Ejemplo_Monk_Invoker.json', 'buildAuto=0' }
    }
    if ($m -in 'es', 'en') { $general += "idioma=$m" }
    # config.ini en UTF-16 LE con BOM (IniRead con acentos); sin actualizador para no salir a internet
    $ini = @('[general]') + $general + @('[actualizacion]', 'url=', 'auto=0')
    [IO.File]::WriteAllText((Join-Path $prog 'config.ini'), (($ini -join "`r`n") + "`r`n"), [Text.Encoding]::Unicode)

    switch ($m) {
        'full'   { Escribe-Lineas $rutaLog ($trozos[0] + $trozos[1] + $trozos[2] + $trozos[3]) }
        'sinlog' { }
        default  {
            Escribe-Lineas $rutaLog $trozos[0]
            1..3 | ForEach-Object { Escribe-Lineas (Join-Path $it "chunk$_.txt") $trozos[$_] }
        }
    }

    Write-Host "=== integración: $m" -ForegroundColor Cyan
    $env:HH_IT_DIR = $it
    # sin log: que el programa no encuentre el Client.txt real del PC (solo lectura, pero es personal)
    $env:HH_PRUEBAS_SIN_LOG = $(if ($m -eq 'sinlog') { '1' } else { '' })
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $Ahk
    $psi.Arguments = "/ErrorStdOut=UTF-8 `"$(Join-Path $tests 'integracion_driver.ahk')`""
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
    $p = [Diagnostics.Process]::Start($psi)
    $tOut = $p.StandardOutput.ReadToEndAsync()
    $tErr = $p.StandardError.ReadToEndAsync()
    $ok = $true
    if (-not $p.WaitForExit(90000)) { $p.Kill(); Write-Host 'FALLO: tiempo agotado'; $ok = $false }
    $p.WaitForExit()
    $salida = $tOut.Result.TrimEnd()
    if ($salida) { $salida -split "`r?`n" | ForEach-Object { Write-Host "  $_" } }
    if ($tErr.Result.Trim()) { Write-Host "FALLO: stderr del driver:`n$($tErr.Result.Trim())"; $ok = $false }
    if ($p.ExitCode -ne 0) { Write-Host "FALLO: el programa no sigue vivo al final (driver rc=$($p.ExitCode))"; $ok = $false }

    $crash = Join-Path $it 'crash.txt'
    if (Test-Path $crash) { Write-Host "FALLO: crash.txt`n$(Get-Content $crash -Raw -Encoding UTF8)"; $ok = $false }
    $errores = Join-Path $prog 'errores.txt'
    if ((Test-Path $errores) -and (Get-Item $errores).Length -gt 0) {
        Write-Host "FALLO: errores.txt`n$(Get-Content $errores -Raw -Encoding UTF8)"; $ok = $false
    }
    $est = Get-ChildItem (Join-Path $prog 'estado') -Name
    Write-Host "  estado guardado: $($est -join ', ')"
    $unk = Join-Path $prog 'zonas_desconocidas.txt'
    if (Test-Path $unk) { Write-Host "  zonas desconocidas: $((Get-Content $unk -Encoding UTF8) -join ' | ')" }
    if ($m -ne 'sinlog' -and -not ((Test-Path $unk) -and (Select-String -Path $unk -Pattern 'G2_X_Desconocida' -Quiet))) {
        Write-Host 'FALLO: no apuntó la zona desconocida G2_X_Desconocida del log'; $ok = $false
    }
    Write-Host ($(if ($ok) { "PASS integración $m" } else { "FAIL integración $m" }))
    return $ok
}

$fallos = 0
foreach ($m in $Modo) { if (-not (Prueba-Modo $m)) { $fallos++ } }
Remove-Item Env:HH_IT_DIR, Env:HH_PRUEBAS_SIN_LOG -ErrorAction SilentlyContinue
Write-Host ''
Write-Host ($(if ($fallos) { "INTEGRACIÓN: $fallos modo(s) con fallos" } else { "INTEGRACIÓN OK ($($Modo.Count) modos)" }))
exit $(if ($fallos) { 1 } else { 0 })
