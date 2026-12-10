"""
Gerador do executável standalone do DevFeraBoy (sem Python para o usuário final).

Uso:
    python build_exe.py              # modo completo (pasta + Chromium embutido + .zip pronto)
    python build_exe.py --mode lite  # .exe único leve (baixa o Chromium na 1ª execução)
    python build_exe.py --skip-deps  # não roda pip install (usa o ambiente atual)

IMPORTANTE: gere no mesmo sistema operacional do destino (no Windows gere o .exe do Windows).
"""

from __future__ import annotations

import argparse
import os
import platform
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DIST = ROOT / "dist"
WORK = ROOT / ".pyinstaller-work"

README_FULL = """============================================================
  DevFeraBoy - Clonador de Paginas (Versao Executavel)
============================================================

COMO USAR:
1. Extraia TODA esta pasta do .zip antes de abrir.
2. De dois cliques em DevFeraBoy.exe (ou DevFeraBoy no Linux).
3. O navegador vai abrir sozinho em http://127.0.0.1:8000
4. Cole a URL do site e clique em "Clonar pagina".
5. Para fechar o app, feche a janelinha preta do console.

NAO PRECISA INSTALAR NADA:
Python e o navegador Chromium ja estao incluidos nesta pasta.
Funciona offline para abrir os clones; para clonar um site novo,
basta ter internet (ou usar "Capturar esta aba" numa pagina aberta).

ONDE FICAM SEUS CLONES:
- Temporarios (ate 3h) na pasta DevFeraBoy_Data/jobs ao lado do app.
- Para guardar para sempre, clique em "Baixar ZIP" ou "Baixar .html".

SE O ANTIVIRUS OU SMARTSCREEN AVISAR:
- Se estiver em C:\\Arquivos de Programas, mova a pasta para a Area de
  Trabalho ou Documentos (pastas protegidas exigem permissao de escrita).
- Nao apague a pasta _internal: ela contem o motor do app.

------------------------------------------------------------
Codigo da ferramenta sob licenca MIT (veja _internal/LICENSE).
Fontes locais sob SIL Open Font License 1.1
(_internal/static/fonts/OFL-LICENSES.txt).
Chromium (c) The Chromium Authors; Playwright (c) Microsoft,
ambos sob licencas permissivas incluidas em _internal.
Os sites clonados pertencem aos seus respectivos titulares.
============================================================
"""


def run(cmd: list[str], env: dict | None = None) -> None:
    print(f"\n> {' '.join(cmd)}", flush=True)
    subprocess.check_call(cmd, cwd=str(ROOT), env=env)


def platform_tag() -> str:
    if os.name == "nt":
        return "win64" if platform.machine().lower() in ("amd64", "x86_64", "arm64") else "win32"
    if sys.platform == "darwin":
        return "macos"
    return "linux"


def zip_tree(src_dir: Path, zip_path: Path, arc_root: str) -> None:
    """Compacta preservando bits de permissão (necessário para executáveis em Linux/macOS)."""
    with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6, allowZip64=True) as zf:
        for f in sorted(src_dir.rglob("*")):
            rel = f"{arc_root}/{f.relative_to(src_dir).as_posix()}"
            if f.is_symlink():
                # Playwright/Chromium em Linux/macOS pode conter symlinks; grava o alvo real
                target = f.resolve()
                if target.is_dir():
                    continue
                info = zipfile.ZipInfo(rel)
                info.external_attr = (target.stat().st_mode & 0xFFFF) << 16
                info.compress_type = zipfile.ZIP_DEFLATED
                zf.writestr(info, target.read_bytes())
            elif f.is_file():
                st = f.stat()
                info = zipfile.ZipInfo.from_file(f, arcname=rel)
                info.external_attr = (st.st_mode & 0xFFFF) << 16
                info.compress_type = zipfile.ZIP_DEFLATED
                with f.open("rb") as fh:
                    zf.writestr(info, fh.read(), compress_type=zipfile.ZIP_DEFLATED, compresslevel=6)


def dir_size_mb(path: Path) -> float:
    if path.is_file():
        return path.stat().st_size / (1024 * 1024)
    return sum(f.stat().st_size for f in path.rglob("*") if f.is_file() and not f.is_symlink()) / (1024 * 1024)


def main() -> int:
    parser = argparse.ArgumentParser(description="Gera o executável standalone do DevFeraBoy.")
    parser.add_argument("--mode", choices=("full", "lite"), default="full")
    parser.add_argument("--skip-deps", action="store_true")
    args = parser.parse_args()

    for required in ("app.py", "launcher.py", "paths.py", "devferaboy.spec", "static/index.html"):
        if not (ROOT / required).exists():
            print(f"[ERRO] Arquivo obrigatorio ausente: {required}")
            return 1

    tag = platform_tag()
    print("=" * 64)
    print(f"  Build DevFeraBoy standalone  |  modo={args.mode}  |  alvo={tag}")
    print("=" * 64)
    if os.name != "nt":
        print("[INFO] Voce esta fora do Windows: sera gerado o binario deste sistema.")
        print("       Para gerar o .exe do Windows, rode gerar_exe.bat num PC Windows.\n")

    if not args.skip_deps:
        print("[1/4] Instalando dependencias de build (PyInstaller)...")
        run([sys.executable, "-m", "pip", "install", "--disable-pip-version-check", "-r", "requirements-build.txt"])
    else:
        print("[1/4] Pulando instalacao de dependencias (--skip-deps).")

    if args.mode == "full":
        print("\n[2/4] Garantindo Chromium do Playwright para embutir...")
        run([sys.executable, "-m", "playwright", "install", "chromium"])
        # Falhar alto e claro em vez de gerar pacote "completo" sem navegador
        browsers_env = os.environ.get("DFB_BROWSERS_DIR", "").strip() or os.environ.get("PLAYWRIGHT_BROWSERS_PATH", "").strip()
        if browsers_env == "0":
            import playwright as _pw
            browsers_dir = Path(_pw.__file__).resolve().parent / ".local-browsers"
        elif browsers_env:
            browsers_dir = Path(browsers_env)
        elif os.name == "nt":
            browsers_dir = Path(os.environ.get("LOCALAPPDATA", str(Path.home() / "AppData" / "Local"))) / "ms-playwright"
        else:
            browsers_dir = Path.home() / ".cache" / "ms-playwright"
        has_browser = browsers_dir.is_dir() and any(
            sub.is_dir() and sub.name.startswith(("chromium-", "chromium_headless_shell-"))
            for sub in browsers_dir.iterdir()
        )
        if not has_browser:
            print(f"[ERRO] Chromium nao encontrado em {browsers_dir} apos a instalacao.")
            print("       O pacote completo NAO foi gerado (ele sairia sem navegador).")
            return 1
    else:
        print("\n[2/4] Modo lite: Chromium sera baixado pelo .exe na primeira execucao.")

    print("\n[3/4] Compilando com PyInstaller (pode levar de 2 a 6 minutos)...")
    DIST.mkdir(exist_ok=True)
    if WORK.exists():
        shutil.rmtree(WORK, ignore_errors=True)

    env = os.environ.copy()
    if args.mode == "full":
        env["DFB_ONEFILE"] = "0"
        env["DFB_BUNDLE_BROWSER"] = "1"
        env["DFB_OUT_NAME"] = "DevFeraBoy"
        raw_out = DIST / "DevFeraBoy"
        if raw_out.exists():
            shutil.rmtree(raw_out, ignore_errors=True)
    else:
        env["DFB_ONEFILE"] = "1"
        env["DFB_BUNDLE_BROWSER"] = "0"
        env["DFB_OUT_NAME"] = "DevFeraBoy" if os.name == "nt" else "DevFeraBoy-lite"

    run(
        [
            sys.executable,
            "-m",
            "PyInstaller",
            "--noconfirm",
            "--clean",
            "--distpath",
            str(DIST),
            "--workpath",
            str(WORK),
            "devferaboy.spec",
        ],
        env=env,
    )

    print("\n[4/4] Finalizando pacote para distribuicao...")
    if args.mode == "full":
        folder_name = f"DevFeraBoy-{tag}"
        final_dir = DIST / folder_name
        if final_dir.exists():
            shutil.rmtree(final_dir, ignore_errors=True)
        shutil.move(str(DIST / "DevFeraBoy"), str(final_dir))
        (final_dir / "LEIA-ME.txt").write_bytes(README_FULL.replace("\n", "\r\n").encode("ascii"))
        zip_path = DIST / f"{folder_name}.zip"
        zip_path.unlink(missing_ok=True)
        zip_tree(final_dir, zip_path, folder_name)
        exe_name = "DevFeraBoy.exe" if os.name == "nt" else "DevFeraBoy"
        print("\n" + "=" * 64)
        print("  BUILD COMPLETO CONCLUIDO!")
        print("=" * 64)
        print(f"  Pasta pronta : {final_dir} ({dir_size_mb(final_dir):.0f} MB)")
        print(f"  ZIP p/ enviar: {zip_path} ({zip_path.stat().st_size / (1024*1024):.1f} MB)")
        print(f"\n  Para testar: abra {final_dir / exe_name}")
        print(f"  Para mandar para outras pessoas: envie apenas {zip_path.name}")
    else:
        exe_path = DIST / ("DevFeraBoy.exe" if os.name == "nt" else "DevFeraBoy-lite")
        print("\n" + "=" * 64)
        print("  BUILD LITE CONCLUIDO!")
        print("=" * 64)
        print(f"  Executavel: {exe_path} ({dir_size_mb(exe_path):.1f} MB)")
        print("  Na 1a abertura ele baixa o Chromium (~160 MB) uma unica vez.")

    shutil.rmtree(WORK, ignore_errors=True)
    print("=" * 64 + "\n")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except subprocess.CalledProcessError as exc:
        print(f"\n[ERRO] O comando falhou com codigo {exc.returncode}.")
        sys.exit(exc.returncode or 1)
    except KeyboardInterrupt:
        print("\nBuild cancelado pelo usuario.")
        sys.exit(130)
