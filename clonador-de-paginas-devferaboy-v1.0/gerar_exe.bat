@echo off
rem ============================================================
rem  DevFeraBoy - Gerador do executavel standalone (.exe)
rem  Dois cliques aqui geram o pacote pronto para distribuir:
rem  sem Python e sem instalar nada para quem recebe.
rem ============================================================
setlocal
chcp 65001 >nul
cd /d "%~dp0"
title DevFeraBoy - Gerar Executavel

if not exist "%~dp0build_exe.py" goto missing_files
if not exist "%~dp0devferaboy.spec" goto missing_files

echo ============================================================
echo   DevFeraBoy - Gerar Executavel (.exe)
echo ============================================================
echo.
echo   Escolha o formato para distribuir:
echo.
echo   [1] COMPLETO (recomendado): pasta + DevFeraBoy-win64.zip
echo       Ja inclui o Chromium. Quem recebe nao instala NADA.
echo.
echo   [2] LEVE: um unico DevFeraBoy.exe (~40 MB)
echo       Baixa o Chromium sozinho na primeira abertura.
echo.
set "MODE=1"
set /p "MODE=Digite 1 ou 2 e pressione Enter [padrao: 1]: "
if not "%MODE%"=="2" set "MODE=1"

set "VENV_DIR=%~dp0.venv"
set "VENV_PY=%VENV_DIR%\Scripts\python.exe"

set "PY_CMD="
where python >nul 2>&1
if not errorlevel 1 (
    python -c "import sys" >nul 2>&1
    if not errorlevel 1 set "PY_CMD=python"
)
if not defined PY_CMD (
    where py >nul 2>&1
    if not errorlevel 1 (
        py -3 -c "import sys" >nul 2>&1
        if not errorlevel 1 set "PY_CMD=py -3"
    )
)
if not defined PY_CMD goto no_python

%PY_CMD% -c "import sys; sys.exit(0 if sys.version_info >= (3, 9) else 1)" >nul 2>&1
if errorlevel 1 goto old_python

if not exist "%VENV_PY%" (
    echo.
    echo Criando ambiente virtual em .venv ...
    %PY_CMD% -m venv "%VENV_DIR%"
    if errorlevel 1 goto venv_error
)

if "%MODE%"=="2" (
    "%VENV_PY%" "%~dp0build_exe.py" --mode lite
) else (
    "%VENV_PY%" "%~dp0build_exe.py" --mode full
)
if errorlevel 1 goto build_error

echo.
echo Tudo pronto! Veja a pasta "dist".
pause
exit /b 0

:missing_files
echo [ERRO] Arquivos do projeto nao encontrados nesta pasta.
echo Extraia TODO o conteudo do clone-agent-windows.zip antes de rodar.
pause
exit /b 1

:no_python
echo [ERRO] Python 3 nao encontrado NESTE computador (necessario so para gerar o .exe).
echo Baixe em https://www.python.org/downloads/ marcando "Add python.exe to PATH".
echo Quem receber o .exe pronto NAO precisa de Python.
pause
exit /b 1

:old_python
echo [ERRO] E necessario Python 3.9 ou superior para compilar.
pause
exit /b 1

:venv_error
echo [ERRO] Nao foi possivel criar o ambiente virtual em "%VENV_DIR%".
pause
exit /b 1

:build_error
echo.
echo [ERRO] O build falhou. Leia a mensagem acima, feche o app se estiver aberto
echo e tente novamente. Se o antivirus bloqueou, libere a pasta do projeto.
pause
exit /b 1
