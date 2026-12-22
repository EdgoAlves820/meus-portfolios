@echo off
rem ============================================================
rem  CloneAgent - Inicializador para Windows
rem  Uso: de dois cliques neste arquivo.
rem  Para usar outra porta:  set PORT=8080 && iniciar.bat
rem ============================================================
setlocal
chcp 65001 >nul
cd /d "%~dp0"
title CloneAgent - Servidor Local

if not exist "%~dp0app.py" goto missing_files
if not exist "%~dp0requirements.txt" goto missing_files

if not defined PORT set "PORT=8000"
echo %PORT%| findstr /r "^[0-9][0-9]*$" >nul
if errorlevel 1 (
    echo [ERRO] PORT invalida: "%PORT%". Use um numero, ex.: set PORT=8080 ^&^& iniciar.bat
    pause
    exit /b 1
)
if %PORT% LSS 1 goto bad_port
if %PORT% GTR 65535 goto bad_port
set "VENV_DIR=%~dp0.venv"
set "VENV_PY=%VENV_DIR%\Scripts\python.exe"
if not defined HOST set "HOST=127.0.0.1"
rem Nao expor na rede sem chave de API
set "HOST_LOCAL="
if /i "%HOST%"=="127.0.0.1" set "HOST_LOCAL=1"
if /i "%HOST%"=="localhost" set "HOST_LOCAL=1"
if "%HOST%"=="::1" set "HOST_LOCAL=1"
echo %HOST%| findstr /b /c:"127." >nul && set "HOST_LOCAL=1"
if not defined HOST_LOCAL if not defined CLONEAGENT_API_KEY goto host_sem_chave
set "APP_URL=http://localhost:%PORT%"

echo ============================================================
echo   CloneAgent - Clonador de paginas em HTML + CSS
echo ============================================================
echo.

rem 1) Localizar Python real (ignora o atalho da Microsoft Store)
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

rem 2) Criar ambiente virtual (.venv) na primeira execucao
if not exist "%VENV_PY%" (
    echo [1/4] Criando ambiente virtual em .venv ^(primeira execucao^)...
    %PY_CMD% -m venv "%VENV_DIR%"
    if errorlevel 1 goto venv_error
) else (
    echo [1/4] Ambiente virtual .venv encontrado.
)

rem 3) Instalar/verificar dependencias
echo [2/4] Verificando dependencias Python...
"%VENV_PY%" -m pip install --disable-pip-version-check -r "%~dp0requirements.txt"
if errorlevel 1 goto pip_error

rem 4) Instalar/verificar Chromium do Playwright
echo [3/4] Verificando navegador Chromium...
"%VENV_PY%" -m playwright install chromium
if errorlevel 1 echo [AVISO] Falha ao baixar o Chromium. O modo rapido sem navegador ainda funcionara.

rem 5) Subir servidor e abrir o navegador quando estiver pronto
echo [4/4] Iniciando servidor em %APP_URL% ...
echo.
echo ============================================================
echo   CloneAgent rodando em:  %APP_URL%
echo   O navegador abrira automaticamente em instantes.
echo.
echo   Para encerrar: pressione Ctrl+C ou feche esta janela.
echo ============================================================
echo.

where powershell >nul 2>&1
if not errorlevel 1 (
    start "CloneAgentAutoOpen" /min powershell -NoProfile -ExecutionPolicy Bypass -Command "for($i=0;$i -lt 40;$i++){ try { $r = Invoke-WebRequest -UseBasicParsing '%APP_URL%/healthz' -TimeoutSec 2; if ($r.StatusCode -eq 200) { Start-Process '%APP_URL%'; exit } } catch {}; Start-Sleep -Milliseconds 700 }"
) else (
    start "CloneAgentAutoOpen" /min cmd /c "timeout /t 3 /nobreak >nul & rundll32 url.dll,FileProtocolHandler %APP_URL%"
)

rem Para rede local: set HOST=0.0.0.0, defina CLONEAGENT_API_KEY e CLONEAGENT_ALLOWED_HOSTS antes de rodar
"%VENV_PY%" -m uvicorn app:app --host %HOST% --port %PORT%
if errorlevel 1 goto server_error

echo.
echo Servidor encerrado.
pause
exit /b 0

:host_sem_chave
echo [ERRO] HOST=%HOST% expoe o Clonador fora deste computador, mas CLONEAGENT_API_KEY nao foi definida.
echo Defina CLONEAGENT_API_KEY ^(e CLONEAGENT_ALLOWED_HOSTS^) ou use HOST=127.0.0.1.
pause
exit /b 1

:bad_port
echo [ERRO] PORT fora do intervalo 1-65535: "%PORT%".
pause
exit /b 1

:missing_files
echo [ERRO] Arquivos do CloneAgent nao encontrados nesta pasta.
echo Se voce baixou um .zip, extraia TODA a pasta antes de executar iniciar.bat.
echo.
pause
exit /b 1

:no_python
echo [ERRO] Python 3 nao foi encontrado neste computador.
echo.
echo 1. Baixe e instale em: https://www.python.org/downloads/
echo 2. IMPORTANTE: marque a caixa "Add python.exe to PATH" no instalador.
echo 3. Feche esta janela e execute iniciar.bat novamente.
echo.
pause
exit /b 1

:old_python
echo [ERRO] E necessario Python 3.9 ou superior.
echo Baixe a versao mais recente em: https://www.python.org/downloads/
echo.
pause
exit /b 1

:venv_error
echo [ERRO] Nao foi possivel criar o ambiente virtual em "%VENV_DIR%".
echo Verifique se a pasta nao esta bloqueada pelo antivirus ou sem permissao de escrita.
echo.
pause
exit /b 1

:pip_error
echo [ERRO] Falha ao instalar as dependencias Python.
echo Verifique sua conexao com a internet ou proxy e tente novamente.
echo Se o problema persistir, apague a pasta .venv e rode iniciar.bat de novo.
echo.
pause
exit /b 1

:server_error
echo.
echo [ERRO] O servidor parou com erro.
echo Se a porta %PORT% ja estiver em uso, feche a outra janela do CloneAgent
echo ou execute no Prompt de Comando:  set PORT=8080 ^&^& iniciar.bat
echo.
pause
exit /b 1
