@echo off
chcp 65001 >nul
title Central do Pc - Ferramentas
powershell -NoProfile -Command "Start-Process powershell -Verb RunAs -ArgumentList '-NoProfile -NoExit -ExecutionPolicy Bypass -File \"%~dp0Ferramentas-PC.ps1\"'"
