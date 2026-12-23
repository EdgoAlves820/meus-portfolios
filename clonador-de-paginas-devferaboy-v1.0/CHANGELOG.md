# Histórico de versões

## v1.0

Lançamento inicial do Clonador de Páginas.

- Clone offline completo de páginas: HTML, CSS, JavaScript, imagens e fontes com links reescritos para arquivos locais, em ZIP estruturado ou HTML único.
- Captura pela aba do navegador (bookmarklet e extensão) para páginas com login ou anti-bot.
- Mini-site de até 10 páginas internas do mesmo domínio, fila de URLs e modos de JavaScript (estático, interações locais e completo).
- Interface em Português, English e Español, com seletor no topo salvo no navegador. Trocar de idioma retraduz na hora tudo o que já está na tela — resultado do clone, estatísticas, validação completa, logs, histórico e botões dinâmicos — sem recarregar a página. Conteúdo do site clonado e mensagens cruas do Chromium/sistema não são traduzidos.
- Validador automático do clone com nota de 0 a 100 e relatório `validacao.json`, com captura do clone no estado final das animações para uma comparação visual justa.
- Aba "Captura original" com a imagem inteira na largura do painel, rolagem vertical e clique para abrir em nova aba.
- ZIP leve: captura integral em JPEG, PDF de referência fora do ZIP (baixável na interface) e arquivos idênticos em URLs diferentes entrando uma vez só no pacote.
- Pronto para lojas grandes: limite de 2.000 arquivos por clone, `srcset` enxuto, placeholder embutido para imagem de CSS que não baixar e remoção de source maps que gerariam referências quebradas.
- Novas tentativas automáticas em HTTP 429/503, respeitando o `Retry-After` do servidor e com pausa compartilhada por domínio.
- Editor pós-clone de textos e links, exportação para WordPress e botão para tentar de novo só os recursos que falharam.
- Segurança: validação do header `Host` contra DNS rebinding (hosts extras em `CLONEAGENT_ALLOWED_HOSTS`), `Content-Security-Policy: sandbox` em todos os arquivos do clone (incluindo SVG), bloqueio SSRF de IPs não-globais como CGNAT `100.64.0.0/10` e recusa de iniciar com `HOST` fora do loopback sem `CLONEAGENT_API_KEY`.
- Empacotador para gerar executável Windows sem Python para quem recebe (`gerar_exe.bat`).
- Identidade DevFeraBoy em vermelho, preto e branco, com a logo do globo vermelho em toda a interface, favicon, extensão e ícone do executável.
