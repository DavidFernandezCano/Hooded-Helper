# test_autoupdate.ps1 — prueba de extremo a extremo de la actualización automática del PROGRAMA
# (lib\AutoUpdate.ahk) en Windows (PowerShell 5.1):
#   1) compila en %TEMP% (con tools\compilar.bat de una copia del código) la versión actual y una
#      «nueva» 9.9.9 con un archivo marcador (lib\marcador_999.txt); no toca dist\ del repo
#   2) sirve con python -m http.server un «GitHub» local: api/releases/latest (JSON como el de la API)
#      y download/HoodedHelper_v9.9.9.zip + download/SHA256SUMS.txt
#   3) instala la versión actual en %TEMP%\...\Hooded Helper (con datos del usuario: config.ini,
#      estado\, mis_notas.txt, una build propia y data\version.txt más nuevo que el del zip) y la arranca
#      con HH_PRUEBAS_URL_RELEASES (solo pruebas) y HH_PRUEBAS_SIN_LOG=1. Escenarios:
#      0) sin el marcador .hh_pruebas junto al exe -> se ignoran los ganchos de pruebas (no consulta el local)
#      a) juego «abierto» (copia de AutoHotkey64.exe como ...\Path of Exile 2\PathOfExile.exe) -> no se actualiza
#      a2) exe renombrado («HoodedHelper (1).exe») -> solo avisa, no se cierra
#      a3) backup\ no escribible (es un archivo) -> solo avisa, no se cierra
#      b) SHA256SUMS.txt con un hash malo -> no se actualiza, se anota en errores.txt
#      b2) SHA256SUMS.txt.sig de otra clave -> no descarga el zip, esa versión pasa a solo avisar
#      c) un archivo del programa bloqueado -> el instalador restaura la copia, vuelve a abrir la versión
#         vieja con /sin-actualizar y no lo reintenta en bucle
#      e) la 9.9.9 falla al cargar (excepción en App.Start: diálogo de error con el proceso vivo) -> el
#         instalador no recibe la marca arrancada=<pid>, cierra ese proceso, restaura y reabre la vieja
#      d) todo bien -> se actualiza sola, conserva lo del usuario y se vuelve a abrir la 9.9.9
#   SHA256SUMS.txt se firma con la clave de PRUEBA (tests\fixtures\firma_prueba, tools\firmar_release.ps1) y
#   el programa la recibe en HH_PRUEBAS_CLAVE_FIRMA (solo vale con el marcador .hh_pruebas).
# Uso: powershell -ExecutionPolicy Bypass -File tests\test_autoupdate.ps1   (código de salida 0 = todo OK)
# Con HH_PRUEBAS_RUTA_JUEGO el programa solo ve el juego falso (un PoE2 real abierto no cuenta).
# Los ganchos HH_PRUEBAS_* (salvo SIN_LOG) solo valen con el archivo marcador <carpeta del programa>\.hh_pruebas,
# que esta prueba crea en su copia (el zip de la release nunca lo trae).
# Mejor con tests\ejecutar_pruebas.ps1 (escritorio oculto: no se ve nada).
# Variables opcionales: $env:AHK_EXE (AutoHotkey64.exe) y $env:PYTHON_EXE. Solo cierra los procesos que lanza.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$utf8 = New-Object System.Text.UTF8Encoding($false)

$HERE = Split-Path -Parent $MyInvocation.MyCommand.Path
$ROOT = Split-Path -Parent $HERE
$AHK = if ($env:AHK_EXE) { $env:AHK_EXE } else { 'C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe' }
$PY = if ($env:PYTHON_EXE) { $env:PYTHON_EXE } else { 'python' }

$rc = 0
function Pass([string]$m) { Write-Output "PASS $m" }
function Fail([string]$m) { Write-Output "FAIL $m"; $script:rc = 1 }
function Info([string]$m) { Write-Output "--- $m" }
function Check([string]$m, [bool]$cond, [string]$detalle = '') { if ($cond) { Pass $m } else { Fail "$m $detalle" } }

$TMP = Join-Path $env:TEMP ('hh_au_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$TEMPUPD = Join-Path $env:TEMP 'hh_actualizacion'
New-Item -ItemType Directory -Force $TMP | Out-Null

function Wait-Until([scriptblock]$cond, [int]$segundos) {
    $t = [Diagnostics.Stopwatch]::StartNew()
    while ($t.Elapsed.TotalSeconds -lt $segundos) {
        try { if (& $cond) { return $true } } catch { }
        Start-Sleep -Milliseconds 500
    }
    return $false
}

# Procesos lanzados por esta prueba: el programa instalado en $TMP, el instalador temporal
# (%TEMP%\hh_actualizacion\...\HoodedHelper_actualizador.exe) y el juego falso
function Get-Nuestros {
    @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $p = $null; try { $p = $_.Path } catch { }
        $p -and ($p.StartsWith($TMP, [StringComparison]::OrdinalIgnoreCase) -or
            ($p.StartsWith($TEMPUPD, [StringComparison]::OrdinalIgnoreCase) -and $_.ProcessName -like 'HoodedHelper*'))
    })
}
function Stop-Nuestros {
    foreach ($p in Get-Nuestros) { try { $p.Kill(); $p.WaitForExit(5000) | Out-Null } catch { } }
}
function Get-HHInstalado {
    @(Get-Nuestros | Where-Object { $_.Path -ieq (Join-Path $INST 'HoodedHelper.exe') })
}
function Get-CmdLine([int]$procId) {
    try { (Get-CimInstance Win32_Process -Filter "ProcessId=$procId").CommandLine } catch { '' }
}
function Get-Version([string]$exe) { (Get-Item -LiteralPath $exe).VersionInfo.FileVersion }
function Read-Estado {
    $m = @{}
    $f = Join-Path $INST 'estado\actualizacion_programa.txt'
    if (Test-Path -LiteralPath $f) {
        foreach ($l in [IO.File]::ReadAllLines($f, $utf8)) { if ($l -match '^([^#=]+)=(.*)$') { $m[$Matches[1]] = $Matches[2] } }
    }
    return $m
}
function Format-Estado { ((Read-Estado).GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join '; ' }
function Read-Errores {
    $f = Join-Path $INST 'errores.txt'
    if (Test-Path -LiteralPath $f) { [IO.File]::ReadAllText($f, $utf8) } else { '' }
}
# SHA-256 de todos los archivos del programa (sin estado\, backup\ ni errores.txt)
function Get-Huella {
    $m = @{}
    Get-ChildItem -LiteralPath $INST -Recurse -File | ForEach-Object {
        $rel = $_.FullName.Substring($INST.Length + 1)
        if ($rel -notmatch '^(estado|backup)\\' -and $rel -ne 'errores.txt') { $m[$rel] = (Get-FileHash -LiteralPath $_.FullName).Hash }
    }
    return $m
}
function Compare-Huella($a, $b) {
    $dif = @()
    foreach ($k in $a.Keys) { if (-not $b.ContainsKey($k) -or $b[$k] -ne $a[$k]) { $dif += $k } }
    foreach ($k in $b.Keys) { if (-not $a.ContainsKey($k)) { $dif += "+$k" } }
    return $dif
}

# Copia el código del repo y lo compila con tools\compilar.bat (ZIPVER) -> carpeta dist de la copia
function Build-Copia([string]$destino, [string]$version, [string]$zipver, [scriptblock]$retocar) {
    New-Item -ItemType Directory -Force $destino | Out-Null
    foreach ($d in 'lib', 'lang', 'data', 'builds', 'assets', 'consejos', 'tools') {
        $o = Join-Path $ROOT $d
        if (Test-Path -LiteralPath $o) {
            & robocopy.exe $o (Join-Path $destino $d) /E /NJH /NJS /NFL /NDL /XF errores.txt zonas_desconocidas.txt frases_desconocidas.txt | Out-Null
            if ($LASTEXITCODE -ge 8) { throw "robocopy $d ($LASTEXITCODE)" }
        }
    }
    foreach ($f in 'HoodedHelper.ahk', 'LEEME.md', 'config.ini', 'mis_notas.txt', 'mis_notas_en.txt') {
        $o = Join-Path $ROOT $f
        if (Test-Path -LiteralPath $o) { Copy-Item -LiteralPath $o -Destination $destino }
    }
    $ahk = Join-Path $destino 'HoodedHelper.ahk'
    $txt = [IO.File]::ReadAllText($ahk, $utf8)
    $txt = [regex]::Replace($txt, '(?m)^(\s*;@Ahk2Exe-SetVersion\s+)\S+', '${1}' + $version)
    [IO.File]::WriteAllText($ahk, $txt, (New-Object System.Text.UTF8Encoding($true)))
    if ($retocar) { & $retocar $destino }
    $env:ZIPVER = $zipver
    $salida = & cmd.exe /c "`"$destino\tools\compilar.bat`"" 2>&1
    $code = $LASTEXITCODE
    Remove-Item Env:\ZIPVER -ErrorAction SilentlyContinue
    if ($code -ne 0) { $salida | ForEach-Object { Write-Output "   $_" }; throw "compilar.bat ($version) ha fallado: $code" }
    return (Join-Path $destino 'dist')
}

$srv = $null
$bloqueo = $null
$envAntes = @{ U = $env:HH_PRUEBAS_URL_RELEASES; L = $env:HH_PRUEBAS_SIN_LOG; J = $env:HH_PRUEBAS_RUTA_JUEGO; K = $env:HH_PRUEBAS_CLAVE_FIRMA; S = $env:HH_PRUEBAS_SIN_FIRMA }
$FIRMAR = Join-Path $ROOT 'tools\firmar_release.ps1'
$CLAVE_PRIV = Join-Path $HERE 'fixtures\firma_prueba\clave_privada_SOLO_PRUEBA.xml'
$CLAVE_OTRA = Join-Path $HERE 'fixtures\firma_prueba\clave_privada_SOLO_PRUEBA_otra.xml'
$CLAVE_PUB = ([IO.File]::ReadAllText((Join-Path $HERE 'fixtures\firma_prueba\clave_publica_SOLO_PRUEBA.txt'))).Trim([char]0xFEFF, ' ', "`r", "`n")
try {
    # ------------------------------------------------------------ 1) compilar las dos versiones
    $sv = Select-String -LiteralPath (Join-Path $ROOT 'HoodedHelper.ahk') -Pattern '^\s*;@Ahk2Exe-SetVersion\s+(\S+)' | Select-Object -First 1
    $VACT = $sv.Matches[0].Groups[1].Value                     # 1.2.0
    $ZACT = $VACT -replace '(\.0)+$', ''                        # 1.2
    Info "compilando la versión actual ($VACT) y la 9.9.9 en $TMP"
    $distAct = Build-Copia (Join-Path $TMP 'src_actual') $VACT $ZACT $null
    $dist999 = Build-Copia (Join-Path $TMP 'src_999') '9.9.9' '9.9.9' {
        param($d)
        [IO.File]::WriteAllText((Join-Path $d 'lib\marcador_999.txt'), "versión 9.9.9 de prueba`n", $utf8)
        # escenario e): con fallar_al_arrancar.txt junto al exe, App.Start lanza una excepción (como un error
        # de carga: diálogo de AutoHotkey con el proceso vivo y sin la marca arrancada=<pid>)
        $f = Join-Path $d 'HoodedHelper.ahk'
        $t = [IO.File]::ReadAllText($f, $utf8)
        $t2 = ([regex]'(?m)^(\s*static Start\(\) \{\r?\n)').Replace($t, ('$1        if FileExist(A_ScriptDir "\fallar_al_arrancar.txt")' + "`r`n" + '            throw Error("fallo de arranque de prueba")' + "`r`n"), 1)
        if ($t2 -eq $t) { throw 'no encuentro App.Start() para el escenario e)' }
        [IO.File]::WriteAllText($f, $t2, (New-Object System.Text.UTF8Encoding($true)))
    }
    $zip999 = Join-Path $dist999 'HoodedHelper_v9.9.9.zip'
    Check 'compilar.bat genera el zip 9.9.9' (Test-Path -LiteralPath $zip999)
    $sums999 = Join-Path $dist999 'SHA256SUMS.txt'
    Check 'compilar.bat genera SHA256SUMS.txt' (Test-Path -LiteralPath $sums999)
    $hash999 = (Get-FileHash -LiteralPath $zip999 -Algorithm SHA256).Hash.ToLower()
    $lineaSums = if (Test-Path -LiteralPath $sums999) { [IO.File]::ReadAllText($sums999, $utf8) } else { '' }
    Check 'SHA256SUMS.txt = "sha256  HoodedHelper_v9.9.9.zip"' ($lineaSums -ceq "$hash999  HoodedHelper_v9.9.9.zip`n") "[$lineaSums]"
    Check "exe actual con versión $VACT" ((Get-Version (Join-Path $distAct 'HoodedHelper\HoodedHelper.exe')) -eq $VACT)

    # ------------------------------------------------------------ 2) «GitHub» local
    $SRVDIR = Join-Path $TMP 'srv'
    New-Item -ItemType Directory -Force (Join-Path $SRVDIR 'api\releases'), (Join-Path $SRVDIR 'download') | Out-Null
    Copy-Item -LiteralPath $zip999 -Destination (Join-Path $SRVDIR 'download')
    $l = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
    $l.Start(); $PORT = $l.LocalEndpoint.Port; $l.Stop()
    $BASE = "http://127.0.0.1:$PORT"
    $zipLen = (Get-Item -LiteralPath $zip999).Length
    $json = '{"tag_name":"9.9.9","name":"v9.9.9","draft":false,"prerelease":false,' +
        '"html_url":"https://github.com/DavidFernandezCano/Hooded-Helper/releases/tag/9.9.9","assets":[' +
        '{"name":"HoodedHelper_v9.9.9.zip","size":' + $zipLen + ',"browser_download_url":"' + $BASE + '/download/HoodedHelper_v9.9.9.zip"},' +
        '{"name":"SHA256SUMS.txt","size":90,"browser_download_url":"' + $BASE + '/download/SHA256SUMS.txt"},' +
        '{"name":"SHA256SUMS.txt.sig","size":600,"browser_download_url":"' + $BASE + '/download/SHA256SUMS.txt.sig"}]}'
    [IO.File]::WriteAllText((Join-Path $SRVDIR 'api\releases\latest'), $json, $utf8)
    # SHA256SUMS.txt + su firma (.sig) con la clave de prueba (u otra, para el escenario de firma mala)
    function Set-Sums([string]$hash, [string]$clave = $CLAVE_PRIV) {
        $s = Join-Path $SRVDIR 'download\SHA256SUMS.txt'
        [IO.File]::WriteAllText($s, "$hash  HoodedHelper_v9.9.9.zip`n", $utf8)
        $o = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $FIRMAR -Archivo $s -Clave $clave -SinComprobarRepo 2>&1
        if ($LASTEXITCODE -ne 0) { $o | ForEach-Object { Write-Output "   $_" }; throw "firmar_release.ps1 ha fallado ($LASTEXITCODE)" }
    }
    $httpLog = Join-Path $TMP 'http.log'
    $srv = Start-Process -FilePath $PY -PassThru -WindowStyle Hidden `
        -ArgumentList ('-m http.server ' + $PORT + ' --bind 127.0.0.1 -d "' + $SRVDIR + '"') `
        -RedirectStandardError $httpLog -RedirectStandardOutput (Join-Path $TMP 'http.out')
    if (-not (Wait-Until { $c = New-Object System.Net.Sockets.TcpClient('127.0.0.1', $PORT); $c.Close(); $true } 10)) {
        throw "no arranca python -m http.server en el puerto $PORT"
    }
    function Get-Peticiones([string]$patron) {
        @(Get-Content -LiteralPath $httpLog -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object { $_ -match $patron }).Count
    }

    # ------------------------------------------------------------ 3) instalación del usuario
    $INST = Join-Path $TMP 'instalado\Hooded Helper'
    New-Item -ItemType Directory -Force (Split-Path $INST) | Out-Null
    Copy-Item -LiteralPath (Join-Path $distAct 'HoodedHelper') -Destination $INST -Recurse
    $cfg = Join-Path $INST 'config.ini'
    $t = [IO.File]::ReadAllText($cfg, [Text.Encoding]::Unicode)
    $t = $t -replace '(?m)^asistenteHecho=.*$', 'asistenteHecho=1' `
            -replace '(?m)^url=https://raw\.githubusercontent\.com\S*', "url=$BASE/datos" `
            -replace '(?m)^programa=.*$', 'programa=auto'
    $t = $t -replace '(?m)^liga=.*$', 'liga=Liga de prueba del usuario'
    [IO.File]::WriteAllText($cfg, $t, [Text.Encoding]::Unicode)
    New-Item -ItemType Directory -Force (Join-Path $INST 'estado') | Out-Null
    [IO.File]::WriteAllText((Join-Path $INST 'estado\aviso_aceptado.txt'), '2026-12-11 10:00', $utf8)
    [IO.File]::WriteAllText((Join-Path $INST 'estado\prueba_usuario.txt'), 'no tocar', $utf8)
    [IO.File]::AppendAllText((Join-Path $INST 'mis_notas.txt'), "`r`n[nivel 5]`r`nNota del usuario de prueba`r`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $INST 'builds\Mi_build_usuario.json'), '{"formato":"hooded-helper-build"}', $utf8)
    [IO.File]::WriteAllText((Join-Path $INST 'data\version.txt'), "2099.01.01-1`n", $utf8)
    $protegidos = @('mis_notas.txt', 'estado\prueba_usuario.txt', 'estado\aviso_aceptado.txt', 'builds\Mi_build_usuario.json', 'data\version.txt')
    $hProt = @{}
    foreach ($f in $protegidos) { $hProt[$f] = (Get-FileHash -LiteralPath (Join-Path $INST $f)).Hash }

    $env:HH_PRUEBAS_URL_RELEASES = "$BASE/api/releases/latest"
    $env:HH_PRUEBAS_SIN_LOG = '1'
    $env:HH_PRUEBAS_RUTA_JUEGO = $TMP      # un PoE2 real abierto en el PC no cuenta (solo el falso de abajo)
    $env:HH_PRUEBAS_CLAVE_FIRMA = $CLAVE_PUB
    Remove-Item Env:\HH_PRUEBAS_SIN_FIRMA -ErrorAction SilentlyContinue
    $exeInst = Join-Path $INST 'HoodedHelper.exe'
    $marca = Join-Path $INST '.hh_pruebas'
    Set-Sums $hash999

    # ------------------------------------------------------------ 0) sin marcador
    Info '0) sin el marcador .hh_pruebas: se ignoran HH_PRUEBAS_URL_RELEASES y compañía'
    Check '0) el zip de la release no trae .hh_pruebas' (-not (Test-Path -LiteralPath $marca))
    $p = Start-Process -FilePath $exeInst -WorkingDirectory $INST -PassThru
    Start-Sleep -Seconds 12
    Check '0) no consulta el «GitHub» local' ((Get-Peticiones 'GET /api/releases/latest') -eq 0)
    Check '0) el programa sigue abierto' (-not $p.HasExited)
    Stop-Nuestros
    [IO.File]::WriteAllText($marca, "marcador de pruebas`n", $utf8)

    # ------------------------------------------------------------ a) juego abierto
    Info 'a) juego abierto: no se actualiza'
    Set-Sums $hash999
    $juegoDir = Join-Path $TMP 'Steam\Path of Exile 2'
    New-Item -ItemType Directory -Force $juegoDir | Out-Null
    Copy-Item -LiteralPath $AHK -Destination (Join-Path $juegoDir 'PathOfExile.exe')
    [IO.File]::WriteAllText((Join-Path $juegoDir 'espera.ahk'), "#Requires AutoHotkey v2.0`nSleep(180000)`n", $utf8)
    $juego = Start-Process -FilePath (Join-Path $juegoDir 'PathOfExile.exe') -ArgumentList ('"' + (Join-Path $juegoDir 'espera.ahk') + '"') -PassThru
    Start-Sleep -Milliseconds 800
    $p = Start-Process -FilePath $exeInst -WorkingDirectory $INST -PassThru
    $consulta = Wait-Until { (Get-Peticiones 'GET /api/releases/latest') -ge 1 } 40
    Check 'a) consulta la API de releases (servidor local)' $consulta
    Start-Sleep -Seconds 8
    Check 'a) no descarga el zip' ((Get-Peticiones 'GET /download/') -eq 0)
    Check "a) sigue la versión $VACT" ((Get-Version $exeInst) -eq $VACT)
    Check 'a) el programa sigue abierto (no se ha cerrado para actualizar)' (-not $p.HasExited)
    Check 'a) no cuenta intento' (-not (Read-Estado).ContainsKey('intentos') -or (Read-Estado)['intentos'] -in @('', '0'))
    Stop-Nuestros
    try { $juego.Kill() } catch { }

    # ------------------------------------------------------------ a2) exe renombrado
    Info 'a2) exe renombrado («HoodedHelper (1).exe»): solo avisa, no se cierra'
    $exeRen = Join-Path $INST 'HoodedHelper (1).exe'
    Move-Item -LiteralPath $exeInst -Destination $exeRen
    $api0 = Get-Peticiones 'GET /api/releases/latest'
    $p = Start-Process -FilePath $exeRen -WorkingDirectory $INST -PassThru
    $ok = Wait-Until { (Read-Errores) -match 'se llama' } 40
    Check 'a2) errores.txt: el programa se llama distinto' $ok ((Read-Errores) + ' | estado: ' + (Format-Estado))
    Check 'a2) ha consultado la API' ((Get-Peticiones 'GET /api/releases/latest') -gt $api0)
    Start-Sleep -Seconds 4
    Check 'a2) no descarga nada' ((Get-Peticiones 'GET /download/') -eq 0)
    Check 'a2) sigue abierto (no se ha cerrado para instalar)' (-not $p.HasExited)
    Check 'a2) decisión: avisar' ((Read-Estado)['decision'] -like 'avisar*') ((Read-Estado)['decision'])
    Stop-Nuestros
    Move-Item -LiteralPath $exeRen -Destination $exeInst

    # ------------------------------------------------------------ a3) backup\ no escribible
    Info 'a3) no se puede escribir en backup\: solo avisa, no se cierra'
    $bkFile = Join-Path $INST 'backup'
    [IO.File]::WriteAllText($bkFile, 'soy un archivo', $utf8)
    $p = Start-Process -FilePath $exeInst -WorkingDirectory $INST -PassThru
    $ok = Wait-Until { (Read-Errores) -match 'No se puede escribir en' } 40
    Check 'a3) errores.txt: no se puede escribir' $ok ((Read-Errores) + ' | estado: ' + (Format-Estado))
    Start-Sleep -Seconds 4
    Check 'a3) no descarga nada' ((Get-Peticiones 'GET /download/') -eq 0)
    Check 'a3) sigue abierto' (-not $p.HasExited)
    Check 'a3) no cuenta intento' (-not (Read-Estado).ContainsKey('intentos') -or (Read-Estado)['intentos'] -in @('', '0'))
    Stop-Nuestros
    Remove-Item -LiteralPath $bkFile -Force

    # ------------------------------------------------------------ b) hash malo
    Info 'b) SHA256SUMS.txt con un hash malo: no se actualiza'
    Set-Sums ('0' * 64)
    $p = Start-Process -FilePath $exeInst -WorkingDirectory $INST -PassThru
    $ok = Wait-Until { (Read-Errores) -match 'no coincide con SHA256SUMS' } 60
    Check 'b) errores.txt: el SHA-256 no coincide' $ok ((Read-Errores) + ' | estado: ' + (Format-Estado))
    Check 'b) ha descargado el zip' ((Get-Peticiones 'GET /download/HoodedHelper_v9\.9\.9\.zip') -ge 1)
    Start-Sleep -Seconds 3
    Check "b) sigue la versión $VACT" ((Get-Version $exeInst) -eq $VACT)
    Check 'b) el mismo proceso sigue abierto' (-not $p.HasExited)
    Check 'b) intentos = 1' ((Read-Estado)['intentos'] -eq '1') ((Read-Estado)['intentos'])
    # backup\ puede existir vacía (la comprobación de escritura del punto 5 la crea): no debe haber copias
    Check 'b) no hay copia de seguridad' (@(Get-ChildItem -LiteralPath (Join-Path $INST 'backup') -Directory -Filter 'programa_*' -ErrorAction SilentlyContinue).Count -eq 0)
    Stop-Nuestros

    # ------------------------------------------------------------ b2) firma mala
    Info 'b2) SHA256SUMS.txt.sig de otra clave: no se instala y pasa a solo avisar'
    Set-Sums $hash999 $CLAVE_OTRA
    $p = Start-Process -FilePath $exeInst -WorkingDirectory $INST -PassThru
    $ok = Wait-Until { (Read-Errores) -match 'Firma de SHA256SUMS.txt no v' } 60
    Check 'b2) errores.txt: firma no válida' $ok ((Read-Errores) + ' | estado: ' + (Format-Estado))
    Check 'b2) descarga la firma' ((Get-Peticiones 'GET /download/SHA256SUMS\.txt\.sig') -ge 1)
    Check 'b2) no descarga el zip' ((Get-Peticiones 'GET /download/HoodedHelper_v9\.9\.9\.zip') -eq 1)
    $ok = Wait-Until { (Read-Estado)['decision'] -like 'avisar*' } 20
    Check 'b2) sin reintentos: esa versión pasa a avisar' ($ok -and [int]((Read-Estado)['intentos']) -ge 3) (Format-Estado)
    Check 'b2) sigue abierto' (-not $p.HasExited)
    Stop-Nuestros
    Remove-Item -LiteralPath (Join-Path $INST 'estado\actualizacion_programa.txt') -Force
    Set-Sums $hash999

    # ------------------------------------------------------------ c) fallo a medias -> restaura
    Info 'c) archivo bloqueado: se restaura y se vuelve a abrir la versión vieja'
    Set-Sums $hash999
    $huellaAntes = Get-Huella
    $bloqueo = [IO.File]::Open((Join-Path $INST 'lib\Json.ahk'), 'Open', 'Read', 'Read')
    $p = Start-Process -FilePath $exeInst -WorkingDirectory $INST -PassThru
    $ok = Wait-Until { (Read-Errores) -match 'se ha restaurado la copia de seguridad' } 120
    Check 'c) errores.txt: restaurada la copia' $ok (Read-Errores)
    Check 'c) el programa viejo se cerró para instalar' ($p.HasExited)
    $vuelto = Wait-Until { @(Get-HHInstalado | Where-Object { $_.Id -ne $p.Id }).Count -ge 1 } 20
    Check 'c) se vuelve a abrir el programa' $vuelto
    $hh = @(Get-HHInstalado)
    if ($hh.Count) { Check 'c) ...con /sin-actualizar' ((Get-CmdLine $hh[0].Id) -match '/sin-actualizar') (Get-CmdLine $hh[0].Id) }
    Check "c) sigue la versión $VACT" ((Get-Version $exeInst) -eq $VACT)
    $bloqueo.Close(); $bloqueo = $null
    $dif = Compare-Huella $huellaAntes (Get-Huella)
    Check 'c) todos los archivos del programa como antes' ($dif.Count -eq 0) ($dif -join ', ')
    Check 'c) intentos = 1 (tras b2 se ha vaciado el estado)' ((Read-Estado)['intentos'] -eq '1') ((Read-Estado)['intentos'])
    Start-Sleep -Seconds 12
    Check 'c) sin bucle: no vuelve a descargar' ((Get-Peticiones 'GET /download/HoodedHelper_v9\.9\.9\.zip') -eq 2)
    Check "c) sin bucle: sigue la $VACT abierta" ((Get-Version $exeInst) -eq $VACT -and @(Get-HHInstalado).Count -eq 1)
    Check 'c) el aviso de «no se pudo» se ha dado (fallida vaciada)' ((Read-Estado)['fallida'] -eq '') ((Read-Estado)['fallida'])
    Stop-Nuestros

    # ------------------------------------------------------------ e) la nueva falla al cargar
    Info 'e) la 9.9.9 falla al cargar (diálogo de error, proceso vivo): se cierra, se restaura y vuelve la vieja'
    Remove-Item -LiteralPath (Join-Path $INST 'backup') -Recurse -Force -ErrorAction SilentlyContinue
    $fallar = Join-Path $INST 'fallar_al_arrancar.txt'
    [IO.File]::WriteAllText($fallar, 'escenario e', $utf8)
    $huellaAntes = Get-Huella
    $p = Start-Process -FilePath $exeInst -WorkingDirectory $INST -PassThru
    $ok = Wait-Until { (Read-Errores) -match 'no ha terminado de arrancar' } 150
    Check 'e) errores.txt: la nueva no ha terminado de arrancar' $ok ((Read-Errores) + ' | estado: ' + (Format-Estado))
    Check 'e) el programa viejo se cerró para instalar' ($p.HasExited)
    $vuelto = Wait-Until { $h = @(Get-HHInstalado); $h.Count -eq 1 -and (Get-CmdLine $h[0].Id) -match '/sin-actualizar' } 30
    Check 'e) solo queda la vieja, abierta con /sin-actualizar (la 9.9.9 colgada se ha cerrado)' $vuelto ((@(Get-HHInstalado) | ForEach-Object { Get-CmdLine $_.Id }) -join ' | ')
    Check "e) sigue la versión $VACT" ((Get-Version $exeInst) -eq $VACT)
    $dif = Compare-Huella $huellaAntes (Get-Huella)
    Check 'e) todos los archivos del programa como antes' ($dif.Count -eq 0) ($dif -join ', ')
    Check 'e) intentos = 2' ((Read-Estado)['intentos'] -eq '2') ((Read-Estado)['intentos'])
    Stop-Nuestros
    Remove-Item -LiteralPath $fallar -Force

    # ------------------------------------------------------------ d) todo bien
    Info 'd) se actualiza sola'
    Remove-Item -LiteralPath (Join-Path $INST 'backup') -Recurse -Force -ErrorAction SilentlyContinue
    $p = Start-Process -FilePath $exeInst -WorkingDirectory $INST -PassThru
    $ok = Wait-Until { (Get-Version $exeInst) -eq '9.9.9' -and @(Get-HHInstalado).Count -ge 1 } 120
    Check 'd) HoodedHelper.exe pasa a la 9.9.9 y se vuelve a abrir' $ok (Read-Errores)
    Check 'd) el programa viejo se cerró' ($p.HasExited)
    Check 'd) marcador de la versión nueva' (Test-Path -LiteralPath (Join-Path $INST 'lib\marcador_999.txt'))
    foreach ($f in $protegidos) {
        Check "d) se conserva $f" ((Get-FileHash -LiteralPath (Join-Path $INST $f)).Hash -eq $hProt[$f])
    }
    # config.ini lo puede reescribir el propio programa (claves nuevas): se mira lo que puso el usuario
    $t = [IO.File]::ReadAllText($cfg, [Text.Encoding]::Unicode)
    Check 'd) se conserva config.ini (liga y url del usuario)' ($t -match '(?m)^liga=Liga de prueba del usuario' -and $t -match ('(?m)^url=' + [regex]::Escape("$BASE/datos")))
    $copias = @(Get-ChildItem -LiteralPath (Join-Path $INST 'backup') -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -like "programa_$($ZACT)_*" })
    Check "d) copia de seguridad backup\programa_$($ZACT)_<fecha>" ($copias.Count -eq 1)
    if ($copias.Count) {
        Check 'd) la copia tiene el exe viejo' ((Get-Version (Join-Path $copias[0].FullName 'HoodedHelper.exe')) -eq $VACT)
        Check 'd) la copia no tiene config.ini' (-not (Test-Path -LiteralPath (Join-Path $copias[0].FullName 'config.ini')))
    }
    Start-Sleep -Seconds 10
    $hh = @(Get-HHInstalado)
    Check 'd) la 9.9.9 sigue abierta' ($hh.Count -eq 1)
    if ($hh.Count) { Check 'd) ...abierta con /actualizado' ((Get-CmdLine $hh[0].Id) -match '/actualizado') }
    $e = Read-Estado
    Check 'd) estado: 3.er intento, desde la vieja, aviso «actualizado» dado' ($e['intentos'] -eq '3' -and $e['desde'] -like "$ZACT*" -and $e['instalada'] -eq '') (($e.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join '; ')
    Check 'd) el instalador temporal ha terminado' (@(Get-Nuestros | Where-Object { $_.ProcessName -like 'HoodedHelper_actualizador*' }).Count -eq 0)
    Check 'd) la nueva no vuelve a descargar' ((Get-Peticiones 'GET /download/HoodedHelper_v9\.9\.9\.zip') -eq 4)
    Check 'd) estado: arrancada = pid de la 9.9.9' ($hh.Count -and $e['arrancada'] -eq [string]$hh[0].Id) ($e['arrancada'])
    Stop-Nuestros
}
catch {
    Fail "excepción: $($_.Exception.Message) (línea $($_.InvocationInfo.ScriptLineNumber))"
}
finally {
    if ($bloqueo) { try { $bloqueo.Close() } catch { } }
    Stop-Nuestros
    if ($srv -and -not $srv.HasExited) { Stop-Process -Id $srv.Id -Force -ErrorAction SilentlyContinue }
    $env:HH_PRUEBAS_URL_RELEASES = $envAntes.U
    $env:HH_PRUEBAS_SIN_LOG = $envAntes.L
    $env:HH_PRUEBAS_RUTA_JUEGO = $envAntes.J
    $env:HH_PRUEBAS_CLAVE_FIRMA = $envAntes.K
    $env:HH_PRUEBAS_SIN_FIRMA = $envAntes.S
    Start-Sleep -Milliseconds 500
    Remove-Item -LiteralPath $TMP -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Output ''
if ($rc -eq 0) { Write-Output 'TEST_AUTOUPDATE OK' } else { Write-Output "TEST_AUTOUPDATE FALLOS (rc=$rc)" }
exit $rc
