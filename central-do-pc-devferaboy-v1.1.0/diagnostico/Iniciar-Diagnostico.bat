@echo off
chcp 65001 >nul
title Central do Pc - Diagnostico
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Diagnostico-PC.ps1" -Elevar
if errorlevel 1 pause
