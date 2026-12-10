@echo off
chcp 65001 >nul
title Central do Pc - Diagnostico
powershell -NoProfile -Command "Start-Process powershell -Verb RunAs -ArgumentList '-NoProfile -NoExit -ExecutionPolicy Bypass -File \"%~dp0Diagnostico-PC.ps1\"'"
