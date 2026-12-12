@echo off
setlocal EnableExtensions
pushd "%~dp0" >nul 2>&1 || (
    echo [ERROR] Could not access script directory: %~dp0
    exit /b 1
)

set "MODEL=qwen4-unbound-rco-iq3_s"

set "SRC_OMP=%CD%\OMP\config.yml"
set "SRC_LAUNCH=%CD%\Strata\launch\%MODEL%.json"
set "SRC_PRESET=%CD%\Strata\launch-presets\%MODEL%.json"

set "DST_OMP_DIR=%USERPROFILE%\.omp\agent"
set "DST_LAUNCH_DIR=%LOCALAPPDATA%\Strata\launch"
set "DST_PRESET_DIR=%APPDATA%\Strata\launch-presets"

echo Installing 3 settings files for %USERNAME% (%USERPROFILE%)...
echo.

for %%D in ("%DST_OMP_DIR%" "%DST_LAUNCH_DIR%" "%DST_PRESET_DIR%") do (
    if not exist "%%~D" mkdir "%%~D" >nul 2>&1
)

:: 1. OMP config.yml
if not exist "%SRC_OMP%" (
    echo [ERROR] Missing source file: %SRC_OMP%
    goto :fail
)
if exist "%DST_OMP_DIR%\config.yml" (
    copy /y "%DST_OMP_DIR%\config.yml" "%DST_OMP_DIR%\config.yml.bak" >nul
    echo [BACKUP] %DST_OMP_DIR%\config.yml.bak
)
copy /y "%SRC_OMP%" "%DST_OMP_DIR%\config.yml" >nul || goto :fail
echo [OK] %DST_OMP_DIR%\config.yml

:: 2. Strata launch\<model>.json (with user-profile path rewrite, UTF-8 no BOM)
call :install_json "%SRC_LAUNCH%" "%DST_LAUNCH_DIR%\%MODEL%.json" || goto :fail

:: 3. Strata launch-presets\<model>.json (with user-profile path rewrite, UTF-8 no BOM)
call :install_json "%SRC_PRESET%" "%DST_PRESET_DIR%\%MODEL%.json" || goto :fail

echo.
echo [DONE] All 3 settings files installed.
popd >nul
exit /b 0

:install_json
set "J_SRC=%~1"
set "J_DST=%~2"
if not exist "%J_SRC%" (
    echo [ERROR] Missing source file: %J_SRC%
    exit /b 1
)
if exist "%J_DST%" (
    copy /y "%J_DST%" "%J_DST%.bak" >nul
    echo [BACKUP] %J_DST%.bak
)
copy /y "%J_SRC%" "%J_DST%" >nul || exit /b 1

set "STRATA_JSON=%J_DST%"
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$p = $env:STRATA_JSON; $u = $env:USERPROFILE.Replace('\', '\\'); $c = [System.IO.File]::ReadAllText($p, [System.Text.Encoding]::UTF8); $r = [regex]::Replace($c, '(?i)[A-Z]:\\\\Users\\\\[^\x22\\]+', { param($m) $u }); [System.IO.File]::WriteAllText($p, $r, [System.Text.UTF8Encoding]::new($false))"
if errorlevel 1 (
    echo [ERROR] Path rewrite failed: %J_DST%
    exit /b 1
)
echo [OK] %J_DST%
exit /b 0

:fail
echo.
echo [FAILED] Installation aborted.
popd >nul
exit /b 1