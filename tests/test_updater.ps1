# test_updater.ps1 — prueba completa del actualizador en Windows (PowerShell 5.1):
#   1) sirve un "repositorio" con python -m http.server en 127.0.0.1:<puerto libre>
#   2) ejecuta tests\test_updater.ahk (Check/Apply por HTTP, hash malo, rutas maliciosas, backup...)
#   3) genera el manifest del mismo repositorio con tools\generar_manifest.py y comprueba que
#      lista exactamente los mismos archivos, tamaños y SHA-256 que el manifest2.txt que deja
#      test_updater.ahk (calculados con Updater.Sha256File, bcrypt) y que excluye lib/, config.ini,
#      mis_notas.txt, estado/, .exe y data/version.txt.
# Uso: powershell -ExecutionPolicy Bypass -File tests\test_updater.ps1   (código de salida 0 = todo OK)
# Variables opcionales: $env:AHK_EXE (AutoHotkey64.exe) y $env:PYTHON_EXE.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$utf8 = New-Object System.Text.UTF8Encoding($false)

$HERE = Split-Path -Parent $MyInvocation.MyCommand.Path
$ROOT = Split-Path -Parent $HERE
$AHK = if ($env:AHK_EXE) { $env:AHK_EXE } else { 'C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe' }
$PY = if ($env:PYTHON_EXE) { $env:PYTHON_EXE } else { 'python' }
$env:PYTHONIOENCODING = 'utf-8'   # que los avisos de generar_manifest.py salgan en UTF-8

function Quote-Arg([string]$s) {
    # comillas para la línea de órdenes de Windows (las rutas no acaban en \)
    return '"' + $s.Replace('"', '\"') + '"'
}

# Ejecuta un programa y devuelve @{Code; Out; Err; TimedOut} con stdout/stderr en UTF-8.
function Run-Proc([string]$exe, [string[]]$argumentos, [int]$timeoutMs = 120000) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $exe
    $psi.Arguments = ($argumentos | ForEach-Object { Quote-Arg $_ }) -join ' '
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $psi.CreateNoWindow = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $tOut = $p.StandardOutput.ReadToEndAsync()
    $tErr = $p.StandardError.ReadToEndAsync()
    $timedOut = -not $p.WaitForExit($timeoutMs)
    if ($timedOut) { try { $p.Kill() } catch {} ; $p.WaitForExit(5000) | Out-Null }
    else { $p.WaitForExit() }   # vacía los lectores asíncronos
    return @{ Code = $(if ($timedOut) { -1 } else { $p.ExitCode }); Out = $tOut.Result; Err = $tErr.Result; TimedOut = $timedOut }
}

$rc = 0
function Pass([string]$m) { Write-Output "PASS $m" }
function Fail([string]$m) { Write-Output "FAIL $m"; $script:rc = 1 }
function Lineas-Archivo([string]$ruta) {
    @([System.IO.File]::ReadAllLines($ruta, $utf8) | Where-Object { $_ -like 'archivo=*' } | Sort-Object -CaseSensitive)
}

$TMP = Join-Path $env:TEMP ('hh_upd_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$REPO = Join-Path $TMP 'repo'
$WORK = Join-Path $TMP 'work'
New-Item -ItemType Directory -Force $REPO, $WORK | Out-Null

# puerto libre
$l = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
$l.Start(); $PORT = $l.LocalEndpoint.Port; $l.Stop()

$srv = $null
try {
    $httpLog = Join-Path $TMP 'http.log'
    $srv = Start-Process -FilePath $PY -PassThru -WindowStyle Hidden `
        -ArgumentList ('-m http.server ' + $PORT + ' --bind 127.0.0.1 -d ' + (Quote-Arg $REPO)) `
        -RedirectStandardError $httpLog -RedirectStandardOutput (Join-Path $TMP 'http.out')
    # esperar a que el servidor escuche (máx. 10 s)
    $listo = $false
    for ($i = 0; $i -lt 50 -and -not $listo; $i++) {
        try { $c = New-Object System.Net.Sockets.TcpClient('127.0.0.1', $PORT); $c.Close(); $listo = $true }
        catch { Start-Sleep -Milliseconds 200 }
    }
    if (-not $listo) { Fail "no arranca python -m http.server en el puerto $PORT" }

    # 2) test_updater.ahk
    $r = Run-Proc $AHK @('/ErrorStdOut=UTF-8', (Join-Path $HERE 'test_updater.ahk'), "http://127.0.0.1:$PORT", $REPO, $WORK) 90000
    Write-Output $r.Out.TrimEnd()
    if ($r.Err.Trim()) { Write-Output $r.Err.TrimEnd() }
    if ($r.TimedOut) { Fail 'test_updater.ahk no terminó en 90 s' }
    elseif ($r.Code -ne 0) { Fail "test_updater.ahk salió con código $($r.Code)" }
    else { Pass 'test_updater.ahk (código 0)' }

    Stop-Process -Id $srv.Id -Force -ErrorAction SilentlyContinue; $srv.WaitForExit(5000) | Out-Null
    $gets = @(Get-Content -LiteralPath $httpLog -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object { $_ -match '"GET ' }).Count
    Write-Output "--- peticiones HTTP servidas: $gets"

    # 3) comparar con generar_manifest.py (el .ahk deja en el repo manifest2.txt, que es lo que lee
    #    Updater.ahk v1.1+ y lo que genera el script por defecto; manifest.txt queda congelado)
    $gen = Join-Path $ROOT 'tools\generar_manifest.py'
    $mPy = Join-Path $TMP 'm_py.txt'
    $g = Run-Proc $PY @($gen, $REPO, '--version', '2026.12.11-1', '--notas', 'Actos 5 y 6 de la 1.0', '--salida', $mPy)
    $mAhk = Join-Path $REPO 'manifest2.txt'
    if (-not (Test-Path -LiteralPath $mAhk) -or -not (Test-Path -LiteralPath $mPy)) {
        Fail "falta un manifest (ahk: $(Test-Path -LiteralPath $mAhk), py: $(Test-Path -LiteralPath $mPy)) $($g.Err)"
    } else {
        $aAhk = Lineas-Archivo $mAhk
        $aPy = Lineas-Archivo $mPy
        $dif = Compare-Object $aAhk $aPy -CaseSensitive
        if ($aPy.Count -gt 0 -and -not $dif) {
            Pass "generar_manifest.py = hashes/tamaños de Updater.ahk ($($aPy.Count) archivos)"
        } else {
            Fail 'generar_manifest.py difiere de Updater.ahk'
            $dif | ForEach-Object { Write-Output ("   " + $(if ($_.SideIndicator -eq '<=') { 'solo ahk: ' } else { 'solo py:  ' }) + $_.InputObject) }
        }
        $todo = [System.IO.File]::ReadAllLines($mPy, $utf8)
        if (($todo -ccontains 'version=2026.12.11-1') -and ($todo -ccontains 'notas=Actos 5 y 6 de la 1.0')) {
            Pass 'generar_manifest.py: version y notas'
        } else { Fail 'generar_manifest.py: version/notas' }
        if (@($aPy | Where-Object { $_ -match '(?i)lib/|config\.ini|mis_notas|estado/|\.exe|version\.txt' }).Count -gt 0) {
            Fail 'generar_manifest.py incluye archivos prohibidos'
        } else {
            Pass 'generar_manifest.py excluye lib/, config.ini, mis_notas.txt, estado/, .exe, version.txt'
        }
    }
    if ($g.Err -match 'malo\.exe: extensión ejecutable') { Pass 'aviso de .exe omitido' }
    else { Fail "aviso .exe (stderr: $($g.Err.Trim()))" }

    # versión automática (sin --version): fecha de hoy, -2 si ya hay un manifest de hoy con -1
    $HOY = Get-Date -Format 'yyyy.MM.dd'
    $mAuto = Join-Path $TMP 'm_auto.txt'
    Run-Proc $PY @($gen, $REPO, '--salida', $mAuto) | Out-Null
    Run-Proc $PY @($gen, $REPO, '--salida', $mAuto) | Out-Null
    if ((Test-Path -LiteralPath $mAuto) -and ([System.IO.File]::ReadAllLines($mAuto, $utf8) -ccontains "version=$HOY-2")) {
        Pass "versión automática $HOY-2"
    } else { Fail 'versión automática' }
}
catch {
    Fail "excepción: $($_.Exception.Message)"
}
finally {
    if ($srv -and -not $srv.HasExited) { Stop-Process -Id $srv.Id -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Milliseconds 300
    Remove-Item -LiteralPath $TMP -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Output ''
if ($rc -eq 0) { Write-Output 'TEST_UPDATER OK' } else { Write-Output "TEST_UPDATER FALLOS (rc=$rc)" }
exit $rc
