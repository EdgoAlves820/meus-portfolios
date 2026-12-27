<p align="center">
  <img src="assets/devferaboy-logo.png" alt="Logo DevFeraBoy" width="140">
</p>

<h1 align="center">Central do Pc</h1>

<p align="center"><strong>DevFeraBoy &lt; / &gt;</strong></p>

<p align="center">
  Diagnóstico, limpeza segura, reparo e manutenção guiada para Windows 10 e 11 — tudo local, sem envio de dados.
</p>

<p align="center">
  <img src="docs/painel-central-do-pc.png" alt="Painel da Central do Pc" width="900">
</p>

> **Para usar:** baixe o ZIP da versão mais recente em **Releases**, extraia a pasta completa e abra `Iniciar-Central.bat`. O guia ilustrado da v1.1.1 está em [`docs/Central-do-Pc-Passo-a-Passo-v1.1.1.pdf`](docs/Central-do-Pc-Passo-a-Passo-v1.1.1.pdf).

[Português](README.md) • [English](README.en.md) • [Español](README.es.md) • [Français](README.fr.md)

**Versão 1.1.1** — manutenção local para Windows 10 e Windows 11, em vermelho, preto e branco, com a logo DevFeraBoy.

A Central reúne manutenção guiada, diagnóstico, limpeza, reparo e ferramentas extras em um painel local. Ela não promete “milagre” nem desativa proteções do Windows: primeiro mede e mostra o problema; depois pede confirmação nas ações que alteram o sistema.

## Idiomas

No topo do painel, use o seletor de idiomas:

- **BR — Português**
- **US — English**
- **ES — Español**
- **FR — Français**

A escolha fica salva no navegador e acompanha o painel, as ferramentas executadas pela Central, perguntas, confirmações, relatórios e cabeçalhos de CSV gerados por ela. Se trocar o idioma com uma ferramenta em execução, o console já exibido é traduzido e as próximas etapas também acompanham a nova escolha. Scripts baixados pelo painel já saem com o idioma escolhido como padrão.

> Mensagens geradas pelo próprio Windows — como partes da saída de DISM, SFC, chkdsk e exceções do sistema — podem continuar no idioma instalado no Windows.

## Como abrir

1. Extraia o ZIP para uma pasta normal, como Documentos ou Área de Trabalho.
2. Abra `Iniciar-Central.bat`.
3. Aceite a permissão de administrador.
4. O painel abre no navegador em `http://127.0.0.1:8787/`.
5. Mantenha a janela da Central aberta enquanto usa o painel.

Se a porta 8787 estiver ocupada, a Central tenta automaticamente as próximas portas e mostra o endereço usado.

Para criar um atalho com a logo na Área de Trabalho, abra `Criar-Atalho.bat`.

## Ferramentas

### Manutenção guiada

Conduz a manutenção em sequência e pede confirmação antes de cada etapa importante:

1. Ponto de restauração opcional.
2. Verificação rápida de sistema, memória, disco e reinicialização pendente.
3. Diagnóstico completo opcional.
4. Limpeza segura opcional.
5. Verificação de rede e segurança.
6. Reparo de integridade opcional com DISM/SFC.
7. Resumo final em HTML e log na pasta `Documentos\DevFeraBoy\Central-do-Pc`.

### Diagnóstico completo

- Mede CPU, memória, disco e clock em tempo real.
- Mostra processos mais pesados.
- Verifica espaço, SMART, temperatura quando disponível, inicialização, eventos e Defender.
- Gera nota de saúde e relatório HTML na pasta `Documentos\DevFeraBoy\Central-do-Pc`.

### Limpeza segura

- Analisa temporários, caches de navegadores, cache de GPU, miniaturas, relatórios de erro, dumps, Lixeira, pastas vazias e duplicados.
- Mostra relatório antes de apagar.
- Pergunta categoria por categoria.
- Duplicados podem ir para quarentena reversível em `_Duplicados_Quarentena`, na raiz do disco.
- Gera relatório HTML, CSV de duplicados e log das ações.

> Confira o relatório de duplicados antes de apagar. Pastas de jogos, programas e projetos podem ter arquivos iguais de propósito.

### Reparador do Windows

- Cria ponto de restauração quando possível.
- Executa DISM e SFC.
- Redefine o cache do Windows Update mantendo pastas `.bak` para conferência.
- Re-registra o app Windows Security.
- Permite reparar com ISO da mesma versão/edição/idioma.
- Verifica a unidade do sistema com `chkdsk /scan`.
- Salva log completo na pasta `Documentos\DevFeraBoy\Central-do-Pc`.

DISM e SFC podem levar muitos minutos. Não desligue o PC durante o reparo.

### Rede e Internet

- Lista adaptadores, IP, gateway, DNS e informações básicas de Wi-Fi.
- Testa gateway, internet, DNS e HTTPS.
- Explica se o problema parece estar no PC, roteador, provedor, DNS ou HTTPS.
- Permite limpar cache DNS, renovar IP e, somente com confirmação reforçada, redefinir Winsock/TCP-IP.

### Segurança

- Mostra antivírus registrados e status do Microsoft Defender.
- Confere firewall, UAC, Secure Boot, TPM e BitLocker quando disponíveis.
- Avisa sobre reinicialização pendente e excesso de administradores locais.
- Atualiza assinaturas e executa verificação rápida ou completa do Defender.

A Central não desativa antivírus, firewall ou outras proteções.

### Anti-PUP com quarentena reversível

- Procura padrões conhecidos de adware, programas potencialmente indesejados (PUP) e sequestro de navegador.
- Verifica programas instalados, inicialização, tarefas agendadas, serviços, extensões e configurações do Chrome, Edge, Brave, Opera e Firefox, atalhos do navegador, arquivo hosts, proxy e DNS.
- Classifica os achados em **Remover recomendado** (padrão conhecido), **Verificar com atenção** (heurística, pode ser legítimo) e **Informação** (contexto).
- Gera relatório HTML e CSV na pasta `Documentos\DevFeraBoy\Central-do-Pc`. Roda sem rede e sem administrador obrigatório (sem administrador, algumas áreas podem ficar indisponíveis para leitura).

> A verificação em si só lê e relata. Depois dela, itens **Remover recomendado** podem ir para uma **quarentena reversível**: nada é apagado permanentemente — arquivo/atalho/extensão é movido, tarefa e serviço são desativados com o estado original registrado, valor do Registro/hosts/proxy sai com backup, e um ponto de restauração é tentado antes. Para desfazer, abra `anti-pup/Restaurar-Quarentena.bat`. A restauração elevada lê só a quarentena do sistema (pasta com permissão só de administradores) e valida cada item do manifesto antes de agir; sem elevação, lê só a quarentena do seu usuário. Itens **Verificar com atenção** nunca são removidos automaticamente, e programa instalado conhecido é desinstalado manualmente em Configurações > Aplicativos. Não é um antivírus e não garante que o PC esteja limpo: a lista inicial de padrões é menor que a de um produto comercial. Para uso separado, abra `anti-pup/Iniciar-AntiPUP.bat`.

### Inicialização e desempenho

- Lista programas que iniciam com o Windows.
- Mostra serviços automáticos de terceiros, tarefas de boot/logon, plano de energia e processos usando mais memória.
- Exporta a lista de inicialização em CSV.
- Abre a tela oficial de aplicativos de inicialização para você desativar apenas o que reconhecer.

### Backup e inventário

- Mostra pontos de restauração e espaço livre.
- Cria ponto de restauração manual.
- Exporta inventário HTML e CSVs de programas, inicialização, drivers e dispositivos com erro.
- Exporta drivers instalados para a pasta `Documentos\DevFeraBoy\Central-do-Pc`, com aviso de tamanho.
- Abre as configurações de backup e a Restauração do Sistema.

Use o inventário antes de formatar, trocar SSD, mexer em drivers ou fazer reparo grande.

## Ordem recomendada

1. **Manutenção guiada** se quiser o passo a passo completo.
2. **Diagnóstico** para descobrir o gargalo.
3. **Limpeza** se houver pouco espaço ou muitos temporários/duplicados.
4. **Backup e inventário** antes de reparos maiores.
5. **Reparador** se houver erro de Windows Update ou arquivos do sistema.
6. **Rede, Segurança, Anti-PUP e Inicialização** conforme o sintoma.

Reinicie o PC antes de começar se houver atualização ou reparo pendente.

## Privacidade e segurança

- O painel escuta somente em `127.0.0.1`, ou seja, neste computador.
- O painel abre com uma chave de uso único trocada por um cookie de sessão `HttpOnly`; as ações usam um token temporário gerado a cada abertura.
- Somente uma ferramenta roda por vez.
- Relatórios e logs são salvos localmente, na pasta `Documentos\DevFeraBoy\Central-do-Pc` (criada automaticamente).
- A Central não envia seus arquivos ou relatórios para a internet.
- Alguns testes de rede acessam `1.1.1.1` e `www.microsoft.com` apenas para confirmar conectividade, DNS e HTTPS.

Relatórios podem conter nomes de programas, caminhos de arquivos, hardware e configurações de rede. Confira antes de compartilhar com alguém.

## Arquivos gerados

Os nomes começam com `Central-do-Pc-`, por exemplo:

- `Central-do-Pc-Manutencao-Guiada-AAAAMMDD-HHMM.html`
- `Central-do-Pc-Diagnostico-AAAAMMDD-HHMM.html`
- `Central-do-Pc-AntiPUP-AAAAMMDD-HHMM.html`
- `Central-do-Pc-AntiPUP-AAAAMMDD-HHMM.csv`
- `Central-do-Pc-Limpeza-AAAAMMDD-HHMM.html`
- `Central-do-Pc-Reparo-AAAAMMDD-HHMM.log`
- `Central-do-Pc-Rede-AAAAMMDD-HHMM.log`
- `Central-do-Pc-Inventario-AAAAMMDD-HHMM/inventario.html`

## Estrutura

```text
Central-do-Pc/
├── Iniciar-Central.bat
├── Central-PC.ps1
├── Central-PC.html
├── Criar-Atalho.bat
├── Criar-Atalho.ps1
├── README.md
├── README.en.md
├── README.es.md
├── README.fr.md
├── assets/
│   ├── devferaboy-logo.webp
│   ├── devferaboy-logo.png
│   └── devferaboy-logo.ico
├── diagnostico/
├── limpeza/
├── reparo-do-pc/
├── anti-pup/
└── ferramentas/
    ├── Ferramentas-PC.ps1
    └── Manutencao-Guiada.ps1
```

Cada pasta de ferramenta também tem um arquivo `Iniciar-*.bat` para uso separado.

## Problemas comuns

### O Windows pediu permissão de administrador

É esperado. Diagnóstico completo, limpeza de áreas do sistema, reparo, exportação de drivers e algumas verificações precisam dessa permissão.

### O painel abriu, mas os botões estão desativados

Abra pelo `Iniciar-Central.bat`, não diretamente pelo `Central-PC.html`. Mantenha a janela da Central aberta.

### A porta estava ocupada

A Central tenta outra porta automaticamente. Use o endereço mostrado na janela dela.

### O antivírus ou SmartScreen avisou sobre o script

Scripts PowerShell baixados da internet podem gerar aviso. Confira se o ZIP veio da fonte esperada, extraia a pasta completa e não execute arquivos `.ps1` soltos de origem desconhecida.

### Uma ferramenta demorou muito

Diagnóstico mede por 30 segundos; na manutenção guiada, por cerca de 15 segundos. Limpeza pode demorar em discos grandes. DISM, SFC e verificação completa do Defender podem levar bastante tempo. Use o botão **Parar** somente se realmente precisar interromper.

## Versão 1.1.1

- Relatórios, logs, inventário, drivers, CSVs e resumo final agora são salvos juntos na pasta `Documentos\DevFeraBoy\Central-do-Pc`, criada automaticamente — nada fica espalhado na Área de Trabalho. O atalho continua na Área de Trabalho.
- Guia passo a passo atualizado para a v1.1.1, com a nova pasta de relatórios.

## Versão 1.1.0

- Novo módulo **Anti-PUP** na categoria Segurança: verificação de adware, programas potencialmente indesejados (PUP) e sequestro de navegador — programas instalados, inicialização, tarefas, serviços, navegadores/extensões, atalhos, hosts, proxy e DNS — com relatório HTML e CSV, em PT/EN/ES/FR, sem rede.
- **Quarentena reversível** para itens de padrão conhecido: nada é apagado permanentemente, tudo tem backup e manifesto, com restauração pelo `anti-pup/Restaurar-Quarentena.bat`. Itens heurísticos nunca são removidos automaticamente.
- Segurança do painel reforçada: chave de abertura de uso único trocada por cookie de sessão `HttpOnly` + `SameSite=Strict`, CSP com nonce e validação de origem.
- Correções: a Limpeza não descarta mais pastas de mesmo comprimento de caminho; os lançadores `.bat` funcionam em pastas com apóstrofo no nome; o reset do Windows Update religa somente os serviços que estavam ligados.
- Limite honesto: o Anti-PUP não é um antivírus e a lista inicial de padrões é menor que a de um produto comercial.

## Versão 1.0.1

- Correção: trocar o idioma durante uma ferramenta em execução agora traduz o console já exibido e aplica a nova escolha às próximas etapas e relatórios.
- Correção: mensagens conhecidas do Windows (ponto de restauração, DISM, SFC e chkdsk) acompanham o idioma escolhido, sem traduzir caminhos nem chaves do Registro.
- Correção: os botões S/N/1/ENTER só enviam quando há uma pergunta aguardando resposta, mostram a resposta no console e avisam quando a ferramenta ainda está trabalhando.

- Painel local em vermelho, preto e branco, com **Central do Pc** e **DevFeraBoy < / >** abaixo do nome.
- Seletor de idiomas PT/EN/ES/FR no topo do painel.
- Manutenção guiada com confirmações e resumo final.
- Diagnóstico, limpeza, reparo, rede, segurança, inicialização e backup/inventário.
- Menu fixo, modo claro/escuro, botão voltar ao topo, animações suaves e layout responsivo.
- Status verde quando conectada e vermelho quando desconectada.
- Relatórios e logs locais com a identidade DevFeraBoy.
