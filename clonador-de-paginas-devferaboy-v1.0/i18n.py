"""Tradução das mensagens do servidor (logs de job, fases, erros, validação).

As mensagens internas continuam em português (código-fonte, validacao.json
e respostas de job): a interface traduz na tela com os mesmos fragmentos
(static/i18n.js), o que permite trocar de idioma depois do clone e ver
resultado/logs/validação acompanharem. Este módulo traduz os erros HTTP
imediatos e está disponível para consumidores da API. Fragmentos
desconhecidos (ex.: mensagem crua do sistema operacional ou do Chromium)
passam como estão — documentado no README.
"""

from __future__ import annotations

SUPPORTED_LANGS = ("pt", "en", "es")


def normalize_lang(value: str | None) -> str:
    lang = (value or "pt").strip().lower()[:2]
    return lang if lang in SUPPORTED_LANGS else "pt"


# Fragmentos PT -> (EN, ES). Aplicados do mais longo para o mais curto.
_FRAGMENTS: dict[str, tuple[str, str]] = {
    "Captura recebida da aba do navegador (extensão ou bookmarklet).": (
        "Capture received from the browser tab (extension or bookmarklet).",
        "Captura recibida de la pestaña del navegador (extensión o bookmarklet)."),
    "Clonagem cancelada pelo usuário.": ("Cloning cancelled by the user.", "Clonación cancelada por el usuario."),
    "Solicitação de cancelamento recebida...": ("Cancellation request received...", "Solicitud de cancelación recibida..."),
    "Iniciando motor Chromium...": ("Starting the Chromium engine...", "Iniciando el motor Chromium..."),
    "Capturando página": ("Capturing page", "Capturando página"),
    "Baixando e reescrevendo assets": ("Downloading and rewriting assets", "Descargando y reescribiendo recursos"),
    "Validando clone offline": ("Validating the offline clone", "Validando el clon sin conexión"),
    "Empacotando .zip": ("Packaging .zip", "Empaquetando .zip"),
    "Recebendo DOM da extensão": ("Receiving DOM from the extension", "Recibiendo DOM de la extensión"),
    "Na fila": ("Queued", "En cola"),
    "Concluído": ("Done", "Completado"),
    "Cancelado": ("Cancelled", "Cancelado"),
    "Erro inesperado": ("Unexpected error", "Error inesperado"),
    "Erro": ("Error", "Error"),
    "URL validada:": ("URL validated:", "URL validada:"),
    "Modo multi-página ativo: até": ("Multi-page mode on: up to", "Modo multipágina activo: hasta"),
    "páginas internas (nav-first).": ("internal pages (nav-first).", "páginas internas (nav-first)."),
    "Abrindo": ("Opening", "Abriendo"),
    "Baixando HTML": ("Downloading HTML", "Descargando HTML"),
    "DOM capturado": ("DOM captured", "DOM capturado"),
    "recursos reaproveitados do navegador": ("resources reused from the browser", "recursos reutilizados del navegador"),
    "recurso(s) disponíveis do cache do navegador.": ("resource(s) available from the browser cache.", "recurso(s) disponibles de la caché del navegador."),
    "Higiene de DOM:": ("DOM cleanup:", "Limpieza de DOM:"),
    "banner(s)/overlay(s) removido(s)": ("banner(s)/overlay(s) removed", "banner(s)/overlay(s) eliminado(s)"),
    "menu(s) restaurado(s)": ("menu(s) restored", "menú(s) restaurado(s)"),
    "Ignorando link com HTTP": ("Skipping link with HTTP", "Omitiendo enlace con HTTP"),
    "Ignorando link com falha:": ("Skipping failed link:", "Omitiendo enlace con error:"),
    "Preparação de lazy-load falhou": ("Lazy-load preparation failed", "La preparación de lazy-load falló"),
    "capturando assim mesmo.": ("capturing anyway.", "capturando de todos modos."),
    "Página muito longa: captura integral limitada aos primeiros 16.000px.": (
        "Very long page: full capture limited to the first 16,000px.",
        "Página muy larga: captura completa limitada a los primeros 16.000px."),
    "Não foi possível gerar a captura integral:": ("Could not generate the full capture:", "No se pudo generar la captura completa:"),
    "PDF de referência indisponível": ("Reference PDF unavailable", "PDF de referencia no disponible"),
    "Processando página": ("Processing page", "Procesando página"),
    "Validando clone offline (referências, console, rede externa e visual)...": (
        "Validating the offline clone (references, console, external network and visuals)...",
        "Validando el clon sin conexión (referencias, consola, red externa y visual)..."),
    "Validação do clone:": ("Clone validation:", "Validación del clon:"),
    "Validador não concluiu": ("Validator did not finish", "El validador no terminó"),
    "clone entregue mesmo assim.": ("clone delivered anyway.", "clon entregado de todos modos."),
    "Aprovado com nota": ("Approved with score", "Aprobado con nota"),
    "Atenção com nota": ("Attention, score", "Atención, nota"),
    "Reprovado com nota": ("Failed with score", "Reprobado con nota"),
    "referência(s) quebrada(s)": ("broken reference(s)", "referencia(s) rota(s)"),
    "recurso(s) externo(s)": ("external resource(s)", "recurso(s) externo(s)"),
    "erro(s) de console/página": ("console/page error(s)", "error(es) de consola/página"),
    "Similaridade visual média:": ("Average visual similarity:", "Similitud visual media:"),
    "Aprovado": ("Approved", "Aprobado"),
    "Atenção": ("Attention", "Atención"),
    "Reprovado": ("Failed", "Reprobado"),
    "recurso(s) não baixado(s) — ver avisos para detalhes.": (
        "resource(s) not downloaded — see warnings for details.",
        "recurso(s) no descargado(s): consulta los avisos para más detalles."),
    "iframe(s) substituído(s) por placeholder local.": (
        "iframe(s) replaced with a local placeholder.",
        "iframe(s) reemplazado(s) por un marcador local."),
    "script(s) de rastreamento removido(s).": ("tracking script(s) removed.", "script(s) de rastreo eliminado(s)."),
    "CSS otimizado em": ("CSS optimized in", "CSS optimizado en"),
    "folha(s):": ("stylesheet(s):", "hoja(s):"),
    "Cobertura de CSS coletada em": ("CSS coverage collected in", "Cobertura de CSS recopilada en"),
    "folha(s) de estilo (1440px + 390px).": ("stylesheet(s) (1440px + 390px).", "hoja(s) de estilo (1440px + 390px)."),
    "Cobertura de CSS indisponível": ("CSS coverage unavailable", "Cobertura de CSS no disponible"),
    "seguindo sem poda.": ("continuing without pruning.", "continuando sin poda."),
    "Falha ao ler cobertura de CSS:": ("Failed to read CSS coverage:", "Error al leer la cobertura de CSS:"),
    "Otimização de CSS por cobertura exige o Chromium; usando CSS completo.": (
        "Coverage-based CSS optimization requires Chromium; using full CSS.",
        "La optimización de CSS por cobertura requiere Chromium; usando CSS completo."),
    "Chromium indisponível": ("Chromium unavailable", "Chromium no disponible"),
    "Usando modo HTTP rápido...": ("Using fast HTTP mode...", "Usando modo HTTP rápido..."),
    "Tentando de novo": ("Retrying", "Reintentando"),
    "recurso(s) que falharam...": ("failed resource(s)...", "recurso(s) que fallaron..."),
    "Recuperado:": ("Recovered:", "Recuperado:"),
    "Ainda falhou:": ("Still failed:", "Sigue fallando:"),
    "Pré-baixando até": ("Pre-downloading up to", "Predescargando hasta"),
    "recursos vistos pela aba...": ("resources seen by the tab...", "recursos vistos por la pestaña..."),
    "DOM recebido da aba ativa": ("DOM received from the active tab", "DOM recibido de la pestaña activa"),
    "Importação da extensão clona a aba atual (1 página).": (
        "Extension import clones the current tab (1 page).",
        "La importación de la extensión clona la pestaña actual (1 página)."),
    "Aviso ao processar CSS:": ("Warning while processing CSS:", "Aviso al procesar CSS:"),
    "limite de requisições do servidor; tentamos de novo com espera — use 'tentar de novo só o que falhou' daqui a pouco": (
        "server rate limit; we retried with backoff — use 'retry only what failed' in a little while",
        "límite de solicitudes del servidor; reintentamos con espera: usa 'reintentar solo lo que falló' en un rato"),
    "servidor devolveu HTML em vez do arquivo": ("server returned HTML instead of the file", "el servidor devolvió HTML en lugar del archivo"),
    "não foi possível salvar": ("could not save", "no se pudo guardar"),
    "Limite total atingido; ignorado:": ("Total size limit reached; skipped:", "Límite total alcanzado; omitido:"),
    "arquivo maior que": ("file larger than", "archivo mayor que"),
    "muitos redirecionamentos": ("too many redirects", "demasiadas redirecciones"),
    "sem Location": ("without Location", "sin Location"),
    "Endereços locais não são permitidos.": ("Local addresses are not allowed.", "No se permiten direcciones locales."),
    "Endereços de rede privada/interna são bloqueados.": (
        "Private/internal network addresses are blocked.",
        "Las direcciones de red privada/interna están bloqueadas."),
    "Por segurança, endereços de rede privada/interna são bloqueados.": (
        "For safety, private/internal network addresses are blocked.",
        "Por seguridad, las direcciones de red privada/interna están bloqueadas."),
    "Domínio não encontrado (DNS):": ("Domain not found (DNS):", "Dominio no encontrado (DNS):"),
    "Nenhum endereço IP válido para:": ("No valid IP address for:", "Sin dirección IP válida para:"),
    "Redirecionamento para endereço interno bloqueado.": (
        "Redirect to an internal address blocked.",
        "Redirección a una dirección interna bloqueada."),
    "O servidor respondeu HTTP": ("The server responded HTTP", "El servidor respondió HTTP"),
    "Use 'Capturar esta aba' se a página exige login ou bloqueia robôs.": (
        "Use 'Capture this tab' if the page requires login or blocks bots.",
        "Usa 'Capturar esta pestaña' si la página exige inicio de sesión o bloquea robots."),
    "Falha ao abrir a página no navegador:": ("Failed to open the page in the browser:", "Error al abrir la página en el navegador:"),
    "Há 3 clonagens em andamento. Aguarde uma finalizar.": (
        "3 clones are already running. Wait for one to finish.",
        "Ya hay 3 clonaciones en curso. Espera a que termine una."),
    "Limite de requisições atingido. Tente novamente em alguns minutos.": (
        "Request limit reached. Try again in a few minutes.",
        "Límite de solicitudes alcanzado. Inténtalo de nuevo en unos minutos."),
    "Concluído em": ("Finished in", "Terminado en"),
    "página(s),": ("page(s),", "página(s),"),
    "assets": ("assets", "recursos"),
    "img,": ("img,", "img,"),
    "fontes).": ("fonts).", "fuentes)."),
    "Link local dentro do arquivo único; a página de destino não está embutida.": ("Local link inside the single file; the target page is not embedded.", "Enlace local dentro del archivo único; la página de destino no está incrustada."),
    "Tentativa de requisição externa ao abrir o clone; bloqueada na validação.": ("External request attempt when opening the clone; blocked during validation.", "Intento de solicitud externa al abrir el clon; bloqueado en la validación."),
    "O clone foi gerado, mas o validador não conseguiu concluir a verificação.": ("The clone was generated, but the validator couldn't finish the check.", "El clon se generó, pero el validador no pudo terminar la verificación."),
    "formato escolhido foi ZIP; arquivo único não foi gerado nesta validação": ("chosen format was ZIP; single file was not generated in this validation", "el formato elegido fue ZIP; el archivo único no se generó en esta validación"),
    "Formulário aponta para fora do clone; o envio não funciona offline.": ("Form points outside the clone; submission doesn't work offline.", "El formulario apunta fuera del clon; el envío no funciona sin conexión."),
    "Recurso externo residual; o clone depende de rede para este item.": ("Residual external resource; the clone depends on the network for this item.", "Recurso externo residual; el clon depende de la red para este elemento."),
    "Iframe externo residual; conteúdo não faz parte do clone offline.": ("Residual external iframe; content is not part of the offline clone.", "Iframe externo residual; el contenido no forma parte del clon sin conexión."),
    "Validação automática desativada nas opções desta clonagem.": ("Automatic validation disabled in this clone's options.", "Validación automática desactivada en las opciones de esta clonación."),
    "Dica de rede externa residual (preconnect/dns-prefetch).": ("Residual external network hint (preconnect/dns-prefetch).", "Pista de red externa residual (preconnect/dns-prefetch)."),
    "Página do clone não encontrada para abrir no navegador.": ("Clone page not found to open in the browser.", "Página del clon no encontrada para abrir en el navegador."),
    "Referência local aponta para fora do pacote do clone.": ("Local reference points outside the clone package.", "La referencia local apunta fuera del paquete del clon."),
    "Referência local não embutida no arquivo único.": ("Local reference not embedded in the single file.", "Referencia local no incrustada en el archivo único."),
    "teto sem verificação completa no navegador": ("cap without full browser verification", "tope sin verificación completa en el navegador"),
    "Página interna não encontrada no pacote:": ("Internal page not found in the package:", "Página interna no encontrada en el paquete:"),
    "Arquivo local não encontrado no pacote:": ("Local file not found in the package:", "Archivo local no encontrado en el paquete:"),
    "falha ao gerar/validar arquivo único:": ("failed to generate/validate single file:", "error al generar/validar el archivo único:"),
    "arquivo único solicitado com falha": ("requested single file failed", "archivo único solicitado con error"),
    "falha ao carregar recurso local": ("failed to load local resource", "error al cargar recurso local"),
    "assets que falharam no download": ("assets that failed to download", "recursos que fallaron al descargar"),
    "falha ao abrir no navegador:": ("failed to open in the browser:", "error al abrir en el navegador:"),
    "referências locais quebradas": ("broken local references", "referencias locales rotas"),
    "recursos externos residuais": ("residual external resources", "recursos externos residuales"),
    "links internos quebrados": ("broken internal links", "enlaces internos rotos"),
    "recurso(s) recuperado(s)": ("resource(s) recovered", "recurso(s) recuperado(s)"),
    "erros de console/página": ("console/page errors", "errores de consola/página"),
    "Relatório completo em": ("Full report in", "Informe completo en"),
    "expirado do servidor": ("expired from the server", "expirado del servidor"),
    "navegador (offline)": ("browser (offline)", "navegador (sin conexión)"),
    "sem base comparável": ("no comparable base", "sin base comparable"),
    "avisos de console": ("console warnings", "avisos de consola"),
    "diferença visual": ("visual difference", "diferencia visual"),
    "dentro do ZIP.": ("inside the ZIP.", "dentro del ZIP."),
    "ainda falhando": ("still failing", "siguen fallando"),
    "Não executado": ("Not run", "No ejecutado"),
    "Interrompido": ("Interrupted", "Interrumpido"),
    "validação": ("validation", "validación"),
    "[media]": ("[medium]", "[media]"),
    "[baixa]": ("[low]", "[baja]"),
    "Pronto:": ("Done:", "Listo:"),
    "[alta]": ("[high]", "[alta]"),
}

_SORTED = sorted(_FRAGMENTS.items(), key=lambda kv: -len(kv[0]))


def translate_message(message: str, lang: str) -> str:
    lang = normalize_lang(lang)
    if lang == "pt" or not message:
        return message
    idx = 0 if lang == "en" else 1
    out = message
    for pt, pair in _SORTED:
        if pt in out:
            out = out.replace(pt, pair[idx])
    return out


def translate_validation(validation: dict | None, lang: str) -> dict | None:
    if not validation or normalize_lang(lang) == "pt":
        return validation
    out = dict(validation)
    if out.get("resumo"):
        out["resumo"] = translate_message(str(out["resumo"]), lang)
    if out.get("status_rotulo"):
        out["status_rotulo"] = translate_message(str(out["status_rotulo"]), lang)
    if isinstance(out.get("problemas"), list):
        problemas = []
        for prob in out["problemas"]:
            if isinstance(prob, dict):
                prob = dict(prob)
                if prob.get("detalhe"):
                    prob["detalhe"] = translate_message(str(prob["detalhe"]), lang)
                if prob.get("arquivo"):
                    prob["arquivo"] = translate_message(str(prob["arquivo"]), lang)
            problemas.append(prob)
        out["problemas"] = problemas
    if isinstance(out.get("descontos"), list):
        descontos = []
        for desc in out["descontos"]:
            if isinstance(desc, dict) and desc.get("item"):
                desc = dict(desc)
                desc["item"] = translate_message(str(desc["item"]), lang)
            descontos.append(desc)
        out["descontos"] = descontos
    return out
