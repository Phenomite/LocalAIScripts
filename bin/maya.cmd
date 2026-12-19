@echo off
pwsh -NoProfile -ExecutionPolicy Bypass -File $env:USERPROFILE "%~dp0maya-launch.ps1" %*
