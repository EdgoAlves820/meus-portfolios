# -*- mode: python ; coding: utf-8 -*-
"""Configuração do PyInstaller para o DevFeraBoy · Clonador de Páginas.

Variáveis de ambiente controladas por build_exe.py / gerar_exe.bat:
- DFB_ONEFILE=0 (padrão): gera pasta onedir (abre rápido, ideal com Chromium embutido).
- DFB_ONEFILE=1: gera um único DevFeraBoy.exe (leve, sem Chromium embutido).
- DFB_BUNDLE_BROWSER=1 (padrão em onedir): embute Chromium + headless_shell + ffmpeg.
- DFB_OUT_NAME: nome da pasta/binário de saída (padrão: DevFeraBoy).
"""

import os
from pathlib import Path

from PyInstaller.utils.hooks import collect_all, collect_submodules

ROOT = Path(SPECPATH)
ONEFILE = os.environ.get("DFB_ONEFILE", "0") == "1"
BUNDLE_BROWSER = os.environ.get("DFB_BUNDLE_BROWSER", "1") == "1"
OUT_NAME = os.environ.get("DFB_OUT_NAME", "DevFeraBoy")

datas = [
    (str(ROOT / "static"), "static"),
    (str(ROOT / "extension"), "extension"),
    (str(ROOT / "LICENSE"), "."),
    (str(ROOT / "README.md"), "."),
]
binaries = []
hiddenimports = (
    collect_submodules("uvicorn")
    + collect_submodules("anyio")
    + [
        "greenlet",
        "greenlet._greenlet",
        "soupsieve",
        "bs4",
        "lxml",
        "lxml.etree",
        "lxml._elementpath",
        "httpx",
        "httpcore",
        "h11",
        "sniffio",
        "certifi",
        "typing_extensions",
        "validator",
    ]
)

pw_datas, pw_binaries, pw_hidden = collect_all("playwright")
datas += pw_datas
binaries += pw_binaries
hiddenimports += pw_hidden

if BUNDLE_BROWSER:
    bp_raw = (
        os.environ.get("DFB_BROWSERS_DIR", "").strip()
        or os.environ.get("PLAYWRIGHT_BROWSERS_PATH", "").strip()
    )
    if not bp_raw:
        if os.name == "nt":
            bp_raw = str(
                Path(os.environ.get("LOCALAPPDATA", str(Path.home() / "AppData" / "Local")))
                / "ms-playwright"
            )
        else:
            bp_raw = str(Path.home() / ".cache" / "ms-playwright")
    if bp_raw == "0":
        # PLAYWRIGHT_BROWSERS_PATH=0 instala dentro do pacote playwright
        import playwright as _pw
        bp = Path(_pw.__file__).resolve().parent / ".local-browsers"
    else:
        bp = Path(bp_raw)
    bundled = []
    if bp.is_dir():
        for sub in sorted(bp.iterdir()):
            if sub.is_dir() and sub.name.startswith(
                ("chromium-", "chromium_headless_shell-", "ffmpeg-")
            ):
                datas.append((str(sub), f"ms-playwright/{sub.name}"))
                bundled.append(sub.name)
    if not any(name.startswith("chromium") for name in bundled):
        raise SystemExit(
            f"[ERRO] DFB_BUNDLE_BROWSER=1 mas nenhum Chromium encontrado em {bp}. "
            "Rode 'python -m playwright install chromium' antes de compilar."
        )

icon_file = ROOT / "build" / "devferaboy.ico"
icon_arg = str(icon_file) if (os.name == "nt" and icon_file.exists()) else None

a = Analysis(
    [str(ROOT / "launcher.py")],
    pathex=[str(ROOT)],
    binaries=binaries,
    datas=datas,
    hiddenimports=hiddenimports,
    hookspath=[],
    runtime_hooks=[],
    excludes=["tkinter", "matplotlib", "numpy", "pandas", "PIL", "fontTools", "pytest"],
    noarchive=False,
)

pyz = PYZ(a.pure)

if ONEFILE:
    exe = EXE(
        pyz,
        a.scripts,
        a.binaries,
        a.datas,
        [],
        name=OUT_NAME,
        debug=False,
        bootloader_ignore_signals=False,
        strip=False,
        upx=False,
        console=True,
        icon=icon_arg,
        disable_windowed_traceback=False,
    )
else:
    exe = EXE(
        pyz,
        a.scripts,
        [],
        exclude_binaries=True,
        name=OUT_NAME,
        debug=False,
        bootloader_ignore_signals=False,
        strip=False,
        upx=False,
        console=True,
        icon=icon_arg,
        disable_windowed_traceback=False,
    )
    coll = COLLECT(
        exe,
        a.binaries,
        a.datas,
        strip=False,
        upx=False,
        name=OUT_NAME,
    )
