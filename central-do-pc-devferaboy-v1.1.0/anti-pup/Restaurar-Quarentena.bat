@echo off
chcp 65001 >nul
title Central do Pc - Anti-PUP (restaurar quarentena)
powershell -NoProfile -NoExit -ExecutionPolicy Bypass -File "%~dp0AntiPUP-PC.ps1" -Restaurar -Elevar
if errorlevel 1 pause
