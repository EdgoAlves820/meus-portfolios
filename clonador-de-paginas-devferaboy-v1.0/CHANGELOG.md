# Histórico de versões

## v1.0.3

- Idiomas acompanham tudo: trocar entre Português, English e Español não recarrega mais a página e retraduz na hora o que já está na tela — resultado do clone, estatísticas, validação completa (resumo, contadores, lista de problemas com severidade e cálculo da nota), logs já exibidos, histórico e botões dinâmicos.
- Correção do casamento de textos longos: parágrafos com quebras de linha no HTML (hero, card "Capturar esta aba", rodapé) agora traduzem, com espaços normalizados na busca.
- Servidor entrega logs/fases/resultado canônicos em português e a interface traduz com dicionário + padrões + fragmentos das mensagens do servidor/validador (URLs e nomes de arquivo são preservados). Conteúdo do site clonado e mensagens cruas do Chromium/sistema não são traduzidos.

## v1.0.2

- Correção da aba "Captura original": a imagem agora cabe inteira na largura do painel, rola na vertical dentro da moldura e abre em nova aba ao clicar (antes ficava cortada/congelada).
- ZIP muito mais leve: a captura integral virou JPEG (antes PNG full-page passava de 100 MB em páginas longas), o PDF de referência saiu do ZIP (continua baixável na interface) e arquivos idênticos em URLs diferentes entram uma vez só no pacote.
- HTTP 429/503: novas tentativas com espera respeitando o `Retry-After` do servidor e pausa compartilhada por domínio, em vez de falhar favicon/logo por limite de requisições.
- Validador mais justo: o screenshot do clone agora espera fontes/imagens, rola a página para disparar reveals e congela animações no estado final (igual à captura do original), sem inflar a nota de clone quebrado.
- Interface em Português, English e Español (seletor no topo, salvo no navegador), incluindo logs, fases e resultado da validação gerados pelo servidor.

## v1.0.1

- Correções de segurança: validação do header `Host` contra DNS rebinding (hosts extras em `CLONEAGENT_ALLOWED_HOSTS`), `Content-Security-Policy: sandbox` em todos os arquivos do clone (incluindo SVG) e bloqueio SSRF de IPs não-globais como CGNAT `100.64.0.0/10`.
- O servidor se recusa a iniciar com `HOST` fora do loopback sem `CLONEAGENT_API_KEY`.
- Estabilidade: referências fortes às tarefas de clonagem, trava por job entre editar e tentar de novo, e limites de quantidade/tamanho nas substituições do editor.

## v1.0

- Clone offline completo de páginas: HTML, CSS, JavaScript, imagens e fontes com links reescritos, em ZIP estruturado ou HTML único.
- Captura pela aba do navegador (bookmarklet e extensão) para páginas com login ou anti-bot.
- Mini-site de até 10 páginas internas, fila de URLs e modos de JavaScript (estático, interações locais e completo).
- Validador automático do clone com nota de 0 a 100 e relatório `validacao.json`.
- Editor pós-clone de textos e links, exportação para WordPress e botão para tentar de novo só os recursos que falharam.
- Empacotador para gerar executável Windows sem Python para quem recebe (`gerar_exe.bat`).
- Identidade DevFeraBoy em vermelho, preto e branco, com a logo do globo vermelho em toda a interface, favicon, extensão e ícone do executável.
- Correção para lojas grandes: limite de 2.000 arquivos por clone, `srcset` enxuto, placeholder embutido para imagem de CSS que não baixar e remoção de source maps que geravam referências quebradas.
