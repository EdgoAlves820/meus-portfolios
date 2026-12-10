@echo off
chcp 65001 >nul
title Central do Pc - DevFeraBoy
color 0F
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Central-PC.ps1"
if errorlevel 1 pause
