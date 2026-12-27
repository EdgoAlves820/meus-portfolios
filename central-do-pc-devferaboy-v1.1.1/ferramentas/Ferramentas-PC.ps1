<#
.SYNOPSIS
    Ferramentas extras da Central do Pc — DevFeraBoy < / >.
.DESCRIPTION
    Rede e Internet, Segurança, Inicialização e desempenho, Backup e inventário.
    As ações que alteram o sistema pedem confirmação. Nada é desativado automaticamente.
.PARAMETER Modo
    Menu (padrão) | Rede | Seguranca | Inicio | Backup
.EXAMPLE
    .\Ferramentas-PC.ps1 -Modo Rede
#>
[CmdletBinding()]
param(
    [ValidateSet('Menu', 'Rede', 'Seguranca', 'Inicio', 'Backup')]
    [string]$Modo = 'Menu',
    [switch]$SomenteAnalise,
    [switch]$Elevar,
    [ValidateSet('pt', 'en', 'es', 'fr')]
    [string]$Idioma = ''
)

# CENTRAL_PC_I18N_START
# Localização embutida: pt, en, es, fr. O idioma vem de -Idioma, CENTRAL_PC_LANG ou do padrão abaixo.
$script:CentralDefaultLang = 'pt'
$script:CentralLang = $script:CentralDefaultLang
if ($env:CENTRAL_PC_LANG) { $script:CentralLang = $env:CENTRAL_PC_LANG }
try { if ($Idioma) { $script:CentralLang = $Idioma } } catch {}
$script:CentralLang = ([string]$script:CentralLang).Trim().ToLowerInvariant()
if ($script:CentralLang.Length -gt 2) { $script:CentralLang = $script:CentralLang.Substring(0, 2) }
if ($script:CentralLang -notin @('pt', 'en', 'es', 'fr')) { $script:CentralLang = 'pt' }
$script:CentralCulture = switch ($script:CentralLang) { 'en' { 'en-US' } 'es' { 'es-ES' } 'fr' { 'fr-FR' } default { 'pt-BR' } }
$script:CentralTranslationCache = @{}
$script:CentralLangFileStamp = $null
function Update-CentralLanguage {
    try {
        if (-not $env:CENTRAL_PC_LANG_FILE -or -not (Test-Path -LiteralPath $env:CENTRAL_PC_LANG_FILE)) { return }
        $item = Get-Item -LiteralPath $env:CENTRAL_PC_LANG_FILE
        $stamp = $item.LastWriteTimeUtc.Ticks
        if ($script:CentralLangFileStamp -eq $stamp) { return }
        $script:CentralLangFileStamp = $stamp
        $requested = ([IO.File]::ReadAllText($env:CENTRAL_PC_LANG_FILE, [Text.Encoding]::UTF8)).Trim().ToLowerInvariant()
        if ($requested.Length -gt 2) { $requested = $requested.Substring(0, 2) }
        if ($requested -in @('pt', 'en', 'es', 'fr') -and $requested -ne $script:CentralLang) {
            $script:CentralLang = $requested
            $script:CentralCulture = switch ($script:CentralLang) { 'en' { 'en-US' } 'es' { 'es-ES' } 'fr' { 'fr-FR' } default { 'pt-BR' } }
            $script:CentralTranslationCache = @{}
        }
    } catch {}
}
$script:CentralTranslations = @{
    en = @(
        ,@('exact', 'A permissão de administrador foi cancelada ou não pôde ser solicitada.', 'Administrator permission was cancelled or could not be requested.')
        ,@('exact', 'ENTER para sair', 'Press ENTER to exit')
        ,@('regex', 'A redefinição retornou os códigos (\d+) e (\d+)\. Reinicie o PC e teste a conexão\.', 'The reset returned codes $1 and $2. Restart the PC and test the connection.')
        ,@('exact', 'Nenhum ponto novo foi criado porque já existe um ponto recente. Seguindo com o ponto existente.', 'No new restore point was created because a recent one already exists. Continuing with the existing point.')
        ,@('exact', 'existente recente', 'recent existing')
        ,@('regex', 'AVISO: Um novo ponto de restauração do sistema não pode ser criado porque um já foi criado nos últimos (\d+) minutos\.', 'WARNING: A new system restore point cannot be created because one was already created within the last $1 minutes.')
        ,@('regex', '(.+) • guarde esta pasta antes de formatar, trocar peças ou reparar o Windows$', '$1 • keep this folder before formatting, replacing parts, or repairing Windows')
        ,@('regex', 'Não foi possível concluir a verificação completa: (.+)$', 'Could not complete the full scan: $1')
        ,@('regex', 'Serviços automáticos de terceiros em execução \((.+)\)$', 'Third-party automatic services running ($1)')
        ,@('regex', 'BitLocker (.+?)\s+(.+?) • (.+?) • (.+)% criptografado$', 'BitLocker $1 $2 • $3 • $4% encrypted')
        ,@('regex', 'Firewall (.+?)\s+Ativo: (.+?) • Entrada padrão: (.+)$', 'Firewall $1 Enabled: $2 • Default inbound: $3')
        ,@('regex', 'Não foi possível concluir a verificação rápida: (.+)$', 'Could not complete the quick scan: $1')
        ,@('regex', 'O Windows retornou código (.+) ao limpar o DNS\.', 'Windows returned code $1 while clearing DNS.')
        ,@('regex', 'Presente: (.+?) • Pronto: (.+?) • Ativado: (.+)$', 'Present: $1 • Ready: $2 • Enabled: $3')
        ,@('regex', 'Não foi possível atualizar as assinaturas: (.+)$', 'Could not update signatures: $1')
        ,@('regex', 'Não consegui criar a pasta do inventário: (.+)$', 'I could not create the inventory folder: $1')
        ,@('regex', 'Programas que iniciam com o Windows \((.+)\)$', 'Programs that start with Windows ($1)')
        ,@('regex', 'Espaço livre em (.+?)\s+([0-9][0-9.,]* GB)$', 'Free space on $1 $2')
        ,@('regex', 'Não foi possível exportar os drivers: (.+)$', 'Could not export drivers: $1')
        ,@('regex', 'Não consegui abrir (.+) automaticamente\.', 'I could not open $1 automatically.')
        ,@('regex', 'Tarefas agendadas no boot/logon \((.+)\)$', 'Scheduled tasks at boot/logon ($1)')
        ,@('regex', 'Drivers exportados: (.+) arquivos • (.+)$', 'Drivers exported: $1 files • $2')
        ,@('regex', 'Windows Update\s+(.+?) • início (.+)$', 'Windows Update $1 • startup $2')
        ,@('regex', '(.+): nenhum endereço para testar\.', '$1: no address to test.')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4})', 'Generated on $2/$1/$3')
        ,@('regex', '(.+) não respondeu \((.+)\)\.', '$1 did not respond ($2).')
        ,@('regex', '(.+) conta\(s\)/grupo\(s\)$', '$1 account(s)/group(s)')
        ,@('regex', 'Inventário exportado: (.+)$', 'Inventory exported: $1')
        ,@('regex', 'Digite (.+) para confirmar', 'Type $1 to confirm')
        ,@('regex', '(.+) respondeu \((.+)\)\.', '$1 responded ($2).')
        ,@('regex', 'Log desta sessão: (.+)$', 'Log for this session: $1')
        ,@('regex', '(\d+)d (\d+)h (\d+)min', '$1d $2h $3min')
        ,@('regex', 'Lista exportada: (.+)$', 'List exported: $1')
        ,@('regex', '\.\.\. e mais (.+)\.$', '... and $1 more.')
        ,@('regex', '(.+) encontrado\(s\)$', '$1 found')
        ,@('regex', '\(código (.+)\)$', '(code $1)')
        ,@('regex', '\(driver (.+)\)$', '(driver $1)')
        ,@('regex', '\(build (.+)\)$', '(build $1)')
        ,@('regex', '(.+) aberto\.$', 'Opened: $1.')
        ,@('regex', '(.+) \[S/N\]$', '$1 [Y/N]')
        ,@('regex', 'Pasta: (.+)$', 'Folder: $1')
        ,@('exact', 'Não foi possível criar agora. O Windows pode limitar a 1 ponto a cada 24 horas ou a proteção pode estar desligada.', 'It could not be created now. Windows may limit restore points to 1 every 24 hours, or protection may be turned off.')
        ,@('exact', 'Isso redefine Winsock e TCP/IP. VPN, proxy e ajustes manuais de rede podem precisar ser reconfigurados.', 'This resets Winsock and TCP/IP. VPN, proxy, and manual network settings may need to be reconfigured.')
        ,@('exact', 'O PC alcança o roteador, mas não a internet: verifique modem, provedor e reinicie os equipamentos.', 'The PC can reach the router but not the internet: check the modem and provider, and restart the equipment.')
        ,@('exact', 'Não desative serviços sem saber a função deles; alguns são de antivírus, drivers e atualizadores.', 'Do not disable services without knowing what they do; some belong to antivirus software, drivers, and updaters.')
        ,@('exact', 'Alto desempenho pode aumentar consumo e temperatura, principalmente em notebook. Continuar?', 'High performance can increase power use and temperature, especially on a laptop. Continue?')
        ,@('exact', 'A proteção em tempo real está desligada. Confirme se outro antivírus está realmente ativo.', 'Real-time protection is turned off. Make sure another antivirus is actually active.')
        ,@('exact', 'Muitos itens de inicialização podem atrasar o boot. Desative apenas o que você reconhecer.', 'Many startup items can slow down boot. Disable only what you recognize.')
        ,@('exact', 'O inventário completo exporta programas, inicialização, drivers e dispositivos com erro.', 'The full inventory exports programs, startup items, drivers, and devices with errors.')
        ,@('exact', 'DNS funciona, mas HTTPS falhou: pode haver proxy, VPN, firewall ou bloqueio temporário.', 'DNS works, but HTTPS failed: there may be a proxy, VPN, firewall, or temporary block.')
        ,@('exact', 'Eu não desativo proteções. As verificações abaixo usam o próprio Microsoft Defender.', 'I do not disable protections. The scans below use Microsoft Defender itself.')
        ,@('exact', 'O problema parece estar entre o PC e o roteador: cabo, Wi-Fi, adaptador ou roteador.', 'The problem seems to be between the PC and the router: cable, Wi-Fi, adapter, or router.')
        ,@('exact', 'Os testes ficaram mistos. Reinicie o PC e teste novamente antes de redefinir a rede.', 'The test results were mixed. Restart the PC and test again before resetting the network.')
        ,@('exact', 'Não detectei DHCP ativo. Renovar pode derrubar um IP fixo configurado manualmente.', 'I did not detect active DHCP. Renewing may drop a manually configured static IP address.')
        ,@('exact', 'Há internet por IP, mas o DNS falhou. Limpar o cache DNS é um bom primeiro passo.', 'Internet works by IP address, but DNS failed. Clearing the DNS cache is a good first step.')
        ,@('exact', 'Há uma reinicialização pendente. Reinicie para concluir atualizações e reparos.', 'A restart is pending. Restart to finish updates and repairs.')
        ,@('exact', 'É necessário executar como administrador para criar um ponto de restauração.', 'You must run as administrator to create a restore point.')
        ,@('exact', 'Sem administrador: algumas verificações e ações podem ficar indisponíveis.', 'Without administrator rights, some checks and actions may be unavailable.')
        ,@('exact', 'Há vários administradores locais. Revise se todos ainda são necessários.', 'There are several local administrators. Check whether they are all still needed.')
        ,@('exact', 'Nenhum ponto de restauração foi encontrado ou a proteção está desligada.', 'No restore point was found, or protection is turned off.')
        ,@('exact', 'Iniciando verificação completa. Não feche a Central durante o processo.', 'Starting full scan. Do not close Central during the process.')
        ,@('exact', 'A exportação pode ocupar vários GB, dependendo dos drivers instalados.', 'The export may take several GB, depending on the installed drivers.')
        ,@('exact', 'Eu listo e exporto. Quem desativa é você, na tela oficial do Windows.', 'I list and export. You are the one who disables items, on the official Windows screen.')
        ,@('exact', 'Iniciando verificação rápida. Não feche a Central durante o processo.', 'Starting quick scan. Do not close Central during the process.')
        ,@('exact', '[A] Apagar definitivamente (digite A e depois APAGAR para confirmar)', '[D] Delete permanently (type D and then DELETE to confirm)')
        ,@('exact', 'Pouco espaço livre pode atrapalhar atualizações, backup e reparos.', 'Low free space can interfere with updates, backups, and repairs.')
        ,@('exact', 'Há vários itens de inicialização. Vale revisar os desnecessários.', 'There are several startup items. It is worth reviewing unnecessary ones.')
        ,@('exact', 'Primeiro eu testo. As correções abaixo só rodam se você escolher.', 'First, I run tests. The fixes below only run if you choose them.')
        ,@('exact', 'Use antes de reparar, formatar, trocar SSD ou mexer em drivers.', 'Use before repairing, formatting, replacing an SSD, or changing drivers.')
        ,@('exact', '[3] Redefinir pilha de rede (avançado; pede reinicialização)', '[3] Reset network stack (advanced; requires restart)')
        ,@('exact', '[3] Verificação completa do Defender (pode demorar bastante)', '[3] Defender full scan (may take a long time)')
        ,@('exact', '[2] Renovar endereço IP (a conexão cai por alguns segundos)', '[2] Renew IP address (the connection drops for a few seconds)')
        ,@('exact', 'Execute como administrador para redefinir a pilha de rede.', 'Run as administrator to reset the network stack.')
        ,@('exact', '"Nome","Versao","Fabricante","DataInstalacao","TamanhoMB"', '"Name","Version","Publisher","InstallDate","SizeMB"')
        ,@('exact', 'A verificação completa pode levar muito tempo. Continuar?', 'The full scan may take a long time. Continue?')
        ,@('exact', 'Coletando programas, inicialização, drivers e hardware...', 'Collecting programs, startup items, drivers, and hardware...')
        ,@('exact', 'Exportar os drivers instalados para a pasta Documentos\DevFeraBoy\Central-do-Pc?', 'Export installed drivers to the Documents\DevFeraBoy\Central-do-Pc folder?')
        ,@('exact', 'Nenhum antivírus foi localizado no Centro de Segurança.', 'No antivirus was found in the Security Center.')
        ,@('exact', 'Pilha de rede redefinida. Reinicie o PC para concluir.', 'Network stack reset. Restart the PC to finish.')
        ,@('exact', 'Exportando drivers. Isso pode levar alguns minutos...', 'Exporting drivers. This may take a few minutes...')
        ,@('exact', 'Rede local, internet, DNS e HTTPS estão respondendo.', 'Local network, internet, DNS, and HTTPS are responding.')
        ,@('exact', '[Q] Mover para QUARENTENA (reversível, recomendado)', '[Q] Move to QUARANTINE (reversible, recommended)')
        ,@('exact', 'Digite APAGAR para confirmar a exclusão definitiva', 'Type DELETE to confirm permanent deletion')
        ,@('exact', 'Execute como administrador para exportar drivers.', 'Run as administrator to export drivers.')
        ,@('exact', '[1] Abrir aplicativos de inicialização do Windows', '[1] Open Windows startup apps')
        ,@('exact', '"Dispositivo","Fabricante","Versao","Data","Inf"', '"Device","Manufacturer","Version","Date","Inf"')
        ,@('exact', 'Não consegui ler o status do Microsoft Defender.', 'I could not read Microsoft Defender status.')
        ,@('exact', 'Não foi possível ativar o plano Alto desempenho.', 'Could not enable the High performance plan.')
        ,@('exact', 'Assinaturas atualizadas ou já estavam atuais.', 'Signatures were updated or were already current.')
        ,@('exact', 'DNS não conseguiu resolver www.microsoft.com.', 'DNS could not resolve www.microsoft.com.')
        ,@('exact', 'Nenhum adaptador foi encontrado pelo Windows.', 'No adapter was found by Windows.')
        ,@('exact', 'Nenhuma configuração IP ativa foi encontrada.', 'No active IP configuration was found.')
        ,@('exact', 'Não foi possível ativar o plano Equilibrado.', 'Could not enable the Balanced plan.')
        ,@('exact', '[4] Abrir configurações de backup do Windows', '[4] Open Windows backup settings')
        ,@('exact', 'Nenhum dispositivo com erro foi encontrado.', 'No device with an error was found.')
        ,@('exact', 'Renovação solicitada. Vou testar novamente.', 'Renewal requested. I will test again.')
        ,@('exact', '[4] Ativar plano de energia Alto desempenho', '[4] Enable High performance power plan')
        ,@('exact', 'Indisponível ou não foi possível confirmar', 'Unavailable or could not be confirmed')
        ,@('exact', '[2] Exportar lista de inicialização em CSV', '[2] Export startup list to CSV')
        ,@('exact', '[3] Ativar plano de energia Equilibrado', '[3] Enable Balanced power plan')
        ,@('exact', 'Liberando e renovando o endereço IP...', 'Releasing and renewing the IP address...')
        ,@('exact', '[1] Atualizar assinaturas do Defender', '[1] Update Defender signatures')
        ,@('exact', 'Criar um ponto de restauração antes?', 'Create a restore point first?')
        ,@('exact', 'Firewall, UAC e inicialização segura', 'Firewall, UAC, and secure boot')
        ,@('exact', 'Processos usando mais memória agora', 'Processes using the most memory now')
        ,@('exact', 'Programas que iniciam com o Windows', 'Programs that start with Windows')
        ,@('exact', '"Nome","Local","Comando","Usuario"', '"Name","Location","Command","User"')
        ,@('exact', '[2] Verificação rápida do Defender', '[2] Defender quick scan')
        ,@('exact', 'Conexão HTTPS de teste funcionou.', 'The HTTPS test connection worked.')
        ,@('exact', 'Inventário do PC — Central do Pc', 'PC Inventory — Central do Pc')
        ,@('exact', '[2] Exportar inventário completo', '[2] Export full inventory')
        ,@('exact', '[5] Abrir Restauração do Sistema', '[5] Open System Restore')
        ,@('exact', '"Dispositivo","CodigoErro","ID"', '"Device","ErrorCode","ID"')
        ,@('exact', 'DNS resolveu www.microsoft.com.', 'DNS resolved www.microsoft.com.')
        ,@('exact', 'Dispositivos com código de erro', 'Devices with an error code')
        ,@('exact', 'Verificação completa concluída.', 'Full scan completed.')
        ,@('exact', '[3] Exportar drivers instalados', '[3] Export installed drivers')
        ,@('exact', '[4] Abrir configurações de rede', '[4] Open network settings')
        ,@('exact', 'Conexão HTTPS de teste falhou.', 'The HTTPS test connection failed.')
        ,@('exact', 'Plano Alto desempenho ativado.', 'High performance plan enabled.')
        ,@('exact', '[1] Criar ponto de restauração', '[1] Create restore point')
        ,@('exact', '[3] Inicialização e desempenho', '[3] Startup and performance')
        ,@('exact', '[4] Abrir Segurança do Windows', '[4] Open Windows Security')
        ,@('exact', '[5] Verificar status novamente', '[5] Check status again')
        ,@('exact', 'Drivers assinados encontrados', 'Signed drivers found')
        ,@('exact', 'Verificação rápida concluída.', 'Quick scan completed.')
        ,@('exact', '[5] Abrir Serviços do Windows', '[5] Open Windows Services')
        ,@('exact', 'Aplicativos de inicialização', 'Startup apps')
        ,@('exact', 'Lista de programas e versões', 'List of programs and versions')
        ,@('exact', 'inventário gerado localmente', 'inventory generated locally')
        ,@('exact', 'Nenhum item foi encontrado.', 'No items were found.')
        ,@('exact', 'Última verificação completa', 'Last full scan')
        ,@('exact', 'Assinaturas atualizadas em', 'Signatures updated on')
        ,@('exact', 'INICIALIZAÇÃO E DESEMPENHO', 'STARTUP AND PERFORMANCE')
        ,@('exact', 'Não foi possível confirmar', 'Could not be confirmed')
        ,@('exact', 'Plano Equilibrado ativado.', 'Balanced plan enabled.')
        ,@('exact', '[6] Atualizar informações', '[6] Refresh information')
        ,@('exact', 'Última verificação rápida', 'Last quick scan')
        ,@('exact', 'Configurações de backup', 'Backup settings')
        ,@('exact', 'Proteção comportamental', 'Behavioral protection')
        ,@('exact', 'Relatório do inventário', 'Inventory report')
        ,@('exact', '[4] Backup e inventário', '[4] Backup and inventory')
        ,@('exact', 'Administradores locais', 'Local administrators')
        ,@('exact', 'Escolha uma ferramenta', 'Choose a tool')
        ,@('exact', 'Itens de inicialização', 'Startup items')
        ,@('exact', 'O que você quer fazer?', 'What do you want to do?')
        ,@('exact', 'Proteção em tempo real', 'Real-time protection')
        ,@('exact', 'Restauração do Sistema', 'System Restore')
        ,@('exact', 'Antivírus e proteções', 'Antivirus and protections')
        ,@('exact', 'Antivírus registrados', 'Registered antivirus products')
        ,@('exact', 'Atualizações e contas', 'Updates and accounts')
        ,@('exact', 'Configurações de rede', 'Network settings')
        ,@('exact', 'Dispositivos com erro', 'Devices with errors')
        ,@('exact', 'Pontos de restauração', 'Restore points')
        ,@('exact', '[6] Atualizar análise', '[6] Refresh analysis')
        ,@('exact', 'Arquivos desta pasta', 'Files in this folder')
        ,@('exact', 'Inicialização rápida', 'Fast Startup')
        ,@('exact', 'Programas instalados', 'Installed programs')
        ,@('exact', 'Restauração e espaço', 'Restore and space')
        ,@('exact', 'Segurança do Windows', 'Windows Security')
        ,@('exact', '[1] Limpar cache DNS', '[1] Clear DNS cache')
        ,@('exact', '[5] Testar novamente', '[5] Test again')
        ,@('exact', 'Adaptadores de rede', 'Network adapters')
        ,@('exact', 'BACKUP E INVENTÁRIO', 'BACKUP AND INVENTORY')
        ,@('exact', 'Renovar o IP agora?', 'Renew the IP address now?')
        ,@('exact', 'Serviços do Windows', 'Windows Services')
        ,@('exact', '[1] Rede e Internet', '[1] Network and Internet')
        ,@('exact', 'Hardware e sistema', 'Hardware and system')
        ,@('exact', 'FERRAMENTAS EXTRAS', 'EXTRA TOOLS')
        ,@('exact', '[N] Não fazer nada', '[N] Do nothing')
        ,@('exact', 'Inventário rápido', 'Quick inventory')
        ,@('exact', 'Proteção na nuvem', 'Cloud protection')
        ,@('exact', 'Testes de conexão', 'Connection tests')
        ,@('exact', '[0] Voltar / sair', '[0] Back / exit')
        ,@('exact', 'Cache DNS limpo.', 'DNS cache cleared.')
        ,@('exact', 'Drivers listados', 'Drivers listed')
        ,@('exact', 'Gateway/roteador', 'Gateway/router')
        ,@('exact', 'Inventário do PC', 'PC Inventory')
        ,@('exact', 'Pasta de drivers', 'Drivers folder')
        ,@('exact', 'Plano de energia', 'Power plan')
        ,@('exact', 'Logo DevFeraBoy', 'DevFeraBoy logo')
        ,@('exact', 'Endereços e DNS', 'Addresses and DNS')
        ,@('exact', 'Opção inválida.', 'Invalid option.')
        ,@('exact', 'REDE E INTERNET', 'NETWORK AND INTERNET')
        ,@('exact', 'DataInstalacao', 'InstallDate')
        ,@('exact', 'Defender ativo', 'Defender active')
        ,@('exact', 'Leitura rápida', 'Quick summary')
        ,@('exact', 'Não encontrado', 'Not found')
        ,@('exact', 'Armazenamento', 'Storage')
        ,@('exact', 'Inicialização', 'Startup')
        ,@('exact', '[2] Segurança', '[2] Security')
        ,@('exact', 'Mais recente', 'Most recent')
        ,@('exact', 'Processador', 'Processor')
        ,@('exact', 'Dispositivo', 'Device')
        ,@('exact', 'CodigoErro', 'ErrorCode')
        ,@('exact', 'Desativada', 'Disabled')
        ,@('exact', 'Desativado', 'Disabled')
        ,@('exact', 'Disponível', 'Available')
        ,@('exact', 'Fabricante', 'Publisher')
        ,@('exact', 'Velocidade', 'Speed')
        ,@('exact', 'Versão 1.1.1', 'Version 1.1.1')
        ,@('exact', 'Placa-mãe', 'Motherboard')
        ,@('exact', 'Descrição', 'Description')
        ,@('exact', 'Programas', 'Programs')
        ,@('exact', 'REDEFINIR', 'RESET')
        ,@('exact', 'SEGURANÇA', 'SECURITY')
        ,@('exact', 'TamanhoMB', 'SizeMB')
        ,@('exact', 'Escolha:', 'Choose:')
        ,@('exact', 'Memória', 'Memory')
        ,@('exact', 'Ativada', 'Enabled')
        ,@('exact', 'Ativado', 'Enabled')
        ,@('exact', 'Comando', 'Command')
        ,@('exact', 'RENOVAR', 'RENEW')
        ,@('exact', 'Unidade', 'Drive')
        ,@('exact', 'Usuario', 'User')
        ,@('exact', 'Código', 'Code')
        ,@('exact', 'Estado', 'State')
        ,@('exact', 'Resumo', 'Summary')
        ,@('exact', 'Versao', 'Version')
        ,@('exact', 'APAGAR', 'DELETE')
        ,@('exact', 'Vídeo', 'Video')
        ,@('exact', 'Canal', 'Channel')
        ,@('exact', 'Livre', 'Free')
        ,@('exact', 'Local', 'Location')
        ,@('exact', 'Rádio', 'Radio')
        ,@('exact', 'Sinal', 'Signal')
        ,@('exact', 'Total', 'Total')
        ,@('exact', '[S/N]', '[Y/N]')
        ,@('exact', 'Data', 'Date')
        ,@('exact', 'Nome', 'Name')
    )
    es = @(
        ,@('exact', 'A permissão de administrador foi cancelada ou não pôde ser solicitada.', 'El permiso de administrador fue cancelado o no pudo solicitarse.')
        ,@('exact', 'ENTER para sair', 'Pulsa ENTER para salir')
        ,@('regex', 'A redefinição retornou os códigos (\d+) e (\d+)\. Reinicie o PC e teste a conexão\.', 'El restablecimiento devolvió los códigos $1 y $2. Reinicia la PC y prueba la conexión.')
        ,@('exact', 'Nenhum ponto novo foi criado porque já existe um ponto recente. Seguindo com o ponto existente.', 'No se creó un punto nuevo porque ya existe uno reciente. Continuando con el punto existente.')
        ,@('exact', 'existente recente', 'existente reciente')
        ,@('regex', 'AVISO: Um novo ponto de restauração do sistema não pode ser criado porque um já foi criado nos últimos (\d+) minutos\.', 'AVISO: No se puede crear un nuevo punto de restauración del sistema porque ya se creó uno en los últimos $1 minutos.')
        ,@('regex', '(.+) • guarde esta pasta antes de formatar, trocar peças ou reparar o Windows$', '$1 • guarda esta carpeta antes de formatear, cambiar piezas o reparar Windows')
        ,@('regex', 'Não foi possível concluir a verificação completa: (.+)$', 'No se pudo completar el análisis completo: $1')
        ,@('regex', 'Serviços automáticos de terceiros em execução \((.+)\)$', 'Servicios automáticos de terceros en ejecución ($1)')
        ,@('regex', 'BitLocker (.+?)\s+(.+?) • (.+?) • (.+)% criptografado$', 'BitLocker $1 $2 • $3 • $4% cifrado')
        ,@('regex', 'Firewall (.+?)\s+Ativo: (.+?) • Entrada padrão: (.+)$', 'Firewall $1 Activo: $2 • Entrada predeterminada: $3')
        ,@('regex', 'Não foi possível concluir a verificação rápida: (.+)$', 'No se pudo completar el análisis rápido: $1')
        ,@('regex', 'O Windows retornou código (.+) ao limpar o DNS\.', 'Windows devolvió el código $1 al limpiar DNS.')
        ,@('regex', 'Presente: (.+?) • Pronto: (.+?) • Ativado: (.+)$', 'Presente: $1 • Listo: $2 • Activado: $3')
        ,@('regex', 'Não foi possível atualizar as assinaturas: (.+)$', 'No se pudieron actualizar las firmas: $1')
        ,@('regex', 'Não consegui criar a pasta do inventário: (.+)$', 'No pude crear la carpeta del inventario: $1')
        ,@('regex', 'Programas que iniciam com o Windows \((.+)\)$', 'Programas que se inician con Windows ($1)')
        ,@('regex', 'Espaço livre em (.+?)\s+([0-9][0-9.,]* GB)$', 'Espacio libre en $1 $2')
        ,@('regex', 'Não foi possível exportar os drivers: (.+)$', 'No se pudieron exportar los controladores: $1')
        ,@('regex', 'Não consegui abrir (.+) automaticamente\.', 'No pude abrir $1 automáticamente.')
        ,@('regex', 'Tarefas agendadas no boot/logon \((.+)\)$', 'Tareas programadas al arrancar/iniciar sesión ($1)')
        ,@('regex', 'Drivers exportados: (.+) arquivos • (.+)$', 'Controladores exportados: $1 archivos • $2')
        ,@('regex', 'Windows Update\s+(.+?) • início (.+)$', 'Windows Update $1 • inicio $2')
        ,@('regex', '(.+): nenhum endereço para testar\.', '$1: ninguna dirección para probar.')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4})', 'Generado el $1/$2/$3')
        ,@('regex', '(.+) não respondeu \((.+)\)\.', '$1 no respondió ($2).')
        ,@('regex', '(.+) conta\(s\)/grupo\(s\)$', '$1 cuenta(s)/grupo(s)')
        ,@('regex', 'Inventário exportado: (.+)$', 'Inventario exportado: $1')
        ,@('regex', 'Digite (.+) para confirmar', 'Escribe $1 para confirmar')
        ,@('regex', '(.+) respondeu \((.+)\)\.', '$1 respondió ($2).')
        ,@('regex', 'Log desta sessão: (.+)$', 'Registro de esta sesión: $1')
        ,@('regex', '(\d+)d (\d+)h (\d+)min', '$1d $2h $3min')
        ,@('regex', 'Lista exportada: (.+)$', 'Lista exportada: $1')
        ,@('regex', '\.\.\. e mais (.+)\.$', '... y $1 más.')
        ,@('regex', '(.+) encontrado\(s\)$', '$1 encontrado(s)')
        ,@('regex', '\(código (.+)\)$', '(código $1)')
        ,@('regex', '\(driver (.+)\)$', '(controlador $1)')
        ,@('regex', '\(build (.+)\)$', '(compilación $1)')
        ,@('regex', '(.+) aberto\.$', 'Se abrió: $1.')
        ,@('regex', '(.+) \[S/N\]$', '$1 [S/N]')
        ,@('regex', 'Pasta: (.+)$', 'Carpeta: $1')
        ,@('exact', 'Não foi possível criar agora. O Windows pode limitar a 1 ponto a cada 24 horas ou a proteção pode estar desligada.', 'No se pudo crear ahora. Windows puede limitar los puntos de restauración a 1 cada 24 horas o la protección puede estar desactivada.')
        ,@('exact', 'Isso redefine Winsock e TCP/IP. VPN, proxy e ajustes manuais de rede podem precisar ser reconfigurados.', 'Esto restablece Winsock y TCP/IP. La VPN, el proxy y los ajustes manuales de red pueden necesitar reconfiguración.')
        ,@('exact', 'O PC alcança o roteador, mas não a internet: verifique modem, provedor e reinicie os equipamentos.', 'El PC llega al router, pero no a internet: revisa el módem y el proveedor, y reinicia los equipos.')
        ,@('exact', 'Não desative serviços sem saber a função deles; alguns são de antivírus, drivers e atualizadores.', 'No desactives servicios sin saber su función; algunos son de antivirus, controladores y actualizadores.')
        ,@('exact', 'Alto desempenho pode aumentar consumo e temperatura, principalmente em notebook. Continuar?', 'Alto rendimiento puede aumentar el consumo y la temperatura, sobre todo en un portátil. ¿Continuar?')
        ,@('exact', 'A proteção em tempo real está desligada. Confirme se outro antivírus está realmente ativo.', 'La protección en tiempo real está desactivada. Confirma que otro antivirus esté realmente activo.')
        ,@('exact', 'Muitos itens de inicialização podem atrasar o boot. Desative apenas o que você reconhecer.', 'Muchos elementos de inicio pueden retrasar el arranque. Desactiva solo lo que reconozcas.')
        ,@('exact', 'O inventário completo exporta programas, inicialização, drivers e dispositivos com erro.', 'El inventario completo exporta programas, inicio, controladores y dispositivos con error.')
        ,@('exact', 'DNS funciona, mas HTTPS falhou: pode haver proxy, VPN, firewall ou bloqueio temporário.', 'DNS funciona, pero HTTPS falló: puede haber un proxy, una VPN, un firewall o un bloqueo temporal.')
        ,@('exact', 'Eu não desativo proteções. As verificações abaixo usam o próprio Microsoft Defender.', 'No desactivo protecciones. Los análisis siguientes usan el propio Microsoft Defender.')
        ,@('exact', 'O problema parece estar entre o PC e o roteador: cabo, Wi-Fi, adaptador ou roteador.', 'El problema parece estar entre el PC y el router: cable, Wi-Fi, adaptador o router.')
        ,@('exact', 'Os testes ficaram mistos. Reinicie o PC e teste novamente antes de redefinir a rede.', 'Los resultados fueron mixtos. Reinicia el PC y prueba de nuevo antes de restablecer la red.')
        ,@('exact', 'Não detectei DHCP ativo. Renovar pode derrubar um IP fixo configurado manualmente.', 'No detecté DHCP activo. Renovar puede cortar una IP fija configurada manualmente.')
        ,@('exact', 'Há internet por IP, mas o DNS falhou. Limpar o cache DNS é um bom primeiro passo.', 'Hay internet por IP, pero DNS falló. Limpiar la caché DNS es un buen primer paso.')
        ,@('exact', 'Há uma reinicialização pendente. Reinicie para concluir atualizações e reparos.', 'Hay un reinicio pendiente. Reinicia para completar actualizaciones y reparaciones.')
        ,@('exact', 'É necessário executar como administrador para criar um ponto de restauração.', 'Debes ejecutar como administrador para crear un punto de restauración.')
        ,@('exact', 'Sem administrador: algumas verificações e ações podem ficar indisponíveis.', 'Sin permisos de administrador, algunas comprobaciones y acciones pueden no estar disponibles.')
        ,@('exact', 'Há vários administradores locais. Revise se todos ainda são necessários.', 'Hay varios administradores locales. Revisa si todos siguen siendo necesarios.')
        ,@('exact', 'Nenhum ponto de restauração foi encontrado ou a proteção está desligada.', 'No se encontró ningún punto de restauración o la protección está desactivada.')
        ,@('exact', 'Iniciando verificação completa. Não feche a Central durante o processo.', 'Iniciando análisis completo. No cierres Central durante el proceso.')
        ,@('exact', 'A exportação pode ocupar vários GB, dependendo dos drivers instalados.', 'La exportación puede ocupar varios GB, según los controladores instalados.')
        ,@('exact', 'Eu listo e exporto. Quem desativa é você, na tela oficial do Windows.', 'Yo enumero y exporto. Tú desactivas los elementos en la pantalla oficial de Windows.')
        ,@('exact', 'Iniciando verificação rápida. Não feche a Central durante o processo.', 'Iniciando análisis rápido. No cierres Central durante el proceso.')
        ,@('exact', '[A] Apagar definitivamente (digite A e depois APAGAR para confirmar)', '[B] Borrar definitivamente (escribe B y después BORRAR para confirmar)')
        ,@('exact', 'Pouco espaço livre pode atrapalhar atualizações, backup e reparos.', 'Poco espacio libre puede interferir con actualizaciones, copias de seguridad y reparaciones.')
        ,@('exact', 'Há vários itens de inicialização. Vale revisar os desnecessários.', 'Hay varios elementos de inicio. Vale la pena revisar los innecesarios.')
        ,@('exact', 'Primeiro eu testo. As correções abaixo só rodam se você escolher.', 'Primero hago las pruebas. Las correcciones siguientes solo se ejecutan si las eliges.')
        ,@('exact', 'Use antes de reparar, formatar, trocar SSD ou mexer em drivers.', 'Úsalo antes de reparar, formatear, cambiar el SSD o modificar controladores.')
        ,@('exact', '[3] Redefinir pilha de rede (avançado; pede reinicialização)', '[3] Restablecer la pila de red (avanzado; requiere reinicio)')
        ,@('exact', '[3] Verificação completa do Defender (pode demorar bastante)', '[3] Análisis completo de Defender (puede tardar bastante)')
        ,@('exact', '[2] Renovar endereço IP (a conexão cai por alguns segundos)', '[2] Renovar dirección IP (la conexión se corta por unos segundos)')
        ,@('exact', 'Execute como administrador para redefinir a pilha de rede.', 'Ejecuta como administrador para restablecer la pila de red.')
        ,@('exact', '"Nome","Versao","Fabricante","DataInstalacao","TamanhoMB"', '"Nombre","Version","Fabricante","FechaInstalacion","TamanoMB"')
        ,@('exact', 'A verificação completa pode levar muito tempo. Continuar?', 'El análisis completo puede tardar mucho. ¿Continuar?')
        ,@('exact', 'Coletando programas, inicialização, drivers e hardware...', 'Recopilando programas, inicio, controladores y hardware...')
        ,@('exact', 'Exportar os drivers instalados para a pasta Documentos\DevFeraBoy\Central-do-Pc?', '¿Exportar los controladores instalados a la carpeta Documentos\DevFeraBoy\Central-do-Pc?')
        ,@('exact', 'Nenhum antivírus foi localizado no Centro de Segurança.', 'No se encontró ningún antivirus en el Centro de seguridad.')
        ,@('exact', 'Pilha de rede redefinida. Reinicie o PC para concluir.', 'Pila de red restablecida. Reinicia el PC para terminar.')
        ,@('exact', 'Exportando drivers. Isso pode levar alguns minutos...', 'Exportando controladores. Esto puede tardar unos minutos...')
        ,@('exact', 'Rede local, internet, DNS e HTTPS estão respondendo.', 'La red local, internet, DNS y HTTPS están respondiendo.')
        ,@('exact', '[Q] Mover para QUARENTENA (reversível, recomendado)', '[C] Mover a CUARENTENA (reversible, recomendado)')
        ,@('exact', 'Digite APAGAR para confirmar a exclusão definitiva', 'Escribe BORRAR para confirmar la eliminación definitiva')
        ,@('exact', 'Execute como administrador para exportar drivers.', 'Ejecuta como administrador para exportar controladores.')
        ,@('exact', '[1] Abrir aplicativos de inicialização do Windows', '[1] Abrir aplicaciones de inicio de Windows')
        ,@('exact', '"Dispositivo","Fabricante","Versao","Data","Inf"', '"Dispositivo","Fabricante","Version","Fecha","Inf"')
        ,@('exact', 'Não consegui ler o status do Microsoft Defender.', 'No pude leer el estado de Microsoft Defender.')
        ,@('exact', 'Não foi possível ativar o plano Alto desempenho.', 'No se pudo activar el plan Alto rendimiento.')
        ,@('exact', 'Assinaturas atualizadas ou já estavam atuais.', 'Las firmas se actualizaron o ya estaban al día.')
        ,@('exact', 'DNS não conseguiu resolver www.microsoft.com.', 'DNS no pudo resolver www.microsoft.com.')
        ,@('exact', 'Nenhum adaptador foi encontrado pelo Windows.', 'Windows no encontró ningún adaptador.')
        ,@('exact', 'Nenhuma configuração IP ativa foi encontrada.', 'No se encontró ninguna configuración IP activa.')
        ,@('exact', 'Não foi possível ativar o plano Equilibrado.', 'No se pudo activar el plan Equilibrado.')
        ,@('exact', '[4] Abrir configurações de backup do Windows', '[4] Abrir configuración de copia de seguridad de Windows')
        ,@('exact', 'Nenhum dispositivo com erro foi encontrado.', 'No se encontró ningún dispositivo con error.')
        ,@('exact', 'Renovação solicitada. Vou testar novamente.', 'Renovación solicitada. Probaré de nuevo.')
        ,@('exact', '[4] Ativar plano de energia Alto desempenho', '[4] Activar plan de energía Alto rendimiento')
        ,@('exact', 'Indisponível ou não foi possível confirmar', 'No disponible o no se pudo confirmar')
        ,@('exact', '[2] Exportar lista de inicialização em CSV', '[2] Exportar lista de inicio a CSV')
        ,@('exact', '[3] Ativar plano de energia Equilibrado', '[3] Activar plan de energía Equilibrado')
        ,@('exact', 'Liberando e renovando o endereço IP...', 'Liberando y renovando la dirección IP...')
        ,@('exact', '[1] Atualizar assinaturas do Defender', '[1] Actualizar firmas de Defender')
        ,@('exact', 'Criar um ponto de restauração antes?', '¿Crear un punto de restauración antes?')
        ,@('exact', 'Firewall, UAC e inicialização segura', 'Firewall, UAC y arranque seguro')
        ,@('exact', 'Processos usando mais memória agora', 'Procesos que más memoria usan ahora')
        ,@('exact', 'Programas que iniciam com o Windows', 'Programas que se inician con Windows')
        ,@('exact', '"Nome","Local","Comando","Usuario"', '"Nombre","Ubicacion","Comando","Usuario"')
        ,@('exact', '[2] Verificação rápida do Defender', '[2] Análisis rápido de Defender')
        ,@('exact', 'Conexão HTTPS de teste funcionou.', 'La conexión HTTPS de prueba funcionó.')
        ,@('exact', 'Inventário do PC — Central do Pc', 'Inventario del PC — Central do Pc')
        ,@('exact', '[2] Exportar inventário completo', '[2] Exportar inventario completo')
        ,@('exact', '[5] Abrir Restauração do Sistema', '[5] Abrir Restaurar sistema')
        ,@('exact', '"Dispositivo","CodigoErro","ID"', '"Dispositivo","CodigoError","ID"')
        ,@('exact', 'DNS resolveu www.microsoft.com.', 'DNS resolvió www.microsoft.com.')
        ,@('exact', 'Dispositivos com código de erro', 'Dispositivos con código de error')
        ,@('exact', 'Verificação completa concluída.', 'Análisis completo completado.')
        ,@('exact', '[3] Exportar drivers instalados', '[3] Exportar controladores instalados')
        ,@('exact', '[4] Abrir configurações de rede', '[4] Abrir configuración de red')
        ,@('exact', 'Conexão HTTPS de teste falhou.', 'La conexión HTTPS de prueba falló.')
        ,@('exact', 'Plano Alto desempenho ativado.', 'Plan Alto rendimiento activado.')
        ,@('exact', '[1] Criar ponto de restauração', '[1] Crear punto de restauración')
        ,@('exact', '[3] Inicialização e desempenho', '[3] Inicio y rendimiento')
        ,@('exact', '[4] Abrir Segurança do Windows', '[4] Abrir Seguridad de Windows')
        ,@('exact', '[5] Verificar status novamente', '[5] Comprobar el estado de nuevo')
        ,@('exact', 'Drivers assinados encontrados', 'Controladores firmados encontrados')
        ,@('exact', 'Verificação rápida concluída.', 'Análisis rápido completado.')
        ,@('exact', '[5] Abrir Serviços do Windows', '[5] Abrir Servicios de Windows')
        ,@('exact', 'Aplicativos de inicialização', 'Aplicaciones de inicio')
        ,@('exact', 'Lista de programas e versões', 'Lista de programas y versiones')
        ,@('exact', 'inventário gerado localmente', 'inventario generado localmente')
        ,@('exact', 'Nenhum item foi encontrado.', 'No se encontró ningún elemento.')
        ,@('exact', 'Última verificação completa', 'Último análisis completo')
        ,@('exact', 'Assinaturas atualizadas em', 'Firmas actualizadas el')
        ,@('exact', 'INICIALIZAÇÃO E DESEMPENHO', 'INICIO Y RENDIMIENTO')
        ,@('exact', 'Não foi possível confirmar', 'No se pudo confirmar')
        ,@('exact', 'Plano Equilibrado ativado.', 'Plan Equilibrado activado.')
        ,@('exact', '[6] Atualizar informações', '[6] Actualizar información')
        ,@('exact', 'Última verificação rápida', 'Último análisis rápido')
        ,@('exact', 'Configurações de backup', 'Configuración de copia de seguridad')
        ,@('exact', 'Proteção comportamental', 'Protección de comportamiento')
        ,@('exact', 'Relatório do inventário', 'Informe del inventario')
        ,@('exact', '[4] Backup e inventário', '[4] Copia de seguridad e inventario')
        ,@('exact', 'Administradores locais', 'Administradores locales')
        ,@('exact', 'Escolha uma ferramenta', 'Elige una herramienta')
        ,@('exact', 'Itens de inicialização', 'Elementos de inicio')
        ,@('exact', 'O que você quer fazer?', '¿Qué quieres hacer?')
        ,@('exact', 'Proteção em tempo real', 'Protección en tiempo real')
        ,@('exact', 'Restauração do Sistema', 'Restaurar sistema')
        ,@('exact', 'Antivírus e proteções', 'Antivirus y protecciones')
        ,@('exact', 'Antivírus registrados', 'Antivirus registrados')
        ,@('exact', 'Atualizações e contas', 'Actualizaciones y cuentas')
        ,@('exact', 'Configurações de rede', 'Configuración de red')
        ,@('exact', 'Dispositivos com erro', 'Dispositivos con error')
        ,@('exact', 'Pontos de restauração', 'Puntos de restauración')
        ,@('exact', '[6] Atualizar análise', '[6] Actualizar análisis')
        ,@('exact', 'Arquivos desta pasta', 'Archivos de esta carpeta')
        ,@('exact', 'Inicialização rápida', 'Inicio rápido')
        ,@('exact', 'Programas instalados', 'Programas instalados')
        ,@('exact', 'Restauração e espaço', 'Restauración y espacio')
        ,@('exact', 'Segurança do Windows', 'Seguridad de Windows')
        ,@('exact', '[1] Limpar cache DNS', '[1] Limpiar caché DNS')
        ,@('exact', '[5] Testar novamente', '[5] Probar de nuevo')
        ,@('exact', 'Adaptadores de rede', 'Adaptadores de red')
        ,@('exact', 'BACKUP E INVENTÁRIO', 'COPIA DE SEGURIDAD E INVENTARIO')
        ,@('exact', 'Renovar o IP agora?', '¿Renovar la IP ahora?')
        ,@('exact', 'Serviços do Windows', 'Servicios de Windows')
        ,@('exact', '[1] Rede e Internet', '[1] Red e Internet')
        ,@('exact', 'Hardware e sistema', 'Hardware y sistema')
        ,@('exact', 'FERRAMENTAS EXTRAS', 'HERRAMIENTAS EXTRA')
        ,@('exact', '[N] Não fazer nada', '[N] No hacer nada')
        ,@('exact', 'Inventário rápido', 'Inventario rápido')
        ,@('exact', 'Proteção na nuvem', 'Protección en la nube')
        ,@('exact', 'Testes de conexão', 'Pruebas de conexión')
        ,@('exact', '[0] Voltar / sair', '[0] Volver / salir')
        ,@('exact', 'Cache DNS limpo.', 'Caché DNS limpiada.')
        ,@('exact', 'Drivers listados', 'Controladores enumerados')
        ,@('exact', 'Gateway/roteador', 'Puerta de enlace/router')
        ,@('exact', 'Inventário do PC', 'Inventario del PC')
        ,@('exact', 'Pasta de drivers', 'Carpeta de controladores')
        ,@('exact', 'Plano de energia', 'Plan de energía')
        ,@('exact', 'Logo DevFeraBoy', 'Logotipo de DevFeraBoy')
        ,@('exact', 'Endereços e DNS', 'Direcciones y DNS')
        ,@('exact', 'Opção inválida.', 'Opción no válida.')
        ,@('exact', 'REDE E INTERNET', 'RED E INTERNET')
        ,@('exact', 'DataInstalacao', 'FechaInstalacion')
        ,@('exact', 'Defender ativo', 'Defender activo')
        ,@('exact', 'Leitura rápida', 'Lectura rápida')
        ,@('exact', 'Não encontrado', 'No encontrado')
        ,@('exact', 'Armazenamento', 'Almacenamiento')
        ,@('exact', 'Inicialização', 'Inicio')
        ,@('exact', '[2] Segurança', '[2] Seguridad')
        ,@('exact', 'Mais recente', 'Más reciente')
        ,@('exact', 'Processador', 'Procesador')
        ,@('exact', 'Dispositivo', 'Dispositivo')
        ,@('exact', 'CodigoErro', 'CodigoError')
        ,@('exact', 'Desativada', 'Desactivada')
        ,@('exact', 'Desativado', 'Desactivado')
        ,@('exact', 'Disponível', 'Disponible')
        ,@('exact', 'Fabricante', 'Fabricante')
        ,@('exact', 'Velocidade', 'Velocidad')
        ,@('exact', 'Versão 1.1.1', 'Versión 1.1.1')
        ,@('exact', 'Placa-mãe', 'Placa base')
        ,@('exact', 'Descrição', 'Descripción')
        ,@('exact', 'Programas', 'Programas')
        ,@('exact', 'REDEFINIR', 'RESTABLECER')
        ,@('exact', 'SEGURANÇA', 'SEGURIDAD')
        ,@('exact', 'TamanhoMB', 'TamanoMB')
        ,@('exact', 'Escolha:', 'Elige:')
        ,@('exact', 'Memória', 'Memoria')
        ,@('exact', 'Ativada', 'Activada')
        ,@('exact', 'Ativado', 'Activado')
        ,@('exact', 'Comando', 'Comando')
        ,@('exact', 'RENOVAR', 'RENOVAR')
        ,@('exact', 'Unidade', 'Unidad')
        ,@('exact', 'Usuario', 'Usuario')
        ,@('exact', 'Código', 'Código')
        ,@('exact', 'Estado', 'Estado')
        ,@('exact', 'Resumo', 'Resumen')
        ,@('exact', 'Versao', 'Version')
        ,@('exact', 'APAGAR', 'BORRAR')
        ,@('exact', 'Vídeo', 'Vídeo')
        ,@('exact', 'Canal', 'Canal')
        ,@('exact', 'Livre', 'Libre')
        ,@('exact', 'Local', 'Ubicacion')
        ,@('exact', 'Rádio', 'Radio')
        ,@('exact', 'Sinal', 'Señal')
        ,@('exact', 'Total', 'Total')
        ,@('exact', '[S/N]', '[S/N]')
        ,@('exact', 'Data', 'Fecha')
        ,@('exact', 'Nome', 'Nombre')
    )
    fr = @(
        ,@('exact', 'A permissão de administrador foi cancelada ou não pôde ser solicitada.', 'L''autorisation d''administrateur a été annulée ou n''a pas pu être demandée.')
        ,@('exact', 'ENTER para sair', 'Appuyez sur ENTRÉE pour quitter')
        ,@('regex', 'A redefinição retornou os códigos (\d+) e (\d+)\. Reinicie o PC e teste a conexão\.', 'La réinitialisation a renvoyé les codes $1 et $2. Redémarrez le PC et testez la connexion.')
        ,@('exact', 'Nenhum ponto novo foi criado porque já existe um ponto recente. Seguindo com o ponto existente.', 'Aucun nouveau point n’’a été créé car un point récent existe déjà. Poursuite avec le point existant.')
        ,@('exact', 'existente recente', 'existant récent')
        ,@('regex', 'AVISO: Um novo ponto de restauração do sistema não pode ser criado porque um já foi criado nos últimos (\d+) minutos\.', 'AVERTISSEMENT : un nouveau point de restauration système ne peut pas être créé car un point a déjà été créé au cours des $1 dernières minutes.')
        ,@('regex', '(.+) • guarde esta pasta antes de formatar, trocar peças ou reparar o Windows$', '$1 • conservez ce dossier avant de formater, remplacer des pièces ou réparer Windows')
        ,@('regex', 'Não foi possível concluir a verificação completa: (.+)$', 'Impossible de terminer l’’analyse complète : $1')
        ,@('regex', 'Serviços automáticos de terceiros em execução \((.+)\)$', 'Services automatiques tiers en cours d’’exécution ($1)')
        ,@('regex', 'BitLocker (.+?)\s+(.+?) • (.+?) • (.+)% criptografado$', 'BitLocker $1 $2 • $3 • $4 % chiffré')
        ,@('regex', 'Firewall (.+?)\s+Ativo: (.+?) • Entrada padrão: (.+)$', 'Pare-feu $1 Activé : $2 • Entrée par défaut : $3')
        ,@('regex', 'Não foi possível concluir a verificação rápida: (.+)$', 'Impossible de terminer l’’analyse rapide : $1')
        ,@('regex', 'O Windows retornou código (.+) ao limpar o DNS\.', 'Windows a renvoyé le code $1 lors du vidage du DNS.')
        ,@('regex', 'Presente: (.+?) • Pronto: (.+?) • Ativado: (.+)$', 'Présent : $1 • Prêt : $2 • Activé : $3')
        ,@('regex', 'Não foi possível atualizar as assinaturas: (.+)$', 'Impossible de mettre à jour les signatures : $1')
        ,@('regex', 'Não consegui criar a pasta do inventário: (.+)$', 'Je n’’ai pas pu créer le dossier d’’inventaire : $1')
        ,@('regex', 'Programas que iniciam com o Windows \((.+)\)$', 'Programmes qui démarrent avec Windows ($1)')
        ,@('regex', 'Espaço livre em (.+?)\s+([0-9][0-9.,]* GB)$', 'Espace libre sur $1 $2')
        ,@('regex', 'Não foi possível exportar os drivers: (.+)$', 'Impossible d’’exporter les pilotes : $1')
        ,@('regex', 'Não consegui abrir (.+) automaticamente\.', 'Je n’’ai pas pu ouvrir $1 automatiquement.')
        ,@('regex', 'Tarefas agendadas no boot/logon \((.+)\)$', 'Tâches planifiées au démarrage/à la connexion ($1)')
        ,@('regex', 'Drivers exportados: (.+) arquivos • (.+)$', 'Pilotes exportés : $1 fichiers • $2')
        ,@('regex', 'Windows Update\s+(.+?) • início (.+)$', 'Windows Update $1 • démarrage $2')
        ,@('regex', '(.+): nenhum endereço para testar\.', '$1 : aucune adresse à tester.')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4})', 'Généré le $1/$2/$3')
        ,@('regex', '(.+) não respondeu \((.+)\)\.', '$1 n’’a pas répondu ($2).')
        ,@('regex', '(.+) conta\(s\)/grupo\(s\)$', '$1 compte(s)/groupe(s)')
        ,@('regex', 'Inventário exportado: (.+)$', 'Inventaire exporté : $1')
        ,@('regex', 'Digite (.+) para confirmar', 'Saisissez $1 pour confirmer')
        ,@('regex', '(.+) respondeu \((.+)\)\.', '$1 a répondu ($2).')
        ,@('regex', 'Log desta sessão: (.+)$', 'Journal de cette session : $1')
        ,@('regex', '(\d+)d (\d+)h (\d+)min', '$1j $2h $3min')
        ,@('regex', 'Lista exportada: (.+)$', 'Liste exportée : $1')
        ,@('regex', '\.\.\. e mais (.+)\.$', '... et $1 de plus.')
        ,@('regex', '(.+) encontrado\(s\)$', '$1 trouvé(s)')
        ,@('regex', '\(código (.+)\)$', '(code $1)')
        ,@('regex', '\(driver (.+)\)$', '(pilote $1)')
        ,@('regex', '\(build (.+)\)$', '(build $1)')
        ,@('regex', '(.+) aberto\.$', 'Ouverture : $1.')
        ,@('regex', '(.+) \[S/N\]$', '$1 [O/N]')
        ,@('regex', 'Pasta: (.+)$', 'Dossier : $1')
        ,@('exact', 'Não foi possível criar agora. O Windows pode limitar a 1 ponto a cada 24 horas ou a proteção pode estar desligada.', 'Impossible de le créer pour le moment. Windows peut limiter les points de restauration à 1 toutes les 24 heures ou la protection peut être désactivée.')
        ,@('exact', 'Isso redefine Winsock e TCP/IP. VPN, proxy e ajustes manuais de rede podem precisar ser reconfigurados.', 'Cela réinitialise Winsock et TCP/IP. Le VPN, le proxy et les paramètres réseau manuels peuvent devoir être reconfigurés.')
        ,@('exact', 'O PC alcança o roteador, mas não a internet: verifique modem, provedor e reinicie os equipamentos.', 'Le PC atteint le routeur mais pas Internet : vérifiez le modem et le fournisseur, puis redémarrez les équipements.')
        ,@('exact', 'Não desative serviços sem saber a função deles; alguns são de antivírus, drivers e atualizadores.', 'Ne désactivez pas de services sans connaître leur fonction ; certains appartiennent à l’’antivirus, aux pilotes et aux programmes de mise à jour.')
        ,@('exact', 'Alto desempenho pode aumentar consumo e temperatura, principalmente em notebook. Continuar?', 'Les hautes performances peuvent augmenter la consommation et la température, surtout sur un ordinateur portable. Continuer ?')
        ,@('exact', 'A proteção em tempo real está desligada. Confirme se outro antivírus está realmente ativo.', 'La protection en temps réel est désactivée. Vérifiez qu’’un autre antivirus est réellement actif.')
        ,@('exact', 'Muitos itens de inicialização podem atrasar o boot. Desative apenas o que você reconhecer.', 'De nombreux éléments de démarrage peuvent ralentir le démarrage. Ne désactivez que ce que vous reconnaissez.')
        ,@('exact', 'O inventário completo exporta programas, inicialização, drivers e dispositivos com erro.', 'L’’inventaire complet exporte les programmes, le démarrage, les pilotes et les périphériques en erreur.')
        ,@('exact', 'DNS funciona, mas HTTPS falhou: pode haver proxy, VPN, firewall ou bloqueio temporário.', 'Le DNS fonctionne, mais HTTPS a échoué : il peut y avoir un proxy, un VPN, un pare-feu ou un blocage temporaire.')
        ,@('exact', 'Eu não desativo proteções. As verificações abaixo usam o próprio Microsoft Defender.', 'Je ne désactive pas les protections. Les analyses ci-dessous utilisent Microsoft Defender lui-même.')
        ,@('exact', 'O problema parece estar entre o PC e o roteador: cabo, Wi-Fi, adaptador ou roteador.', 'Le problème semble se situer entre le PC et le routeur : câble, Wi-Fi, carte réseau ou routeur.')
        ,@('exact', 'Os testes ficaram mistos. Reinicie o PC e teste novamente antes de redefinir a rede.', 'Les résultats sont mitigés. Redémarrez le PC et testez à nouveau avant de réinitialiser le réseau.')
        ,@('exact', 'Não detectei DHCP ativo. Renovar pode derrubar um IP fixo configurado manualmente.', 'Je n’’ai pas détecté de DHCP actif. Le renouvellement peut couper une adresse IP statique configurée manuellement.')
        ,@('exact', 'Há internet por IP, mas o DNS falhou. Limpar o cache DNS é um bom primeiro passo.', 'Internet fonctionne par adresse IP, mais le DNS a échoué. Vider le cache DNS est une bonne première étape.')
        ,@('exact', 'Há uma reinicialização pendente. Reinicie para concluir atualizações e reparos.', 'Un redémarrage est en attente. Redémarrez pour terminer les mises à jour et réparations.')
        ,@('exact', 'É necessário executar como administrador para criar um ponto de restauração.', 'Vous devez exécuter en tant qu’’administrateur pour créer un point de restauration.')
        ,@('exact', 'Sem administrador: algumas verificações e ações podem ficar indisponíveis.', 'Sans droits d’’administrateur, certaines vérifications et actions peuvent être indisponibles.')
        ,@('exact', 'Há vários administradores locais. Revise se todos ainda são necessários.', 'Il y a plusieurs administrateurs locaux. Vérifiez s’’ils sont tous encore nécessaires.')
        ,@('exact', 'Nenhum ponto de restauração foi encontrado ou a proteção está desligada.', 'Aucun point de restauration n’’a été trouvé ou la protection est désactivée.')
        ,@('exact', 'Iniciando verificação completa. Não feche a Central durante o processo.', 'Démarrage de l’’analyse complète. Ne fermez pas Central pendant le processus.')
        ,@('exact', 'A exportação pode ocupar vários GB, dependendo dos drivers instalados.', 'L’’exportation peut occuper plusieurs Go, selon les pilotes installés.')
        ,@('exact', 'Eu listo e exporto. Quem desativa é você, na tela oficial do Windows.', 'Je liste et j’’exporte. C’’est vous qui désactivez les éléments, dans l’’écran officiel de Windows.')
        ,@('exact', 'Iniciando verificação rápida. Não feche a Central durante o processo.', 'Démarrage de l’’analyse rapide. Ne fermez pas Central pendant le processus.')
        ,@('exact', '[A] Apagar definitivamente (digite A e depois APAGAR para confirmar)', '[E] Effacer définitivement (saisissez E puis EFFACER pour confirmer)')
        ,@('exact', 'Pouco espaço livre pode atrapalhar atualizações, backup e reparos.', 'Un faible espace libre peut nuire aux mises à jour, sauvegardes et réparations.')
        ,@('exact', 'Há vários itens de inicialização. Vale revisar os desnecessários.', 'Il y a plusieurs éléments de démarrage. Il vaut la peine de vérifier ceux qui sont inutiles.')
        ,@('exact', 'Primeiro eu testo. As correções abaixo só rodam se você escolher.', 'Je teste d’’abord. Les corrections ci-dessous ne s’’exécutent que si vous les choisissez.')
        ,@('exact', 'Use antes de reparar, formatar, trocar SSD ou mexer em drivers.', 'À utiliser avant de réparer, formater, remplacer un SSD ou modifier les pilotes.')
        ,@('exact', '[3] Redefinir pilha de rede (avançado; pede reinicialização)', '[3] Réinitialiser la pile réseau (avancé ; redémarrage requis)')
        ,@('exact', '[3] Verificação completa do Defender (pode demorar bastante)', '[3] Analyse complète Defender (peut prendre longtemps)')
        ,@('exact', '[2] Renovar endereço IP (a conexão cai por alguns segundos)', '[2] Renouveler l’’adresse IP (la connexion tombe pendant quelques secondes)')
        ,@('exact', 'Execute como administrador para redefinir a pilha de rede.', 'Exécutez en tant qu’’administrateur pour réinitialiser la pile réseau.')
        ,@('exact', '"Nome","Versao","Fabricante","DataInstalacao","TamanhoMB"', '"Nom","Version","Fabricant","DateInstallation","TailleMo"')
        ,@('exact', 'A verificação completa pode levar muito tempo. Continuar?', 'L’’analyse complète peut prendre longtemps. Continuer ?')
        ,@('exact', 'Coletando programas, inicialização, drivers e hardware...', 'Collecte des programmes, du démarrage, des pilotes et du matériel...')
        ,@('exact', 'Exportar os drivers instalados para a pasta Documentos\DevFeraBoy\Central-do-Pc?', 'Exporter les pilotes installés dans le dossier Documents\DevFeraBoy\Central-do-Pc ?')
        ,@('exact', 'Nenhum antivírus foi localizado no Centro de Segurança.', 'Aucun antivirus n’’a été trouvé dans le Centre de sécurité.')
        ,@('exact', 'Pilha de rede redefinida. Reinicie o PC para concluir.', 'Pile réseau réinitialisée. Redémarrez le PC pour terminer.')
        ,@('exact', 'Exportando drivers. Isso pode levar alguns minutos...', 'Exportation des pilotes. Cela peut prendre quelques minutes...')
        ,@('exact', 'Rede local, internet, DNS e HTTPS estão respondendo.', 'Le réseau local, Internet, le DNS et HTTPS répondent.')
        ,@('exact', '[Q] Mover para QUARENTENA (reversível, recomendado)', '[Q] Déplacer en QUARANTAINE (réversible, recommandé)')
        ,@('exact', 'Digite APAGAR para confirmar a exclusão definitiva', 'Saisissez EFFACER pour confirmer la suppression définitive')
        ,@('exact', 'Execute como administrador para exportar drivers.', 'Exécutez en tant qu’’administrateur pour exporter les pilotes.')
        ,@('exact', '[1] Abrir aplicativos de inicialização do Windows', '[1] Ouvrir les applications de démarrage Windows')
        ,@('exact', '"Dispositivo","Fabricante","Versao","Data","Inf"', '"Peripherique","Fabricant","Version","Date","Inf"')
        ,@('exact', 'Não consegui ler o status do Microsoft Defender.', 'Je n’’ai pas pu lire l’’état de Microsoft Defender.')
        ,@('exact', 'Não foi possível ativar o plano Alto desempenho.', 'Impossible d’’activer le mode Hautes performances.')
        ,@('exact', 'Assinaturas atualizadas ou já estavam atuais.', 'Les signatures ont été mises à jour ou étaient déjà à jour.')
        ,@('exact', 'DNS não conseguiu resolver www.microsoft.com.', 'Le DNS n’’a pas pu résoudre www.microsoft.com.')
        ,@('exact', 'Nenhum adaptador foi encontrado pelo Windows.', 'Windows n’’a trouvé aucune carte réseau.')
        ,@('exact', 'Nenhuma configuração IP ativa foi encontrada.', 'Aucune configuration IP active n’’a été trouvée.')
        ,@('exact', 'Não foi possível ativar o plano Equilibrado.', 'Impossible d’’activer le mode Équilibré.')
        ,@('exact', '[4] Abrir configurações de backup do Windows', '[4] Ouvrir les paramètres de sauvegarde Windows')
        ,@('exact', 'Nenhum dispositivo com erro foi encontrado.', 'Aucun périphérique en erreur n’’a été trouvé.')
        ,@('exact', 'Renovação solicitada. Vou testar novamente.', 'Renouvellement demandé. Je vais tester à nouveau.')
        ,@('exact', '[4] Ativar plano de energia Alto desempenho', '[4] Activer le mode d’’alimentation Hautes performances')
        ,@('exact', 'Indisponível ou não foi possível confirmar', 'Indisponible ou impossible à confirmer')
        ,@('exact', '[2] Exportar lista de inicialização em CSV', '[2] Exporter la liste de démarrage en CSV')
        ,@('exact', '[3] Ativar plano de energia Equilibrado', '[3] Activer le mode d’’alimentation Équilibré')
        ,@('exact', 'Liberando e renovando o endereço IP...', 'Libération et renouvellement de l’’adresse IP...')
        ,@('exact', '[1] Atualizar assinaturas do Defender', '[1] Mettre à jour les signatures Defender')
        ,@('exact', 'Criar um ponto de restauração antes?', 'Créer d’’abord un point de restauration ?')
        ,@('exact', 'Firewall, UAC e inicialização segura', 'Pare-feu, UAC et démarrage sécurisé')
        ,@('exact', 'Processos usando mais memória agora', 'Processus utilisant le plus de mémoire actuellement')
        ,@('exact', 'Programas que iniciam com o Windows', 'Programmes qui démarrent avec Windows')
        ,@('exact', '"Nome","Local","Comando","Usuario"', '"Nom","Emplacement","Commande","Utilisateur"')
        ,@('exact', '[2] Verificação rápida do Defender', '[2] Analyse rapide Defender')
        ,@('exact', 'Conexão HTTPS de teste funcionou.', 'La connexion HTTPS de test a fonctionné.')
        ,@('exact', 'Inventário do PC — Central do Pc', 'Inventaire du PC — Central do Pc')
        ,@('exact', '[2] Exportar inventário completo', '[2] Exporter l’’inventaire complet')
        ,@('exact', '[5] Abrir Restauração do Sistema', '[5] Ouvrir la Restauration du système')
        ,@('exact', '"Dispositivo","CodigoErro","ID"', '"Peripherique","CodeErreur","ID"')
        ,@('exact', 'DNS resolveu www.microsoft.com.', 'Le DNS a résolu www.microsoft.com.')
        ,@('exact', 'Dispositivos com código de erro', 'Périphériques avec un code d’’erreur')
        ,@('exact', 'Verificação completa concluída.', 'Analyse complète terminée.')
        ,@('exact', '[3] Exportar drivers instalados', '[3] Exporter les pilotes installés')
        ,@('exact', '[4] Abrir configurações de rede', '[4] Ouvrir les paramètres réseau')
        ,@('exact', 'Conexão HTTPS de teste falhou.', 'La connexion HTTPS de test a échoué.')
        ,@('exact', 'Plano Alto desempenho ativado.', 'Mode Hautes performances activé.')
        ,@('exact', '[1] Criar ponto de restauração', '[1] Créer un point de restauration')
        ,@('exact', '[3] Inicialização e desempenho', '[3] Démarrage et performances')
        ,@('exact', '[4] Abrir Segurança do Windows', '[4] Ouvrir Sécurité Windows')
        ,@('exact', '[5] Verificar status novamente', '[5] Vérifier à nouveau l’’état')
        ,@('exact', 'Drivers assinados encontrados', 'Pilotes signés trouvés')
        ,@('exact', 'Verificação rápida concluída.', 'Analyse rapide terminée.')
        ,@('exact', '[5] Abrir Serviços do Windows', '[5] Ouvrir les Services Windows')
        ,@('exact', 'Aplicativos de inicialização', 'Applications de démarrage')
        ,@('exact', 'Lista de programas e versões', 'Liste des programmes et versions')
        ,@('exact', 'inventário gerado localmente', 'inventaire généré localement')
        ,@('exact', 'Nenhum item foi encontrado.', 'Aucun élément n’’a été trouvé.')
        ,@('exact', 'Última verificação completa', 'Dernière analyse complète')
        ,@('exact', 'Assinaturas atualizadas em', 'Signatures mises à jour le')
        ,@('exact', 'INICIALIZAÇÃO E DESEMPENHO', 'DÉMARRAGE ET PERFORMANCES')
        ,@('exact', 'Não foi possível confirmar', 'Impossible à confirmer')
        ,@('exact', 'Plano Equilibrado ativado.', 'Mode Équilibré activé.')
        ,@('exact', '[6] Atualizar informações', '[6] Actualiser les informations')
        ,@('exact', 'Última verificação rápida', 'Dernière analyse rapide')
        ,@('exact', 'Configurações de backup', 'Paramètres de sauvegarde')
        ,@('exact', 'Proteção comportamental', 'Protection comportementale')
        ,@('exact', 'Relatório do inventário', 'Rapport d’’inventaire')
        ,@('exact', '[4] Backup e inventário', '[4] Sauvegarde et inventaire')
        ,@('exact', 'Administradores locais', 'Administrateurs locaux')
        ,@('exact', 'Escolha uma ferramenta', 'Choisissez un outil')
        ,@('exact', 'Itens de inicialização', 'Éléments de démarrage')
        ,@('exact', 'O que você quer fazer?', 'Que voulez-vous faire ?')
        ,@('exact', 'Proteção em tempo real', 'Protection en temps réel')
        ,@('exact', 'Restauração do Sistema', 'Restauration du système')
        ,@('exact', 'Antivírus e proteções', 'Antivirus et protections')
        ,@('exact', 'Antivírus registrados', 'Antivirus enregistrés')
        ,@('exact', 'Atualizações e contas', 'Mises à jour et comptes')
        ,@('exact', 'Configurações de rede', 'Paramètres réseau')
        ,@('exact', 'Dispositivos com erro', 'Périphériques en erreur')
        ,@('exact', 'Pontos de restauração', 'Points de restauration')
        ,@('exact', '[6] Atualizar análise', '[6] Actualiser l’’analyse')
        ,@('exact', 'Arquivos desta pasta', 'Fichiers de ce dossier')
        ,@('exact', 'Inicialização rápida', 'Démarrage rapide')
        ,@('exact', 'Programas instalados', 'Programmes installés')
        ,@('exact', 'Restauração e espaço', 'Restauration et espace')
        ,@('exact', 'Segurança do Windows', 'Sécurité Windows')
        ,@('exact', '[1] Limpar cache DNS', '[1] Vider le cache DNS')
        ,@('exact', '[5] Testar novamente', '[5] Tester à nouveau')
        ,@('exact', 'Adaptadores de rede', 'Cartes réseau')
        ,@('exact', 'BACKUP E INVENTÁRIO', 'SAUVEGARDE ET INVENTAIRE')
        ,@('exact', 'Renovar o IP agora?', 'Renouveler l’’adresse IP maintenant ?')
        ,@('exact', 'Serviços do Windows', 'Services Windows')
        ,@('exact', '[1] Rede e Internet', '[1] Réseau et Internet')
        ,@('exact', 'Hardware e sistema', 'Matériel et système')
        ,@('exact', 'FERRAMENTAS EXTRAS', 'OUTILS SUPPLÉMENTAIRES')
        ,@('exact', '[N] Não fazer nada', '[N] Ne rien faire')
        ,@('exact', 'Inventário rápido', 'Inventaire rapide')
        ,@('exact', 'Proteção na nuvem', 'Protection cloud')
        ,@('exact', 'Testes de conexão', 'Tests de connexion')
        ,@('exact', '[0] Voltar / sair', '[0] Retour / quitter')
        ,@('exact', 'Cache DNS limpo.', 'Cache DNS vidé.')
        ,@('exact', 'Drivers listados', 'Pilotes répertoriés')
        ,@('exact', 'Gateway/roteador', 'Passerelle/routeur')
        ,@('exact', 'Inventário do PC', 'Inventaire du PC')
        ,@('exact', 'Pasta de drivers', 'Dossier des pilotes')
        ,@('exact', 'Plano de energia', 'Mode d’’alimentation')
        ,@('exact', 'Logo DevFeraBoy', 'Logo DevFeraBoy')
        ,@('exact', 'Endereços e DNS', 'Adresses et DNS')
        ,@('exact', 'Opção inválida.', 'Option invalide.')
        ,@('exact', 'REDE E INTERNET', 'RÉSEAU ET INTERNET')
        ,@('exact', 'DataInstalacao', 'DateInstallation')
        ,@('exact', 'Defender ativo', 'Defender actif')
        ,@('exact', 'Leitura rápida', 'Résumé rapide')
        ,@('exact', 'Não encontrado', 'Introuvable')
        ,@('exact', 'Armazenamento', 'Stockage')
        ,@('exact', 'Inicialização', 'Démarrage')
        ,@('exact', '[2] Segurança', '[2] Sécurité')
        ,@('exact', 'Mais recente', 'Le plus récent')
        ,@('exact', 'Processador', 'Processeur')
        ,@('exact', 'Dispositivo', 'Périphérique')
        ,@('exact', 'CodigoErro', 'CodeErreur')
        ,@('exact', 'Desativada', 'Désactivé')
        ,@('exact', 'Desativado', 'Désactivé')
        ,@('exact', 'Disponível', 'Disponible')
        ,@('exact', 'Fabricante', 'Fabricant')
        ,@('exact', 'Velocidade', 'Vitesse')
        ,@('exact', 'Versão 1.1.1', 'Version 1.1.1')
        ,@('exact', 'Placa-mãe', 'Carte mère')
        ,@('exact', 'Descrição', 'Description')
        ,@('exact', 'Programas', 'Programmes')
        ,@('exact', 'REDEFINIR', 'RÉINITIALISER')
        ,@('exact', 'SEGURANÇA', 'SÉCURITÉ')
        ,@('exact', 'TamanhoMB', 'TailleMo')
        ,@('exact', 'Escolha:', 'Choisissez :')
        ,@('exact', 'Memória', 'Mémoire')
        ,@('exact', 'Ativada', 'Activé')
        ,@('exact', 'Ativado', 'Activé')
        ,@('exact', 'Comando', 'Commande')
        ,@('exact', 'RENOVAR', 'RENOUVELER')
        ,@('exact', 'Unidade', 'Lecteur')
        ,@('exact', 'Usuario', 'Utilisateur')
        ,@('exact', 'Código', 'Code')
        ,@('exact', 'Estado', 'État')
        ,@('exact', 'Resumo', 'Résumé')
        ,@('exact', 'Versao', 'Version')
        ,@('exact', 'APAGAR', 'EFFACER')
        ,@('exact', 'Vídeo', 'Vidéo')
        ,@('exact', 'Canal', 'Canal')
        ,@('exact', 'Livre', 'Libre')
        ,@('exact', 'Local', 'Emplacement')
        ,@('exact', 'Rádio', 'Radio')
        ,@('exact', 'Sinal', 'Signal')
        ,@('exact', 'Total', 'Total')
        ,@('exact', '[S/N]', '[O/N]')
        ,@('exact', 'Data', 'Date')
        ,@('exact', 'Nome', 'Nom')
    )
}

function ConvertTo-CentralText($text) {
    if ($null -eq $text) { return $text }
    $result = [string]$text
    Update-CentralLanguage
    if ($script:CentralLang -eq 'pt' -or $result.Length -eq 0) { return $result }
    if ($script:CentralTranslationCache.ContainsKey($result)) { return $script:CentralTranslationCache[$result] }

    $protected = New-Object System.Collections.ArrayList
    $protect = {
        param($match)
        $token = "__CENTRAL_PROTECTED_$($protected.Count)__"
        [void]$protected.Add($match.Value)
        return $token
    }
    # Não traduzir CSS nem imagens embutidas em relatórios HTML.
    $result = [regex]::Replace($result, '(?is)<style\b[^>]*>.*?</style>', $protect)
    $result = [regex]::Replace($result, 'data:image/[^;]+;base64,[A-Za-z0-9+/=]+', $protect)
    # Não traduzir caminhos, chaves do Registro, URLs nem identificadores técnicos.
    $result = [regex]::Replace($result, '(?i)\b(?:HKLM|HKCU|HKCR|HKU|HKCC)\\[^\s''"]+', $protect)
    $result = [regex]::Replace($result, '(?i)\b[A-Z]:\\[^\s''"]+', $protect)
    $result = [regex]::Replace($result, 'https?://[^\s''"]+', $protect)
    $result = [regex]::Replace($result, '''[^''\r\n]*\\[^''\r\n]*''', $protect)
    $result = [regex]::Replace($result, '"[^"\r\n]*\\[^"\r\n]*"', $protect)
    $result = [regex]::Replace($result, '\b[A-Za-z0-9_.-]+(?:\\[A-Za-z0-9_.-]+)+', $protect)
    $result = [regex]::Replace($result, '\b[A-Za-z]+(?:[A-Z][a-z]+){2,}\b', $protect)

    foreach ($entry in $script:CentralTranslations[$script:CentralLang]) {
        $type = $entry[0]
        $source = $entry[1]
        $translation = $entry[2]
        if ($type -eq 'regex') {
            $pattern = $source
            if ($pattern.StartsWith('^')) { $pattern = $pattern.Substring(1) }
            if ($pattern.EndsWith('$') -and -not $pattern.EndsWith('\$')) { $pattern = $pattern.Substring(0, $pattern.Length - 1) }
            try {
                $result = [regex]::Replace($result, $pattern, $translation, [System.Text.RegularExpressions.RegexOptions]::Multiline)
            } catch {}
        } elseif ($result.Contains($source)) {
            $result = $result.Replace($source, $translation)
        }
    }

    $result = $result.Replace('lang="pt-BR"', ('lang="{0}"' -f $script:CentralCulture))
    $result = $result.Replace("lang='pt-BR'", ("lang='{0}'" -f $script:CentralCulture))
    for ($i = 0; $i -lt $protected.Count; $i++) {
        $result = $result.Replace("__CENTRAL_PROTECTED_${i}__", [string]$protected[$i])
    }
    if ($result.Length -lt 20000) { $script:CentralTranslationCache[$text] = $result }
    return $result
}
function Convert-CentralCsvHeader($path) {
    if ($script:CentralLang -eq 'pt' -or -not (Test-Path -LiteralPath $path)) { return }
    try {
        $lines = [IO.File]::ReadAllLines($path, [Text.Encoding]::UTF8)
        if ($lines.Count -gt 0) {
            $lines[0] = ConvertTo-CentralText $lines[0]
            [IO.File]::WriteAllLines($path, $lines, (New-Object System.Text.UTF8Encoding($true)))
        }
    } catch {}
}
function Write-Host {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
        [object]$Object,
        [ConsoleColor]$ForegroundColor,
        [ConsoleColor]$BackgroundColor,
        [switch]$NoNewline,
        [object]$Separator
    )
    $params = @{}
    if ($PSBoundParameters.ContainsKey('ForegroundColor')) { $params.ForegroundColor = $ForegroundColor }
    if ($PSBoundParameters.ContainsKey('BackgroundColor')) { $params.BackgroundColor = $BackgroundColor }
    if ($NoNewline) { $params.NoNewline = $true }
    if ($PSBoundParameters.ContainsKey('Separator')) { $params.Separator = $Separator }
    $value = $Object
    if ($value -is [System.Collections.IList]) {
        $value = @($value | ForEach-Object { if ($_ -is [string]) { ConvertTo-CentralText $_ } else { $_ } })
        if ($value.Count -eq 1) { $value = $value[0] }
    } elseif ($value -is [string]) {
        $value = ConvertTo-CentralText $value
    }
    Microsoft.PowerShell.Utility\Write-Host $value @params
}

# CENTRAL_PC_I18N_END

# Elevacao pedida pelo inicializador .bat (-Elevar): relanca o proprio script como
# administrador, preservando os parametros. Sem -Elevar, roda como sempre rodou.
if ($Elevar) {
    $ehAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $ehAdmin) {
        function ConvertTo-ArgumentoSeguro($valor) {
            return '"' + ([string]$valor -replace '([`"$])', '`$1') + '"'
        }
        $partes = @('-NoProfile', '-NoExit', '-ExecutionPolicy', 'Bypass', '-File', (ConvertTo-ArgumentoSeguro $PSCommandPath))
        foreach ($nomeParam in $PSBoundParameters.Keys) {
            if ($nomeParam -eq 'Elevar') { continue }
            $valorParam = $PSBoundParameters[$nomeParam]
            if ($valorParam -is [switch]) {
                if ($valorParam.IsPresent) { $partes += "-$nomeParam" }
            } elseif ($valorParam -is [array]) {
                $partes += "-$nomeParam"
                $partes += (($valorParam | ForEach-Object { ConvertTo-ArgumentoSeguro $_ }) -join ',')
            } else {
                $partes += "-$nomeParam"
                $partes += (ConvertTo-ArgumentoSeguro $valorParam)
            }
        }
        try {
            Start-Process powershell.exe -Verb RunAs -ArgumentList ($partes -join ' ') -ErrorAction Stop
        } catch {
            Write-Host "  A permissão de administrador foi cancelada ou não pôde ser solicitada." -ForegroundColor Red
            Write-Host "  ENTER para sair" -ForegroundColor White
            Read-Host | Out-Null
        }
        return
    }
}

$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference    = 'SilentlyContinue'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$script:Stamp   = Get-Date -Format 'yyyyMMdd-HHmm'
# Pasta propria de saida: todos os arquivos gerados ficam juntos em
# Documentos\DevFeraBoy\Central-do-Pc (criada automaticamente).
$script:PastaSaida = [Environment]::GetFolderPath('MyDocuments')
if (-not $script:PastaSaida -and $env:USERPROFILE) { $script:PastaSaida = Join-Path $env:USERPROFILE 'Documents' }
if ($script:PastaSaida) {
    $script:PastaSaida = Join-Path $script:PastaSaida 'DevFeraBoy\Central-do-Pc'
    try { New-Item -ItemType Directory -Path $script:PastaSaida -Force | Out-Null } catch {}
}
if (-not $script:PastaSaida -or -not (Test-Path -LiteralPath $script:PastaSaida)) { $script:PastaSaida = $env:USERPROFILE }
$script:IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

# ------------------------------------------------------------ utilidades
function HE($s) { [System.Net.WebUtility]::HtmlEncode([string]$s) }

function Get-LogoDataUri {
    $candidatos = @()
    if ($env:CENTRAL_PC_ROOT) { $candidatos += (Join-Path $env:CENTRAL_PC_ROOT 'assets\devferaboy-logo.webp') }
    if ($PSScriptRoot) {
        $candidatos += (Join-Path $PSScriptRoot '..\assets\devferaboy-logo.webp')
        $candidatos += (Join-Path $PSScriptRoot 'assets\devferaboy-logo.webp')
    }
    foreach ($caminho in $candidatos) {
        if ($caminho -and (Test-Path -LiteralPath $caminho)) {
            try { return 'data:image/webp;base64,' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($caminho)) } catch {}
        }
    }
    return $null
}

function Mostrar-Cabecalho($titulo) {
    try { Clear-Host } catch {}
    $linhaTitulo = $titulo.PadLeft([int][math]::Floor((50 + $titulo.Length) / 2)).PadRight(50)
    Write-Host ""
    Write-Host "  ╔══════════════════════════════════════════════════╗" -ForegroundColor Red
    Write-Host "  ║                  Central do Pc                   ║" -ForegroundColor White
    Write-Host "  ║               DevFeraBoy < / >                   ║" -ForegroundColor Red
    Write-Host "  ║$linhaTitulo║" -ForegroundColor White
    Write-Host "  ╚══════════════════════════════════════════════════╝" -ForegroundColor Red
    if (-not $script:IsAdmin) {
        Write-Host "  ▲ Sem administrador: algumas verificações e ações podem ficar indisponíveis." -ForegroundColor Red
    }
}

function Titulo($t) { Write-Host ""; Write-Host "  ▌ $t" -ForegroundColor Red }
function Info($t)   { Write-Host "    $t" -ForegroundColor Gray }
function Bom($t)    { Write-Host "    ✔ $t" -ForegroundColor White }
function Aviso($t)  { Write-Host "    ▲ $t" -ForegroundColor Red }
function Falha($t)  { Write-Host "    ✖ $t" -ForegroundColor Red }
function Linha($k, $v, $cor = 'White') {
    Write-Host ("    {0,-30}" -f $k) -NoNewline -ForegroundColor DarkGray
    Write-Host $v -ForegroundColor $cor
}

function Ler-Resposta($prompt) {
    Write-Host "    $prompt" -ForegroundColor White
    if ($env:CENTRAL_PC_LANG_FILE) {
        if ($env:CENTRAL_PC_TOOL) { try { [Console]::Out.WriteLine('[[CENTRAL_PROMPT]]'); [Console]::Out.Flush() } catch {} }
    }
    $resposta = Read-Host
    if ($null -eq $resposta) { return '' }
    return [string]$resposta
}

function Perguntar($txt) {
    $r = Ler-Resposta "$txt [S/N]"
    return ($r.Trim().ToLower() -in @('s', 'sim', 'y', 'yes', 'sí', 'si', 'o', 'oui'))
}

function Confirmar-Texto($palavra, $descricao) {
    Aviso $descricao
    $r = Ler-Resposta "Digite $palavra para confirmar"
    $equivalentes = @{
        'RENOVAR'   = @('RENOVAR', 'RENEW', 'RENOUVELER')
        'REDEFINIR' = @('REDEFINIR', 'RESET', 'RESTABLECER', 'RÉINITIALISER', 'REINITIALISER')
    }
    $aceitas = if ($equivalentes.ContainsKey($palavra)) { $equivalentes[$palavra] } else { @($palavra) }
    return ($r.Trim().ToUpperInvariant() -in $aceitas)
}

function Format-Bytes($bytes) {
    if ($bytes -ge 1GB) { return ('{0:N2} GB' -f ($bytes / 1GB)) }
    if ($bytes -ge 1MB) { return ('{0:N1} MB' -f ($bytes / 1MB)) }
    if ($bytes -ge 1KB) { return ('{0:N0} KB' -f ($bytes / 1KB)) }
    return "$bytes B"
}

function Get-PendingReboot {
    return [bool](
        (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
        (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or
        (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\PostRebootReporting')
    )
}

function Criar-PontoRestauracao {
    if (-not $script:IsAdmin) {
        Aviso "É necessário executar como administrador para criar um ponto de restauração."
        return $false
    }
    try {
        Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction SilentlyContinue
        $antes = Get-ComputerRestorePoint -ErrorAction SilentlyContinue | Sort-Object SequenceNumber -Descending | Select-Object -First 1
        Checkpoint-Computer -Description "Central do Pc $script:Stamp" -RestorePointType MODIFY_SETTINGS -ErrorAction Stop -WarningAction SilentlyContinue
        $depois = Get-ComputerRestorePoint -ErrorAction SilentlyContinue | Sort-Object SequenceNumber -Descending | Select-Object -First 1
        if ($depois -and (-not $antes -or $depois.SequenceNumber -gt $antes.SequenceNumber)) {
            Bom "Ponto de restauração criado."
            return $true
        }
        Aviso "Nenhum ponto novo foi criado porque já existe um ponto recente. Seguindo com o ponto existente."
        return $false
    } catch {
        Aviso "Não foi possível criar agora. O Windows pode limitar a 1 ponto a cada 24 horas ou a proteção pode estar desligada."
        return $false
    }
}

function Abrir-Alvo($alvo, $descricao) {
    try {
        Start-Process $alvo -ErrorAction Stop
        Bom "$descricao aberto."
    } catch {
        Aviso "Não consegui abrir $descricao automaticamente."
    }
}

function Export-CsvSeguro($dados, $caminho, $cabecalho) {
    $lista = @($dados)
    if ($lista.Count -gt 0) {
        $lista | Export-Csv -LiteralPath $caminho -NoTypeInformation -Encoding UTF8
        Convert-CentralCsvHeader $caminho
    } else {
        Set-Content -LiteralPath $caminho -Value (ConvertTo-CentralText $cabecalho) -Encoding UTF8
    }
}

function Get-InstalledPrograms {
    $caminhos = @(
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    $programas = foreach ($caminho in $caminhos) {
        Get-ItemProperty -Path $caminho -ErrorAction SilentlyContinue |
            Where-Object { $_.DisplayName } |
            ForEach-Object {
                [pscustomobject]@{
                    Nome           = [string]$_.DisplayName
                    Versao         = [string]$_.DisplayVersion
                    Fabricante     = [string]$_.Publisher
                    DataInstalacao = [string]$_.InstallDate
                    TamanhoMB      = if ($_.EstimatedSize) { [math]::Round($_.EstimatedSize / 1024, 1) } else { $null }
                }
            }
    }
    return @($programas | Sort-Object Nome, Versao -Unique)
}

function Get-StartupItems {
    return @(Get-CimInstance Win32_StartupCommand -ErrorAction SilentlyContinue |
        Sort-Object Name |
        ForEach-Object {
            [pscustomobject]@{
                Nome    = [string]$_.Name
                Local   = [string]$_.Location
                Comando = [string]$_.Command
                Usuario = [string]$_.User
            }
        })
}

function Get-ProblemDevices {
    return @(Get-CimInstance Win32_PnPEntity -ErrorAction SilentlyContinue |
        Where-Object { $_.ConfigManagerErrorCode -ne 0 } |
        Sort-Object Name |
        ForEach-Object {
            [pscustomobject]@{
                Dispositivo = [string]$_.Name
                CodigoErro  = [int]$_.ConfigManagerErrorCode
                ID          = [string]$_.PNPDeviceID
            }
        })
}

function Get-DriverInventory {
    return @(Get-CimInstance Win32_PnPSignedDriver -ErrorAction SilentlyContinue |
        Where-Object { $_.DeviceName } |
        Sort-Object DeviceName |
        ForEach-Object {
            $data = ''
            if ($_.DriverDate) {
                try { $data = ([datetime]$_.DriverDate).ToString('dd/MM/yyyy') } catch { $data = [string]$_.DriverDate }
            }
            [pscustomobject]@{
                Dispositivo = [string]$_.DeviceName
                Fabricante  = [string]$_.Manufacturer
                Versao      = [string]$_.DriverVersion
                Data        = $data
                Inf         = [string]$_.InfName
            }
        })
}

# ------------------------------------------------------------ rede
function Test-PingAlvo($nome, $alvo) {
    if (-not $alvo) {
        Aviso "$nome`: nenhum endereço para testar."
        return $false
    }
    $endereco = ([string]$alvo -replace '%.*$', '')
    $ok = [bool](Test-Connection -ComputerName $endereco -Count 2 -Quiet -ErrorAction SilentlyContinue)
    if ($ok) { Bom "$nome respondeu ($endereco)." } else { Falha "$nome não respondeu ($endereco)." }
    return $ok
}

function Mostrar-Rede {
    Titulo "Adaptadores de rede"
    $adaptadores = @(Get-NetAdapter -ErrorAction SilentlyContinue | Sort-Object @{ Expression = { if ($_.Status -eq 'Up') { 0 } else { 1 } } }, Name)
    if ($adaptadores.Count -eq 0) {
        Aviso "Nenhum adaptador foi encontrado pelo Windows."
    } else {
        foreach ($a in $adaptadores) {
            $cor = if ($a.Status -eq 'Up') { 'White' } else { 'DarkGray' }
            Linha $a.Name "$($a.Status) • $($a.LinkSpeed) • $($a.InterfaceDescription)" $cor
        }
    }

    Titulo "Endereços e DNS"
    $gateway = $null
    $dns = @()
    $dhcpAtivo = $false
    $configs = @(Get-NetIPConfiguration -ErrorAction SilentlyContinue | Where-Object { $_.IPv4Address -or $_.IPv6Address })
    if ($configs.Count -eq 0) { Aviso "Nenhuma configuração IP ativa foi encontrada." }
    foreach ($config in $configs) {
        $ips = @($config.IPv4Address | ForEach-Object { $_.IPAddress }) -join ', '
        $gateways = @($config.IPv4DefaultGateway | ForEach-Object { $_.NextHop })
        $servidores = @($config.DNSServer | ForEach-Object { $_.ServerAddresses })
        if (-not $gateway -and $gateways.Count -gt 0) { $gateway = $gateways[0] }
        if ($servidores.Count -gt 0) { $dns += $servidores }
        $interface = Get-NetIPInterface -InterfaceAlias $config.InterfaceAlias -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($interface -and [string]$interface.Dhcp -eq 'Enabled') { $dhcpAtivo = $true }
        $detalhes = @()
        if ($ips) { $detalhes += "IP $ips" }
        if ($gateways.Count) { $detalhes += "Gateway $($gateways -join ', ')" }
        if ($servidores.Count) { $detalhes += "DNS $($servidores -join ', ')" }
        Linha $config.InterfaceAlias ($detalhes -join ' • ')
    }
    $dns = @($dns | Select-Object -Unique)

    $wifi = @(& netsh.exe wlan show interfaces 2>$null)
    if ($wifi.Count -gt 0) {
        $estado = $null; $sinal = $null; $radio = $null; $canal = $null
        foreach ($linhaWifi in $wifi) {
            if ($linhaWifi -match '^\s*(Estado|State)\s*:\s*(.+)$') { $estado = $Matches[2].Trim() }
            elseif ($linhaWifi -match '^\s*(Sinal|Signal)\s*:\s*(.+)$') { $sinal = $Matches[2].Trim() }
            elseif ($linhaWifi -match '^\s*(Tipo de rádio|Radio type)\s*:\s*(.+)$') { $radio = $Matches[2].Trim() }
            elseif ($linhaWifi -match '^\s*(Canal|Channel)\s*:\s*(.+)$') { $canal = $Matches[2].Trim() }
        }
        if ($estado -or $sinal) {
            Titulo "Wi-Fi"
            if ($estado) { Linha "Estado" $estado }
            if ($sinal) { Linha "Sinal" $sinal }
            if ($radio) { Linha "Rádio" $radio }
            if ($canal) { Linha "Canal" $canal }
        }
    }

    Titulo "Testes de conexão"
    $okGateway = Test-PingAlvo 'Gateway/roteador' $gateway
    $okInternet = Test-PingAlvo 'Internet (1.1.1.1)' '1.1.1.1'
    $okDns = $false
    try {
        $resolucao = Resolve-DnsName -Name 'www.microsoft.com' -Type A -DnsOnly -ErrorAction Stop | Select-Object -First 1
        if ($resolucao) { $okDns = $true; Bom "DNS resolveu www.microsoft.com." }
    } catch { Falha "DNS não conseguiu resolver www.microsoft.com." }

    $okHttps = [bool](Test-NetConnection -ComputerName 'www.microsoft.com' -Port 443 -InformationLevel Quiet -WarningAction SilentlyContinue)
    if ($okHttps) { Bom "Conexão HTTPS de teste funcionou." } else { Falha "Conexão HTTPS de teste falhou." }

    Titulo "Leitura rápida"
    if ($okGateway -and $okInternet -and $okDns -and $okHttps) {
        Bom "Rede local, internet, DNS e HTTPS estão respondendo."
    } elseif (-not $okGateway) {
        Aviso "O problema parece estar entre o PC e o roteador: cabo, Wi-Fi, adaptador ou roteador."
    } elseif ($okGateway -and -not $okInternet) {
        Aviso "O PC alcança o roteador, mas não a internet: verifique modem, provedor e reinicie os equipamentos."
    } elseif ($okInternet -and -not $okDns) {
        Aviso "Há internet por IP, mas o DNS falhou. Limpar o cache DNS é um bom primeiro passo."
    } elseif ($okDns -and -not $okHttps) {
        Aviso "DNS funciona, mas HTTPS falhou: pode haver proxy, VPN, firewall ou bloqueio temporário."
    } else {
        Aviso "Os testes ficaram mistos. Reinicie o PC e teste novamente antes de redefinir a rede."
    }

    return [pscustomobject]@{ Gateway = $gateway; Dns = $dns; DhcpAtivo = $dhcpAtivo }
}

function Fluxo-Rede {
    Mostrar-Cabecalho 'REDE E INTERNET'
    Info "Primeiro eu testo. As correções abaixo só rodam se você escolher."
    $rede = Mostrar-Rede
    $sair = $false
    while (-not $sair) {
        Titulo "O que você quer fazer?"
        Write-Host "    [1] Limpar cache DNS"
        Write-Host "    [2] Renovar endereço IP (a conexão cai por alguns segundos)"
        Write-Host "    [3] Redefinir pilha de rede (avançado; pede reinicialização)"
        Write-Host "    [4] Abrir configurações de rede"
        Write-Host "    [5] Testar novamente"
        Write-Host "    [0] Voltar / sair"
        $escolha = (Ler-Resposta "Escolha:").Trim()
        switch ($escolha) {
            '1' {
                & ipconfig.exe /flushdns | Out-Null
                if ($LASTEXITCODE -eq 0) { Bom "Cache DNS limpo." } else { Aviso "O Windows retornou código $LASTEXITCODE ao limpar o DNS." }
            }
            '2' {
                if (-not $rede.DhcpAtivo) {
                    if (-not (Confirmar-Texto 'RENOVAR' 'Não detectei DHCP ativo. Renovar pode derrubar um IP fixo configurado manualmente.')) { break }
                } elseif (-not (Perguntar 'Renovar o IP agora?')) { break }
                Info "Liberando e renovando o endereço IP..."
                & ipconfig.exe /release | Out-Null
                & ipconfig.exe /renew | Out-Null
                Bom "Renovação solicitada. Vou testar novamente."
                $rede = Mostrar-Rede
            }
            '3' {
                if (-not $script:IsAdmin) { Aviso "Execute como administrador para redefinir a pilha de rede."; break }
                if (Perguntar 'Criar um ponto de restauração antes?') { [void](Criar-PontoRestauracao) }
                if (-not (Confirmar-Texto 'REDEFINIR' 'Isso redefine Winsock e TCP/IP. VPN, proxy e ajustes manuais de rede podem precisar ser reconfigurados.')) { break }
                & netsh.exe winsock reset | Out-Null
                $codigoWinsock = [int]$LASTEXITCODE
                & netsh.exe int ip reset | Out-Null
                $codigoIp = [int]$LASTEXITCODE
                if ($codigoWinsock -eq 0 -and $codigoIp -eq 0) {
                    Bom "Pilha de rede redefinida. Reinicie o PC para concluir."
                } else {
                    Aviso "A redefinição retornou os códigos $codigoWinsock e $codigoIp. Reinicie o PC e teste a conexão."
                }
                if (Perguntar 'Reiniciar o PC agora?') { Restart-Computer -Force }
            }
            '4' { Abrir-Alvo 'ms-settings:network' 'Configurações de rede' }
            '5' { $rede = Mostrar-Rede }
            '0' { $sair = $true }
            default { Aviso "Opção inválida." }
        }
    }
}

# ------------------------------------------------------------ segurança
function Mostrar-Seguranca {
    Titulo "Antivírus e proteções"
    $av = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction SilentlyContinue |
        ForEach-Object { $_.displayName } | Select-Object -Unique)
    if ($av.Count -gt 0) { Linha "Antivírus registrados" ($av -join ', ') } else { Aviso "Nenhum antivírus foi localizado no Centro de Segurança." }

    $def = Get-MpComputerStatus -ErrorAction SilentlyContinue
    if ($def) {
        Linha "Defender ativo" ([string]$def.AntivirusEnabled)
        Linha "Proteção em tempo real" ([string]$def.RealTimeProtectionEnabled) $(if ($def.RealTimeProtectionEnabled) { 'White' } else { 'Red' })
        Linha "Proteção comportamental" ([string]$def.BehaviorMonitorEnabled)
        Linha "Proteção na nuvem" ([string]$def.IoavProtectionEnabled)
        if ($def.AntivirusSignatureLastUpdated) { Linha "Assinaturas atualizadas em" ('{0:dd/MM/yyyy HH:mm}' -f $def.AntivirusSignatureLastUpdated) }
        if ($def.QuickScanEndTime) { Linha "Última verificação rápida" ('{0:dd/MM/yyyy HH:mm}' -f $def.QuickScanEndTime) }
        if ($def.FullScanEndTime) { Linha "Última verificação completa" ('{0:dd/MM/yyyy HH:mm}' -f $def.FullScanEndTime) }
        if (-not $def.RealTimeProtectionEnabled -and $av.Count -le 1) {
            Aviso "A proteção em tempo real está desligada. Confirme se outro antivírus está realmente ativo."
        }
    } else {
        Aviso "Não consegui ler o status do Microsoft Defender."
    }

    Titulo "Firewall, UAC e inicialização segura"
    foreach ($perfil in @(Get-NetFirewallProfile -ErrorAction SilentlyContinue)) {
        Linha "Firewall $($perfil.Name)" "Ativo: $($perfil.Enabled) • Entrada padrão: $($perfil.DefaultInboundAction)" $(if ($perfil.Enabled) { 'White' } else { 'Red' })
    }
    $uac = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -ErrorAction SilentlyContinue).EnableLUA
    if ($null -ne $uac) { Linha "UAC" $(if ($uac -eq 1) { 'Ativado' } else { 'Desativado' }) $(if ($uac -eq 1) { 'White' } else { 'Red' }) }

    try {
        $secureBoot = Confirm-SecureBootUEFI -ErrorAction Stop
        Linha "Secure Boot" $(if ($secureBoot) { 'Ativado' } else { 'Desativado' }) $(if ($secureBoot) { 'White' } else { 'Red' })
    } catch { Linha "Secure Boot" 'Indisponível ou não foi possível confirmar' 'DarkGray' }

    $tpm = Get-Tpm -ErrorAction SilentlyContinue
    if ($tpm) { Linha "TPM" "Presente: $($tpm.TpmPresent) • Pronto: $($tpm.TpmReady) • Ativado: $($tpm.TpmActivated)" }

    $bitlocker = Get-BitLockerVolume -MountPoint $env:SystemDrive -ErrorAction SilentlyContinue
    if ($bitlocker) {
        Linha "BitLocker $($env:SystemDrive)" "$($bitlocker.ProtectionStatus) • $($bitlocker.VolumeStatus) • $($bitlocker.EncryptionPercentage)% criptografado"
    } else {
        Linha "BitLocker $($env:SystemDrive)" 'Não foi possível confirmar' 'DarkGray'
    }

    Titulo "Atualizações e contas"
    $wu = Get-Service -Name wuauserv -ErrorAction SilentlyContinue
    if ($wu) { Linha "Windows Update" "$($wu.Status) • início $($wu.StartType)" }
    if (Get-PendingReboot) { Aviso "Há uma reinicialização pendente. Reinicie para concluir atualizações e reparos." }
    else { Bom "Nenhuma reinicialização pendente foi detectada." }

    $admins = @()
    foreach ($grupo in @('Administradores', 'Administrators')) {
        $admins = @(Get-LocalGroupMember -Group $grupo -ErrorAction SilentlyContinue)
        if ($admins.Count -gt 0) { break }
    }
    if ($admins.Count -gt 0) {
        Linha "Administradores locais" "$($admins.Count) conta(s)/grupo(s)"
        if ($admins.Count -gt 3) { Aviso "Há vários administradores locais. Revise se todos ainda são necessários." }
    }
}

function Fluxo-Seguranca {
    Mostrar-Cabecalho 'SEGURANÇA'
    Info "Eu não desativo proteções. As verificações abaixo usam o próprio Microsoft Defender."
    Mostrar-Seguranca
    $sair = $false
    while (-not $sair) {
        Titulo "O que você quer fazer?"
        Write-Host "    [1] Atualizar assinaturas do Defender"
        Write-Host "    [2] Verificação rápida do Defender"
        Write-Host "    [3] Verificação completa do Defender (pode demorar bastante)"
        Write-Host "    [4] Abrir Segurança do Windows"
        Write-Host "    [5] Verificar status novamente"
        Write-Host "    [0] Voltar / sair"
        $escolha = (Ler-Resposta "Escolha:").Trim()
        switch ($escolha) {
            '1' {
                try { Update-MpSignature -ErrorAction Stop; Bom "Assinaturas atualizadas ou já estavam atuais." }
                catch { Aviso "Não foi possível atualizar as assinaturas: $($_.Exception.Message)" }
            }
            '2' {
                Info "Iniciando verificação rápida. Não feche a Central durante o processo."
                try { Start-MpScan -ScanType QuickScan -ErrorAction Stop; Bom "Verificação rápida concluída."; Mostrar-Seguranca }
                catch { Aviso "Não foi possível concluir a verificação rápida: $($_.Exception.Message)" }
            }
            '3' {
                if (-not (Perguntar 'A verificação completa pode levar muito tempo. Continuar?')) { break }
                Info "Iniciando verificação completa. Não feche a Central durante o processo."
                try { Start-MpScan -ScanType FullScan -ErrorAction Stop; Bom "Verificação completa concluída."; Mostrar-Seguranca }
                catch { Aviso "Não foi possível concluir a verificação completa: $($_.Exception.Message)" }
            }
            '4' { Abrir-Alvo 'windowsdefender:' 'Segurança do Windows' }
            '5' { Mostrar-Seguranca }
            '0' { $sair = $true }
            default { Aviso "Opção inválida." }
        }
    }
}

# ------------------------------------------------------------ inicialização
function Mostrar-Inicio {
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    Titulo "Resumo"
    if ($os -and $os.LastBootUpTime) {
        $uptime = (Get-Date) - $os.LastBootUpTime
        Linha "Ligado há" ("{0}d {1}h {2}min" -f $uptime.Days, $uptime.Hours, $uptime.Minutes)
    }
    $plano = ((& powercfg.exe /getactivescheme) -join ' ') -replace '.*\((.*)\).*', '$1'
    if ($plano) { Linha "Plano de energia" $plano }
    $fast = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -ErrorAction SilentlyContinue).HiberbootEnabled
    if ($null -ne $fast) { Linha "Inicialização rápida" $(if ($fast -eq 1) { 'Ativada' } else { 'Desativada' }) }

    $inicio = @(Get-StartupItems)
    Titulo "Programas que iniciam com o Windows ($($inicio.Count))"
    if ($inicio.Count -eq 0) { Info "Nenhum item foi encontrado." }
    foreach ($item in $inicio) {
        $comando = $item.Comando
        if ($comando.Length -gt 105) { $comando = $comando.Substring(0, 105) + '…' }
        Write-Host "    • $($item.Nome)" -ForegroundColor White
        Write-Host "      $comando" -ForegroundColor DarkGray
    }
    if ($inicio.Count -gt 18) { Aviso "Muitos itens de inicialização podem atrasar o boot. Desative apenas o que você reconhecer." }
    elseif ($inicio.Count -gt 10) { Aviso "Há vários itens de inicialização. Vale revisar os desnecessários." }

    $servicos = @(Get-CimInstance Win32_Service -ErrorAction SilentlyContinue |
        Where-Object { $_.StartMode -eq 'Auto' -and $_.State -eq 'Running' -and $_.PathName -and $_.PathName -notmatch '\\Windows\\(System32|SysWOW64|servicing)\\' } |
        Sort-Object DisplayName)
    Titulo "Serviços automáticos de terceiros em execução ($($servicos.Count))"
    foreach ($servico in ($servicos | Select-Object -First 20)) {
        Write-Host "    • $($servico.DisplayName) ($($servico.Name))" -ForegroundColor Gray
    }
    if ($servicos.Count -gt 20) { Info "... e mais $($servicos.Count - 20)." }
    Info "Não desative serviços sem saber a função deles; alguns são de antivírus, drivers e atualizadores."

    $tarefas = @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object {
        $_.State -ne 'Disabled' -and $_.TaskPath -notlike '\Microsoft\*' -and
        @($_.Triggers | Where-Object { $_.CimClass.CimClassName -match 'MSFT_Task(Logon|Boot)Trigger' }).Count -gt 0
    })
    Titulo "Tarefas agendadas no boot/logon ($($tarefas.Count))"
    foreach ($tarefa in ($tarefas | Select-Object -First 15)) {
        Write-Host "    • $($tarefa.TaskPath)$($tarefa.TaskName)" -ForegroundColor Gray
    }

    Titulo "Processos usando mais memória agora"
    foreach ($processo in @(Get-Process -ErrorAction SilentlyContinue | Sort-Object WorkingSet64 -Descending | Select-Object -First 8)) {
        Linha $processo.ProcessName ("{0:N0} MB • PID {1}" -f ($processo.WorkingSet64 / 1MB), $processo.Id)
    }

    return $inicio
}

function Fluxo-Inicio {
    Mostrar-Cabecalho 'INICIALIZAÇÃO E DESEMPENHO'
    Info "Eu listo e exporto. Quem desativa é você, na tela oficial do Windows."
    $inicio = @(Mostrar-Inicio)
    $sair = $false
    while (-not $sair) {
        Titulo "O que você quer fazer?"
        Write-Host "    [1] Abrir aplicativos de inicialização do Windows"
        Write-Host "    [2] Exportar lista de inicialização em CSV"
        Write-Host "    [3] Ativar plano de energia Equilibrado"
        Write-Host "    [4] Ativar plano de energia Alto desempenho"
        Write-Host "    [5] Abrir Serviços do Windows"
        Write-Host "    [6] Atualizar análise"
        Write-Host "    [0] Voltar / sair"
        $escolha = (Ler-Resposta "Escolha:").Trim()
        switch ($escolha) {
            '1' { Abrir-Alvo 'ms-settings:startupapps' 'Aplicativos de inicialização' }
            '2' {
                $arquivo = Join-Path $script:PastaSaida "Central-do-Pc-Inicializacao-$script:Stamp.csv"
                Export-CsvSeguro $inicio $arquivo '"Nome","Local","Comando","Usuario"'
                Bom "Lista exportada: $arquivo"
            }
            '3' {
                & powercfg.exe /setactive SCHEME_BALANCED | Out-Null
                if ($LASTEXITCODE -eq 0) { Bom "Plano Equilibrado ativado." } else { Aviso "Não foi possível ativar o plano Equilibrado." }
            }
            '4' {
                if (-not (Perguntar 'Alto desempenho pode aumentar consumo e temperatura, principalmente em notebook. Continuar?')) { break }
                & powercfg.exe /setactive SCHEME_MIN | Out-Null
                if ($LASTEXITCODE -eq 0) { Bom "Plano Alto desempenho ativado." } else { Aviso "Não foi possível ativar o plano Alto desempenho." }
            }
            '5' { Abrir-Alvo 'services.msc' 'Serviços do Windows' }
            '6' { $inicio = @(Mostrar-Inicio) }
            '0' { $sair = $true }
            default { Aviso "Opção inválida." }
        }
    }
}

# ------------------------------------------------------------ backup e inventário
function Mostrar-Backup {
    Titulo "Restauração e espaço"
    $pontos = @(Get-ComputerRestorePoint -ErrorAction SilentlyContinue | Sort-Object SequenceNumber -Descending)
    if ($pontos.Count -gt 0) {
        $ultimo = $pontos[0]
        $data = [string]$ultimo.CreationTime
        try { $data = [Management.ManagementDateTimeConverter]::ToDateTime($ultimo.CreationTime).ToString('dd/MM/yyyy HH:mm') } catch {}
        Linha "Pontos de restauração" "$($pontos.Count) encontrado(s)"
        Linha "Mais recente" "$($ultimo.Description) • $data"
    } else {
        Aviso "Nenhum ponto de restauração foi encontrado ou a proteção está desligada."
    }

    $drive = Get-PSDrive -Name $env:SystemDrive.TrimEnd(':') -ErrorAction SilentlyContinue
    if ($drive) {
        Linha "Espaço livre em $env:SystemDrive" ("{0:N1} GB" -f ($drive.Free / 1GB))
        if ($drive.Free -lt 15GB) { Aviso "Pouco espaço livre pode atrapalhar atualizações, backup e reparos." }
    }

    Titulo "Inventário rápido"
    $programas = @(Get-InstalledPrograms)
    $inicio = @(Get-StartupItems)
    $problemas = @(Get-ProblemDevices)
    Linha "Programas instalados" $programas.Count
    Linha "Itens de inicialização" $inicio.Count
    Linha "Dispositivos com erro" $problemas.Count $(if ($problemas.Count -gt 0) { 'Red' } else { 'White' })
    foreach ($problema in ($problemas | Select-Object -First 10)) {
        Write-Host "    ▲ $($problema.Dispositivo) (código $($problema.CodigoErro))" -ForegroundColor Red
    }
    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    Linha "Winget" $(if ($winget) { 'Disponível' } else { 'Não encontrado' })
    Info "O inventário completo exporta programas, inicialização, drivers e dispositivos com erro."
}

function Exportar-Inventario {
    $pasta = Join-Path $script:PastaSaida "Central-do-Pc-Inventario-$script:Stamp"
    try { New-Item -ItemType Directory -Path $pasta -Force -ErrorAction Stop | Out-Null }
    catch { Falha "Não consegui criar a pasta do inventário: $($_.Exception.Message)"; return }

    Info "Coletando programas, inicialização, drivers e hardware..."
    $programas = @(Get-InstalledPrograms)
    $inicio = @(Get-StartupItems)
    $drivers = @(Get-DriverInventory)
    $problemas = @(Get-ProblemDevices)

    Export-CsvSeguro $programas (Join-Path $pasta 'programas-instalados.csv') '"Nome","Versao","Fabricante","DataInstalacao","TamanhoMB"'
    Export-CsvSeguro $inicio (Join-Path $pasta 'inicializacao.csv') '"Nome","Local","Comando","Usuario"'
    Export-CsvSeguro $drivers (Join-Path $pasta 'drivers.csv') '"Dispositivo","Fabricante","Versao","Data","Inf"'
    Export-CsvSeguro $problemas (Join-Path $pasta 'dispositivos-com-erro.csv') '"Dispositivo","CodigoErro","ID"'

    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
    $cpu = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
    $board = Get-CimInstance Win32_BaseBoard -ErrorAction SilentlyContinue
    $bios = Get-CimInstance Win32_BIOS -ErrorAction SilentlyContinue
    $gpus = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue)
    $discos = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue)
    $adaptadores = @(Get-NetAdapter -ErrorAction SilentlyContinue | Sort-Object Name)
    $ramGb = if ($os) { [math]::Round($os.TotalVisibleMemorySize / 1MB, 1) } else { 0 }

    $css = @'
:root{--bg:#050505;--card:#101010;--card2:#171717;--line:#2b2b2b;--txt:#fff;--mut:#bdbdbd;--acc:#e10600;--red2:#ff2b21}
*{box-sizing:border-box;margin:0}body{background:radial-gradient(1100px 560px at 10% -10%,rgba(225,6,0,.28),transparent 60%),var(--bg);color:var(--txt);font-family:'Segoe UI',system-ui,sans-serif;padding:40px 24px 80px;line-height:1.5}.wrap{max-width:1100px;margin:0 auto}
.brand{display:flex;align-items:center;gap:14px;margin-bottom:24px}.brand-logo{width:64px;height:64px;border-radius:50%;object-fit:cover;border:2px solid var(--acc);box-shadow:0 0 24px rgba(225,6,0,.38);background:#000}.brand-name{font-size:22px;font-weight:850}.brand-sub{color:var(--red2);font-size:12px;font-weight:850;letter-spacing:.16em;text-transform:uppercase}
h1{font-size:32px;letter-spacing:-.6px}.sub{color:var(--mut);margin-top:5px}h2{font-size:13px;letter-spacing:.14em;text-transform:uppercase;color:var(--mut);margin:34px 0 13px}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:14px}.card{background:linear-gradient(180deg,var(--card2),var(--card));border:1px solid var(--line);border-radius:16px;padding:20px}.k{color:var(--mut);font-size:12px;text-transform:uppercase;letter-spacing:.08em}.v{font-size:30px;font-weight:800;margin-top:4px}
table{width:100%;border-collapse:collapse;font-size:13.5px}th{text-align:left;color:var(--mut);font-size:11px;text-transform:uppercase;letter-spacing:.08em;padding:0 12px 10px 0}td{padding:9px 12px 9px 0;border-top:1px solid var(--line);vertical-align:top;word-break:break-word}.mut{color:var(--mut)}dl{display:grid;grid-template-columns:170px 1fr;gap:9px 14px;font-size:14px}dt{color:var(--mut)}footer{margin-top:46px;text-align:center;color:var(--mut);font-size:12px}
'@
    $logo = Get-LogoDataUri
    $logoHtml = if ($logo) { "<img class='brand-logo' src='$logo' alt='Logo DevFeraBoy'>" } else { '' }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append("<!doctype html><html lang='pt-BR'><head><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'><title>Inventário do PC — Central do Pc</title><style>$css</style></head><body><div class='wrap'>")
    [void]$sb.Append("<div class='brand'>$logoHtml<div><div class='brand-name'>Central do Pc</div><div class='brand-sub'>DevFeraBoy &lt; / &gt;</div></div></div>")
    [void]$sb.Append("<h1>Inventário do PC</h1><div class='sub'>$(HE (Get-Date -Format 'dd/MM/yyyy HH:mm')) • guarde esta pasta antes de formatar, trocar peças ou reparar o Windows</div>")
    [void]$sb.Append("<h2>Resumo</h2><div class='grid'>")
    [void]$sb.Append("<div class='card'><div class='k'>Programas</div><div class='v'>$($programas.Count)</div></div>")
    [void]$sb.Append("<div class='card'><div class='k'>Inicialização</div><div class='v'>$($inicio.Count)</div></div>")
    [void]$sb.Append("<div class='card'><div class='k'>Drivers listados</div><div class='v'>$($drivers.Count)</div></div>")
    [void]$sb.Append("<div class='card'><div class='k'>Dispositivos com erro</div><div class='v'>$($problemas.Count)</div></div></div>")

    [void]$sb.Append("<h2>Hardware e sistema</h2><div class='card'><dl>")
    $hw = [ordered]@{
        'Computador'   = "$($cs.Manufacturer) $($cs.Model)"
        'Sistema'      = "$($os.Caption) (build $($os.BuildNumber))"
        'Processador'  = if ($cpu) { $cpu.Name.Trim() } else { '' }
        'Memória'      = "$ramGb GB"
        'Vídeo'        = (($gpus | ForEach-Object { "$($_.Name) (driver $($_.DriverVersion))" }) -join ' | ')
        'Placa-mãe'    = "$($board.Manufacturer) $($board.Product)"
        'BIOS'         = [string]$bios.SMBIOSBIOSVersion
    }
    foreach ($chave in $hw.Keys) { [void]$sb.Append("<dt>$(HE $chave)</dt><dd>$(HE $hw[$chave])</dd>") }
    [void]$sb.Append("</dl></div>")

    [void]$sb.Append("<h2>Armazenamento</h2><div class='card'><table><tr><th>Unidade</th><th>Nome</th><th>Total</th><th>Livre</th></tr>")
    foreach ($disco in $discos) {
        [void]$sb.Append("<tr><td>$(HE $disco.DeviceID)</td><td>$(HE $disco.VolumeName)</td><td>$([math]::Round($disco.Size / 1GB, 1)) GB</td><td>$([math]::Round($disco.FreeSpace / 1GB, 1)) GB</td></tr>")
    }
    [void]$sb.Append("</table></div>")

    [void]$sb.Append("<h2>Adaptadores de rede</h2><div class='card'><table><tr><th>Nome</th><th>Status</th><th>Velocidade</th><th>Descrição</th></tr>")
    foreach ($adaptador in $adaptadores) {
        [void]$sb.Append("<tr><td>$(HE $adaptador.Name)</td><td>$(HE $adaptador.Status)</td><td>$(HE $adaptador.LinkSpeed)</td><td>$(HE $adaptador.InterfaceDescription)</td></tr>")
    }
    [void]$sb.Append("</table></div>")

    [void]$sb.Append("<h2>Dispositivos com erro</h2><div class='card'>")
    if ($problemas.Count -eq 0) { [void]$sb.Append("<div class='mut'>Nenhum dispositivo com erro foi encontrado.</div>") }
    else {
        [void]$sb.Append("<table><tr><th>Dispositivo</th><th>Código</th></tr>")
        foreach ($problema in $problemas) { [void]$sb.Append("<tr><td>$(HE $problema.Dispositivo)</td><td>$($problema.CodigoErro)</td></tr>") }
        [void]$sb.Append("</table>")
    }
    [void]$sb.Append("</div>")

    [void]$sb.Append("<h2>Arquivos desta pasta</h2><div class='card'><dl>")
    [void]$sb.Append("<dt>programas-instalados.csv</dt><dd>Lista de programas e versões</dd>")
    [void]$sb.Append("<dt>inicializacao.csv</dt><dd>Programas que iniciam com o Windows</dd>")
    [void]$sb.Append("<dt>drivers.csv</dt><dd>Drivers assinados encontrados</dd>")
    [void]$sb.Append("<dt>dispositivos-com-erro.csv</dt><dd>Dispositivos com código de erro</dd>")
    [void]$sb.Append("</dl></div><footer>Central do Pc • DevFeraBoy &lt; / &gt; • inventário gerado localmente</footer></div></body></html>")

    $html = Join-Path $pasta 'inventario.html'
    [IO.File]::WriteAllText($html, (ConvertTo-CentralText $sb.ToString()), (New-Object System.Text.UTF8Encoding($true)))
    Bom "Inventário exportado: $pasta"
    Abrir-Alvo $html 'Relatório do inventário'
}

function Exportar-Drivers {
    if (-not $script:IsAdmin) { Aviso "Execute como administrador para exportar drivers."; return }
    Aviso "A exportação pode ocupar vários GB, dependendo dos drivers instalados."
    if (-not (Perguntar 'Exportar os drivers instalados para a pasta Documentos\DevFeraBoy\Central-do-Pc?')) { return }
    $destino = Join-Path $script:PastaSaida "Central-do-Pc-Drivers-$script:Stamp"
    try {
        New-Item -ItemType Directory -Path $destino -Force -ErrorAction Stop | Out-Null
        Info "Exportando drivers. Isso pode levar alguns minutos..."
        Export-WindowsDriver -Online -Destination $destino -ErrorAction Stop | Out-Null
        $arquivos = @(Get-ChildItem -LiteralPath $destino -Recurse -File -ErrorAction SilentlyContinue)
        $bytes = [int64]0
        foreach ($arquivo in $arquivos) { $bytes += $arquivo.Length }
        Bom "Drivers exportados: $($arquivos.Count) arquivos • $(Format-Bytes $bytes)"
        Info "Pasta: $destino"
        Abrir-Alvo $destino 'Pasta de drivers'
    } catch {
        Falha "Não foi possível exportar os drivers: $($_.Exception.Message)"
    }
}

function Fluxo-Backup {
    Mostrar-Cabecalho 'BACKUP E INVENTÁRIO'
    Info "Use antes de reparar, formatar, trocar SSD ou mexer em drivers."
    Mostrar-Backup
    $sair = $false
    while (-not $sair) {
        Titulo "O que você quer fazer?"
        Write-Host "    [1] Criar ponto de restauração"
        Write-Host "    [2] Exportar inventário completo"
        Write-Host "    [3] Exportar drivers instalados"
        Write-Host "    [4] Abrir configurações de backup do Windows"
        Write-Host "    [5] Abrir Restauração do Sistema"
        Write-Host "    [6] Atualizar informações"
        Write-Host "    [0] Voltar / sair"
        $escolha = (Ler-Resposta "Escolha:").Trim()
        switch ($escolha) {
            '1' { [void](Criar-PontoRestauracao) }
            '2' { Exportar-Inventario }
            '3' { Exportar-Drivers }
            '4' { Abrir-Alvo 'ms-settings:backup' 'Configurações de backup' }
            '5' { Abrir-Alvo 'rstrui.exe' 'Restauração do Sistema' }
            '6' { Mostrar-Backup }
            '0' { $sair = $true }
            default { Aviso "Opção inválida." }
        }
    }
}

# ------------------------------------------------------------ principal
function Mostrar-MenuFerramentas {
    Mostrar-Cabecalho 'FERRAMENTAS EXTRAS'
    $sair = $false
    while (-not $sair) {
        Titulo "Escolha uma ferramenta"
        Write-Host "    [1] Rede e Internet"
        Write-Host "    [2] Segurança"
        Write-Host "    [3] Inicialização e desempenho"
        Write-Host "    [4] Backup e inventário"
        Write-Host "    [0] Sair"
        $escolha = (Ler-Resposta "Escolha:").Trim()
        switch ($escolha) {
            '1' { Fluxo-Rede; Mostrar-Cabecalho 'FERRAMENTAS EXTRAS' }
            '2' { Fluxo-Seguranca; Mostrar-Cabecalho 'FERRAMENTAS EXTRAS' }
            '3' { Fluxo-Inicio; Mostrar-Cabecalho 'FERRAMENTAS EXTRAS' }
            '4' { Fluxo-Backup; Mostrar-Cabecalho 'FERRAMENTAS EXTRAS' }
            '0' { $sair = $true }
            default { Aviso "Opção inválida." }
        }
    }
}

$nomeLog = if ($Modo -eq 'Menu') { 'Ferramentas' } else { $Modo }
$logPath = Join-Path $script:PastaSaida "Central-do-Pc-$nomeLog-$script:Stamp.log"
try { Start-Transcript -LiteralPath $logPath -Force | Out-Null } catch {}
try {
    if ($SomenteAnalise) {
        switch ($Modo) {
            'Rede'      { Mostrar-Cabecalho 'REDE E INTERNET'; Mostrar-Rede | Out-Null }
            'Seguranca' { Mostrar-Cabecalho 'SEGURANÇA'; Mostrar-Seguranca }
            'Inicio'    { Mostrar-Cabecalho 'INICIALIZAÇÃO E DESEMPENHO'; Mostrar-Inicio | Out-Null }
            'Backup'    { Mostrar-Cabecalho 'BACKUP E INVENTÁRIO'; Mostrar-Backup }
            default     { Mostrar-MenuFerramentas }
        }
    } else {
        switch ($Modo) {
            'Rede'      { Fluxo-Rede }
            'Seguranca' { Fluxo-Seguranca }
            'Inicio'    { Fluxo-Inicio }
            'Backup'    { Fluxo-Backup }
            default     { Mostrar-MenuFerramentas }
        }
    }
    Write-Host ""
    Info "Log desta sessão: $logPath"
} finally {
    try { Stop-Transcript | Out-Null } catch {}
}
Write-Host ""
