@echo off
rem ===========================================================================
rem  tools\compilar.bat [entrada.ahk]  -  compilar Hooded Helper en Windows con Ahk2Exe oficial
rem  Equivale a tools/compilar.sh (Linux/Wine). Genera dist\HoodedHelper\, dist\HoodedHelper_v%ZIPVER%.zip
rem  y dist\SHA256SUMS.txt ("sha256  HoodedHelper_vX.Y.zip"). En cada release hay que subir el zip Y SHA256SUMS.txt:
rem  sin el archivo de hashes la actualizacion automatica del programa (lib\AutoUpdate.ahk) no instala nada.
rem
rem  Requisitos: AutoHotkey v2 instalado (https://www.autohotkey.com) y Ahk2Exe (el instalador de AutoHotkey
rem  lo descarga la primera vez que abres "Compile Script"; o descomprime Ahk2Exe de
rem  https://github.com/AutoHotkey/Ahk2Exe/releases en "%ProgramFiles%\AutoHotkey\Compiler").
rem  Si estan en otra carpeta: set AHK2EXE=...\Ahk2Exe.exe  y  set AHKBASE=...\AutoHotkey64.exe
rem
rem  Comando de compilacion (lo que hace este .bat, por si quieres lanzarlo a mano desde la carpeta del programa):
rem    "%ProgramFiles%\AutoHotkey\Compiler\Ahk2Exe.exe" /in HoodedHelper.ahk /out dist\HoodedHelper\HoodedHelper.exe
rem        /base "%ProgramFiles%\AutoHotkey\v2\AutoHotkey64.exe" /icon assets\icono.ico /silent verbose
rem  Las directivas ;@Ahk2Exe-Set* (nombre, version...) las lee Ahk2Exe del script. Si el script aun no las
rem  tiene, este .bat crea un envoltorio temporal con las de tools\ahk2exe_directivas.txt + #Include del script.
rem ===========================================================================
setlocal EnableExtensions
set "HERE=%~dp0"
pushd "%HERE%.."
set "SRC=%CD%"
if "%AHK2EXE%"=="" set "AHK2EXE=%ProgramFiles%\AutoHotkey\Compiler\Ahk2Exe.exe"
if "%AHKBASE%"=="" set "AHKBASE=%ProgramFiles%\AutoHotkey\v2\AutoHotkey64.exe"
set "ENTRADA=%~1"
if "%ENTRADA%"=="" set "ENTRADA=HoodedHelper.ahk"
if not exist "%SRC%\%ENTRADA%" (
  if exist "%SRC%\PoE2Consejero.ahk" ( echo No existe %ENTRADA%, uso PoE2Consejero.ahk & set "ENTRADA=PoE2Consejero.ahk" ) else ( echo ERROR: no encuentro %ENTRADA% & goto :error )
)
rem --- version del zip: la de ;@Ahk2Exe-SetVersion de la entrada (o de tools\ahk2exe_directivas.txt) sin los
rem     ".0" finales (1.2.0 -> 1.2; 1.2.3 -> 1.2.3), como tools/compilar.sh. Si ZIPVER ya esta definido y no
rem     coincide (ni con la corta ni con la completa), se aborta: el zip de la release tiene que llamarse como el exe.
set "VERPROG="
set "VERCORTA="
for /f "usebackq tokens=1,2" %%A in (`powershell -NoProfile -Command "$f = @('%SRC%\%ENTRADA%', '%HERE%ahk2exe_directivas.txt'); foreach ($x in $f) { if (Test-Path -LiteralPath $x) { $m = Select-String -LiteralPath $x -Pattern '^\s*;@Ahk2Exe-SetVersion\s+(\S+)' | Select-Object -First 1; if ($m) { $v = $m.Matches[0].Groups[1].Value; $v + ' ' + ($v -replace '^(\d+\.\d+)(\.0)+$', '$1'); break } } }"`) do (
  set "VERPROG=%%A"
  set "VERCORTA=%%B"
)
if "%VERCORTA%"=="" (
  if "%ZIPVER%"=="" ( echo ERROR: no encuentro ;@Ahk2Exe-SetVersion en %ENTRADA% y ZIPVER no esta definido & goto :error )
  echo AVISO: no encuentro ;@Ahk2Exe-SetVersion; uso ZIPVER=%ZIPVER%
) else (
  if "%ZIPVER%"=="" set "ZIPVER=%VERCORTA%"
)
if not "%VERCORTA%"=="" if not "%ZIPVER%"=="%VERCORTA%" if not "%ZIPVER%"=="%VERPROG%" (
  echo ERROR: ZIPVER=%ZIPVER% no coincide con la version del programa ^(%VERPROG%, zip v%VERCORTA%^). Quita ZIPVER o corrigelo.
  goto :error
)
echo Version %VERPROG% -^> HoodedHelper_v%ZIPVER%.zip
if not exist "%AHK2EXE%" ( echo ERROR: no encuentro Ahk2Exe en "%AHK2EXE%" & goto :error )
if not exist "%AHKBASE%" ( echo ERROR: no encuentro AutoHotkey64.exe v2 en "%AHKBASE%" & goto :error )

set "OUT=%SRC%\dist\HoodedHelper"
if exist "%OUT%" rmdir /s /q "%OUT%"
if exist "%SRC%\dist\HoodedHelper_v*.zip" del /q "%SRC%\dist\HoodedHelper_v*.zip"
if exist "%SRC%\dist\SHA256SUMS.txt" del /q "%SRC%\dist\SHA256SUMS.txt"
mkdir "%OUT%"

rem --- directivas: si el script no tiene ;@Ahk2Exe-SetVersion, envoltorio temporal en la carpeta del programa
set "IN=%SRC%\%ENTRADA%"
findstr /b /i /c:";@Ahk2Exe-SetVersion" "%IN%" >nul
if errorlevel 1 (
  echo Directivas tomadas de tools\ahk2exe_directivas.txt
  powershell -NoProfile -Command "$d = Get-Content -Encoding UTF8 '%HERE%ahk2exe_directivas.txt' | Where-Object { $_ -like ';@Ahk2Exe-*' }; $t = @('#Requires AutoHotkey v2.0') + $d + @('#Include %%A_ScriptDir%%\%ENTRADA%'); [IO.File]::WriteAllLines('%SRC%\_compilar_envoltorio.ahk', $t, (New-Object Text.UTF8Encoding $true))"
  set "IN=%SRC%\_compilar_envoltorio.ahk"
)

echo Compilando %ENTRADA% ...
"%AHK2EXE%" /in "%IN%" /out "%OUT%\HoodedHelper.exe" /base "%AHKBASE%" /icon "%SRC%\assets\icono.ico" /silent verbose
set "RC=%ERRORLEVEL%"
if exist "%SRC%\_compilar_envoltorio.ahk" del /q "%SRC%\_compilar_envoltorio.ahk"
if not "%RC%"=="0" ( echo ERROR: Ahk2Exe ha fallado ^(codigo %RC%^) & goto :error )
if not exist "%OUT%\HoodedHelper.exe" ( echo ERROR: no se ha generado el exe & goto :error )

echo Copiando archivos ...
copy /y "%SRC%\%ENTRADA%" "%OUT%\HoodedHelper.ahk" >nul
for %%D in (lib lang consejos data builds assets) do if exist "%SRC%\%%D" robocopy "%SRC%\%%D" "%OUT%\%%D" /e /njh /njs /nfl /ndl /xf errores.txt zonas_desconocidas.txt frases_desconocidas.txt *.bak >nul
for %%F in (LEEME.md README_EN.md LICENSE config.ini mis_notas.txt mis_notas_en.txt) do if exist "%SRC%\%%F" copy /y "%SRC%\%%F" "%OUT%\" >nul
rem Herramientas de builds (Python 3): validador y conversor de guías de Mobalytics
if not exist "%OUT%\tools" mkdir "%OUT%\tools"
for %%F in (validar_build.py mobalytics_a_json.py) do if exist "%SRC%\tools\%%F" copy /y "%SRC%\tools\%%F" "%OUT%\tools\" >nul

echo Comprimiendo ...
powershell -NoProfile -Command "Compress-Archive -Path '%OUT%' -DestinationPath '%SRC%\dist\HoodedHelper_v%ZIPVER%.zip' -Force"
if errorlevel 1 ( echo ERROR al crear el zip & goto :error )
rem --- SHA256SUMS.txt (formato de sha256sum, UTF-8 sin BOM, LF): lo comprueba la actualizacion automatica
powershell -NoProfile -Command "$z = Get-Item -LiteralPath '%SRC%\dist\HoodedHelper_v%ZIPVER%.zip'; $h = (Get-FileHash -Algorithm SHA256 -LiteralPath $z.FullName).Hash.ToLower(); [IO.File]::WriteAllText('%SRC%\dist\SHA256SUMS.txt', $h + '  ' + $z.Name + [char]10, (New-Object Text.UTF8Encoding $false))"
if errorlevel 1 ( echo ERROR al crear SHA256SUMS.txt & goto :error )
rem --- firma de SHA256SUMS.txt (tools\firmar_release.ps1 -> SHA256SUMS.txt.sig) con la clave privada de releases,
rem     que vive fuera del repo (la crea una vez tools\generar_clave_firma.ps1). Sin firma no hay actualizacion automatica.
if "%CLAVEFIRMA%"=="" set "CLAVEFIRMA=%USERPROFILE%\.hooded-helper\clave_firma_privada.xml"
if exist "%SRC%\dist\SHA256SUMS.txt.sig" del /q "%SRC%\dist\SHA256SUMS.txt.sig"
if exist "%CLAVEFIRMA%" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%firmar_release.ps1" -Archivo "%SRC%\dist\SHA256SUMS.txt" -Clave "%CLAVEFIRMA%"
  if errorlevel 1 ( echo ERROR al firmar SHA256SUMS.txt & goto :error )
) else (
  echo.
  echo AVISO: no encuentro la clave de firma "%CLAVEFIRMA%": NO se crea SHA256SUMS.txt.sig.
  echo        Esta release NO se podra instalar sola con la actualizacion automatica del programa.
  echo        Genera la clave una vez con tools\generar_clave_firma.ps1 - ver ACTUALIZAR.md.
)
echo.
echo Hecho: %OUT%\HoodedHelper.exe
echo        %SRC%\dist\HoodedHelper_v%ZIPVER%.zip
echo        %SRC%\dist\SHA256SUMS.txt  ^(subelo a la release junto al zip^)
if exist "%SRC%\dist\SHA256SUMS.txt.sig" echo        %SRC%\dist\SHA256SUMS.txt.sig  ^(la firma: subela tambien^)
popd
exit /b 0

:error
popd
exit /b 1
