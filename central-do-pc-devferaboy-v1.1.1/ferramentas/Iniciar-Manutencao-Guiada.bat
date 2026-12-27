@echo off
chcp 65001 >nul
title Central do Pc - Manutencao Guiada
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Manutencao-Guiada.ps1" -Elevar
if errorlevel 1 pause
