@echo off
chcp 65001 >nul
title Central do Pc - Anti-PUP (quarentena reversivel)
powershell -NoProfile -NoExit -ExecutionPolicy Bypass -File "%~dp0AntiPUP-PC.ps1"
