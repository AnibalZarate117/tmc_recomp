@echo off
setlocal enabledelayedexpansion

set "SCRIPT_DIR=%~dp0"
set "BASE_DIR=%SCRIPT_DIR%.."
set "ROM_PATH=%BASE_DIR%\MinishCap.gba"
set "LABELS=%BASE_DIR%\symbols\tmc.labels"

echo [1/5] Verificando ROM y etiquetas...
if not exist "%ROM_PATH%" (
    echo Error: No se encontro la ROM en %ROM_PATH%
    exit /b 1
)
if not exist "%LABELS%" (
    echo Error: No se encontro %LABELS%. Copialo desde tu build de Linux.
    exit /b 1
)

echo [2/5] Verificando herramientas del entorno...
if exist "%USERPROFILE%\.cargo\bin" set "PATH=%USERPROFILE%\.cargo\bin;%PATH%"
if exist "%ProgramFiles%\Git\cmd" set "PATH=%ProgramFiles%\Git\cmd;%PATH%"
if exist "%LOCALAPPDATA%\Microsoft\WinGet\Links" set "PATH=%LOCALAPPDATA%\Microsoft\WinGet\Links;%PATH%"

set "NEED_SETUP=0"
where git >nul 2>nul || set "NEED_SETUP=1"
where cargo >nul 2>nul || set "NEED_SETUP=1"
where cc >nul 2>nul || set "NEED_SETUP=1"
where zig >nul 2>nul || (
    dir /s /b "%LOCALAPPDATA%\Microsoft\WinGet\Packages\*zig*\zig.exe" >nul 2>nul || set "NEED_SETUP=1"
)

if "!NEED_SETUP!"=="1" (
    echo Faltan dependencias. Ejecutando 00_setup_windows.bat...
    call "%SCRIPT_DIR%00_setup_windows.bat"
)

:: Cargar entorno de compilacion C/C++ (enlazador MSVC) si no esta en PATH
where cl >nul 2>nul
if %errorlevel% equ 0 goto tools_ready

set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if not exist "%VSWHERE%" goto tools_ready

for /f "usebackq tokens=*" %%i in (`"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do (
    set "VCVARS_BAT=%%~si\VC\Auxiliary\Build\vcvars64.bat"
)

if not defined VCVARS_BAT goto tools_ready
if not exist "%VCVARS_BAT%" goto tools_ready

echo Cargando entorno MSVC...
endlocal & call "%VCVARS_BAT%" >nul

:tools_ready
:: Redefinir todas las rutas limpias despues de endlocal/vcvars64
set "SCRIPT_DIR=%~dp0"
set "BASE_DIR=%SCRIPT_DIR%.."
set "ROM_PATH=%BASE_DIR%\MinishCap.gba"
set "LABELS=%BASE_DIR%\symbols\tmc.labels"
set "RECOMP_DIR=%BASE_DIR%\gba-recomp"
set "RECOMP_BIN=%RECOMP_DIR%\target\release\recomp.exe"

:: Asegurar rutas de Cargo, Git y WinGet Links en PATH
if exist "%USERPROFILE%\.cargo\bin" set "PATH=%USERPROFILE%\.cargo\bin;%PATH%"
if exist "%ProgramFiles%\Git\cmd" set "PATH=%ProgramFiles%\Git\cmd;%PATH%"
if exist "%LOCALAPPDATA%\Microsoft\WinGet\Links" set "PATH=%LOCALAPPDATA%\Microsoft\WinGet\Links;%PATH%"

where cargo >nul 2>nul || (echo Error: Cargo sigue sin detectarse. Reinicia PowerShell. & exit /b 1)
where git >nul 2>nul || (echo Error: Git sigue sin detectarse. Reinicia PowerShell. & exit /b 1)
where cc >nul 2>nul || (echo Error: No se encontro cc.cmd. Ejecuta 00_setup_windows.bat primero. & exit /b 1)

echo [3/5] Verificando binario de JRickey/gba-recomp...
if not exist "%RECOMP_DIR%" (
    git clone https://github.com/JRickey/gba-recomp.git "%RECOMP_DIR%"
)
cd /d "%RECOMP_DIR%"
cargo build --release
if not exist "%RECOMP_BIN%" (
    echo Error: No se genero %RECOMP_BIN%
    exit /b 1
)

echo [4/5] Recompilando ROM estaticamente...
"%RECOMP_BIN%" build "%ROM_PATH%" --ram --labels "%LABELS%"
if %errorlevel% neq 0 (
    echo Error durante la recompilacion estatica.
    exit /b 1
)

echo [5/5] Importando etiquetas...
"%RECOMP_BIN%" labels import "%ROM_PATH%" "%LABELS%"
if %errorlevel% neq 0 (
    echo Aviso: 'labels import' fallo; copiando como MinishCap.gba.labels
    copy /Y "%LABELS%" "%ROM_PATH%.labels" >nul
)

echo.
echo --- Proceso en Windows completado ---
echo Para ejecutar el juego:
echo   "%RECOMP_BIN%" play "%ROM_PATH%" --stats
pause