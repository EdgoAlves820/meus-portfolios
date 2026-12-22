"""
Ponto de entrada do executável DevFeraBoy (.exe no Windows / binário em Linux/macOS).

- Abre o navegador automaticamente quando o servidor está pronto.
- Se já houver um DevFeraBoy rodando na porta, apenas abre a aba (não duplica servidor).
- Se a porta estiver ocupada por outro programa, escolhe a próxima livre automaticamente.
- No modo .exe leve (sem Chromium embutido), baixa o Chromium uma única vez para a pasta de dados.
"""

from __future__ import annotations

import multiprocessing

multiprocessing.freeze_support()

import json
import os
import socket
import subprocess
import sys
import threading
import time
import urllib.request
import webbrowser
from pathlib import Path

for _stream in (sys.stdout, sys.stderr):
    if _stream is not None and hasattr(_stream, "reconfigure"):
        try:
            _stream.reconfigure(encoding="utf-8", errors="replace")
        except Exception:
            pass

from paths import APP_NAME, configure_browser_path, data_dir, is_frozen, resource_dir

APP_ID = "devferaboy-clonador"


def _health(port: int) -> dict | None:
    try:
        with urllib.request.urlopen(f"http://127.0.0.1:{port}/healthz", timeout=1.0) as resp:
            if resp.status == 200:
                return json.loads(resp.read().decode("utf-8"))
    except Exception:
        return None
    return None


def _port_in_use(port: int) -> bool:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.settimeout(0.35)
        return s.connect_ex(("127.0.0.1", port)) == 0


def _has_chromium(browsers_dir: Path) -> bool:
    if not browsers_dir.is_dir():
        return False
    names = ("headless_shell.exe", "chrome.exe") if os.name == "nt" else ("headless_shell", "chrome")
    for sub in browsers_dir.glob("chromium*"):
        if sub.is_dir():
            for name in names:
                if any(sub.rglob(name)):
                    return True
    return False


def ensure_chromium(browsers_dir: Path) -> bool:
    if _has_chromium(browsers_dir):
        return True
    driver = resource_dir() / "playwright" / "driver"
    node = driver / ("node.exe" if os.name == "nt" else "node")
    cli = driver / "package" / "cli.js"
    if not node.exists() or not cli.exists():
        if is_frozen():
            print("[AVISO] Driver do Playwright nao encontrado dentro do executavel.")
        else:
            print("[AVISO] Chromium nao encontrado. Rode iniciar.bat (Windows) ou:")
            print("        python -m playwright install chromium")
        return False

    print("\n" + "=" * 62)
    print("  PRIMEIRA EXECUCAO: baixando o navegador Chromium (~160 MB)")
    print("  Isso acontece so uma vez e precisa de internet.")
    print("=" * 62 + "\n", flush=True)

    env = os.environ.copy()
    env["PLAYWRIGHT_BROWSERS_PATH"] = str(browsers_dir)
    creationflags = subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0
    try:
        rc = subprocess.call([str(node), str(cli), "install", "chromium"], env=env, creationflags=creationflags)
    except Exception as exc:
        print(f"[AVISO] Falha ao baixar o Chromium: {exc}")
        return False

    ok = rc == 0 and _has_chromium(browsers_dir)
    if not ok:
        print("[AVISO] Download incompleto. O modo rapido (sem JavaScript) continuara disponivel.")
    else:
        print("\n[OK] Chromium instalado! Iniciando o DevFeraBoy...\n", flush=True)
    return ok


def _open_browser_when_ready(port: int, stop_flag: threading.Event):
    url = f"http://127.0.0.1:{port}/"
    for _ in range(80):
        if stop_flag.is_set():
            return
        h = _health(port)
        if h and h.get("app") == APP_ID:
            webbrowser.open(url)
            return
        time.sleep(0.25)


def main() -> int:
    browsers_dir = configure_browser_path()

    try:
        port = int(os.environ.get("PORT", "8000"))
    except ValueError:
        port = 8000

    existing = _health(port)
    if existing and existing.get("app") == APP_ID:
        url = f"http://127.0.0.1:{port}/"
        print(f"O {APP_NAME} ja esta rodando em {url}")
        print("Abrindo o navegador... (esta janela pode ser fechada)")
        webbrowser.open(url)
        time.sleep(2.5)
        return 0

    if _port_in_use(port):
        for candidate in range(port + 1, port + 30):
            if not _port_in_use(candidate):
                print(f"[INFO] Porta {port} ocupada por outro programa; usando a porta {candidate}.")
                port = candidate
                break
        else:
            print(f"[ERRO] Nenhuma porta livre encontrada entre {port} e {port + 29}.")
            return 1

    host = os.environ.get("HOST", "127.0.0.1")
    try:
        from app import validate_bind_config

        validate_bind_config(host, os.environ.get("CLONEAGENT_API_KEY", ""))
    except RuntimeError as exc:
        print(f"[ERRO] {exc}")
        return 1

    ensure_chromium(browsers_dir)

    import uvicorn
    from app import VERSION, app

    url = f"http://127.0.0.1:{port}/"
    bar = "=" * 66
    print("\n" + bar)
    print(f"  {APP_NAME}  ·  v{VERSION}")
    print(bar)
    print(f"  Endereco local :  {url}")
    print(f"  Seus clones    :  {data_dir()}")
    print("")
    print("  O navegador vai abrir automaticamente em instantes.")
    print("  Para encerrar o app: feche esta janela ou pressione Ctrl+C.")
    print(bar + "\n", flush=True)

    stop_flag = threading.Event()
    opener = threading.Thread(target=_open_browser_when_ready, args=(port, stop_flag), daemon=True)
    opener.start()

    config = uvicorn.Config(
        app,
        host=host,
        port=port,
        log_level="warning",
        access_log=False,
        timeout_graceful_shutdown=2,
    )
    server = uvicorn.Server(config)
    try:
        server.run()
    except KeyboardInterrupt:
        pass
    finally:
        stop_flag.set()
    print("\nDevFeraBoy encerrado. Ate logo!")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as exc:  # janela não fecha sem explicação em caso de erro fatal
        print(f"\n[ERRO FATAL] {exc}")
        if os.name == "nt":
            try:
                input("Pressione Enter para fechar...")
            except EOFError:
                time.sleep(8)
        sys.exit(1)
