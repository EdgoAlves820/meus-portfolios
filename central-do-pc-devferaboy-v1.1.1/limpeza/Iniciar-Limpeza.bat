@echo off
chcp 65001 >nul
title Central do Pc - Limpeza
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Limpeza-PC.ps1" -Elevar
if errorlevel 1 pause
