"""Testes da v1.0.3: idiomas acompanham tudo (cobertura total PT/EN/ES)."""

import json
import os
import re
import sys
import tempfile
import unittest
from html.parser import HTMLParser
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
os.environ.setdefault("DFB_DATA_DIR", tempfile.mkdtemp(prefix="cloneagent-test-jobs-"))

ROOT = Path(__file__).resolve().parent.parent

# Textos dos screenshots do teste real que ficavam em português com English ativo.
SCREENSHOT_PT = [
    "Cole a URL e receba o site inteiro empacotado: HTML, CSS, JavaScript, imagens e "
    "fontes, com os links reescritos pra funcionar sem internet. Agora com limpeza de "
    "banners de cookies, modos de JavaScript, mini-sites de até 10 páginas e captura de "
    "abas com login.",
    "Para páginas com login, CAPTCHA ou proteção anti-bot, o servidor não entra — mas o "
    "seu navegador já está dentro. Arraste o botão abaixo para a sua barra de favoritos; "
    "na página que você quer clonar, clique nele: o HTML já renderizado é copiado. Depois "
    "cole aqui e eu baixo os arquivos e monto o pacote.",
    "Concluído", "Exportar para WordPress", ".html único", "Baixar ZIP",
    "Atividade da captura", "Páginas", "Arquivos", "Pacote ZIP", "Tempo", "CSS podado",
    "Como a nota foi calculada",
]


def load_data():
    js = (ROOT / "static" / "i18n.js").read_text("utf-8")
    m = re.search(r"var DATA = (\{.*?\});\n  var KEY", js, re.S)
    assert m, "DATA não encontrado em static/i18n.js"
    return json.loads(m.group(1))


def norm(s):
    return " ".join(str(s).split())


def translate_core(core, data, lang):
    """Espelho da lógica do static/i18n.js (dicionário -> padrões -> fragmentos)."""
    core = norm(core)
    if lang == "pt" or not core:
        return core
    idx = 1 if lang == "en" else 2
    dict_norm = {norm(k): v for k, v in data[lang].items()}
    if core in dict_norm:
        return dict_norm[core]
    for pat in data.get("patterns", []):
        if re.search(pat[0], core):
            return re.sub(pat[0], lambda m: _expand(pat[idx], m), core)
    out = core
    for frag in sorted(data.get("fragments", []), key=lambda f: -len(f[0])):
        out = out.replace(frag[0], frag[idx])
    return out


def _expand(template, match):
    out = template
    for i, group in enumerate(match.groups(), 1):
        out = out.replace(f"${i}", group or "")
    return out


class FullCoverageTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data = load_data()

    def test_screenshot_strings_translate_en_es(self):
        for pt in SCREENSHOT_PT:
            for lang in ("en", "es"):
                out = translate_core(pt, self.data, lang)
                if out == norm(pt):
                    # Igual só é aceito se a tradução declarada for idêntica
                    # (ex.: ".html único" em espanhol).
                    self.assertEqual(self.data[lang].get(pt), pt,
                                     f"{lang} não traduziu: {pt[:60]}")

    def test_footer_pattern(self):
        pt = "© 2026 · todos os direitos reservados · versão v1.0.3"
        self.assertEqual(translate_core(pt, self.data, "en"),
                         "© 2026 · all rights reserved · version v1.0.3")
        self.assertIn("todos los derechos", translate_core(pt, self.data, "es"))

    def test_validation_result_screen_translates(self):
        casos = [
            "Validação do clone: Reprovado",
            "Reprovado com nota 69/100: 0 referência(s) quebrada(s), 31 recurso(s) "
            "externo(s), 9 erro(s) de console/página. Relatório completo em",
            "dentro do ZIP.",
            "Referências quebradas:", "Links internos quebrados:", "Recursos externos:",
            "Erros de console:",
            "Visual: desktop: sem base comparável · mobile: sem base comparável",
            "43 problema(s) encontrado(s) — detalhes",
            "[media] index.html https://www.gigamaisfibra.com.br/feed/ — Recurso externo "
            "residual; o clone depende de rede para este item.",
            "[baixa] index.html https://www.gigamaisfibra.com.br/ — Formulário aponta "
            "para fora do clone; o envio não funciona offline.",
            "recursos externos residuais: -15 (31x)",
            "erros de console/página: -16 (9x)",
        ]
        proibidas_en = ["Reprovado", "referência", "recurso(s) externo", "console/página",
                        "sem base comparável", "problema(s) encontrado", "[media]", "[baixa]",
                        "Recurso externo residual", "Formulário aponta", "residuais"]
        for pt in casos:
            out = translate_core(pt, self.data, "en")
            for proibida in proibidas_en:
                self.assertNotIn(proibida, out, f"EN manteve {proibida!r} em: {out}")
            self.assertIn("https://", out) if "https://" in pt else None

    def test_all_static_texts_and_attrs_covered(self):
        html = (ROOT / "static" / "index.html").read_text("utf-8")
        body = html[html.index("<body"):html.index("<script>", html.index("<body"))]

        class P(HTMLParser):
            def __init__(self):
                super().__init__()
                self.texts, self.attrs = [], []

            def handle_data(self, d):
                t = norm(d)
                if t:
                    self.texts.append(t)

            def handle_starttag(self, tag, attrs):
                for name, value in attrs:
                    if name in ("placeholder", "title", "aria-label", "alt") and value:
                        self.attrs.append(norm(value))

        p = P()
        p.feed(body)
        ignorar = {"DevFeraBoy", "</>", "example.com", "getbootstrap.com", "PDF", "ZIP",
                   "Desktop", "768px", "390px", "↻", "index.html", "cloneagent-extension.zip",
                   "chrome://extensions", "→", "http://localhost:8000", ".", "1", "0", "—",
                   "</> HTML", "0%", "assets 0 / 0", ":hover", "English", "Español"}
        faltando = []
        for t in dict.fromkeys(p.texts + p.attrs):
            if t in ignorar or t.startswith("https://site"):
                continue
            for lang in ("en", "es"):
                # ES pode coincidir com PT em palavras iguais (ex.: "Links"->"Enlaces"
                # difere; "Tempo"->"Tiempo" difere). Só aceita igual se estiver no
                # dicionário com tradução idêntica declarada.
                if translate_core(t, self.data, lang) == t and \
                        self.data[lang].get(t, t) == t and t not in self.data[lang]:
                    faltando.append((lang, t))
        self.assertEqual(faltando, [])

    def test_no_reload_on_language_switch(self):
        js = (ROOT / "static" / "i18n.js").read_text("utf-8")
        self.assertNotIn("location.reload", js)
        self.assertIn("DFB_SET_LANG", js)
        self.assertIn("originals", js)  # originais PT guardados por nó

    def test_server_job_payload_is_canonical_pt(self):
        from app import Job

        job = Job(id="abc123abc123", url="https://example.com/", lang="en")
        job.log("Capturando página", "info")
        job.phase = "Concluído"
        job.result = {"validation": {"resumo": "Reprovado com nota 69/100",
                                     "status_rotulo": "Reprovado"}}
        d = job.to_dict()
        self.assertEqual(d["phase"], "Concluído")
        self.assertEqual(d["logs"][0]["msg"], "Capturando página")
        self.assertEqual(d["result"]["validation"]["status_rotulo"], "Reprovado")

    def test_translate_validation_full(self):
        from i18n import translate_validation

        v = translate_validation({
            "resumo": "Reprovado com nota 69/100: 0 referência(s) quebrada(s), "
                      "31 recurso(s) externo(s), 9 erro(s) de console/página.",
            "status_rotulo": "Reprovado",
            "problemas": [{"severidade": "media", "arquivo": "index.html",
                           "referencia": "https://x/feed/",
                           "detalhe": "Recurso externo residual; o clone depende de "
                                      "rede para este item."}],
            "descontos": [{"item": "recursos externos residuais", "quantidade": 31,
                           "pontos": 15}],
        }, "en")
        self.assertIn("Failed with score 69/100", v["resumo"])
        self.assertEqual(v["status_rotulo"], "Failed")
        self.assertIn("Residual external resource", v["problemas"][0]["detalhe"])
        self.assertEqual(v["problemas"][0]["referencia"], "https://x/feed/")
        self.assertEqual(v["descontos"][0]["item"], "residual external resources")


if __name__ == "__main__":
    unittest.main()
