@echo off
setlocal
set "AGENT=%USERPROFILE%\.omp\agent" 
if exist "%AGENT%\history.db"  del /f /q "%AGENT%\history.db"
if exist "%AGENT%\agent.db"  del /f /q "%AGENT%\agent.db"
if exist "%AGENT%\blobs" (rd /s /q "%AGENT%\blobs" && mkdir "%AGENT%\blobs")
if exist "%AGENT%\sessions" (rd /s /q "%AGENT%\sessions" && mkdir "%AGENT%\sessions")
if exist "%AGENT%\cache\document-conversions" (rd /s /q "%AGENT%\cache\document-conversions" && mkdir "%AGENT%\cache\document-conversions")
if exist "%AGENT%\cache\terminal-sessions" (rd /s /q "%AGENT%\terminal-sessions" && mkdir "%AGENT%\terminal-sessions")
if exist "%LOCALAPPDATA%\Strata\launch\*.engine.log" del /f /q "%LOCALAPPDATA%\Strata\launch\*.engine.log"

endlocal
