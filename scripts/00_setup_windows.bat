@echo off
setlocal enabledelayedexpansion

echo =========================================================
echo  Instalacion de dependencias para gba-recomp en Windows
echo =========================================================

if exist "%LOCALAPPDATA%\Microsoft\WindowsApps" (
    set "PATH=%LOCALAPPDATA%\Microsoft\WindowsApps;%PATH%"
)

where winget.exe >nul 2>nul
if %errorlevel% neq 0 (
    echo Error: 'winget.exe' no se encontro en %LOCALAPPDATA%\Microsoft\WindowsApps.
    exit /b 1
)

:: 1. Instalar Git si falta
where git >nul 2>nul
if %errorlevel% equ 0 (
    echo [1/4] Git ya esta instalado.
) else (
    echo [1/4] Instalando Git for Windows...
    winget.exe install --id Git.Git -e --accept-package-agreements --accept-source-agreements
)

:: 2. Verificar Visual Studio 2022 Build Tools (enlazador/SDK de Windows para Rust MSVC)
set "HAS_MSVC=0"
where cl >nul 2>nul && set "HAS_MSVC=1"

set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if not exist "%VSWHERE%" goto check_msvc_result

for /f "usebackq tokens=*" %%i in (`"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do (
    set "HAS_MSVC=1"
)

:check_msvc_result
if "!HAS_MSVC!"=="1" (
    echo [2/4] Visual Studio Build Tools ^(MSVC^) ya esta instalado.
) else (
    echo [2/4] Instalando Visual Studio 2022 Build Tools...
    echo       Esto descargara unos gigas y puede tardar varios minutos. No cierres la ventana.
    winget.exe install --id Microsoft.VisualStudio.2022.BuildTools -e --accept-package-agreements --accept-source-agreements --override "--quiet --wait --norestart --nocache --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"
)

:: 3. Instalar Rust (rustup) si falta
if exist "%USERPROFILE%\.cargo\bin\cargo.exe" goto rust_ok
where cargo >nul 2>nul
if %errorlevel% equ 0 goto rust_ok

echo [3/4] Instalando Rust ^(rustup^)...
winget.exe install --id Rustlang.Rustup -e --accept-package-agreements --accept-source-agreements
if exist "%USERPROFILE%\.cargo\bin\rustup-init.exe" (
    "%USERPROFILE%\.cargo\bin\rustup-init.exe" -y --default-toolchain stable-x86_64-pc-windows-msvc
)
goto step_zig

:rust_ok
echo [3/4] Rust/Cargo ya esta instalado.

:step_zig
:: 4. Instalar Zig y crear wrapper cc.cmd con ruta absoluta para gba-recomp
if exist "%LOCALAPPDATA%\Microsoft\WinGet\Links" set "PATH=%LOCALAPPDATA%\Microsoft\WinGet\Links;%PATH%"

where zig >nul 2>nul
if %errorlevel% equ 0 (
    echo [4/4] Zig ya esta instalado.
) else (
    echo [4/4] Instalando Zig ^(compilador C compatible con cc^)...
    winget.exe install --id zig.zig -e --accept-package-agreements --accept-source-agreements
)

:: Buscar zig.exe en todas las ubicaciones posibles (WinGet Links, WinGet Packages, Program Files)
set "ZIG_EXE="
if exist "%LOCALAPPDATA%\Microsoft\WinGet\Links\zig.exe" set "ZIG_EXE=%LOCALAPPDATA%\Microsoft\WinGet\Links\zig.exe"
if not defined ZIG_EXE (
    for /f "delims=" %%z in ('where zig 2^>nul') do if not defined ZIG_EXE set "ZIG_EXE=%%z"
)
if not defined ZIG_EXE (
    for /f "delims=" %%z in ('dir /s /b "%LOCALAPPDATA%\Microsoft\WinGet\zig.exe" 2^>nul') do if not defined ZIG_EXE set "ZIG_EXE=%%z"
)
if not defined ZIG_EXE (
    for /f "delims=" %%z in ('dir /s /b "%ProgramFiles%\zig.exe" 2^>nul') do if not defined ZIG_EXE set "ZIG_EXE=%%z"
)

if defined ZIG_EXE (
    echo @"%ZIG_EXE%" cc %%*> "%USERPROFILE%\.cargo\bin\cc.cmd"
    echo       Wrapper 'cc.cmd' creado apuntando a: %ZIG_EXE%
    goto end_setup
)

:: Respaldo: si zig.exe no aparece, buscar clang.exe dentro de Visual Studio Build Tools
set "CLANG_EXE="
for /f "delims=" %%c in ('dir /s /b "%ProgramFiles(x86)%\Microsoft Visual Studio\2022\BuildTools\clang.exe" 2^>nul') do if not defined CLANG_EXE set "CLANG_EXE=%%c"
if defined CLANG_EXE (
    echo @"%CLANG_EXE%" %%*> "%USERPROFILE%\.cargo\bin\cc.cmd"
    echo       Wrapper 'cc.cmd' creado apuntando a Clang: %CLANG_EXE%
    goto end_setup
)

echo Error: No se pudo localizar ni zig.exe ni clang.exe en el sistema.
exit /b 1

:end_setup
echo.
echo [OK] Instalacion de dependencias finalizada.