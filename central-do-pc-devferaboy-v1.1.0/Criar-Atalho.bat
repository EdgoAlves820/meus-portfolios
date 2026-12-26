@echo off
chcp 65001 >nul
title Central do Pc - Criar atalho
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Criar-Atalho.ps1"
