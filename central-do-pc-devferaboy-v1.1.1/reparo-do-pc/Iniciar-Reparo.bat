@echo off
chcp 65001 >nul
title Central do Pc - Reparador
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Reparador-Windows.ps1" -Elevar
if errorlevel 1 pause
