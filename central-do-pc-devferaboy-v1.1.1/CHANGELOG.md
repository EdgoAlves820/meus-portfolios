# Histórico de versões

## v1.1.1 — 2026-12-27

- Arquivos gerados (relatórios, logs, inventário, drivers, CSVs e resumo final) agora são salvos juntos na pasta `Documentos\DevFeraBoy\Central-do-Pc`, criada automaticamente, em vez de ficarem espalhados na Área de Trabalho. O atalho continua sendo criado na Área de Trabalho. Testado no Windows: CSV e relatório do Anti-PUP salvos na nova pasta (inclusive com a Documentos redirecionada pelo OneDrive), sem arquivos soltos na Área de Trabalho.
- Guia passo a passo atualizado para a v1.1.1 (`docs/Central-do-Pc-Passo-a-Passo-v1.1.1.pdf`), com a nova pasta de relatórios.

## v1.1.0

- Novo módulo **Anti-PUP** na categoria Segurança: verificação de adware, programas potencialmente indesejados (PUP) e sequestro de navegador (programas instalados, inicialização, tarefas, serviços, navegadores/extensões, atalhos, hosts, proxy e DNS), com relatório HTML e CSV, em PT/EN/ES/FR e sem rede. Não é um antivírus: a lista inicial de padrões é menor que a de um produto comercial.
- **Quarentena reversível** para itens de padrão conhecido: nada é apagado permanentemente (mover/desativar/remover valor com backup e manifesto), ponto de restauração tentado antes e restauração pelo `anti-pup/Restaurar-Quarentena.bat`. Itens heurísticos nunca são removidos automaticamente; programa instalado conhecido é desinstalado manualmente.
- Segurança da restauração da quarentena: processo elevado lê só a quarentena do sistema em `ProgramData` (ACL só de administradores/SYSTEM), nunca a do usuário; cada item do manifesto é validado contra uma lista permitida antes de restaurar; itens interrompidos ou que falharam também podem ser restaurados; valores do Registro são guardados e restaurados no tipo bruto original (sem expandir variáveis), e nada é removido se o backup `.reg` falhar. Padrões Ask/Babylon ajustados para não casar `task.com` nem Babylon.js.
- Segurança do painel: chave de abertura de uso único trocada por cookie de sessão `HttpOnly` + `SameSite=Strict`, CSP com nonce, validação de origem e caminho exato das ferramentas (sem busca por nome em subpastas).
- Correção: a Limpeza não descarta mais pastas com o mesmo comprimento de caminho (ex.: Downloads e Documents).
- Correção: lançadores `.bat` funcionam em pastas com apóstrofo no nome (autoelevação no próprio script).
- Reparador: o reset do Windows Update registra o estado inicial dos serviços e religa somente os que estavam ligados, com relatório por serviço.

## v1.0.1

- Trocar o idioma com uma ferramenta em execução traduz o console já exibido e aplica a nova escolha às próximas etapas e relatórios.
- Mensagens conhecidas do Windows sobre ponto de restauração, DISM, SFC e chkdsk acompanham o idioma escolhido, sem traduzir caminhos nem chaves do Registro.
- Se já existir um ponto de restauração recente, a Central informa que nenhum ponto novo foi criado e segue com o existente.
- Os botões S/N/1/ENTER só enviam quando há uma pergunta aguardando resposta, mostram a resposta no console e avisam quando a ferramenta ainda está trabalhando.

## v1.0

- Painel local em vermelho, preto e branco com a identidade DevFeraBoy.
- Seletor de idiomas PT/EN/ES/FR.
- Manutenção guiada com confirmações e resumo final.
- Diagnóstico, limpeza, reparo, rede, segurança, inicialização e backup/inventário.
- READMEs em português, inglês, espanhol e francês.
