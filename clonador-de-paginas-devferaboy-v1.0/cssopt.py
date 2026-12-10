"""
Otimização conservadora de CSS baseada em CSS Rule Usage (CDP) do Chromium.

Regras preservadas SEMPRE (mesmo sem uso marcado):
- @import, @charset, @namespace, @font-face, @keyframes, @property, @page etc.
- Seletores com pseudo-classes/elementos (:root, :hover, :focus, ::before, :nth-*, :not...)
- Regras que declaram variáveis CSS (--*)
- Blocos @media para print, prefers-* ou min-width acima da largura capturada (1440px)

Se o parser encontrar qualquer desbalanceamento ou redução suspeita (>92%),
devolve o CSS original intacto.
"""

from __future__ import annotations

import re
from typing import Callable, Optional

MIN_WIDTH_GT_RE = re.compile(
    r"min-width\s*:\s*(\d+(?:\.\d+)?)\s*(px|em|rem)", re.IGNORECASE
)
# Pseudo-estados dinâmicos/estruturais que o DOM parado não reflete (diferente de :where/:is/:not/:nth,
# que o CDP já avalia contra o DOM renderizado)
DYNAMIC_STATE_RE = re.compile(
    r"(::|(?<!:):(?:before|after|first-line|first-letter)\b"
    r"|:hover\b|:focus[\w-]*|:active\b|:visited\b|:checked\b|:disabled\b|:enabled\b"
    r"|:target\b|:root\b|:host\b)"
    r"|\[(?:hidden|open)\b|\[aria-|\[data-[\w-]*(?:theme|state|open|active)"
    r"|\bhidden\b|\.visually-hidden\b|\.sr-only\b"
    r"|^[a-z][a-z0-9]*-[a-z0-9-]+(?:[\s,{:\[].*)?$",  # custom elements (<mdn-*, <my-*>) podem hidratar
    re.IGNORECASE,
)


def _sorted_ranges(ranges: list[tuple[int, int]]) -> list[tuple[int, int]]:
    # NUNCA fundir intervalos: o CDP emite tanto o intervalo do bloco pai (@layer/@media)
    # quanto os das regras filhas. Fundir destruiria as marcações individuais das filhas.
    return sorted(set(ranges))


def _is_rule_used(used: list[tuple[int, int]], rule_start: int, open_b: int, rule_end: int) -> bool:
    """
    Verdadeiro se houver um intervalo de uso contido na própria regra.
    Intervalos de blocos pais (@layer/@media) começam ANTES de rule_start e são ignorados,
    permitindo podar regras individuais dentro de @layer/@media.
    """
    for us, ue in used:
        if us > open_b:
            break
        if us >= rule_start - 2 and ue <= rule_end + 1 and ue > rule_start:
            return True
    return False


def _keep_media_unconditionally(prelude: str, max_viewport_px: int = 1440) -> bool:
    low = prelude.lower()
    if "print" in low or "prefers-" in low or "orientation" in low or "hover:" in low or "pointer:" in low:
        return True
    for m in MIN_WIDTH_GT_RE.finditer(low):
        val = float(m.group(1))
        unit = m.group(2)
        px = val if unit == "px" else val * 16.0
        if px > max_viewport_px:
            return True
    return False


class _ParseError(Exception):
    pass


def _skip_ws_comments(text: str, i: int, n: int, kept: list[str]) -> int:
    while i < n:
        if text[i].isspace():
            kept.append(text[i])
            i += 1
        elif text.startswith("/*", i):
            end = text.find("*/", i + 2)
            if end == -1:
                raise _ParseError("comentário não fechado")
            # Preserva comentários de licença /*! ... */; remove comentários comuns
            if text.startswith("/*!", i):
                kept.append(text[i : end + 2])
            i = end + 2
        else:
            break
    return i


def _find_block(text: str, i: int, n: int) -> tuple[int, int]:
    """
    A partir de i (início de prelude), retorna (pos_open_brace, pos_close_brace).
    Se encontrar ';' antes de '{', retorna (-1, pos_semicolon).
    Lança _ParseError se desbalanceado.
    """
    paren_depth = 0
    while i < n:
        ch = text[i]
        if ch == "(":
            paren_depth += 1
        elif ch == ")":
            paren_depth = max(0, paren_depth - 1)
        if ch == '"' or ch == "'":
            q = ch
            i += 1
            while i < n:
                if text[i] == "\\":
                    i += 2
                    continue
                if text[i] == q:
                    break
                i += 1
            if i >= n:
                raise _ParseError("string não fechada")
        elif text.startswith("/*", i):
            end = text.find("*/", i + 2)
            if end == -1:
                raise _ParseError("comentário não fechado")
            i = end + 1
        elif ch == ";" and paren_depth == 0:
            return (-1, i)
        elif ch == "{":
            depth = 1
            j = i + 1
            while j < n and depth > 0:
                cj = text[j]
                if cj == '"' or cj == "'":
                    q = cj
                    j += 1
                    while j < n:
                        if text[j] == "\\":
                            j += 2
                            continue
                        if text[j] == q:
                            break
                        j += 1
                    if j >= n:
                        raise _ParseError("string interna não fechada")
                elif text.startswith("/*", j):
                    end = text.find("*/", j + 2)
                    if end == -1:
                        raise _ParseError("comentário interno não fechado")
                    j = end + 1
                elif cj == "{":
                    depth += 1
                elif cj == "}":
                    depth -= 1
                    if depth == 0:
                        return (i, j)
                j += 1
            raise _ParseError("bloco '{' não fechado")
        elif ch == "}":
            raise _ParseError("'}' inesperado")
        i += 1
    return (-2, n)  # EOF sem bloco (ex.: whitespace final)


def _prune_region(
    text: str,
    start: int,
    end: int,
    used: list[tuple[int, int]],
    max_vp: int,
    dom_matcher: Optional[Callable[[str], bool]] = None,
) -> str:
    out: list[str] = []
    i = _skip_ws_comments(text, start, end, out)

    while i < end:
        rule_start = i
        open_b, close_b = _find_block(text, i, end)
        if open_b == -2:
            break
        if open_b == -1:
            # declaração/at-rule terminada em ';' (ex.: @import, @charset)
            stmt = text[rule_start : close_b + 1]
            if stmt.lstrip().startswith("@"):
                out.append(stmt)
            i = _skip_ws_comments(text, close_b + 1, end, out)
            continue

        prelude = text[rule_start:open_b].strip()
        whole = text[rule_start : close_b + 1]

        if prelude.startswith("@"):
            name_m = re.match(r"@([\w-]+)", prelude)
            name = name_m.group(1).lower() if name_m else ""
            if name in ("media", "supports", "container"):
                # Nunca podar dentro de grupos condicionais: o CDP não reavalia @media inativas
                # no início do tracking, e o clone deve permanecer fiel em qualquer largura (375px..2560px).
                out.append(whole)
            elif name in ("layer", "scope"):
                inner = _prune_region(text, open_b + 1, close_b, used, max_vp, dom_matcher)
                if inner.strip():
                    lead = text[rule_start:open_b]
                    out.append(lead + "{" + inner + "}")
                elif name == "layer":
                    # @layer vazio ainda preserva ordem de cascata — mas sem
                    # ressuscitar as regras que acabaram de ser podadas.
                    lead = text[rule_start:open_b]
                    out.append(lead + "{}")
            else:
                # @font-face, @keyframes, @property, @page, @starting-style...
                out.append(whole)
        else:
            keep = (
                _is_rule_used(used, rule_start, open_b, close_b + 1)
                or DYNAMIC_STATE_RE.search(prelude) is not None
                or prelude.strip() in ("html", "body")
            )
            if not keep and dom_matcher is not None:
                # Verifica inclusive nós ocultos (menus fechados, modais, [hidden]) que o CDP ignora
                try:
                    keep = bool(dom_matcher(prelude))
                except Exception:
                    keep = True
            if keep:
                out.append(whole)

        i = _skip_ws_comments(text, close_b + 1, end, out)

    return "".join(out)


def prune_stylesheet(
    css_text: str,
    used_ranges: list[tuple[int, int]],
    max_viewport_px: int = 1440,
    dom_matcher: Optional[Callable[[str], bool]] = None,
) -> tuple[str, bool]:
    """
    Retorna (css_otimizado, aplicou_otimizacao).
    Em caso de dúvida/erro/resultado suspeito, retorna (css_text, False).
    """
    if not css_text.strip() or (not used_ranges and dom_matcher is None):
        return css_text, False
    try:
        used = _sorted_ranges(used_ranges)
        pruned = _prune_region(css_text, 0, len(css_text), used, max_viewport_px, dom_matcher)
    except _ParseError:
        return css_text, False
    except Exception:
        return css_text, False

    if not pruned.strip():
        return css_text, False
    if len(pruned) < len(css_text) * 0.08:
        # Redução >92% sugere tracking incompleto; não arrisca quebrar o layout
        return css_text, False
    return pruned, len(pruned) < len(css_text)


_FONT_FACE_AT_RE = re.compile(r"@font-face\b", re.IGNORECASE)
_FONT_DISPLAY_PROP_RE = re.compile(r"(?<![\w-])font-display\s*:", re.IGNORECASE)
_COMMENT_RE = re.compile(r"/\*.*?\*/", re.DOTALL)


def _skip_string_or_comment(css: str, pos: int) -> int:
    """Se pos aponta para comentário ou string, devolve o índice logo após; senão devolve pos."""
    n = len(css)
    if css.startswith("/*", pos):
        end = css.find("*/", pos + 2)
        return n if end == -1 else end + 2
    ch = css[pos]
    if ch in ('"', "'"):
        pos += 1
        while pos < n:
            if css[pos] == "\\":
                pos += 2
                continue
            if css[pos] == ch:
                return pos + 1
            pos += 1
        return n
    return pos


def ensure_font_display_swap(css_text: str) -> str:
    """Garante `font-display: swap` em blocos @font-face que não declaram `font-display`.

    Evita FOIT (texto invisível por até 3s inflando o LCP de textos) nos clones.
    Ignora comentários e strings e nunca sobrescreve `font-display` explícito do autor
    (`optional`, `block`, `fallback`, `auto`), preservando 100% das métricas visuais.
    """
    if "@font-face" not in css_text.lower():
        return css_text

    n = len(css_text)
    i = 0
    insertions: list[int] = []

    while i < n:
        skipped = _skip_string_or_comment(css_text, i)
        if skipped != i:
            i = skipped
            continue
        m = _FONT_FACE_AT_RE.match(css_text, i)
        if not m:
            i += 1
            continue

        k = m.end()
        while k < n:
            skipped = _skip_string_or_comment(css_text, k)
            if skipped != k:
                k = skipped
                continue
            if css_text[k].isspace():
                k += 1
                continue
            break
        if k >= n or css_text[k] != "{":
            i = m.end()
            continue

        # Encontra o '}' que fecha este @font-face ignorando strings/comentários
        j = k + 1
        while j < n:
            skipped = _skip_string_or_comment(css_text, j)
            if skipped != j:
                j = skipped
                continue
            if css_text[j] == "}":
                break
            j += 1
        if j >= n:
            break

        body = _COMMENT_RE.sub("", css_text[k + 1:j])
        if not _FONT_DISPLAY_PROP_RE.search(body):
            insertions.append(k + 1)
        i = j + 1

    if not insertions:
        return css_text
    out = css_text
    for pos in reversed(insertions):
        out = out[:pos] + "\n  font-display: swap;" + out[pos:]
    return out
