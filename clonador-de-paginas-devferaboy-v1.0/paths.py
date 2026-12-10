"""
Resolução de caminhos para modo código-fonte (iniciar.bat / start.sh) e modo executável (PyInstaller).

- Recursos somente-leitura (static/, extension/, LICENSE) ficam em `resource_dir()`
  (`sys._MEIPASS` quando empacotado).
- Dados graváveis (jobs/, .import_token) NUNCA ficam em `_MEIPASS`: em modo executável usam
  `DevFeraBoy_Data/jobs` ao lado do `.exe` (modo portátil) ou `%LOCALAPPDATA%\\DevFeraBoy\\jobs`
  caso a pasta do `.exe` seja protegida (ex.: `C:\\Program Files`).
"""

from __future__ import annotations

import os
import sys
from pathlib import Path

APP_NAME = "DevFeraBoy - Clonador de Paginas"

_DATA_DIR: Path | None = None


def is_frozen() -> bool:
    return bool(getattr(sys, "frozen", False))


def resource_dir() -> Path:
    if is_frozen() and hasattr(sys, "_MEIPASS"):
        return Path(getattr(sys, "_MEIPASS")).resolve()
    return Path(__file__).resolve().parent


def _default_appdata_dir() -> Path:
    if os.name == "nt":
        base = os.environ.get("LOCALAPPDATA") or str(Path.home() / "AppData" / "Local")
        return Path(base) / "DevFeraBoy"
    if sys.platform == "darwin":
        return Path.home() / "Library" / "Application Support" / "DevFeraBoy"
    xdg = os.environ.get("XDG_DATA_HOME", "").strip()
    return (Path(xdg) if xdg else Path.home() / ".local" / "share") / "devferaboy"


def _is_writable_dir(path: Path) -> bool:
    try:
        path.mkdir(parents=True, exist_ok=True)
        probe = path / ".write_probe"
        probe.write_text("ok", encoding="ascii")
        probe.unlink(missing_ok=True)
        return True
    except OSError:
        return False


def data_dir() -> Path:
    global _DATA_DIR
    if _DATA_DIR is not None:
        return _DATA_DIR

    env = os.environ.get("DFB_DATA_DIR", "").strip()
    if env:
        _DATA_DIR = Path(env).expanduser().resolve()
    elif not is_frozen():
        # Compatível 100% com iniciar.bat / start.sh e suítes de teste existentes
        _DATA_DIR = Path(__file__).resolve().parent / "jobs"
    else:
        portable = Path(sys.executable).resolve().parent / "DevFeraBoy_Data" / "jobs"
        _DATA_DIR = portable if _is_writable_dir(portable) else _default_appdata_dir() / "jobs"

    _DATA_DIR.mkdir(parents=True, exist_ok=True)
    return _DATA_DIR


def configure_browser_path() -> Path:
    """Aponta o Playwright para o Chromium embutido (se houver) ou para a pasta persistente do usuário."""
    if not is_frozen():
        env = os.environ.get("PLAYWRIGHT_BROWSERS_PATH", "").strip()
        if env:
            return Path(env)
        if os.name == "nt":
            return Path(os.environ.get("LOCALAPPDATA", str(Path.home() / "AppData" / "Local"))) / "ms-playwright"
        return Path.home() / ".cache" / "ms-playwright"

    bundled = resource_dir() / "ms-playwright"
    if bundled.is_dir() and any(p.is_dir() for p in bundled.glob("chromium*")):
        os.environ["PLAYWRIGHT_BROWSERS_PATH"] = str(bundled)
        return bundled

    persistent = data_dir().parent / "browsers"
    persistent.mkdir(parents=True, exist_ok=True)
    os.environ["PLAYWRIGHT_BROWSERS_PATH"] = str(persistent)
    return persistent
