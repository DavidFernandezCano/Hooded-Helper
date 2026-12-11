<#
.SYNOPSIS
    Ejecuta las pruebas de Hooded Helper en Windows (AutoHotkey v2, Python y PowerShell).

.DESCRIPTION
    Lanza en serie (nunca en paralelo: las demos abren ventanas y comprueban el foco) los test_*.ahk,
    las demo_*.ahk, la prueba de tools\validar_build.py y, si existen, tests\test_updater.ps1 y
    tests\integracion.ps1. Cada prueba se da por fallida si: el código de salida no es 0, imprime
    alguna línea que empieza por FAIL o FALLO, se pasa del tiempo máximo o escribe algo en stderr.
    Al final saca una tabla resumen y sale con 0 (todo bien) o 1 (algún fallo).

    Por defecto cada prueba corre en un escritorio Win32 nuevo (hh_pruebas_<PID>_<n>) que nunca se muestra:
    no aparece nada en pantalla y se puede seguir usando el ordenador. Con -Visible corren en tu escritorio.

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
    Sin -Visible van a escritorios ocultos; allí demo_toasts y demo_regex comprueban el foco con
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
    [switch]$Visible
)

$ErrorActionPreference = 'Stop'
$tests = $PSScriptRoot
$raiz = Split-Path $tests -Parent
$oculto = -not $Visible
$nEscritorio = 0

# ------------------------------------------------------------------ modo oculto (por defecto)
# Cada prueba se lanza con CreateProcess en un escritorio Win32 nuevo (CreateDesktop en la estación WinSta0,
# STARTUPINFO.lpDesktop), que nunca se muestra; todo lo que abra (ventanas de AHK, el programa de la
# integración...) nace allí. Uno por prueba: así ninguna hereda el estado de foco que deja la anterior.
# Un objeto de trabajo (job) con KILL_ON_JOB_CLOSE mata a la prueba y a todo lo que haya abierto al acabar,
# al pasarse de tiempo o si se corta con Ctrl+C; el escritorio desaparece cuando ya no queda nada en él.
if ($oculto) {
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.IO.Pipes;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
namespace HoodedHelper {
public sealed class PruebaOculta : IDisposable {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct STARTUPINFO {
        public int cb; public string lpReserved; public string lpDesktop; public string lpTitle;
        public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
        public short wShowWindow, cbReserved2; public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct PROCESS_INFORMATION { public IntPtr hProcess, hThread; public int dwProcessId, dwThreadId; }
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    delegate bool EnumProc(IntPtr h, IntPtr l);

    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern IntPtr CreateDesktop(string name, IntPtr dev, IntPtr devmode, int flags, uint access, IntPtr sa);
    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern IntPtr OpenDesktop(string name, int flags, bool inherit, uint access);
    [DllImport("user32.dll", SetLastError = true)] static extern bool CloseDesktop(IntPtr h);
    [DllImport("user32.dll", SetLastError = true)] static extern bool SetThreadDesktop(IntPtr h);
    [DllImport("user32.dll")] static extern bool EnumDesktopWindows(IntPtr desk, EnumProc f, IntPtr l);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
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
    AnonymousPipeServerStream tuboOut, tuboErr, tuboIn;
    public StreamReader Salida, Errores;
    public string Escritorio;

    // linea: línea de órdenes completa; entorno: "NOMBRE=valor" (el bloque de entorno entero del proceso)
    public static PruebaOculta Lanzar(string nombre, string linea, string dir, string[] entorno) {
        var p = new PruebaOculta();
        try { p.Iniciar(nombre, linea, dir, entorno); } catch { p.Dispose(); throw; }
        return p;
    }

    void Iniciar(string nombre, string linea, string dir, string[] entorno) {
        Escritorio = nombre;
        escritorio = CreateDesktop(nombre, IntPtr.Zero, IntPtr.Zero, 0, 0x10000000 /* GENERIC_ALL */, IntPtr.Zero);
        if (escritorio == IntPtr.Zero) throw new InvalidOperationException("CreateDesktop: error " + Marshal.GetLastWin32Error());

        trabajo = CreateJobObject(IntPtr.Zero, null);
        if (trabajo == IntPtr.Zero) throw new InvalidOperationException("CreateJobObject: error " + Marshal.GetLastWin32Error());
        int tam = IntPtr.Size == 8 ? 144 : 112;              // JOBOBJECT_EXTENDED_LIMIT_INFORMATION
        IntPtr info = Marshal.AllocHGlobal(tam);
        try {
            for (int i = 0; i < tam; i++) Marshal.WriteByte(info, i, 0);
            Marshal.WriteInt32(info, 16, 0x2000);            // LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
            if (!SetInformationJobObject(trabajo, 9, info, tam))
                throw new InvalidOperationException("SetInformationJobObject: error " + Marshal.GetLastWin32Error());
        } finally { Marshal.FreeHGlobal(info); }

        tuboOut = new AnonymousPipeServerStream(PipeDirection.In, HandleInheritability.Inheritable);
        tuboErr = new AnonymousPipeServerStream(PipeDirection.In, HandleInheritability.Inheritable);
        tuboIn = new AnonymousPipeServerStream(PipeDirection.Out, HandleInheritability.Inheritable);
        var si = new STARTUPINFO();
        si.cb = Marshal.SizeOf(typeof(STARTUPINFO));
        si.lpDesktop = "WinSta0\\" + nombre;
        si.dwFlags = 0x100;                                   // STARTF_USESTDHANDLES
        si.hStdInput = tuboIn.ClientSafePipeHandle.DangerousGetHandle();
        si.hStdOutput = tuboOut.ClientSafePipeHandle.DangerousGetHandle();
        si.hStdError = tuboErr.ClientSafePipeHandle.DangerousGetHandle();

        var ent = new List<string>(entorno);
        ent.Sort(StringComparer.OrdinalIgnoreCase);
        IntPtr bloque = Marshal.StringToHGlobalUni(string.Join("\0", ent.ToArray()) + "\0\0");
        PROCESS_INFORMATION pi;
        try {
            const uint CREATE_SUSPENDED = 0x4, CREATE_UNICODE_ENVIRONMENT = 0x400, CREATE_NO_WINDOW = 0x08000000;
            if (!CreateProcess(null, new StringBuilder(linea, 32767), IntPtr.Zero, IntPtr.Zero, true,
                    CREATE_SUSPENDED | CREATE_UNICODE_ENVIRONMENT | CREATE_NO_WINDOW, bloque, dir, ref si, out pi))
                throw new InvalidOperationException("CreateProcess: error " + Marshal.GetLastWin32Error());
        } finally { Marshal.FreeHGlobal(bloque); }
        proceso = pi.hProcess;
        if (!AssignProcessToJobObject(trabajo, proceso)) {
            int err = Marshal.GetLastWin32Error();
            TerminateProcess(proceso, 1); CloseHandle(pi.hThread);
            throw new InvalidOperationException("AssignProcessToJobObject: error " + err);
        }
        ResumeThread(pi.hThread);
        CloseHandle(pi.hThread);
        tuboOut.DisposeLocalCopyOfClientHandle();
        tuboErr.DisposeLocalCopyOfClientHandle();
        tuboIn.DisposeLocalCopyOfClientHandle();
        tuboIn.Dispose(); tuboIn = null;                      // la prueba lee fin de archivo si mira stdin
        var utf8 = new UTF8Encoding(false);
        Salida = new StreamReader(tuboOut, utf8);
        Errores = new StreamReader(tuboErr, utf8);
    }

    public bool Termino(int ms) { return WaitForSingleObject(proceso, (uint)ms) == 0; }
    public int Codigo() { uint c; GetExitCodeProcess(proceso, out c); return (int)c; }

    // Mata a la prueba y a todo lo que haya abierto (sigue vivo o no); el escritorio se va con ellos
    public void Dispose() {
        if (trabajo != IntPtr.Zero) { CloseHandle(trabajo); trabajo = IntPtr.Zero; }
        if (proceso != IntPtr.Zero) { WaitForSingleObject(proceso, 5000); CloseHandle(proceso); proceso = IntPtr.Zero; }
        foreach (var t in new Stream[] { tuboOut, tuboErr, tuboIn }) if (t != null) try { t.Dispose(); } catch { }
        tuboOut = tuboErr = tuboIn = null;
        if (escritorio != IntPtr.Zero) { CloseDesktop(escritorio); escritorio = IntPtr.Zero; }
    }

    // Captura del escritorio oculto: no se puede copiar de la pantalla (CopyFromScreen falla, no se muestra),
    // así que se pinta cada ventana visible con PrintWindow, de la de más abajo a la de más arriba en el
    // orden Z, en su sitio de la pantalla virtual. Se hace en un hilo propio que se pasa a ese escritorio.
    public static int Capturar(string nombre, Graphics g, int origenX, int origenY) {
        int n = 0; Exception fallo = null;
        IntPtr d = OpenDesktop(nombre, 0, false, 0x1 | 0x40 /* READOBJECTS | ENUMERATE */);
        if (d == IntPtr.Zero) throw new InvalidOperationException("OpenDesktop: error " + Marshal.GetLastWin32Error());
        // CloseDesktop falla mientras algún hilo lo use: se cierra después de que acabe el hilo
        var hilo = new Thread(() => {
            try {
                if (!SetThreadDesktop(d)) { fallo = new InvalidOperationException("SetThreadDesktop: error " + Marshal.GetLastWin32Error()); return; }
                var lista = new List<IntPtr>();
                EnumDesktopWindows(d, (h, l) => { lista.Add(h); return true; }, IntPtr.Zero);
                lista.Reverse();                              // EnumDesktopWindows va de arriba abajo
                foreach (var h in lista) {
                    RECT r;
                    if (!IsWindowVisible(h) || IsIconic(h) || !GetWindowRect(h, out r)) continue;
                    int w = r.R - r.L, alto = r.B - r.T;
                    if (w <= 0 || alto <= 0) continue;
                    using (var bmp = new Bitmap(w, alto)) {
                        bool ok;
                        using (var gv = Graphics.FromImage(bmp)) {
                            IntPtr hdc = gv.GetHdc();
                            try { ok = PrintWindow(h, hdc, 0); } finally { gv.ReleaseHdc(hdc); }
                        }
                        if (!ok) continue;
                        lock (g) g.DrawImageUnscaled(bmp, r.L - origenX, r.T - origenY);
                        n++;
                    }
                }
            } catch (Exception e) { fallo = e; }
        });
        hilo.Start();
        hilo.Join();
        CloseDesktop(d);
        if (fallo != null) throw fallo;
        return n;
    }
}
}
'@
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
foreach ($n in 'test_json', 'test_builddata', 'test_trade', 'test_tips', 'test_config_avisos', 'test_version', 'test_autoupdate', 'test_firma', 'test_hover') {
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
Add-Prueba 'mobalytics' 'py' (Join-Path $tests 'validar_build\probar_mobalytics.py')
$tu = Join-Path $tests 'test_updater.ps1'
if (Test-Path -LiteralPath $tu) { Add-Prueba 'test_updater' 'ps1' $tu -Segundos ([Math]::Max($Timeout, 300)) }
$ta = Join-Path $tests 'test_autoupdate.ps1'     # compila dos versiones y actualiza una copia en %TEMP%
if (Test-Path -LiteralPath $ta) { Add-Prueba 'test_autoupdate_e2e' 'ps1' $ta -Segundos ([Math]::Max($Timeout, 600)) }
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
$compartido = [hashtable]::Synchronized(@{ Prueba = ''; Parar = $false; Hechas = 0; Errores = @(); Oculto = $false; Escritorio = '' })
$capTmp = $null
if ($Capturas) {
    # Sin esto, con escalado de pantalla > 100 % la captura sale recortada
    Add-Type -Namespace HoodedHelper -Name Dpi -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();'
    [void][HoodedHelper.Dpi]::SetProcessDPIAware()
    Add-Type -AssemblyName System.Drawing, System.Windows.Forms
    $compartido.Oculto = $oculto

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
                            if ($c.Escritorio) { [void][HoodedHelper.PruebaOculta]::Capturar($c.Escritorio, $g, $r.Left, $r.Top) }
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
    if ($oculto) { $psi.EnvironmentVariables['HH_ESCRITORIO_OCULTO'] = '1' }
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
    if ($oculto) {
        # Escritorio nuevo para cada prueba (ver «modo oculto» arriba); el job mata lo que quede al final
        $entorno = @($psi.EnvironmentVariables.Keys | ForEach-Object { "$_=$($psi.EnvironmentVariables[$_])" })
        $linea = (Format-Arg $psi.FileName) + ' ' + $psi.Arguments
        $escritorio = 'hh_pruebas_{0}_{1}' -f $PID, (++$script:nEscritorio)
        $po = [HoodedHelper.PruebaOculta]::Lanzar($escritorio, $linea, $psi.WorkingDirectory, $entorno)
        $compartido.Escritorio = $escritorio
        try {
            $tOut = $po.Salida.ReadToEndAsync()
            $tErr = $po.Errores.ReadToEndAsync()
            $agotado = -not $po.Termino($p.Segundos * 1000)
            $codigo = $(if ($agotado) { $null } else { $po.Codigo() })
            if ($agotado) { $po.Dispose() }
            $reloj.Stop()
            # Un proceso nieto que herede la salida podría dejarla abierta: no esperamos más de 10 s
            $salida = $(if ($tOut.Wait(10000)) { $tOut.Result } else { '' })
            $errores = $(if ($tErr.Wait(10000)) { $tErr.Result } else { '' })
        } finally {
            $compartido.Escritorio = ''
            $po.Dispose()
        }
    } else {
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
    }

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
if ($oculto) {
    Write-Host "Pruebas:    $($filtradas.Count), cada una en un escritorio oculto (no se ve nada; -Visible para verlas)."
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
