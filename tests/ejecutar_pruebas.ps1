<#
.SYNOPSIS
    Ejecuta las pruebas de Hooded Helper en Windows (AutoHotkey v2, Python y PowerShell).

.DESCRIPTION
    Lanza en serie (nunca en paralelo: las demos abren ventanas y comprueban el foco) los test_*.ahk,
    las demo_*.ahk, la prueba de tools\validar_build.py y, si existen, tests\test_updater.ps1 y
    tests\integracion.ps1. Cada prueba se da por fallida si: el código de salida no es 0, imprime
    alguna línea que empieza por FAIL o FALLO, se pasa del tiempo máximo o escribe algo en stderr.
    Al final saca una tabla resumen y sale con 0 (todo bien) o 1 (algún fallo).

    Por defecto todo corre en un escritorio Win32 aparte ('hh_pruebas_<PID>') que nunca se muestra: no aparece
    nada en pantalla y se puede seguir usando el ordenador. Con -Visible corre en el escritorio normal.

.PARAMETER Ahk
    Ruta de AutoHotkey64.exe v2. Si no se da: C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe y luego el PATH.

.PARAMETER Solo
    Filtra las pruebas por nombre (comodines de -like; sin comodines busca la subcadena).
    Admite varios: -Solo test_json,demo_regex

.PARAMETER Capturas
    Crea una carpeta temporal, la pone en AHKCAP_DIR y atiende las peticiones de captura de las demos:
    al ver req_<nombre> guarda la pantalla virtual completa en tests\capturas\<prueba>\<nombre>.png y
    crea done_<nombre>.

.PARAMETER Detalle
    Muestra toda la salida de cada prueba (si no, solo la de las que fallan).

.PARAMETER Visible
    Ejecuta las pruebas en tu escritorio, viendo las ventanas (no toques ratón ni teclado mientras tanto).
    Sin -Visible van al escritorio oculto 'hh_pruebas_<PID>'; allí demo_toasts y demo_regex comprueban el foco con
    GetActiveWindow y simulan clics y teclas con mensajes (ver tests\LEEME.md).

.PARAMETER Timeout
    Segundos máximos por prueba (120 por defecto; integracion.ps1 y test_updater.ps1 tienen más margen).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tests\ejecutar_pruebas.ps1
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tests\ejecutar_pruebas.ps1 -Capturas -Solo demo_buildpanel
#>
[CmdletBinding()]
param(
    [string]$Ahk = '',
    [string[]]$Solo = @(),
    [switch]$Capturas,
    [switch]$Detalle,
    [int]$Timeout = 120,
    [switch]$Visible,
    # Uso interno: lo pone el propio lanzador al relanzarse dentro del escritorio oculto
    [Parameter(DontShow)][switch]$EnEscritorioOculto
)

$ErrorActionPreference = 'Stop'
$tests = $PSScriptRoot
$raiz = Split-Path $tests -Parent
# Uno por ejecución (con el PID): CreateDesktop con un nombre que ya existe abre ese escritorio, y dos
# ejecuciones a la vez en el mismo escritorio se pisarían el foco y los menús
$nombreEscritorio = $(if ($EnEscritorioOculto -and $env:HH_ESCRITORIO_PRUEBAS) { $env:HH_ESCRITORIO_PRUEBAS } else { "hh_pruebas_$PID" })

# ------------------------------------------------------------------ modo oculto (por defecto)
# Se crea un escritorio Win32 aparte (CreateDesktop) en la estación WinSta0 y se relanza este mismo
# script dentro con CreateProcess (STARTUPINFO.lpDesktop). Todo lo que abran las pruebas (ventanas de
# AHK, el programa de la integración...) nace en ese escritorio, que nunca se muestra. La salida vuelve
# por una tubería y aquí se reimprime. Un objeto de trabajo (job) con KILL_ON_JOB_CLOSE garantiza que,
# al acabar o si se corta con Ctrl+C, no queda ningún proceso de las pruebas vivo en el escritorio.
function Invoke-EnEscritorioOculto {
    if (-not ('HoodedHelper.EscritorioOculto' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.IO.Pipes;
using System.Runtime.InteropServices;
using System.Text;
namespace HoodedHelper {
public sealed class EscritorioOculto : IDisposable {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct STARTUPINFO {
        public int cb; public string lpReserved; public string lpDesktop; public string lpTitle;
        public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
        public short wShowWindow, cbReserved2; public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct PROCESS_INFORMATION { public IntPtr hProcess, hThread; public int dwProcessId, dwThreadId; }
    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern IntPtr CreateDesktop(string name, IntPtr dev, IntPtr devmode, int flags, uint access, IntPtr sa);
    [DllImport("user32.dll", SetLastError = true)] static extern bool CloseDesktop(IntPtr h);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool CreateProcess(string app, StringBuilder cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags,
        IntPtr env, string dir, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
    [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr CreateJobObject(IntPtr sa, string name);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool SetInformationJobObject(IntPtr job, int cls, IntPtr info, int len);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr proc);
    [DllImport("kernel32.dll")] static extern uint ResumeThread(IntPtr h);
    [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr h, uint ms);
    [DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr h, out uint code);
    [DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr h, uint code);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);

    IntPtr escritorio, trabajo, proceso;
    AnonymousPipeServerStream tubo;
    public StreamReader Salida;
    public int Pid;

    public static EscritorioOculto Lanzar(string nombre, string linea, string dir) {
        var e = new EscritorioOculto();
        try { e.Iniciar(nombre, linea, dir); } catch { e.Dispose(); throw; }
        return e;
    }

    void Iniciar(string nombre, string linea, string dir) {
        const uint GENERIC_ALL = 0x10000000;
        escritorio = CreateDesktop(nombre, IntPtr.Zero, IntPtr.Zero, 0, GENERIC_ALL, IntPtr.Zero);
        if (escritorio == IntPtr.Zero) throw new InvalidOperationException("CreateDesktop: error " + Marshal.GetLastWin32Error());

        trabajo = CreateJobObject(IntPtr.Zero, null);
        if (trabajo == IntPtr.Zero) throw new InvalidOperationException("CreateJobObject: error " + Marshal.GetLastWin32Error());
        int tam = IntPtr.Size == 8 ? 144 : 112;             // JOBOBJECT_EXTENDED_LIMIT_INFORMATION
        IntPtr info = Marshal.AllocHGlobal(tam);
        try {
            for (int i = 0; i < tam; i++) Marshal.WriteByte(info, i, 0);
            Marshal.WriteInt32(info, 16, 0x2000);           // LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
            if (!SetInformationJobObject(trabajo, 9, info, tam))
                throw new InvalidOperationException("SetInformationJobObject: error " + Marshal.GetLastWin32Error());
        } finally { Marshal.FreeHGlobal(info); }

        tubo = new AnonymousPipeServerStream(PipeDirection.In, HandleInheritability.Inheritable);
        IntPtr hijo = tubo.ClientSafePipeHandle.DangerousGetHandle();
        var si = new STARTUPINFO();
        si.cb = Marshal.SizeOf(typeof(STARTUPINFO));
        si.lpDesktop = "WinSta0\\" + nombre;
        si.dwFlags = 0x100;                                  // STARTF_USESTDHANDLES
        si.hStdOutput = hijo; si.hStdError = hijo;
        PROCESS_INFORMATION pi;
        const uint CREATE_SUSPENDED = 0x4, CREATE_NO_WINDOW = 0x08000000;
        if (!CreateProcess(null, new StringBuilder(linea, 32767), IntPtr.Zero, IntPtr.Zero, true,
                CREATE_SUSPENDED | CREATE_NO_WINDOW, IntPtr.Zero, dir, ref si, out pi))
            throw new InvalidOperationException("CreateProcess: error " + Marshal.GetLastWin32Error());
        proceso = pi.hProcess; Pid = pi.dwProcessId;
        if (!AssignProcessToJobObject(trabajo, proceso)) {
            int err = Marshal.GetLastWin32Error();
            TerminateProcess(proceso, 1); CloseHandle(pi.hThread);
            throw new InvalidOperationException("AssignProcessToJobObject: error " + err);
        }
        ResumeThread(pi.hThread);
        CloseHandle(pi.hThread);
        tubo.DisposeLocalCopyOfClientHandle();
        Salida = new StreamReader(tubo, new UTF8Encoding(false));
    }

    public bool Termino(int ms) { return WaitForSingleObject(proceso, (uint)ms) == 0; }

    public int Codigo() { uint c; GetExitCodeProcess(proceso, out c); return (int)c; }

    public void Dispose() {
        // Cerrar el job mata al lanzador oculto y a todo lo que haya abierto (y siga vivo)
        if (trabajo != IntPtr.Zero) { CloseHandle(trabajo); trabajo = IntPtr.Zero; }
        if (proceso != IntPtr.Zero) { WaitForSingleObject(proceso, 5000); CloseHandle(proceso); proceso = IntPtr.Zero; }
        if (tubo != null) { try { tubo.Dispose(); } catch { } tubo = null; }
        // El escritorio desaparece cuando no queda ningún hilo en él ni ningún handle abierto
        if (escritorio != IntPtr.Zero) { CloseDesktop(escritorio); escritorio = IntPtr.Zero; }
    }
}
}
'@
    }

    $argsHijo = @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath, '-EnEscritorioOculto')
    if ($Ahk) { $argsHijo += @('-Ahk', $Ahk) }
    if ($Solo.Count) { $argsHijo += @('-Solo', ($Solo -join ',')) }
    if ($Capturas) { $argsHijo += '-Capturas' }
    if ($Detalle) { $argsHijo += '-Detalle' }
    $argsHijo += @('-Timeout', [string]$Timeout)
    $env:HH_ESCRITORIO_PRUEBAS = $nombreEscritorio   # el hijo lo hereda para sus mensajes
    $linea = (@((Join-Path $PSHOME 'powershell.exe')) + $argsHijo | ForEach-Object {
        if ($_ -notmatch '[\s"]') { $_ } else { '"' + ($_ -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"' }
    }) -join ' '

    Write-Host "Modo oculto: las pruebas corren en el escritorio '$nombreEscritorio' (no se ve nada; -Visible para verlas)." -ForegroundColor DarkGray
    $eo = $null
    try {
        $eo = [HoodedHelper.EscritorioOculto]::Lanzar($nombreEscritorio, $linea, $raiz)
        $finVisto = $null
        while ($true) {
            $t = $eo.Salida.ReadLineAsync()
            # Un proceso suelto que herede la tubería podría dejarla abierta: si el lanzador oculto ya
            # terminó, se esperan 3 s más como mucho
            while (-not $t.Wait(250)) {
                if ($eo.Termino(0)) {
                    if (-not $finVisto) { $finVisto = [Diagnostics.Stopwatch]::StartNew() }
                    elseif ($finVisto.Elapsed.TotalSeconds -gt 3) { break }
                }
            }
            if (-not $t.IsCompleted -or $null -eq $t.Result) { break }
            Write-LineaColor $t.Result
        }
        [void]$eo.Termino(-1)
        return $eo.Codigo()
    } finally {
        if ($eo) { $eo.Dispose() }
    }
}

# Reimprime una línea de la salida del lanzador oculto con los colores del modo visible
function Write-LineaColor([string]$l) {
    if ($l -match '^(== \S+ )(OK|FALLO|TIEMPO|SALTADA|FALTA EL ARCHIVO)(.*)$') {
        Write-Host $Matches[1] -NoNewline -ForegroundColor Cyan
        $c = switch ($Matches[2]) { 'OK' { 'Green' } 'SALTADA' { 'Yellow' } default { 'Red' } }
        Write-Host ($Matches[2] + $Matches[3]) -ForegroundColor $c
    } elseif ($l -match '^RESULTADO: todas bien') { Write-Host $l -ForegroundColor Green }
    elseif ($l -match '^(RESULTADO:|FALLO:|  Error de captura:)|^\s+(FAIL|FALLO)\b') { Write-Host $l -ForegroundColor Red }
    elseif ($l -match '^AVISO|^\s*SALTADA') { Write-Host $l -ForegroundColor Yellow }
    else { Write-Host $l }
}

if (-not $Visible -and -not $EnEscritorioOculto) {
    exit (Invoke-EnEscritorioOculto)
}
if ($EnEscritorioOculto) {
    # La salida va por una tubería al lanzador visible: en UTF-8 para que lleguen bien los acentos
    [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false
}

# ------------------------------------------------------------------ localizar programas
function Find-AhkV2 {
    param([string]$Ruta)
    $candidatos = @()
    if ($Ruta) { $candidatos += $Ruta }
    $candidatos += 'C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe'
    $enPath = Get-Command AutoHotkey64.exe -ErrorAction SilentlyContinue
    if ($enPath) { $candidatos += $enPath.Source }
    foreach ($c in $candidatos) {
        if (-not (Test-Path -LiteralPath $c -PathType Leaf)) {
            if ($c -eq $Ruta) { Write-Host "AVISO: no existe -Ahk '$Ruta'" -ForegroundColor Yellow }
            continue
        }
        $v = (Get-Item -LiteralPath $c).VersionInfo.ProductVersion
        if ($v -and $v.Trim().StartsWith('2')) { return (Resolve-Path -LiteralPath $c).Path }
        Write-Host "AVISO: '$c' no es AutoHotkey v2 (versión $v)" -ForegroundColor Yellow
    }
    return $null
}

function Find-Python {
    foreach ($n in 'python.exe', 'py.exe') {
        $cmd = Get-Command $n -ErrorAction SilentlyContinue
        # El alias de la Microsoft Store (WindowsApps) no es un Python de verdad
        if ($cmd -and $cmd.Source -notmatch '\\WindowsApps\\') { return $cmd.Source }
    }
    return $null
}

$Ahk = Find-AhkV2 $Ahk
if (-not $Ahk) {
    Write-Host 'FALLO: no encuentro AutoHotkey64.exe v2 (instálalo o usa -Ahk <ruta>)' -ForegroundColor Red
    exit 1
}
$python = Find-Python
$psExe = Join-Path $PSHOME 'powershell.exe'

# ------------------------------------------------------------------ lista de pruebas
$logEjemplo = Join-Path $tests 'fixtures\Client_ejemplo.txt'
$pruebas = New-Object System.Collections.Generic.List[object]
function Add-Prueba {
    param([string]$Nombre, [string]$Tipo, [string]$Ruta, [string[]]$Argumentos = @(), [string[]]$ArgsCap = @(), [int]$Segundos = 0)
    $pruebas.Add([pscustomobject]@{
        Nombre = $Nombre; Tipo = $Tipo; Ruta = $Ruta; Args = $Argumentos; ArgsCap = $ArgsCap
        Segundos = $(if ($Segundos) { $Segundos } else { $Timeout })
    })
}
foreach ($n in 'test_json', 'test_builddata', 'test_trade', 'test_tips', 'test_config_avisos', 'test_version') {
    Add-Prueba $n 'ahk' (Join-Path $tests "$n.ahk")
}
Add-Prueba 'test_motor' 'ahk' (Join-Path $tests 'test_motor.ahk') -Argumentos @($logEjemplo)
foreach ($n in 'demo_buildpanel', 'demo_buildpreview', 'demo_import') {
    Add-Prueba $n 'ahk' (Join-Path $tests "$n.ahk")
}
# Estas dos solo piden capturas si reciben el argumento "cap"
Add-Prueba 'demo_settings_v11' 'ahk' (Join-Path $tests 'demo_settings_v11.ahk') -ArgsCap @('cap')
Add-Prueba 'demo_ajustes' 'ahk' (Join-Path $tests 'demo_ajustes.ahk') -ArgsCap @('cap')
foreach ($n in 'demo_toasts', 'demo_wizard', 'demo_regex', 'demo_treemap') {
    Add-Prueba $n 'ahk' (Join-Path $tests "$n.ahk")
}
Add-Prueba 'validar_build' 'py' (Join-Path $tests 'validar_build\probar_validar_build.py')
$tu = Join-Path $tests 'test_updater.ps1'
if (Test-Path -LiteralPath $tu) { Add-Prueba 'test_updater' 'ps1' $tu -Segundos ([Math]::Max($Timeout, 300)) }
$ip = Join-Path $tests 'integracion.ps1'
if (Test-Path -LiteralPath $ip) { Add-Prueba 'integracion' 'ps1' $ip -Segundos ([Math]::Max($Timeout, 900)) }

# Con -File, "-Solo a,b" llega como una sola cadena: se separa por comas
$Solo = @($Solo | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
if ($Solo.Count) {
    $filtradas = @($pruebas | Where-Object {
        $p = $_
        @($Solo | Where-Object { $pat = $(if ($_ -match '[\*\?\[]') { $_ } else { "*$_*" }); $p.Nombre -like $pat }).Count -gt 0
    })
} else {
    $filtradas = $pruebas.ToArray()   # @(List[object]) falla en PowerShell 5.1
}
if (-not $filtradas.Count) {
    Write-Host "FALLO: ninguna prueba coincide con -Solo $($Solo -join ',')" -ForegroundColor Red
    Write-Host "Pruebas: $(($pruebas | ForEach-Object Nombre) -join ', ')"
    exit 1
}

# ------------------------------------------------------------------ vigilante de capturas
$vigilante = $null
$compartido = [hashtable]::Synchronized(@{ Prueba = ''; Parar = $false; Hechas = 0; Errores = @(); Oculto = $false })
$capTmp = $null
if ($Capturas) {
    # Sin esto, con escalado de pantalla > 100 % la captura sale recortada
    Add-Type -Namespace HoodedHelper -Name Dpi -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();'
    [void][HoodedHelper.Dpi]::SetProcessDPIAware()
    Add-Type -AssemblyName System.Drawing, System.Windows.Forms
    if ($EnEscritorioOculto) {
        # En un escritorio que no se muestra no hay nada que copiar de la pantalla (CopyFromScreen da
        # «controlador no válido»): se pinta cada ventana visible con PrintWindow, de la de más abajo a la
        # de más arriba, en su sitio de la pantalla virtual.
        Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Runtime.InteropServices;
namespace HoodedHelper {
public static class CapturaVentanas {
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [DllImport("user32.dll")] static extern bool EnumDesktopWindows(IntPtr desk, EnumProc f, IntPtr l);
    [DllImport("user32.dll")] static extern IntPtr GetThreadDesktop(int tid);
    [DllImport("kernel32.dll")] static extern int GetCurrentThreadId();
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);

    // Devuelve cuántas ventanas ha pintado
    public static int Pintar(Graphics g, int origenX, int origenY) {
        var lista = new List<IntPtr>();
        EnumDesktopWindows(GetThreadDesktop(GetCurrentThreadId()), (h, l) => { lista.Add(h); return true; }, IntPtr.Zero);
        lista.Reverse();                     // EnumDesktopWindows va de arriba abajo en el orden Z
        int n = 0;
        foreach (var h in lista) {
            RECT r;
            if (!IsWindowVisible(h) || IsIconic(h) || !GetWindowRect(h, out r)) continue;
            int w = r.R - r.L, alto = r.B - r.T;
            if (w <= 0 || alto <= 0) continue;
            using (var bmp = new Bitmap(w, alto)) {
                using (var gv = Graphics.FromImage(bmp)) {
                    IntPtr hdc = gv.GetHdc();
                    bool ok;
                    try { ok = PrintWindow(h, hdc, 0); } finally { gv.ReleaseHdc(hdc); }
                    if (!ok) continue;
                }
                g.DrawImageUnscaled(bmp, r.L - origenX, r.T - origenY);
                n++;
            }
        }
        return n;
    }
}
}
'@
        $compartido.Oculto = $true
    }

    $capTmp = Join-Path ([IO.Path]::GetTempPath()) ("hh_ahkcap_" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path $capTmp -Force | Out-Null
    $capDestino = Join-Path $tests 'capturas'

    $rs = [runspacefactory]::CreateRunspace()
    $rs.Open()
    $vigilante = [powershell]::Create()
    $vigilante.Runspace = $rs
    [void]$vigilante.AddScript({
        param($dir, $destino, $c)
        Add-Type -AssemblyName System.Drawing, System.Windows.Forms
        while (-not $c.Parar) {
            foreach ($req in @(Get-ChildItem -LiteralPath $dir -Filter 'req_*' -File -ErrorAction SilentlyContinue)) {
                $nombre = $req.Name.Substring(4)
                try {
                    Start-Sleep -Milliseconds 100   # deja que la ventana termine de pintarse
                    $carpeta = Join-Path $destino $(if ($c.Prueba) { $c.Prueba } else { 'sin_prueba' })
                    if (-not (Test-Path -LiteralPath $carpeta)) { New-Item -ItemType Directory -Path $carpeta -Force | Out-Null }
                    $r = [System.Windows.Forms.SystemInformation]::VirtualScreen
                    $bmp = New-Object System.Drawing.Bitmap $r.Width, $r.Height
                    $g = [System.Drawing.Graphics]::FromImage($bmp)
                    try {
                        if ($c.Oculto) {
                            $g.Clear([System.Drawing.Color]::Black)
                            [void][HoodedHelper.CapturaVentanas]::Pintar($g, $r.Left, $r.Top)
                        } else {
                            $g.CopyFromScreen($r.Left, $r.Top, 0, 0, $bmp.Size)
                        }
                        $bmp.Save((Join-Path $carpeta "$nombre.png"), [System.Drawing.Imaging.ImageFormat]::Png)
                        $c.Hechas++
                    } finally { $g.Dispose(); $bmp.Dispose() }
                } catch {
                    $c.Errores += "$nombre : $($_.Exception.Message)"
                }
                Remove-Item -LiteralPath $req.FullName -Force -ErrorAction SilentlyContinue
                New-Item -ItemType File -Path (Join-Path $dir "done_$nombre") -Force | Out-Null
            }
            Start-Sleep -Milliseconds 100
        }
    }).AddArgument($capTmp).AddArgument($capDestino).AddArgument($compartido)
    $asyncVigilante = $vigilante.BeginInvoke()
}

# ------------------------------------------------------------------ ejecutar una prueba
function Format-Arg([string]$a) {
    if ($a -eq '') { return '""' }
    if ($a -notmatch '[\s"]') { return $a }
    return '"' + ($a -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"'
}

function Invoke-Prueba($p) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true            # sin consolas emergentes (las ventanas de AHK sí se ven)
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = New-Object System.Text.UTF8Encoding $false
    $psi.StandardErrorEncoding = New-Object System.Text.UTF8Encoding $false
    $psi.WorkingDirectory = $raiz
    $psi.EnvironmentVariables['PYTHONIOENCODING'] = 'utf-8'
    $psi.EnvironmentVariables['PYTHONUTF8'] = '1'
    $psi.EnvironmentVariables['AHK_EXE'] = $Ahk
    if ($python) { $psi.EnvironmentVariables['PYTHON_EXE'] = $python }
    if ($Capturas) { $psi.EnvironmentVariables['AHKCAP_DIR'] = $capTmp }
    elseif ($psi.EnvironmentVariables.ContainsKey('AHKCAP_DIR')) { $psi.EnvironmentVariables.Remove('AHKCAP_DIR') }
    # Las demos que miran el foco o simulan clics/teclas cambian de método en el escritorio oculto
    if ($EnEscritorioOculto) { $psi.EnvironmentVariables['HH_ESCRITORIO_OCULTO'] = '1' }
    elseif ($psi.EnvironmentVariables.ContainsKey('HH_ESCRITORIO_OCULTO')) { $psi.EnvironmentVariables.Remove('HH_ESCRITORIO_OCULTO') }

    $argumentos = @($p.Args)
    if ($Capturas) { $argumentos += $p.ArgsCap }
    switch ($p.Tipo) {
        'ahk' {
            $psi.FileName = $Ahk
            $lista = @('/ErrorStdOut=UTF-8', $p.Ruta) + $argumentos
        }
        'py' {
            if (-not $python) { return [pscustomobject]@{ Saltada = 'no encuentro Python' } }
            $psi.FileName = $python
            $lista = @()
            if ([IO.Path]::GetFileName($python) -ieq 'py.exe') { $lista += '-3' }
            $lista += @('-X', 'utf8', $p.Ruta) + $argumentos
        }
        'ps1' {
            $psi.FileName = $psExe
            $extra = ''
            try {
                if ((Get-Command -LiteralPath $p.Ruta -ErrorAction Stop).Parameters.ContainsKey('Ahk')) {
                    $extra = " -Ahk '" + ($Ahk -replace "'", "''") + "'"
                }
            } catch { }
            $cmd = "[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding `$false; " +
                   "`$global:LASTEXITCODE = 0; & '" + ($p.Ruta -replace "'", "''") + "'$extra; exit `$LASTEXITCODE"
            $lista = @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', $cmd)
        }
    }
    $psi.Arguments = ($lista | ForEach-Object { Format-Arg $_ }) -join ' '

    $reloj = [Diagnostics.Stopwatch]::StartNew()
    $proc = [System.Diagnostics.Process]::Start($psi)
    $tOut = $proc.StandardOutput.ReadToEndAsync()
    $tErr = $proc.StandardError.ReadToEndAsync()
    $agotado = -not $proc.WaitForExit($p.Segundos * 1000)
    if ($agotado) {
        & taskkill.exe /PID $proc.Id /T /F 2>&1 | Out-Null
        [void]$proc.WaitForExit(5000)
    } else {
        $proc.WaitForExit()   # vacía los búferes de salida
    }
    $reloj.Stop()
    # Un proceso nieto que herede la salida podría dejarla abierta: no esperamos más de 10 s
    $salida = $(if ($tOut.Wait(10000)) { $tOut.Result } else { '' })
    $errores = $(if ($tErr.Wait(10000)) { $tErr.Result } else { '' })
    $codigo = $(if ($agotado) { $null } else { $proc.ExitCode })
    $proc.Dispose()

    $lineas = @($salida -split "`r?`n")
    $patronOk = $(if ($p.Tipo -eq 'py') { '^\s*(PASS|ok)\b' } else { '^\s*PASS\b' })
    $nPass = @($lineas | Where-Object { $_ -match $patronOk }).Count
    $lineasFallo = @($lineas | Where-Object { $_ -match '^\s*(FAIL|FALLO)\b' })
    $motivos = @()
    if ($agotado) { $motivos += "tiempo agotado ($($p.Segundos) s)" }
    elseif ($codigo -ne 0) { $motivos += "código $codigo" }
    if ($lineasFallo.Count) { $motivos += "$($lineasFallo.Count) FAIL/FALLO" }
    if ($errores.Trim()) { $motivos += 'stderr' }

    [pscustomobject]@{
        Saltada = ''; Salida = $salida; Stderr = $errores; Codigo = $codigo; Agotado = $agotado
        Pass = $nPass; Fail = $lineasFallo.Count; LineasFallo = $lineasFallo
        Segundos = [Math]::Round($reloj.Elapsed.TotalSeconds, 1); Motivos = $motivos
    }
}

# ------------------------------------------------------------------ bucle principal
Write-Host "AutoHotkey: $Ahk"
Write-Host "Python:     $(if ($python) { $python } else { '(no encontrado)' })"
if ($Capturas) { Write-Host "Capturas:   $(Join-Path $tests 'capturas') (AHKCAP_DIR=$capTmp)" }
if ($EnEscritorioOculto) {
    Write-Host "Pruebas:    $($filtradas.Count), en el escritorio oculto '$nombreEscritorio' (puedes seguir usando el ordenador)."
} else {
    Write-Host "Pruebas:    $($filtradas.Count). No toques el ratón ni el teclado mientras corren las demos."
}
Write-Host ''

$resumen = New-Object System.Collections.Generic.List[object]
try {
    foreach ($p in $filtradas) {
        Write-Host ("== {0} " -f $p.Nombre) -NoNewline -ForegroundColor Cyan
        if (-not (Test-Path -LiteralPath $p.Ruta)) {
            Write-Host 'FALTA EL ARCHIVO' -ForegroundColor Red
            $resumen.Add([pscustomobject]@{ Prueba = $p.Nombre; Resultado = 'FALLO'; PASS = 0; FAIL = 0; Codigo = '-'; Segundos = 0; Motivo = 'no existe el archivo' })
            continue
        }
        $antes = $compartido.Hechas
        if ($Capturas) {
            # Carpeta de intercambio limpia: un done_<nombre> viejo haría que la demo no esperase
            Get-ChildItem -LiteralPath $capTmp -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
            $dest = Join-Path (Join-Path $tests 'capturas') $p.Nombre
            if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Recurse -Force }
            $compartido.Prueba = $p.Nombre
        }

        $r = Invoke-Prueba $p
        if ($r.Saltada) {
            Write-Host "SALTADA ($($r.Saltada))" -ForegroundColor Yellow
            $resumen.Add([pscustomobject]@{ Prueba = $p.Nombre; Resultado = 'SALTADA'; PASS = 0; FAIL = 0; Codigo = '-'; Segundos = 0; Motivo = $r.Saltada })
            continue
        }
        $ok = -not $r.Motivos.Count
        $resultado = $(if ($ok) { 'OK' } elseif ($r.Agotado) { 'TIEMPO' } else { 'FALLO' })
        $extraCap = $(if ($Capturas) { ", $($compartido.Hechas - $antes) capturas" } else { '' })
        Write-Host ("{0}  ({1} PASS, {2} FAIL, {3} s{4})" -f $resultado, $r.Pass, $r.Fail, $r.Segundos, $extraCap) -ForegroundColor $(if ($ok) { 'Green' } else { 'Red' })

        if ($Detalle -or -not $ok) {
            if ($Detalle) {
                $r.Salida.TrimEnd() -split "`r?`n" | ForEach-Object { Write-Host "   $_" }
            } else {
                $r.LineasFallo | ForEach-Object { Write-Host "   $_" -ForegroundColor Red }
                Write-Host '   --- últimas líneas de la salida:' -ForegroundColor DarkGray
                @($r.Salida.TrimEnd() -split "`r?`n") | Select-Object -Last 15 | ForEach-Object { Write-Host "   $_" }
            }
            if ($r.Stderr.Trim()) {
                Write-Host '   --- stderr:' -ForegroundColor Red
                $r.Stderr.TrimEnd() -split "`r?`n" | ForEach-Object { Write-Host "   $_" -ForegroundColor Red }
            }
        }
        $resumen.Add([pscustomobject]@{
            Prueba = $p.Nombre; Resultado = $resultado; PASS = $r.Pass; FAIL = $r.Fail
            Codigo = $(if ($null -eq $r.Codigo) { '-' } else { $r.Codigo }); Segundos = $r.Segundos
            Motivo = ($r.Motivos -join ', ')
        })
    }
} finally {
    if ($vigilante) {
        $compartido.Parar = $true
        try { [void]$vigilante.EndInvoke($asyncVigilante) } catch { }
        $vigilante.Runspace.Close()
        $vigilante.Dispose()
        if ($capTmp -and (Test-Path -LiteralPath $capTmp)) { Remove-Item -LiteralPath $capTmp -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# ------------------------------------------------------------------ resumen
Write-Host ''
Write-Host ($resumen | Format-Table -AutoSize Prueba, Resultado, PASS, FAIL, Codigo, Segundos, Motivo | Out-String).TrimEnd()
Write-Host ''
if ($Capturas) {
    Write-Host "Capturas guardadas: $($compartido.Hechas) en $(Join-Path $tests 'capturas')"
    foreach ($e in $compartido.Errores) { Write-Host "  Error de captura: $e" -ForegroundColor Red }
}
$malas = @($resumen | Where-Object { $_.Resultado -ne 'OK' -and $_.Resultado -ne 'SALTADA' })
$saltadas = @($resumen | Where-Object { $_.Resultado -eq 'SALTADA' })
$totPass = ($resumen | Measure-Object PASS -Sum).Sum
$totFail = ($resumen | Measure-Object FAIL -Sum).Sum
if ($malas.Count) {
    Write-Host "RESULTADO: $($malas.Count) de $($resumen.Count) pruebas con fallos ($totPass PASS, $totFail FAIL): $(($malas | ForEach-Object Prueba) -join ', ')" -ForegroundColor Red
    exit 1
}
$txtSalt = $(if ($saltadas.Count) { ", $($saltadas.Count) saltadas" } else { '' })
Write-Host "RESULTADO: todas bien ($($resumen.Count) pruebas, $totPass PASS$txtSalt)" -ForegroundColor Green
exit 0
