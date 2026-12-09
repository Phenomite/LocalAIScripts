@echo off
setlocal EnableExtensions

set "SRC=%~dp0"
set "OMP_DST=%USERPROFILE%\.omp\agent"
set "LAUNCH_DST=%LOCALAPPDATA%\Strata\launch"
set "PRESET_DST=%APPDATA%\Strata\launch-presets"
set "FAILED=0"

echo Installing OMP and Strata settings for: %USERNAME% (%USERPROFILE%)
echo.

if not exist "%OMP_DST%" mkdir "%OMP_DST%"
if not exist "%LAUNCH_DST%" mkdir "%LAUNCH_DST%"
if not exist "%PRESET_DST%" mkdir "%PRESET_DST%"

:: OMP config.yml
if exist "%SRC%OMP\config.yml" (
    if exist "%OMP_DST%\config.yml" copy /Y "%OMP_DST%\config.yml" "%OMP_DST%\config.yml.bak" >nul
    copy /Y "%SRC%OMP\config.yml" "%OMP_DST%\config.yml" >nul
    echo [OK] OMP config  -^> %OMP_DST%\config.yml
) else (
    echo [WARN] Missing: %SRC%OMP\config.yml
)

:: Strata launch-presets JSON(s)
for %%F in ("%SRC%Strata\launch-presets\*.json") do (
    if exist "%PRESET_DST%\%%~nxF" copy /Y "%PRESET_DST%\%%~nxF" "%PRESET_DST%\%%~nxF.bak" >nul
    copy /Y "%%~fF" "%PRESET_DST%\%%~nxF" >nul
    echo [OK] Preset      -^> %PRESET_DST%\%%~nxF
)

:: Strata launch JSON(s) (rewrites hardcoded C:\Users\<OldUser> paths to current user's profile)
for %%F in ("%SRC%Strata\launch\*.json") do call :copy_launch_json "%%~fF" "%LAUNCH_DST%\%%~nxF"

echo.
if "%FAILED%"=="1" (
    echo Finished with errors. Check messages above.
    pause
    exit /b 1
)

echo Done! Existing files (if any) were backed up with .bak.
echo Launch with: StrataController or strata launch --preset "qwen4-gsq-rco-iq3_s" --no-tui
pause
exit /b 0

:copy_launch_json
set "IN_FILE=%~1"
set "OUT_FILE=%~2"
if exist "%OUT_FILE%" copy /Y "%OUT_FILE%" "%OUT_FILE%.bak" >nul
:: Swaps my username for yours in the json files
powershell -NoProfile -ExecutionPolicy Bypass -Command "$e = New-Object Text.UTF8Encoding $false; $u = $env:USERPROFILE.Replace('\', '\\'); $t = [IO.File]::ReadAllText($env:IN_FILE, $e); $t = [regex]::Replace($t, '(?i)[A-Z]:\\\\Users\\\\[^\x22\\]+', { param($m) $u }); [IO.File]::WriteAllText($env:OUT_FILE, $t, $e)"
if errorlevel 1 (
    echo [ERR] Failed to write %OUT_FILE%
    set "FAILED=1"
    exit /b 1
)
echo [OK] Launch cfg  -^> %OUT_FILE%
exit /b 0