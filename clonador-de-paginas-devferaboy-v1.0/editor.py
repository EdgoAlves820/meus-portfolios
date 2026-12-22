"""Editor rápido pós-clone: trocar textos e links no clone já capturado.

Serve para personalizar um clone antes de publicar/exportar (nome da
empresa, telefone/WhatsApp, preços, links de redes sociais etc.) sem
abrir o HTML na mão.

Escopo deliberado (previsível e testável):
- Textos: nós de texto do HTML (fora de <script>/<style>), atributos
  alt/title/placeholder e o content de <meta>. Não altera scripts.
- Links: atributos href/src/action/poster/data-src/cite/background,
  srcset, url()/@import em CSS e em <style>/style="" do HTML.
- Só arquivos dentro da pasta do clone, sem symlinks. Arquivo que não
  muda não é reescrito (nada de reformatar o clone inteiro).
"""

from __future__ import annotations

import json
import re
import zipfile
from pathlib import Path

from bs4 import BeautifulSoup, NavigableString

MAX_PAIRS = 100
MAX_FROM_LEN = 2000
MAX_TO_LEN = 2000
_HTML_SUFFIXES = {".html", ".htm"}
_CSS_SUFFIXES = {".css"}
_URL_ATTRS = ("href", "src", "action", "poster", "data-src", "cite", "background")
_SRCSET_ATTRS = ("srcset", "data-srcset")
_TEXT_ATTRS = ("alt", "title", "placeholder")
_CSS_URL_RE = re.compile(r"url\(\s*(['\"]?)([^'\")]+)\1\s*\)", re.IGNORECASE)
_CSS_IMPORT_RE = re.compile(r"(@import\s+)(['\"])([^'\"]+)\2", re.IGNORECASE)
_DANGEROUS_SCHEMES = ("javascript:", "vbscript:", "data:text/html")


class EditError(ValueError):
    """Entrada inválida do editor (vira HTTP 400 na API)."""


def _normalize_pairs(pairs, kind: str) -> list[tuple[str, str]]:
    """Valida e deduplica pares (de, para) vindos da API/UI."""
    if pairs is None:
        return []
    if not isinstance(pairs, list):
        raise EditError(f"Lista de {kind} inválida.")
    if len(pairs) > MAX_PAIRS:
        raise EditError(f"Máximo de {MAX_PAIRS} trocas de {kind} por vez.")
    normalized: list[tuple[str, str]] = []
    seen: set[str] = set()
    for pair in pairs:
        if not isinstance(pair, dict):
            raise EditError(f"Troca de {kind} inválida: esperado objeto com 'from' e 'to'.")
        old = pair.get("from")
        new = pair.get("to")
        if not isinstance(old, str) or not isinstance(new, str):
            raise EditError(f"Troca de {kind} inválida: 'from' e 'to' devem ser textos.")
        if not old.strip():
            raise EditError(f"Troca de {kind} sem texto de origem ('from' vazio).")
        if len(old) > MAX_FROM_LEN or len(new) > MAX_TO_LEN:
            raise EditError(f"Troca de {kind} longa demais (máx. {MAX_TO_LEN} caracteres).")
        if kind == "links" and new.strip().lower().startswith(_DANGEROUS_SCHEMES):
            raise EditError("Destino de link não permitido (esquema perigoso).")
        if old in seen:
            continue
        seen.add(old)
        normalized.append((old, new))
    return normalized


def _collect_files(site_dir: Path) -> list[Path]:
    """Arquivos editáveis do clone, sem symlinks nem fugas da pasta."""
    root = site_dir.resolve()
    files: list[Path] = []
    for path in sorted(site_dir.rglob("*")):
        if path.is_symlink() or not path.is_file():
            continue
        if root not in path.resolve().parents:
            continue
        if path.suffix.lower() in _HTML_SUFFIXES | _CSS_SUFFIXES:
            files.append(path)
    return files


def _apply_pairs(value: str, pairs, counts: list[int]) -> str:
    """Substitui cada 'de' por 'para' em value, somando em counts."""
    updated = value
    for idx, (old, new) in enumerate(pairs):
        hits = updated.count(old)
        if hits:
            updated = updated.replace(old, new)
            counts[idx] += hits
    return updated


def _replace_in_css_urls(text: str, pairs, counts: list[int]) -> tuple[str, int]:
    """Substitui ocorrências só dentro de url()/@import de um CSS."""
    total = 0

    def apply(value: str) -> str:
        nonlocal total
        before = sum(counts)
        out = _apply_pairs(value, pairs, counts)
        total += sum(counts) - before
        return out

    text = _CSS_URL_RE.sub(lambda m: f"url({m.group(1)}{apply(m.group(2))}{m.group(1)})", text)
    text = _CSS_IMPORT_RE.sub(lambda m: f"{m.group(1)}{m.group(2)}{apply(m.group(3))}{m.group(2)}", text)
    return text, total


def _edit_html(text: str, text_pairs, link_pairs, text_counts, link_counts) -> tuple[str, int]:
    """Aplica as trocas num HTML. Retorna (novo_texto, nº de alterações)."""
    soup = BeautifulSoup(text, "html.parser")
    changed = 0

    if text_pairs:
        # Nós de texto fora de <script>/<style>
        for node in soup.find_all(string=True):
            if not isinstance(node, NavigableString):
                continue
            parent = node.parent
            if parent is not None and parent.name in ("script", "style"):
                continue
            original = str(node)
            updated = _apply_pairs(original, text_pairs, text_counts)
            if updated != original:
                changed += 1
                node.replace_with(NavigableString(updated))

        # Atributos de texto: alt/title/placeholder e content de <meta>
        for tag in soup.find_all(True):
            attrs = _TEXT_ATTRS + (("content",) if tag.name == "meta" else ())
            for attr in attrs:
                value = tag.get(attr)
                if not isinstance(value, str):
                    continue
                updated = _apply_pairs(value, text_pairs, text_counts)
                if updated != value:
                    tag[attr] = updated
                    changed += 1

    if link_pairs:
        for tag in soup.find_all(True):
            for attr in _URL_ATTRS + _SRCSET_ATTRS:
                value = tag.get(attr)
                if not isinstance(value, str):
                    continue
                updated = _apply_pairs(value, link_pairs, link_counts)
                if updated != value:
                    tag[attr] = updated
                    changed += 1
            style = tag.get("style")
            if isinstance(style, str) and "url(" in style.lower():
                updated, hits = _replace_in_css_urls(style, link_pairs, link_counts)
                if hits:
                    tag["style"] = updated
                    changed += 1
        for style_tag in soup.find_all("style"):
            css = style_tag.string
            if css and ("url(" in css.lower() or "@import" in css.lower()):
                updated, hits = _replace_in_css_urls(str(css), link_pairs, link_counts)
                if hits:
                    style_tag.string = updated
                    changed += 1

    return str(soup), changed


def apply_edits(site_dir: Path, text_replacements=None, link_replacements=None) -> dict:
    """Aplica as trocas no clone. Retorna relatório com contagens e avisos."""
    text_pairs = _normalize_pairs(text_replacements, "textos")
    link_pairs = _normalize_pairs(link_replacements, "links")
    if not text_pairs and not link_pairs:
        raise EditError("Nenhuma troca informada: preencha ao menos um par 'de/para'.")

    site_dir = Path(site_dir)
    if not site_dir.is_dir():
        raise EditError("Pasta do clone não encontrada.")

    text_counts = [0] * len(text_pairs)
    link_counts = [0] * len(link_pairs)
    files_changed: list[str] = []
    warnings: list[str] = []

    for path in _collect_files(site_dir):
        rel = path.relative_to(site_dir).as_posix()
        try:
            original = path.read_text("utf-8")
        except (UnicodeDecodeError, OSError):
            warnings.append(f"Não consegui ler como texto UTF-8, pulei: {rel}")
            continue
        if path.suffix.lower() in _HTML_SUFFIXES:
            updated, changed = _edit_html(
                original, text_pairs, link_pairs, text_counts, link_counts
            )
        elif link_pairs:
            updated, css_hits = _replace_in_css_urls(original, link_pairs, link_counts)
            changed = css_hits
        else:
            continue
        if changed and updated != original:
            path.write_text(updated, "utf-8")
            files_changed.append(rel)

    report_text = [
        {"from": old, "to": new, "count": text_counts[i]}
        for i, (old, new) in enumerate(text_pairs)
    ]
    report_links = [
        {"from": old, "to": new, "count": link_counts[i]}
        for i, (old, new) in enumerate(link_pairs)
    ]
    for item in report_text:
        if item["count"] == 0:
            warnings.append(f"Texto não encontrado no clone: {item['from']!r}")
    for item in report_links:
        if item["count"] == 0:
            warnings.append(f"Link não encontrado no clone: {item['from']!r}")

    return {
        "text_replacements": report_text,
        "link_replacements": report_links,
        "files_changed": files_changed,
        "total_changes": sum(text_counts) + sum(link_counts),
        "warnings": warnings,
    }


def rebuild_package(site_dir: Path, job_dir: Path) -> list[dict]:
    """Recria clone.zip e files.json após a edição (mesma regra do cloner)."""
    site_dir = Path(site_dir)
    job_dir = Path(job_dir)
    zip_path = job_dir / "clone.zip"
    entries: list[dict] = []
    with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        for f in sorted(site_dir.rglob("*")):
            if f.is_file() and not f.is_symlink():
                rel = f.relative_to(site_dir).as_posix()
                zf.write(f, arcname=rel)
                entries.append({"path": rel, "size": f.stat().st_size})
        # Mesma regra do cloner: só a captura integral JPEG entra no ZIP;
        # o PDF de referência fica fora do pacote (baixável na interface).
        for extra_name, src in (
            ("referencia-fullpage.jpg", job_dir / "fullpage.jpg"),
        ):
            if src.exists():
                zf.write(src, arcname=extra_name)
                entries.append({"path": extra_name, "size": src.stat().st_size})
    (job_dir / "files.json").write_text(json.dumps(entries, ensure_ascii=False), "utf-8")
    return entries
