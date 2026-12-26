@echo off
chcp 65001 >nul
title Central do Pc - Ferramentas
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Ferramentas-PC.ps1" -Elevar
if errorlevel 1 pause
