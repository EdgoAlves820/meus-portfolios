<#
.SYNOPSIS
    Verificação Anti-PUP com quarentena reversível da Central do Pc — DevFeraBoy < / >.
.DESCRIPTION
    Procura padrões conhecidos de adware, programas potencialmente indesejados
    (PUP) e sequestro de navegador em programas instalados, inicialização,
    tarefas agendadas, serviços, navegadores, atalhos, hosts, proxy e DNS.
    A verificação só lê. Depois dela, itens de padrão conhecido podem ir para
    quarentena reversível (backup + manifesto + restauração); nada é apagado
    permanentemente. Não é um antivírus e não garante que o PC esteja limpo.
    Gera relatório HTML e CSV na pasta Documentos\DevFeraBoy\Central-do-Pc. Sem rede.
.EXAMPLE
    .\AntiPUP-PC.ps1 -Restaurar
.EXAMPLE
    .\AntiPUP-PC.ps1
#>
[CmdletBinding()]
param(
    [ValidateSet('pt', 'en', 'es', 'fr')]
    [string]$Idioma = '',
    [switch]$Restaurar,
    [switch]$Elevar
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
        ,@('exact', '"Categoria","Nivel","Item","Detalhe","Local"', '"Category","Level","Item","Detail","Location"')
        ,@('exact', 'ANTI-PUP — SOMENTE LEITURA', 'ANTI-PUP — READ ONLY')
        ,@('exact', 'Esta verificação apenas lê informações do PC. Nada será apagado, desativado ou alterado.', 'This scan only reads information from the PC. Nothing will be deleted, disabled, or changed.')
        ,@('exact', 'Ela procura padrões conhecidos de adware, programas potencialmente indesejados (PUP) e sequestro de navegador.', 'It looks for known patterns of adware, potentially unwanted programs (PUPs), and browser hijacking.')
        ,@('exact', 'Isto não é um antivírus e não garante que o PC esteja limpo: a lista inicial é menor que a de um produto comercial.', 'This is not an antivirus and does not guarantee the PC is clean: the initial list is smaller than a commercial product’’s.')
        ,@('exact', '▲ Rodando sem administrador: algumas áreas do sistema podem ficar indisponíveis para leitura. A verificação continua.', '▲ Running without administrator rights: some system areas may be unavailable for reading. The scan continues.')
        ,@('exact', '✔ Rodando com administrador: leitura completa das áreas verificadas.', '✔ Running as administrator: full read access to the checked areas.')
        ,@('exact', 'Verificando programas instalados', 'Checking installed programs')
        ,@('exact', 'Verificando inicialização', 'Checking startup')
        ,@('exact', 'Verificando tarefas agendadas', 'Checking scheduled tasks')
        ,@('exact', 'Verificando serviços', 'Checking services')
        ,@('exact', 'Verificando navegadores e extensões', 'Checking browsers and extensions')
        ,@('exact', 'Verificando atalhos do navegador', 'Checking browser shortcuts')
        ,@('exact', 'Verificando hosts, proxy e DNS', 'Checking hosts, proxy, and DNS')
        ,@('exact', 'Resumo da verificação Anti-PUP', 'Anti-PUP scan summary')
        ,@('exact', 'Remover recomendado', 'Removal recommended')
        ,@('exact', 'Verificar com atenção', 'Check carefully')
        ,@('exact', 'Informação', 'Information')
        ,@('exact', 'Programas instalados', 'Installed programs')
        ,@('exact', 'Inicialização', 'Startup')
        ,@('exact', 'Tarefas agendadas', 'Scheduled tasks')
        ,@('exact', 'Serviços', 'Services')
        ,@('exact', 'Navegador', 'Browser')
        ,@('exact', 'Extensões do navegador', 'Browser extensions')
        ,@('exact', 'Políticas do navegador', 'Browser policies')
        ,@('exact', 'Atalhos', 'Shortcuts')
        ,@('exact', 'Rede e sistema', 'Network and system')
        ,@('regex', 'Padrão conhecido de adware/PUP detectado: (.+)\.', 'Known adware/PUP pattern detected: $1.')
        ,@('exact', 'Executável em pasta temporária ou do usuário (Temp/AppData): confira se você reconhece este item.', 'Executable in a temporary or user folder (Temp/AppData): check whether you recognize this item.')
        ,@('exact', 'Arquivo executável ou script direto na pasta de inicialização: confira se você reconhece este item.', 'Executable file or script directly in the startup folder: check whether you recognize this item.')
        ,@('exact', 'Extensão instalada fora da loja oficial do navegador (update_url diferente): confira se você a instalou.', 'Extension installed outside the browser’’s official store (different update_url): check whether you installed it.')
        ,@('exact', 'Extensão sem assinatura do Firefox: confira se você a instalou.', 'Unsigned Firefox extension: check whether you installed it.')
        ,@('regex', 'Página inicial configurada: (.+)', 'Configured homepage: $1')
        ,@('regex', 'Buscador configurado: (.+)', 'Configured search engine: $1')
        ,@('regex', 'Página de abertura configurada: (.+)', 'Configured startup page: $1')
        ,@('exact', 'Política de navegador definida no Registro: confira se foi você ou a empresa que a definiu.', 'Browser policy set in the Registry: check whether you or your company set it.')
        ,@('regex', 'Atalho do navegador abre um endereço automaticamente: (.+)', 'Browser shortcut automatically opens an address: $1')
        ,@('regex', 'Entrada ativa no arquivo hosts: (.+)', 'Active entry in the hosts file: $1')
        ,@('exact', 'Entradas no hosts podem redirecionar sites. Confira se você reconhece cada uma.', 'Hosts entries can redirect websites. Check whether you recognize each one.')
        ,@('exact', 'Nenhuma entrada ativa fora do padrão foi encontrada no arquivo hosts.', 'No non-standard active entry was found in the hosts file.')
        ,@('regex', 'Item reconhecido: (.+)\. Programa conhecido e legítimo; confira apenas se foi você que instalou\.', 'Recognized item: $1. Known legitimate program; just check that you installed it.')
        ,@('regex', 'Programa conhecido por mostrar propaganda e iniciar junto com o Windows: (.+)\. Mantenha apenas se você usa de propósito\.', 'Program known for showing ads and starting with Windows: $1. Keep it only if you use it on purpose.')
        ,@('regex', 'Entrada conhecida do Docker Desktop no arquivo hosts: (.+)\. É criada pelo Docker para os contêineres alcançarem o PC\.', 'Known Docker Desktop entry in the hosts file: $1. Docker creates it so containers can reach the PC.')
        ,@('regex', 'Proxy do Windows ligado: (.+)', 'Windows proxy is on: $1')
        ,@('exact', 'Um proxy ligado pode redirecionar sua navegação. Confira se foi você ou a empresa que o ligou.', 'An enabled proxy can redirect your browsing. Check whether you or your company turned it on.')
        ,@('exact', 'Proxy do Windows desligado.', 'Windows proxy is off.')
        ,@('regex', 'Servidores DNS configurados: (.+)', 'Configured DNS servers: $1')
        ,@('regex', '(\d+) extensões verificadas neste navegador\.', '$1 extensions checked in this browser.')
        ,@('exact', 'Não foi possível ler as preferências deste perfil (navegador aberto ou arquivo protegido).', 'Could not read this profile’’s preferences (browser open or protected file).')
        ,@('exact', 'Não foi possível ler a lista de extensões deste perfil.', 'Could not read this profile’’s extension list.')
        ,@('exact', 'A lista de tarefas agendadas não pôde ser lida neste Windows.', 'The scheduled task list could not be read on this Windows.')
        ,@('exact', 'A lista de serviços não pôde ser lida neste Windows.', 'The service list could not be read on this Windows.')
        ,@('regex', 'Limite de leitura atingido nesta área; mostrando os primeiros (\d+) itens\.', 'Read limit reached in this area; showing the first $1 items.')
        ,@('regex', 'Remover recomendado: (\d+)', 'Removal recommended: $1')
        ,@('regex', 'Verificar com atenção: (\d+)', 'Check carefully: $1')
        ,@('regex', 'Informação: (\d+)', 'Information: $1')
        ,@('regex', 'Total de achados: (\d+)', 'Total findings: $1')
        ,@('exact', '✔ Nenhum padrão conhecido nem item suspeito foi encontrado nesta verificação. Isso não é garantia de que o PC esteja limpo.', '✔ No known pattern or suspicious item was found in this scan. This is not a guarantee that the PC is clean.')
        ,@('exact', 'Principais achados:', 'Main findings:')
        ,@('regex', 'Mostrando os primeiros (\d+) achados\. A lista completa está no relatório\.', 'Showing the first $1 findings. The full list is in the report.')
        ,@('regex', '✔ Relatório salvo em: (.+)', '✔ Report saved to: $1')
        ,@('regex', '✔ CSV salvo em: (.+)', '✔ CSV saved to: $1')
        ,@('exact', '▲ Não foi possível salvar o relatório HTML. O resumo acima continua válido.', '▲ Could not save the HTML report. The summary above is still valid.')
        ,@('exact', '▲ Não foi possível salvar o CSV. O resumo acima continua válido.', '▲ Could not save the CSV. The summary above is still valid.')
        ,@('exact', 'Nada foi apagado, desativado ou alterado nesta verificação.', 'Nothing was deleted, disabled, or changed in this scan.')
        ,@('exact', 'Verificação Anti-PUP — Central do Pc', 'Anti-PUP scan — Central do Pc')
        ,@('exact', 'Verificação Anti-PUP (somente leitura)', 'Anti-PUP scan (read only)')
        ,@('exact', 'Achados da verificação', 'Scan findings')
        ,@('exact', 'Categoria', 'Category')
        ,@('exact', 'Nível', 'Level')
        ,@('exact', 'Item encontrado', 'Item found')
        ,@('exact', 'Detalhe', 'Detail')
        ,@('exact', 'Local encontrado', 'Location found')
        ,@('exact', 'Nenhum achado registrado.', 'No findings recorded.')
        ,@('exact', 'Como ler este relatório', 'How to read this report')
        ,@('exact', '«Remover recomendado» significa padrão conhecido de adware/PUP. «Verificar com atenção» é heurística: pode ser legítimo, confira se você reconhece. «Informação» é só contexto.', '«Removal recommended» means a known adware/PUP pattern. «Check carefully» is a heuristic: it may be legitimate, check whether you recognize it. «Information» is context only.')
        ,@('exact', 'Esta verificação não apagou, desativou nem alterou nada. Ela não é um antivírus e não garante que o PC esteja limpo.', 'This scan did not delete, disable, or change anything. It is not an antivirus and does not guarantee the PC is clean.')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4}) às (\d{2}:\d{2})', 'Generated on $2/$1/$3 at $4')
        ,@('exact', 'Central do Pc • DevFeraBoy < / > • Gerado por AntiPUP-PC.ps1 • verificação somente leitura', 'Central do Pc • DevFeraBoy < / > • Generated by AntiPUP-PC.ps1 • read-only scan')
        ,@('exact', 'ANTI-PUP — QUARENTENA REVERSÍVEL', 'ANTI-PUP — REVERSIBLE QUARANTINE')
        ,@('exact', 'A verificação só lê. Depois, itens de padrão conhecido podem ir para quarentena reversível, com backup e restauração. Nada é apagado permanentemente.', 'The scan only reads. Afterwards, known-pattern items can go to reversible quarantine, with backup and restore. Nothing is permanently deleted.')
        ,@('exact', '✔ Rodando com administrador: leitura completa e quarentena de itens do sistema liberada.', '✔ Running as administrator: full read access and system-item quarantine enabled.')
        ,@('exact', '▲ Rodando sem administrador: a verificação continua; itens do sistema não entram na quarentena.', '▲ Running without administrator rights: the scan continues; system items do not enter quarantine.')
        ,@('exact', 'Ação manual: desinstale em Configurações > Aplicativos. A Central não desinstala programas automaticamente.', 'Manual action: uninstall it in Settings > Apps. Central does not uninstall programs automatically.')
        ,@('exact', 'Correção manual no navegador: confira a página inicial, a página de abertura e o buscador nas configurações do navegador.', 'Manual fix in the browser: check the homepage, startup page, and search engine in the browser settings.')
        ,@('exact', 'Correção manual: remova a extensão nas configurações do navegador.', 'Manual fix: remove the extension in the browser settings.')
        ,@('exact', 'Quarentena reversível', 'Reversible quarantine')
        ,@('exact', 'Só itens de padrão conhecido entram na quarentena. Itens «Verificar com atenção» nunca são removidos automaticamente.', 'Only known-pattern items enter quarantine. «Check carefully» items are never removed automatically.')
        ,@('regex', 'Itens de ação manual \(não entram na quarentena\): (\d+)', 'Manual-action items (do not enter quarantine): $1')
        ,@('exact', '✔ Nenhum item acionável para quarentena. Nada precisa ser feito.', '✔ No actionable item for quarantine. Nothing needs to be done.')
        ,@('regex', 'Itens acionáveis para quarentena: (\d+)', 'Actionable items for quarantine: $1')
        ,@('exact', 'Sem administrador: itens do sistema serão pulados. Rode pelo painel ou como administrador para incluí-los.', 'Without administrator rights: system items will be skipped. Run from the panel or as administrator to include them.')
        ,@('exact', 'Quer colocar itens em quarentena reversível? (S/N)', 'Put items into reversible quarantine? (Y/N)')
        ,@('exact', 'Seleção cancelada. Nada foi alterado.', 'Selection cancelled. Nothing was changed.')
        ,@('exact', 'Digite TODOS ou os números separados por vírgula (ex.: 1,3):', 'Type TODOS or the numbers separated by commas (e.g.: 1,3):')
        ,@('exact', 'Seleção inválida. Tente de novo.', 'Invalid selection. Try again.')
        ,@('exact', 'Resumo do que será feito (tudo reversível, com backup):', 'Summary of what will be done (all reversible, with backup):')
        ,@('exact', 'remover o valor do Registro (backup no manifesto e .reg)', 'remove the Registry value (backup in the manifest and .reg)')
        ,@('exact', 'mover o arquivo para a quarentena', 'move the file to quarantine')
        ,@('exact', 'mover a extensão para a quarentena', 'move the extension to quarantine')
        ,@('exact', 'desativar a tarefa agendada (backup XML)', 'disable the scheduled task (XML backup)')
        ,@('exact', 'parar e desativar o serviço (estado original registrado)', 'stop and disable the service (original state recorded)')
        ,@('exact', 'remover a linha do arquivo hosts (backup integral guardado)', 'remove the hosts file line (full backup kept)')
        ,@('exact', 'desativar o proxy (valores originais registrados)', 'disable the proxy (original values recorded)')
        ,@('exact', 'Feche o navegador antes de continuar, para as extensões não ficarem presas.', 'Close the browser before continuing, so extensions do not stay locked.')
        ,@('exact', 'Para confirmar, digite QUARENTENA (a mesma palavra nos quatro idiomas):', 'To confirm, type QUARENTENA (the same word in all four languages):')
        ,@('exact', 'Confirmação não confere. Nada foi alterado.', 'Confirmation does not match. Nothing was changed.')
        ,@('exact', 'Tentando criar um ponto de restauração antes de agir...', 'Trying to create a restore point before acting...')
        ,@('exact', '✔ Ponto de restauração criado.', '✔ Restore point created.')
        ,@('exact', '▲ Não foi possível criar o ponto de restauração (pode estar desativado ou já existir um recente).', '▲ Could not create the restore point (it may be disabled or a recent one may already exist).')
        ,@('exact', 'Continuar mesmo sem ponto de restauração? (S/N)', 'Continue even without a restore point? (Y/N)')
        ,@('exact', 'Sem administrador, o ponto de restauração não pode ser criado. A quarentena continua reversível pelo manifesto.', 'Without administrator rights, the restore point cannot be created. Quarantine remains reversible through the manifest.')
        ,@('exact', 'Resultado da quarentena:', 'Quarantine result:')
        ,@('regex', '✔ Quarentena feita: (.+)', '✔ Quarantined: $1')
        ,@('regex', '✖ Falhou: (.+)', '✖ Failed: $1')
        ,@('regex', '▲ Pulado: (.+)', '▲ Skipped: $1')
        ,@('exact', 'precisa de administrador', 'needs administrator rights')
        ,@('exact', 'arquivo ou pasta não encontrado', 'file or folder not found')
        ,@('exact', 'caminho protegido do Windows', 'protected Windows path')
        ,@('exact', 'link simbólico ou reparse point não é movido', 'symbolic link or reparse point is not moved')
        ,@('exact', 'tamanho acima do limite de segurança', 'size above the safety limit')
        ,@('exact', 'já existe item no destino', 'an item already exists at the destination')
        ,@('exact', 'ação manual', 'manual action')
        ,@('regex', 'Quarentena guardada em: (.+)', 'Quarantine stored in: $1')
        ,@('exact', 'Para desfazer, use Restaurar-Quarentena.bat na pasta anti-pup.', 'To undo, use Restaurar-Quarentena.bat in the anti-pup folder.')
        ,@('exact', 'Nada foi apagado permanentemente.', 'Nothing was permanently deleted.')
        ,@('exact', 'Restaurar quarentena do Anti-PUP', 'Restore Anti-PUP quarantine')
        ,@('exact', '✔ Nenhuma sessão de quarentena foi encontrada. Nada para restaurar.', '✔ No quarantine session was found. Nothing to restore.')
        ,@('exact', 'Sessões de quarentena encontradas:', 'Quarantine sessions found:')
        ,@('regex', '(\d+) itens \((\d+) restauráveis\)', '$1 items ($2 restorable)')
        ,@('exact', 'Digite o número da sessão (ENTER cancela):', 'Type the session number (ENTER cancels):')
        ,@('exact', 'Itens da sessão:', 'Session items:')
        ,@('exact', 'restaurável', 'restorable')
        ,@('exact', 'já restaurado', 'already restored')
        ,@('exact', 'Para confirmar a restauração, digite RESTAURAR:', 'To confirm the restore, type RESTAURAR:')
        ,@('regex', '▲ Item já restaurado, ignorado: (.+)', '▲ Item already restored, ignored: $1')
        ,@('regex', '✔ Restaurado: (.+)', '✔ Restored: $1')
        ,@('regex', '✖ Falha ao restaurar: (.+)', '✖ Failed to restore: $1')
        ,@('exact', 'Item não está mais na quarentena ou já foi restaurado.', 'Item is no longer in quarantine or was already restored.')
        ,@('exact', 'Restauração concluída.', 'Restore finished.')
        ,@('exact', 'A verificação em si não apagou nem alterou nada. Qualquer quarentena é reversível pelo Restaurar-Quarentena.bat.', 'The scan itself deleted and changed nothing. Any quarantine is reversible through Restaurar-Quarentena.bat.')
        ,@('exact', 'Verificação Anti-PUP', 'Anti-PUP scan')
        ,@('exact', 'A verificação em si não apagou nem alterou nada. Itens de padrão conhecido podem ir para quarentena reversível, com backup e restauração. Ela não é um antivírus e não garante que o PC esteja limpo.', 'The scan itself deleted and changed nothing. Known-pattern items can go to reversible quarantine, with backup and restore. It is not an antivirus and does not guarantee the PC is clean.')
        ,@('exact', 'Central do Pc • DevFeraBoy < / > • Gerado por AntiPUP-PC.ps1 • quarentena reversível', 'Central do Pc • DevFeraBoy < / > • Generated by AntiPUP-PC.ps1 • reversible quarantine')
        ,@('exact', 'A permissão de administrador foi cancelada ou não pôde ser solicitada.', 'Administrator permission was cancelled or could not be requested.')
        ,@('exact', 'ENTER para sair', 'Press ENTER to exit')
        ,@('exact', 'Sem administrador, a restauração lê só a quarentena do seu usuário. Sessões do sistema ficam escondidas e itens do sistema são recusados.', 'Without administrator rights, restore reads only your user quarantine. System sessions stay hidden and system items are refused.')
        ,@('exact', 'Com administrador, a restauração lê só a quarentena do sistema. A quarentena do usuário nunca é lida com elevação.', 'As administrator, restore reads only the system quarantine. The user quarantine is never read while elevated.')
        ,@('exact', 'item do manifesto recusado pela validação de segurança', 'manifest item refused by the security validation')
        ,@('exact', 'backup .reg falhou; o valor não foi removido', '.reg backup failed; the value was not removed')
        ,@('exact', '▲ Não foi possível restringir as permissões da pasta de quarentena do sistema. A validação do manifesto continua ativa.', '▲ Could not restrict the permissions of the system quarantine folder. Manifest validation remains active.')
        ,@('exact', 'interrompido (restaurável)', 'interrupted (restorable)')
        ,@('exact', 'falhou (restaurável)', 'failed (restorable)')
        ,@('regex', '✔ Já estava no estado original: (.+)', '✔ Already in the original state: $1')
        ,@('exact', 'Sem administrador, continuando só com a quarentena do seu usuário.', 'Without administrator rights, continuing with your user quarantine only.')
    )
    es = @(
        ,@('exact', '"Categoria","Nivel","Item","Detalhe","Local"', '"Categoria","Nivel","Elemento","Detalle","Ubicacion"')
        ,@('exact', 'ANTI-PUP — SOMENTE LEITURA', 'ANTI-PUP — SOLO LECTURA')
        ,@('exact', 'Esta verificação apenas lê informações do PC. Nada será apagado, desativado ou alterado.', 'Esta verificación solo lee información del PC. Nada se borrará, desactivará ni cambiará.')
        ,@('exact', 'Ela procura padrões conhecidos de adware, programas potencialmente indesejados (PUP) e sequestro de navegador.', 'Busca patrones conocidos de adware, programas potencialmente no deseados (PUP) y secuestro del navegador.')
        ,@('exact', 'Isto não é um antivírus e não garante que o PC esteja limpo: a lista inicial é menor que a de um produto comercial.', 'Esto no es un antivirus y no garantiza que el PC esté limpio: la lista inicial es menor que la de un producto comercial.')
        ,@('exact', '▲ Rodando sem administrador: algumas áreas do sistema podem ficar indisponíveis para leitura. A verificação continua.', '▲ Ejecutando sin administrador: algunas áreas del sistema pueden no estar disponibles para lectura. La verificación continúa.')
        ,@('exact', '✔ Rodando com administrador: leitura completa das áreas verificadas.', '✔ Ejecutando como administrador: lectura completa de las áreas verificadas.')
        ,@('exact', 'Verificando programas instalados', 'Verificando programas instalados')
        ,@('exact', 'Verificando inicialização', 'Verificando el inicio')
        ,@('exact', 'Verificando tarefas agendadas', 'Verificando tareas programadas')
        ,@('exact', 'Verificando serviços', 'Verificando servicios')
        ,@('exact', 'Verificando navegadores e extensões', 'Verificando navegadores y extensiones')
        ,@('exact', 'Verificando atalhos do navegador', 'Verificando accesos directos del navegador')
        ,@('exact', 'Verificando hosts, proxy e DNS', 'Verificando hosts, proxy y DNS')
        ,@('exact', 'Resumo da verificação Anti-PUP', 'Resumen de la verificación Anti-PUP')
        ,@('exact', 'Remover recomendado', 'Eliminación recomendada')
        ,@('exact', 'Verificar com atenção', 'Verificar con atención')
        ,@('exact', 'Informação', 'Información')
        ,@('exact', 'Programas instalados', 'Programas instalados')
        ,@('exact', 'Inicialização', 'Inicio')
        ,@('exact', 'Tarefas agendadas', 'Tareas programadas')
        ,@('exact', 'Serviços', 'Servicios')
        ,@('exact', 'Navegador', 'Navegador')
        ,@('exact', 'Extensões do navegador', 'Extensiones del navegador')
        ,@('exact', 'Políticas do navegador', 'Políticas del navegador')
        ,@('exact', 'Atalhos', 'Accesos directos')
        ,@('exact', 'Rede e sistema', 'Red y sistema')
        ,@('regex', 'Padrão conhecido de adware/PUP detectado: (.+)\.', 'Patrón conocido de adware/PUP detectado: $1.')
        ,@('exact', 'Executável em pasta temporária ou do usuário (Temp/AppData): confira se você reconhece este item.', 'Ejecutable en carpeta temporal o del usuario (Temp/AppData): comprueba si reconoces este elemento.')
        ,@('exact', 'Arquivo executável ou script direto na pasta de inicialização: confira se você reconhece este item.', 'Archivo ejecutable o script directamente en la carpeta de inicio: comprueba si reconoces este elemento.')
        ,@('exact', 'Extensão instalada fora da loja oficial do navegador (update_url diferente): confira se você a instalou.', 'Extensión instalada fuera de la tienda oficial del navegador (update_url diferente): comprueba si la instalaste.')
        ,@('exact', 'Extensão sem assinatura do Firefox: confira se você a instalou.', 'Extensión de Firefox sin firma: comprueba si la instalaste.')
        ,@('regex', 'Página inicial configurada: (.+)', 'Página de inicio configurada: $1')
        ,@('regex', 'Buscador configurado: (.+)', 'Buscador configurado: $1')
        ,@('regex', 'Página de abertura configurada: (.+)', 'Página de apertura configurada: $1')
        ,@('exact', 'Política de navegador definida no Registro: confira se foi você ou a empresa que a definiu.', 'Política del navegador definida en el Registro: comprueba si la definiste tú o la empresa.')
        ,@('regex', 'Atalho do navegador abre um endereço automaticamente: (.+)', 'El acceso directo del navegador abre una dirección automáticamente: $1')
        ,@('regex', 'Entrada ativa no arquivo hosts: (.+)', 'Entrada activa en el archivo hosts: $1')
        ,@('exact', 'Entradas no hosts podem redirecionar sites. Confira se você reconhece cada uma.', 'Las entradas en hosts pueden redirigir sitios. Comprueba si reconoces cada una.')
        ,@('exact', 'Nenhuma entrada ativa fora do padrão foi encontrada no arquivo hosts.', 'No se encontró ninguna entrada activa fuera del estándar en el archivo hosts.')
        ,@('regex', 'Item reconhecido: (.+)\. Programa conhecido e legítimo; confira apenas se foi você que instalou\.', 'Elemento reconocido: $1. Programa conocido y legítimo; comprueba solo que lo instalaste tú.')
        ,@('regex', 'Programa conhecido por mostrar propaganda e iniciar junto com o Windows: (.+)\. Mantenha apenas se você usa de propósito\.', 'Programa conocido por mostrar publicidad e iniciar con Windows: $1. Consérvalo solo si lo usas a propósito.')
        ,@('regex', 'Entrada conhecida do Docker Desktop no arquivo hosts: (.+)\. É criada pelo Docker para os contêineres alcançarem o PC\.', 'Entrada conocida de Docker Desktop en el archivo hosts: $1. Docker la crea para que los contenedores lleguen a la PC.')
        ,@('regex', 'Proxy do Windows ligado: (.+)', 'Proxy de Windows activado: $1')
        ,@('exact', 'Um proxy ligado pode redirecionar sua navegação. Confira se foi você ou a empresa que o ligou.', 'Un proxy activado puede redirigir tu navegación. Comprueba si lo activaste tú o la empresa.')
        ,@('exact', 'Proxy do Windows desligado.', 'Proxy de Windows desactivado.')
        ,@('regex', 'Servidores DNS configurados: (.+)', 'Servidores DNS configurados: $1')
        ,@('regex', '(\d+) extensões verificadas neste navegador\.', '$1 extensiones verificadas en este navegador.')
        ,@('exact', 'Não foi possível ler as preferências deste perfil (navegador aberto ou arquivo protegido).', 'No se pudieron leer las preferencias de este perfil (navegador abierto o archivo protegido).')
        ,@('exact', 'Não foi possível ler a lista de extensões deste perfil.', 'No se pudo leer la lista de extensiones de este perfil.')
        ,@('exact', 'A lista de tarefas agendadas não pôde ser lida neste Windows.', 'La lista de tareas programadas no se pudo leer en este Windows.')
        ,@('exact', 'A lista de serviços não pôde ser lida neste Windows.', 'La lista de servicios no se pudo leer en este Windows.')
        ,@('regex', 'Limite de leitura atingido nesta área; mostrando os primeiros (\d+) itens\.', 'Límite de lectura alcanzado en esta área; mostrando los primeros $1 elementos.')
        ,@('regex', 'Remover recomendado: (\d+)', 'Eliminación recomendada: $1')
        ,@('regex', 'Verificar com atenção: (\d+)', 'Verificar con atención: $1')
        ,@('regex', 'Informação: (\d+)', 'Información: $1')
        ,@('regex', 'Total de achados: (\d+)', 'Total de hallazgos: $1')
        ,@('exact', '✔ Nenhum padrão conhecido nem item suspeito foi encontrado nesta verificação. Isso não é garantia de que o PC esteja limpo.', '✔ No se encontró ningún patrón conocido ni elemento sospechoso en esta verificación. Esto no garantiza que el PC esté limpio.')
        ,@('exact', 'Principais achados:', 'Principales hallazgos:')
        ,@('regex', 'Mostrando os primeiros (\d+) achados\. A lista completa está no relatório\.', 'Mostrando los primeros $1 hallazgos. La lista completa está en el informe.')
        ,@('regex', '✔ Relatório salvo em: (.+)', '✔ Informe guardado en: $1')
        ,@('regex', '✔ CSV salvo em: (.+)', '✔ CSV guardado en: $1')
        ,@('exact', '▲ Não foi possível salvar o relatório HTML. O resumo acima continua válido.', '▲ No se pudo guardar el informe HTML. El resumen anterior sigue siendo válido.')
        ,@('exact', '▲ Não foi possível salvar o CSV. O resumo acima continua válido.', '▲ No se pudo guardar el CSV. El resumen anterior sigue siendo válido.')
        ,@('exact', 'Nada foi apagado, desativado ou alterado nesta verificação.', 'Nada se borró, desactivó ni cambió en esta verificación.')
        ,@('exact', 'Verificação Anti-PUP — Central do Pc', 'Verificación Anti-PUP — Central do Pc')
        ,@('exact', 'Verificação Anti-PUP (somente leitura)', 'Verificación Anti-PUP (solo lectura)')
        ,@('exact', 'Achados da verificação', 'Hallazgos de la verificación')
        ,@('exact', 'Categoria', 'Categoría')
        ,@('exact', 'Nível', 'Nivel')
        ,@('exact', 'Item encontrado', 'Elemento encontrado')
        ,@('exact', 'Detalhe', 'Detalle')
        ,@('exact', 'Local encontrado', 'Ubicación encontrada')
        ,@('exact', 'Nenhum achado registrado.', 'Ningún hallazgo registrado.')
        ,@('exact', 'Como ler este relatório', 'Cómo leer este informe')
        ,@('exact', '«Remover recomendado» significa padrão conhecido de adware/PUP. «Verificar com atenção» é heurística: pode ser legítimo, confira se você reconhece. «Informação» é só contexto.', '«Eliminación recomendada» significa patrón conocido de adware/PUP. «Verificar con atención» es heurística: puede ser legítimo, comprueba si lo reconoces. «Información» es solo contexto.')
        ,@('exact', 'Esta verificação não apagou, desativou nem alterou nada. Ela não é um antivírus e não garante que o PC esteja limpo.', 'Esta verificación no borró, desactivó ni cambió nada. No es un antivirus y no garantiza que el PC esté limpio.')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4}) às (\d{2}:\d{2})', 'Generado el $1/$2/$3 a las $4')
        ,@('exact', 'Central do Pc • DevFeraBoy < / > • Gerado por AntiPUP-PC.ps1 • verificação somente leitura', 'Central do Pc • DevFeraBoy < / > • Generado por AntiPUP-PC.ps1 • verificación de solo lectura')
        ,@('exact', 'ANTI-PUP — QUARENTENA REVERSÍVEL', 'ANTI-PUP — CUARENTENA REVERSIBLE')
        ,@('exact', 'A verificação só lê. Depois, itens de padrão conhecido podem ir para quarentena reversível, com backup e restauração. Nada é apagado permanentemente.', 'La verificación solo lee. Después, los elementos de patrón conocido pueden ir a cuarentena reversible, con copia de seguridad y restauración. Nada se borra permanentemente.')
        ,@('exact', '✔ Rodando com administrador: leitura completa e quarentena de itens do sistema liberada.', '✔ Ejecutando como administrador: lectura completa y cuarentena de elementos del sistema habilitada.')
        ,@('exact', '▲ Rodando sem administrador: a verificação continua; itens do sistema não entram na quarentena.', '▲ Ejecutando sin administrador: la verificación continúa; los elementos del sistema no entran en cuarentena.')
        ,@('exact', 'Ação manual: desinstale em Configurações > Aplicativos. A Central não desinstala programas automaticamente.', 'Acción manual: desinstálalo en Configuración > Aplicaciones. Central no desinstala programas automáticamente.')
        ,@('exact', 'Correção manual no navegador: confira a página inicial, a página de abertura e o buscador nas configurações do navegador.', 'Corrección manual en el navegador: comprueba la página de inicio, la página de apertura y el buscador en los ajustes del navegador.')
        ,@('exact', 'Correção manual: remova a extensão nas configurações do navegador.', 'Corrección manual: elimina la extensión en los ajustes del navegador.')
        ,@('exact', 'Quarentena reversível', 'Cuarentena reversible')
        ,@('exact', 'Só itens de padrão conhecido entram na quarentena. Itens «Verificar com atenção» nunca são removidos automaticamente.', 'Solo los elementos de patrón conocido entran en cuarentena. Los elementos «Verificar con atención» nunca se eliminan automáticamente.')
        ,@('regex', 'Itens de ação manual \(não entram na quarentena\): (\d+)', 'Elementos de acción manual (no entran en cuarentena): $1')
        ,@('exact', '✔ Nenhum item acionável para quarentena. Nada precisa ser feito.', '✔ Ningún elemento accionable para cuarentena. No hay nada que hacer.')
        ,@('regex', 'Itens acionáveis para quarentena: (\d+)', 'Elementos accionables para cuarentena: $1')
        ,@('exact', 'Sem administrador: itens do sistema serão pulados. Rode pelo painel ou como administrador para incluí-los.', 'Sin administrador: los elementos del sistema se omitirán. Ejecuta desde el panel o como administrador para incluirlos.')
        ,@('exact', 'Quer colocar itens em quarentena reversível? (S/N)', '¿Poner elementos en cuarentena reversible? (S/N)')
        ,@('exact', 'Seleção cancelada. Nada foi alterado.', 'Selección cancelada. No se cambió nada.')
        ,@('exact', 'Digite TODOS ou os números separados por vírgula (ex.: 1,3):', 'Escribe TODOS o los números separados por comas (ej.: 1,3):')
        ,@('exact', 'Seleção inválida. Tente de novo.', 'Selección no válida. Inténtalo de nuevo.')
        ,@('exact', 'Resumo do que será feito (tudo reversível, com backup):', 'Resumen de lo que se hará (todo reversible, con copia de seguridad):')
        ,@('exact', 'remover o valor do Registro (backup no manifesto e .reg)', 'eliminar el valor del Registro (copia en el manifiesto y .reg)')
        ,@('exact', 'mover o arquivo para a quarentena', 'mover el archivo a cuarentena')
        ,@('exact', 'mover a extensão para a quarentena', 'mover la extensión a cuarentena')
        ,@('exact', 'desativar a tarefa agendada (backup XML)', 'desactivar la tarea programada (copia XML)')
        ,@('exact', 'parar e desativar o serviço (estado original registrado)', 'detener y desactivar el servicio (estado original registrado)')
        ,@('exact', 'remover a linha do arquivo hosts (backup integral guardado)', 'eliminar la línea del archivo hosts (copia completa guardada)')
        ,@('exact', 'desativar o proxy (valores originais registrados)', 'desactivar el proxy (valores originales registrados)')
        ,@('exact', 'Feche o navegador antes de continuar, para as extensões não ficarem presas.', 'Cierra el navegador antes de continuar, para que las extensiones no queden bloqueadas.')
        ,@('exact', 'Para confirmar, digite QUARENTENA (a mesma palavra nos quatro idiomas):', 'Para confirmar, escribe QUARENTENA (la misma palabra en los cuatro idiomas):')
        ,@('exact', 'Confirmação não confere. Nada foi alterado.', 'La confirmación no coincide. No se cambió nada.')
        ,@('exact', 'Tentando criar um ponto de restauração antes de agir...', 'Intentando crear un punto de restauración antes de actuar...')
        ,@('exact', '✔ Ponto de restauração criado.', '✔ Punto de restauración creado.')
        ,@('exact', '▲ Não foi possível criar o ponto de restauração (pode estar desativado ou já existir um recente).', '▲ No se pudo crear el punto de restauración (puede estar desactivado o ya existir uno reciente).')
        ,@('exact', 'Continuar mesmo sem ponto de restauração? (S/N)', '¿Continuar aun sin punto de restauración? (S/N)')
        ,@('exact', 'Sem administrador, o ponto de restauração não pode ser criado. A quarentena continua reversível pelo manifesto.', 'Sin administrador, no se puede crear el punto de restauración. La cuarentena sigue siendo reversible mediante el manifiesto.')
        ,@('exact', 'Resultado da quarentena:', 'Resultado de la cuarentena:')
        ,@('regex', '✔ Quarentena feita: (.+)', '✔ Cuarentena hecha: $1')
        ,@('regex', '✖ Falhou: (.+)', '✖ Falló: $1')
        ,@('regex', '▲ Pulado: (.+)', '▲ Omitido: $1')
        ,@('exact', 'precisa de administrador', 'necesita administrador')
        ,@('exact', 'arquivo ou pasta não encontrado', 'archivo o carpeta no encontrado')
        ,@('exact', 'caminho protegido do Windows', 'ruta protegida de Windows')
        ,@('exact', 'link simbólico ou reparse point não é movido', 'el enlace simbólico o reparse point no se mueve')
        ,@('exact', 'tamanho acima do limite de segurança', 'tamaño por encima del límite de seguridad')
        ,@('exact', 'já existe item no destino', 'ya existe un elemento en el destino')
        ,@('exact', 'ação manual', 'acción manual')
        ,@('regex', 'Quarentena guardada em: (.+)', 'Cuarentena guardada en: $1')
        ,@('exact', 'Para desfazer, use Restaurar-Quarentena.bat na pasta anti-pup.', 'Para deshacer, usa Restaurar-Quarentena.bat en la carpeta anti-pup.')
        ,@('exact', 'Nada foi apagado permanentemente.', 'Nada se borró permanentemente.')
        ,@('exact', 'Restaurar quarentena do Anti-PUP', 'Restaurar cuarentena del Anti-PUP')
        ,@('exact', '✔ Nenhuma sessão de quarentena foi encontrada. Nada para restaurar.', '✔ No se encontró ninguna sesión de cuarentena. Nada que restaurar.')
        ,@('exact', 'Sessões de quarentena encontradas:', 'Sesiones de cuarentena encontradas:')
        ,@('regex', '(\d+) itens \((\d+) restauráveis\)', '$1 elementos ($2 restaurables)')
        ,@('exact', 'Digite o número da sessão (ENTER cancela):', 'Escribe el número de la sesión (ENTER cancela):')
        ,@('exact', 'Itens da sessão:', 'Elementos de la sesión:')
        ,@('exact', 'restaurável', 'restaurable')
        ,@('exact', 'já restaurado', 'ya restaurado')
        ,@('exact', 'Para confirmar a restauração, digite RESTAURAR:', 'Para confirmar la restauración, escribe RESTAURAR:')
        ,@('regex', '▲ Item já restaurado, ignorado: (.+)', '▲ Elemento ya restaurado, ignorado: $1')
        ,@('regex', '✔ Restaurado: (.+)', '✔ Restaurado: $1')
        ,@('regex', '✖ Falha ao restaurar: (.+)', '✖ Error al restaurar: $1')
        ,@('exact', 'Item não está mais na quarentena ou já foi restaurado.', 'El elemento ya no está en cuarentena o ya fue restaurado.')
        ,@('exact', 'Restauração concluída.', 'Restauración concluida.')
        ,@('exact', 'A verificação em si não apagou nem alterou nada. Qualquer quarentena é reversível pelo Restaurar-Quarentena.bat.', 'La verificación en sí no borró ni cambió nada. Cualquier cuarentena es reversible mediante Restaurar-Quarentena.bat.')
        ,@('exact', 'Verificação Anti-PUP', 'Verificación Anti-PUP')
        ,@('exact', 'A verificação em si não apagou nem alterou nada. Itens de padrão conhecido podem ir para quarentena reversível, com backup e restauração. Ela não é um antivírus e não garante que o PC esteja limpo.', 'La verificación en sí no borró ni cambió nada. Los elementos de patrón conocido pueden ir a cuarentena reversible, con copia de seguridad y restauración. No es un antivirus y no garantiza que la PC esté limpia.')
        ,@('exact', 'Central do Pc • DevFeraBoy < / > • Gerado por AntiPUP-PC.ps1 • quarentena reversível', 'Central do Pc • DevFeraBoy < / > • Generado por AntiPUP-PC.ps1 • cuarentena reversible')
        ,@('exact', 'A permissão de administrador foi cancelada ou não pôde ser solicitada.', 'El permiso de administrador fue cancelado o no pudo solicitarse.')
        ,@('exact', 'ENTER para sair', 'Pulsa ENTER para salir')
        ,@('exact', 'Sem administrador, a restauração lê só a quarentena do seu usuário. Sessões do sistema ficam escondidas e itens do sistema são recusados.', 'Sin administrador, la restauración lee solo la cuarentena de tu usuario. Las sesiones del sistema quedan ocultas y los elementos del sistema se rechazan.')
        ,@('exact', 'Com administrador, a restauração lê só a quarentena do sistema. A quarentena do usuário nunca é lida com elevação.', 'Como administrador, la restauración lee solo la cuarentena del sistema. La cuarentena del usuario nunca se lee con elevación.')
        ,@('exact', 'item do manifesto recusado pela validação de segurança', 'elemento del manifiesto rechazado por la validación de seguridad')
        ,@('exact', 'backup .reg falhou; o valor não foi removido', 'la copia .reg falló; el valor no se eliminó')
        ,@('exact', '▲ Não foi possível restringir as permissões da pasta de quarentena do sistema. A validação do manifesto continua ativa.', '▲ No se pudieron restringir los permisos de la carpeta de cuarentena del sistema. La validación del manifiesto sigue activa.')
        ,@('exact', 'interrompido (restaurável)', 'interrumpido (restaurable)')
        ,@('exact', 'falhou (restaurável)', 'falló (restaurable)')
        ,@('regex', '✔ Já estava no estado original: (.+)', '✔ Ya estaba en el estado original: $1')
        ,@('exact', 'Sem administrador, continuando só com a quarentena do seu usuário.', 'Sin administrador, continuando solo con la cuarentena de tu usuario.')
    )
    fr = @(
        ,@('exact', '"Categoria","Nivel","Item","Detalhe","Local"', '"Categorie","Niveau","Element","Detail","Emplacement"')
        ,@('exact', 'ANTI-PUP — SOMENTE LEITURA', 'ANTI-PUP — LECTURE SEULE')
        ,@('exact', 'Esta verificação apenas lê informações do PC. Nada será apagado, desativado ou alterado.', 'Cette vérification lit uniquement des informations du PC. Rien ne sera supprimé, désactivé ni modifié.')
        ,@('exact', 'Ela procura padrões conhecidos de adware, programas potencialmente indesejados (PUP) e sequestro de navegador.', 'Elle recherche des motifs connus d’’adware, de programmes potentiellement indésirables (PUP) et de détournement de navigateur.')
        ,@('exact', 'Isto não é um antivírus e não garante que o PC esteja limpo: a lista inicial é menor que a de um produto comercial.', 'Ce n’’est pas un antivirus et cela ne garantit pas que le PC est propre : la liste initiale est plus petite que celle d’’un produit commercial.')
        ,@('exact', '▲ Rodando sem administrador: algumas áreas do sistema podem ficar indisponíveis para leitura. A verificação continua.', '▲ Exécution sans droits d’’administrateur : certaines zones du système peuvent être illisibles. La vérification continue.')
        ,@('exact', '✔ Rodando com administrador: leitura completa das áreas verificadas.', '✔ Exécution en administrateur : lecture complète des zones vérifiées.')
        ,@('exact', 'Verificando programas instalados', 'Vérification des programmes installés')
        ,@('exact', 'Verificando inicialização', 'Vérification du démarrage')
        ,@('exact', 'Verificando tarefas agendadas', 'Vérification des tâches planifiées')
        ,@('exact', 'Verificando serviços', 'Vérification des services')
        ,@('exact', 'Verificando navegadores e extensões', 'Vérification des navigateurs et extensions')
        ,@('exact', 'Verificando atalhos do navegador', 'Vérification des raccourcis du navigateur')
        ,@('exact', 'Verificando hosts, proxy e DNS', 'Vérification de hosts, proxy et DNS')
        ,@('exact', 'Resumo da verificação Anti-PUP', 'Résumé de la vérification Anti-PUP')
        ,@('exact', 'Remover recomendado', 'Suppression recommandée')
        ,@('exact', 'Verificar com atenção', 'À vérifier attentivement')
        ,@('exact', 'Informação', 'Information')
        ,@('exact', 'Programas instalados', 'Programmes installés')
        ,@('exact', 'Inicialização', 'Démarrage')
        ,@('exact', 'Tarefas agendadas', 'Tâches planifiées')
        ,@('exact', 'Serviços', 'Services')
        ,@('exact', 'Navegador', 'Navigateur')
        ,@('exact', 'Extensões do navegador', 'Extensions du navigateur')
        ,@('exact', 'Políticas do navegador', 'Stratégies du navigateur')
        ,@('exact', 'Atalhos', 'Raccourcis')
        ,@('exact', 'Rede e sistema', 'Réseau et système')
        ,@('regex', 'Padrão conhecido de adware/PUP detectado: (.+)\.', 'Motif connu d’’adware/PUP détecté : $1.')
        ,@('exact', 'Executável em pasta temporária ou do usuário (Temp/AppData): confira se você reconhece este item.', 'Exécutable dans un dossier temporaire ou utilisateur (Temp/AppData) : vérifiez si vous reconnaissez cet élément.')
        ,@('exact', 'Arquivo executável ou script direto na pasta de inicialização: confira se você reconhece este item.', 'Fichier exécutable ou script directement dans le dossier de démarrage : vérifiez si vous reconnaissez cet élément.')
        ,@('exact', 'Extensão instalada fora da loja oficial do navegador (update_url diferente): confira se você a instalou.', 'Extension installée hors de la boutique officielle du navigateur (update_url différent) : vérifiez si vous l’’avez installée.')
        ,@('exact', 'Extensão sem assinatura do Firefox: confira se você a instalou.', 'Extension Firefox non signée : vérifiez si vous l’’avez installée.')
        ,@('regex', 'Página inicial configurada: (.+)', 'Page d’’accueil configurée : $1')
        ,@('regex', 'Buscador configurado: (.+)', 'Moteur de recherche configuré : $1')
        ,@('regex', 'Página de abertura configurada: (.+)', 'Page d’’ouverture configurée : $1')
        ,@('exact', 'Política de navegador definida no Registro: confira se foi você ou a empresa que a definiu.', 'Stratégie de navigateur définie dans le Registre : vérifiez si c’’est vous ou l’’entreprise qui l’’avez définie.')
        ,@('regex', 'Atalho do navegador abre um endereço automaticamente: (.+)', 'Le raccourci du navigateur ouvre automatiquement une adresse : $1')
        ,@('regex', 'Entrada ativa no arquivo hosts: (.+)', 'Entrée active dans le fichier hosts : $1')
        ,@('exact', 'Entradas no hosts podem redirecionar sites. Confira se você reconhece cada uma.', 'Les entrées hosts peuvent rediriger des sites. Vérifiez si vous reconnaissez chacune d’’elles.')
        ,@('exact', 'Nenhuma entrada ativa fora do padrão foi encontrada no arquivo hosts.', 'Aucune entrée active non standard n’’a été trouvée dans le fichier hosts.')
        ,@('regex', 'Item reconhecido: (.+)\. Programa conhecido e legítimo; confira apenas se foi você que instalou\.', 'Élément reconnu : $1. Programme connu et légitime ; vérifiez seulement que vous l’’avez installé.')
        ,@('regex', 'Programa conhecido por mostrar propaganda e iniciar junto com o Windows: (.+)\. Mantenha apenas se você usa de propósito\.', 'Programme connu pour afficher de la publicité et démarrer avec Windows : $1. Gardez-le seulement si vous l’’utilisez volontairement.')
        ,@('regex', 'Entrada conhecida do Docker Desktop no arquivo hosts: (.+)\. É criada pelo Docker para os contêineres alcançarem o PC\.', 'Entrée connue de Docker Desktop dans le fichier hosts : $1. Docker la crée pour que les conteneurs atteignent le PC.')
        ,@('regex', 'Proxy do Windows ligado: (.+)', 'Proxy Windows activé : $1')
        ,@('exact', 'Um proxy ligado pode redirecionar sua navegação. Confira se foi você ou a empresa que o ligou.', 'Un proxy activé peut rediriger votre navigation. Vérifiez si c’’est vous ou l’’entreprise qui l’’avez activé.')
        ,@('exact', 'Proxy do Windows desligado.', 'Proxy Windows désactivé.')
        ,@('regex', 'Servidores DNS configurados: (.+)', 'Serveurs DNS configurés : $1')
        ,@('regex', '(\d+) extensões verificadas neste navegador\.', '$1 extensions vérifiées dans ce navigateur.')
        ,@('exact', 'Não foi possível ler as preferências deste perfil (navegador aberto ou arquivo protegido).', 'Impossible de lire les préférences de ce profil (navigateur ouvert ou fichier protégé).')
        ,@('exact', 'Não foi possível ler a lista de extensões deste perfil.', 'Impossible de lire la liste d’’extensions de ce profil.')
        ,@('exact', 'A lista de tarefas agendadas não pôde ser lida neste Windows.', 'La liste des tâches planifiées n’’a pas pu être lue sur ce Windows.')
        ,@('exact', 'A lista de serviços não pôde ser lida neste Windows.', 'La liste des services n’’a pas pu être lue sur ce Windows.')
        ,@('regex', 'Limite de leitura atingido nesta área; mostrando os primeiros (\d+) itens\.', 'Limite de lecture atteinte dans cette zone ; affichage des $1 premiers éléments.')
        ,@('regex', 'Remover recomendado: (\d+)', 'Suppression recommandée : $1')
        ,@('regex', 'Verificar com atenção: (\d+)', 'À vérifier attentivement : $1')
        ,@('regex', 'Informação: (\d+)', 'Information : $1')
        ,@('regex', 'Total de achados: (\d+)', 'Total des éléments trouvés : $1')
        ,@('exact', '✔ Nenhum padrão conhecido nem item suspeito foi encontrado nesta verificação. Isso não é garantia de que o PC esteja limpo.', '✔ Aucun motif connu ni élément suspect n’’a été trouvé dans cette vérification. Cela ne garantit pas que le PC est propre.')
        ,@('exact', 'Principais achados:', 'Principaux éléments trouvés :')
        ,@('regex', 'Mostrando os primeiros (\d+) achados\. A lista completa está no relatório\.', 'Affichage des $1 premiers éléments. La liste complète est dans le rapport.')
        ,@('regex', '✔ Relatório salvo em: (.+)', '✔ Rapport enregistré dans : $1')
        ,@('regex', '✔ CSV salvo em: (.+)', '✔ CSV enregistré dans : $1')
        ,@('exact', '▲ Não foi possível salvar o relatório HTML. O resumo acima continua válido.', '▲ Impossible d’’enregistrer le rapport HTML. Le résumé ci-dessus reste valable.')
        ,@('exact', '▲ Não foi possível salvar o CSV. O resumo acima continua válido.', '▲ Impossible d’’enregistrer le CSV. Le résumé ci-dessus reste valable.')
        ,@('exact', 'Nada foi apagado, desativado ou alterado nesta verificação.', 'Rien n’’a été supprimé, désactivé ni modifié lors de cette vérification.')
        ,@('exact', 'Verificação Anti-PUP — Central do Pc', 'Vérification Anti-PUP — Central do Pc')
        ,@('exact', 'Verificação Anti-PUP (somente leitura)', 'Vérification Anti-PUP (lecture seule)')
        ,@('exact', 'Achados da verificação', 'Éléments trouvés')
        ,@('exact', 'Categoria', 'Catégorie')
        ,@('exact', 'Nível', 'Niveau')
        ,@('exact', 'Item encontrado', 'Élément trouvé')
        ,@('exact', 'Detalhe', 'Détail')
        ,@('exact', 'Local encontrado', 'Emplacement trouvé')
        ,@('exact', 'Nenhum achado registrado.', 'Aucun élément enregistré.')
        ,@('exact', 'Como ler este relatório', 'Comment lire ce rapport')
        ,@('exact', '«Remover recomendado» significa padrão conhecido de adware/PUP. «Verificar com atenção» é heurística: pode ser legítimo, confira se você reconhece. «Informação» é só contexto.', '« Suppression recommandée » signifie un motif connu d’’adware/PUP. « À vérifier attentivement » est une heuristique : cela peut être légitime, vérifiez si vous le reconnaissez. « Information » n’’est que du contexte.')
        ,@('exact', 'Esta verificação não apagou, desativou nem alterou nada. Ela não é um antivírus e não garante que o PC esteja limpo.', 'Cette vérification n’’a rien supprimé, désactivé ni modifié. Ce n’’est pas un antivirus et elle ne garantit pas que le PC est propre.')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4}) às (\d{2}:\d{2})', 'Généré le $1/$2/$3 à $4')
        ,@('exact', 'Central do Pc • DevFeraBoy < / > • Gerado por AntiPUP-PC.ps1 • verificação somente leitura', 'Central do Pc • DevFeraBoy < / > • Généré par AntiPUP-PC.ps1 • vérification en lecture seule')
        ,@('exact', 'ANTI-PUP — QUARENTENA REVERSÍVEL', 'ANTI-PUP — QUARANTAINE RÉVERSIBLE')
        ,@('exact', 'A verificação só lê. Depois, itens de padrão conhecido podem ir para quarentena reversível, com backup e restauração. Nada é apagado permanentemente.', 'La vérification ne fait que lire. Ensuite, les éléments de motif connu peuvent aller en quarantaine réversible, avec sauvegarde et restauration. Rien n’’est supprimé définitivement.')
        ,@('exact', '✔ Rodando com administrador: leitura completa e quarentena de itens do sistema liberada.', '✔ Exécution en administrateur : lecture complète et quarantaine des éléments système activée.')
        ,@('exact', '▲ Rodando sem administrador: a verificação continua; itens do sistema não entram na quarentena.', '▲ Exécution sans administrateur : la vérification continue ; les éléments système n’’entrent pas en quarantaine.')
        ,@('exact', 'Ação manual: desinstale em Configurações > Aplicativos. A Central não desinstala programas automaticamente.', 'Action manuelle : désinstallez-le dans Paramètres > Applications. Central ne désinstalle pas les programmes automatiquement.')
        ,@('exact', 'Correção manual no navegador: confira a página inicial, a página de abertura e o buscador nas configurações do navegador.', 'Correction manuelle dans le navigateur : vérifiez la page d’’accueil, la page d’’ouverture et le moteur de recherche dans les paramètres du navigateur.')
        ,@('exact', 'Correção manual: remova a extensão nas configurações do navegador.', 'Correction manuelle : supprimez l’’extension dans les paramètres du navigateur.')
        ,@('exact', 'Quarentena reversível', 'Quarantaine réversible')
        ,@('exact', 'Só itens de padrão conhecido entram na quarentena. Itens «Verificar com atenção» nunca são removidos automaticamente.', 'Seuls les éléments de motif connu entrent en quarantaine. Les éléments « À vérifier attentivement » ne sont jamais supprimés automatiquement.')
        ,@('regex', 'Itens de ação manual \(não entram na quarentena\): (\d+)', 'Éléments d’’action manuelle (n’’entrent pas en quarantaine) : $1')
        ,@('exact', '✔ Nenhum item acionável para quarentena. Nada precisa ser feito.', '✔ Aucun élément actionnable pour la quarantaine. Rien à faire.')
        ,@('regex', 'Itens acionáveis para quarentena: (\d+)', 'Éléments actionnables pour la quarantaine : $1')
        ,@('exact', 'Sem administrador: itens do sistema serão pulados. Rode pelo painel ou como administrador para incluí-los.', 'Sans administrateur : les éléments système seront ignorés. Lancez depuis le panneau ou en administrateur pour les inclure.')
        ,@('exact', 'Quer colocar itens em quarentena reversível? (S/N)', 'Mettre des éléments en quarantaine réversible ? (O/N)')
        ,@('exact', 'Seleção cancelada. Nada foi alterado.', 'Sélection annulée. Rien n’’a été modifié.')
        ,@('exact', 'Digite TODOS ou os números separados por vírgula (ex.: 1,3):', 'Saisissez TODOS ou les numéros séparés par des virgules (ex. : 1,3) :')
        ,@('exact', 'Seleção inválida. Tente de novo.', 'Sélection invalide. Réessayez.')
        ,@('exact', 'Resumo do que será feito (tudo reversível, com backup):', 'Résumé de ce qui sera fait (tout réversible, avec sauvegarde) :')
        ,@('exact', 'remover o valor do Registro (backup no manifesto e .reg)', 'supprimer la valeur du Registre (sauvegarde dans le manifeste et .reg)')
        ,@('exact', 'mover o arquivo para a quarentena', 'déplacer le fichier en quarantaine')
        ,@('exact', 'mover a extensão para a quarentena', 'déplacer l’’extension en quarantaine')
        ,@('exact', 'desativar a tarefa agendada (backup XML)', 'désactiver la tâche planifiée (sauvegarde XML)')
        ,@('exact', 'parar e desativar o serviço (estado original registrado)', 'arrêter et désactiver le service (état d’’origine enregistré)')
        ,@('exact', 'remover a linha do arquivo hosts (backup integral guardado)', 'supprimer la ligne du fichier hosts (sauvegarde complète conservée)')
        ,@('exact', 'desativar o proxy (valores originais registrados)', 'désactiver le proxy (valeurs d’’origine enregistrées)')
        ,@('exact', 'Feche o navegador antes de continuar, para as extensões não ficarem presas.', 'Fermez le navigateur avant de continuer, pour que les extensions ne restent pas verrouillées.')
        ,@('exact', 'Para confirmar, digite QUARENTENA (a mesma palavra nos quatro idiomas):', 'Pour confirmer, saisissez QUARENTENA (le même mot dans les quatre langues) :')
        ,@('exact', 'Confirmação não confere. Nada foi alterado.', 'La confirmation ne correspond pas. Rien n’’a été modifié.')
        ,@('exact', 'Tentando criar um ponto de restauração antes de agir...', 'Tentative de création d’’un point de restauration avant d’’agir...')
        ,@('exact', '✔ Ponto de restauração criado.', '✔ Point de restauration créé.')
        ,@('exact', '▲ Não foi possível criar o ponto de restauração (pode estar desativado ou já existir um recente).', '▲ Impossible de créer le point de restauration (il peut être désactivé ou un récent peut déjà exister).')
        ,@('exact', 'Continuar mesmo sem ponto de restauração? (S/N)', 'Continuer même sans point de restauration ? (O/N)')
        ,@('exact', 'Sem administrador, o ponto de restauração não pode ser criado. A quarentena continua reversível pelo manifesto.', 'Sans administrateur, le point de restauration ne peut pas être créé. La quarantaine reste réversible via le manifeste.')
        ,@('exact', 'Resultado da quarentena:', 'Résultat de la quarantaine :')
        ,@('regex', '✔ Quarentena feita: (.+)', '✔ Quarantaine effectuée : $1')
        ,@('regex', '✖ Falhou: (.+)', '✖ Échec : $1')
        ,@('regex', '▲ Pulado: (.+)', '▲ Ignoré : $1')
        ,@('exact', 'precisa de administrador', 'nécessite un administrateur')
        ,@('exact', 'arquivo ou pasta não encontrado', 'fichier ou dossier introuvable')
        ,@('exact', 'caminho protegido do Windows', 'chemin Windows protégé')
        ,@('exact', 'link simbólico ou reparse point não é movido', 'le lien symbolique ou reparse point n’’est pas déplacé')
        ,@('exact', 'tamanho acima do limite de segurança', 'taille au-dessus de la limite de sécurité')
        ,@('exact', 'já existe item no destino', 'un élément existe déjà à la destination')
        ,@('exact', 'ação manual', 'action manuelle')
        ,@('regex', 'Quarentena guardada em: (.+)', 'Quarantaine conservée dans : $1')
        ,@('exact', 'Para desfazer, use Restaurar-Quarentena.bat na pasta anti-pup.', 'Pour annuler, utilisez Restaurar-Quarentena.bat dans le dossier anti-pup.')
        ,@('exact', 'Nada foi apagado permanentemente.', 'Rien n’’a été supprimé définitivement.')
        ,@('exact', 'Restaurar quarentena do Anti-PUP', 'Restaurer la quarantaine Anti-PUP')
        ,@('exact', '✔ Nenhuma sessão de quarentena foi encontrada. Nada para restaurar.', '✔ Aucune session de quarantaine trouvée. Rien à restaurer.')
        ,@('exact', 'Sessões de quarentena encontradas:', 'Sessions de quarantaine trouvées :')
        ,@('regex', '(\d+) itens \((\d+) restauráveis\)', '$1 éléments ($2 restaurables)')
        ,@('exact', 'Digite o número da sessão (ENTER cancela):', 'Saisissez le numéro de la session (ENTRÉE annule) :')
        ,@('exact', 'Itens da sessão:', 'Éléments de la session :')
        ,@('exact', 'restaurável', 'restaurable')
        ,@('exact', 'já restaurado', 'déjà restauré')
        ,@('exact', 'Para confirmar a restauração, digite RESTAURAR:', 'Pour confirmer la restauration, saisissez RESTAURAR :')
        ,@('regex', '▲ Item já restaurado, ignorado: (.+)', '▲ Élément déjà restauré, ignoré : $1')
        ,@('regex', '✔ Restaurado: (.+)', '✔ Restauré : $1')
        ,@('regex', '✖ Falha ao restaurar: (.+)', '✖ Échec de la restauration : $1')
        ,@('exact', 'Item não está mais na quarentena ou já foi restaurado.', 'L’’élément n’’est plus en quarantaine ou a déjà été restauré.')
        ,@('exact', 'Restauração concluída.', 'Restauration terminée.')
        ,@('exact', 'A verificação em si não apagou nem alterou nada. Qualquer quarentena é reversível pelo Restaurar-Quarentena.bat.', 'La vérification elle-même n’’a rien supprimé ni modifié. Toute quarantaine est réversible via Restaurar-Quarentena.bat.')
        ,@('exact', 'Verificação Anti-PUP', 'Vérification Anti-PUP')
        ,@('exact', 'A verificação em si não apagou nem alterou nada. Itens de padrão conhecido podem ir para quarentena reversível, com backup e restauração. Ela não é um antivírus e não garante que o PC esteja limpo.', 'La vérification elle-même n’’a rien supprimé ni modifié. Les éléments de motif connu peuvent aller en quarantaine réversible, avec sauvegarde et restauration. Ce n’’est pas un antivirus et elle ne garantit pas que le PC est propre.')
        ,@('exact', 'Central do Pc • DevFeraBoy < / > • Gerado por AntiPUP-PC.ps1 • quarentena reversível', 'Central do Pc • DevFeraBoy < / > • Généré par AntiPUP-PC.ps1 • quarantaine réversible')
        ,@('exact', 'A permissão de administrador foi cancelada ou não pôde ser solicitada.', 'L’’autorisation d’’administrateur a été annulée ou n’’a pas pu être demandée.')
        ,@('exact', 'ENTER para sair', 'ENTRÉE pour quitter')
        ,@('exact', 'Sem administrador, a restauração lê só a quarentena do seu usuário. Sessões do sistema ficam escondidas e itens do sistema são recusados.', 'Sans administrateur, la restauration ne lit que la quarantaine de votre utilisateur. Les sessions système restent masquées et les éléments système sont refusés.')
        ,@('exact', 'Com administrador, a restauração lê só a quarentena do sistema. A quarentena do usuário nunca é lida com elevação.', 'En administrateur, la restauration ne lit que la quarantaine système. La quarantaine utilisateur n’’est jamais lue avec élévation.')
        ,@('exact', 'item do manifesto recusado pela validação de segurança', 'élément du manifeste refusé par la validation de sécurité')
        ,@('exact', 'backup .reg falhou; o valor não foi removido', 'la sauvegarde .reg a échoué ; la valeur n’’a pas été supprimée')
        ,@('exact', '▲ Não foi possível restringir as permissões da pasta de quarentena do sistema. A validação do manifesto continua ativa.', '▲ Impossible de restreindre les autorisations du dossier de quarantaine système. La validation du manifeste reste active.')
        ,@('exact', 'interrompido (restaurável)', 'interrompu (restaurable)')
        ,@('exact', 'falhou (restaurável)', 'échec (restaurable)')
        ,@('regex', '✔ Já estava no estado original: (.+)', '✔ Déjà dans l’’état d’’origine : $1')
        ,@('exact', 'Sem administrador, continuando só com a quarentena do seu usuário.', 'Sans administrateur, poursuite avec votre quarantaine utilisateur uniquement.')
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
function Sinalizar-Prompt {
    # Avisa o painel da Central que estamos esperando resposta (mesmo marcador
    # das outras ferramentas); sem isso o painel recusa o clique em S/N/1.
    if ($env:CENTRAL_PC_TOOL) { try { [Console]::Out.WriteLine('[[CENTRAL_PROMPT]]'); [Console]::Out.Flush() } catch {} }
}
function Ler-Resposta {
    Sinalizar-Prompt
    return (Read-Host)
}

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
        $continuarSemElevar = $false
        try {
            Start-Process powershell.exe -Verb RunAs -ArgumentList ($partes -join ' ') -ErrorAction Stop
        } catch {
            Write-Host "  A permissão de administrador foi cancelada ou não pôde ser solicitada." -ForegroundColor Red
            if ($Restaurar) {
                # Sem elevação a restauração continua, mas lê SÓ a quarentena
                # do usuário e recusa itens do sistema (ver fluxo abaixo).
                Write-Host "  Sem administrador, continuando só com a quarentena do seu usuário." -ForegroundColor Red
                $continuarSemElevar = $true
            } else {
                Write-Host "  ENTER para sair" -ForegroundColor White
                Sinalizar-Prompt
                Read-Host | Out-Null
                return
            }
        }
        if (-not $continuarSemElevar) { return }
    }
}

$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference    = 'SilentlyContinue'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

# ---------------------------------------------------------------- utilidades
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
function Titulo($t) { Update-CentralLanguage; Write-Host ""; Write-Host "  ▌ $t" -ForegroundColor Red }
function Limitar-Texto($s, $max = 400) {
    $t = ([string]$s).Trim()
    if ($t.Length -gt $max) { return $t.Substring(0, $max) + '…' }
    return $t
}

$script:Achados = New-Object System.Collections.ArrayList
$script:AchadosVistos = @{}
$script:MaxAchados = 500
function Add-Achado($Categoria, $Nivel, $Item, $Detalhe, $Local, $Acao = $null) {
    if ($script:Achados.Count -ge $script:MaxAchados) { return }
    $itemTxt = Limitar-Texto $Item 220
    if (-not $itemTxt) { $itemTxt = '-' }
    $chaveAcao = ''
    if ($Acao) { $chaveAcao = "$($Acao.Tipo)|$($Acao.Nome)|$($Acao.Origem)" }
    $chave = "$Categoria|$Nivel|$itemTxt|$Local|$chaveAcao"
    if ($script:AchadosVistos.ContainsKey($chave)) { return }
    $script:AchadosVistos[$chave] = $true
    $ordem = switch ($Nivel) { 'Remover recomendado' { 0 } 'Verificar com atenção' { 1 } default { 2 } }
    [void]$script:Achados.Add([pscustomobject]@{
        Categoria = $Categoria; Nivel = $Nivel; Item = $itemTxt
        Detalhe = (Limitar-Texto $Detalhe 700); Local = (Limitar-Texto $Local 400); Ordem = $ordem
        Acao = $Acao
    })
}

# Lista embutida e conservadora de padrões conhecidos de adware/PUP/hijacker.
# Nome exibido + regex de detecção (sem marca, textos ou banco de terceiros).
$script:PadroesConhecidos = @(
    @{ Nome = 'Ask Toolbar';    Regex = '(^|[^a-z0-9])ask\.com([^a-z0-9]|$)|ask\s*toolbar|asksearch' }
    @{ Nome = 'Babylon';        Regex = 'babylon(?![.]?js\b)|babylon\.(com|net)|babylon\s*(toolbar|search|translator)' }
    @{ Nome = 'Conduit';        Regex = 'conduit' }
    @{ Nome = 'Search Protect'; Regex = 'search\s*protect' }
    @{ Nome = 'Delta Search';   Regex = 'delta\s*(search|toolbar|homes)' }
    @{ Nome = 'Trovi';          Regex = 'trovi' }
    @{ Nome = 'iStartSurf';     Regex = 'istartsurf' }
    @{ Nome = 'Sweet-Page';     Regex = 'sweet[-\s]?page' }
    @{ Nome = 'Hao123';         Regex = 'hao123' }
    @{ Nome = 'Snap.do';        Regex = 'snap\.do' }
    @{ Nome = 'Omiga';          Regex = 'omiga' }
    @{ Nome = 'FunMoods';       Regex = 'funmoods' }
    @{ Nome = 'Incredibar';     Regex = 'incredibar' }
    @{ Nome = 'MySearchDial';   Regex = 'mysearchdial' }
    @{ Nome = 'WebsSearches';   Regex = 'webssearches' }
    @{ Nome = 'Qone8';          Regex = 'qone8' }
    @{ Nome = 'v9';             Regex = '(^|[^a-z0-9])v9([^a-z0-9]|$)|v9\.com' }
)
function Test-PadraoConhecido($texto) {
    if (-not $texto) { return $null }
    $t = [string]$texto
    foreach ($p in $script:PadroesConhecidos) {
        if ($t -match $p.Regex) { return $p.Nome }
    }
    return $null
}
function Test-TempAppData($texto) {
    if (-not $texto) { return $false }
    return ([string]$texto) -match '(?i)\\AppData\\|\\Temp\\|\\Temporary Internet Files\\'
}
function Detalhe-Padrao($nomePadrao) { return "Padrão conhecido de adware/PUP detectado: $nomePadrao." }
# Programas conhecidos e legitimos que costumam cair na heuristica de Temp/AppData:
# viram apenas Informacao, com nota de reconhecido (nao e garantia de seguranca).
$script:Reconhecidos = @(
    @{ Nome = 'Figma';  Regex = '(?i)figma' }
    @{ Nome = 'Docker'; Regex = '(?i)docker' }
)
# Programas legitimos, mas conhecidos por propaganda e inicializacao insistente:
# continuam em Verificar com atencao, com o motivo explicado.
$script:AtencaoConhecidos = @(
    @{ Nome = 'WPS Office'; Regex = '(?i)wps|kingsoft' }
    @{ Nome = 'TeraBox';    Regex = '(?i)terabox' }
)
function Get-ClassificacaoHeuristica($texto, $detalhePadrao) {
    $t = [string]$texto
    foreach ($r in $script:Reconhecidos) {
        if ($t -match $r.Regex) {
            return @{ Nivel = 'Informação'; Detalhe = "Item reconhecido: $($r.Nome). Programa conhecido e legítimo; confira apenas se foi você que instalou." }
        }
    }
    foreach ($a in $script:AtencaoConhecidos) {
        if ($t -match $a.Regex) {
            return @{ Nivel = 'Verificar com atenção'; Detalhe = "Programa conhecido por mostrar propaganda e iniciar junto com o Windows: $($a.Nome). Mantenha apenas se você usa de propósito." }
        }
    }
    return @{ Nivel = 'Verificar com atenção'; Detalhe = $detalhePadrao }
}

$script:Shell = $null
function Get-AtalhoInfo($caminho) {
    try {
        if (-not $script:Shell) { $script:Shell = New-Object -ComObject WScript.Shell }
        $atalho = $script:Shell.CreateShortcut($caminho)
        return @{ Target = [string]$atalho.TargetPath; Arguments = [string]$atalho.Arguments }
    } catch { return $null }
}

# ---------------------------------------------------------------- quarentena reversível
# Nada é apagado permanentemente: mover, desativar ou remover valor sempre com
# backup + manifesto gravado ANTES da ação (write-ahead) + restauração.
$script:QuarentenaVersao = '1.1.1'
function Get-QuarentenaRaizes {
    # SEGURANÇA: processo elevado lê SÓ a quarentena do sistema (ProgramData,
    # pasta com ACL de administradores). A quarentena do usuário
    # (%LOCALAPPDATA%) é gravável por qualquer programa do usuário e NUNCA é
    # lida com elevação — um manifesto forjado ali viraria administrador.
    # Sem elevação, lê só a do usuário e recusa itens do sistema.
    if ($isAdmin -and $env:ProgramData) { return @((Join-Path $env:ProgramData 'CentralDoPc\Quarentena')) }
    if ($env:LOCALAPPDATA) { return @((Join-Path $env:LOCALAPPDATA 'CentralDoPc\Quarentena')) }
    return @()
}
function Protect-PastaQuarentenaSistema($raiz) {
    # Restringe CentralDoPc e Quarentena em ProgramData: só Administradores e
    # SYSTEM com controle total, sem herança e sem escrita de Usuários.
    # Retorna $true se a ACL foi aplicada; $false = fallback relatado.
    try {
        $pai = Split-Path -Parent $raiz
        foreach ($pasta in @($pai, $raiz)) {
            if (-not (Test-Path -LiteralPath $pasta)) { New-Item -ItemType Directory -Path $pasta -Force -ErrorAction Stop | Out-Null }
            & icacls.exe $pasta /inheritance:r /grant:r '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-18:(OI)(CI)F' /q 2>$null | Out-Null
            if ($LASTEXITCODE -ne 0) { return $false }
        }
        return $true
    } catch { return $false }
}
function Get-QuarentenaRaizAtual {
    if ($isAdmin -and $env:ProgramData) { return (Join-Path $env:ProgramData 'CentralDoPc\Quarentena') }
    return (Join-Path $env:LOCALAPPDATA 'CentralDoPc\Quarentena')
}
function Save-Manifesto($sessaoDir, $manifesto) {
    $destino = Join-Path $sessaoDir 'manifesto.json'
    $temporario = Join-Path $sessaoDir 'manifesto.json.tmp'
    $json = $manifesto | ConvertTo-Json -Depth 8
    [IO.File]::WriteAllText($temporario, $json, (New-Object System.Text.UTF8Encoding($true)))
    Move-Item -LiteralPath $temporario -Destination $destino -Force -ErrorAction Stop
}
function Add-LogQuarentena($sessaoDir, $texto) {
    try {
        $linha = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $texto + "`r`n"
        [IO.File]::AppendAllText((Join-Path $sessaoDir 'log.txt'), $linha, (New-Object System.Text.UTF8Encoding($true)))
    } catch {}
}
function Test-DentroDe($filho, $pai) {
    try {
        $f = [IO.Path]::GetFullPath([string]$filho).TrimEnd('\')
        $p = [IO.Path]::GetFullPath([string]$pai).TrimEnd('\')
        return ($f -eq $p -or $f.StartsWith($p + '\', [StringComparison]::OrdinalIgnoreCase))
    } catch { return $false }
}
function Test-CaminhoProtegido($caminho) {
    if (-not $caminho) { return $true }
    if ($env:SystemRoot -and (Test-DentroDe $caminho $env:SystemRoot)) { return $true }
    if ($env:windir -and (Test-DentroDe $caminho $env:windir)) { return $true }
    return $false
}
function Get-NomeSeguro($nome) {
    $limpo = ([string]$nome) -replace '[^\w\-. ]', '_'
    $limpo = $limpo.Trim(' ', '.')
    if (-not $limpo) { $limpo = 'item' }
    if ($limpo.Length -gt 60) { $limpo = $limpo.Substring(0, 60) }
    return $limpo
}
function ConvertTo-Selecao($texto, $total) {
    $t = ([string]$texto).Trim()
    if (-not $t) { return $null }
    if ($t -match '(?i)^(todos|todas|all|todo|tous)$') { return @(1..$total) }
    $numeros = @()
    foreach ($parte in ($t -split '[,;\s]+')) {
        if (-not $parte) { continue }
        $n = 0
        if (-not [int]::TryParse($parte, [ref]$n)) { return $null }
        if ($n -lt 1 -or $n -gt $total) { return $null }
        if ($numeros -notcontains $n) { $numeros += $n }
    }
    if ($numeros.Count -eq 0) { return $null }
    return @($numeros | Sort-Object)
}
function Confirmar-SN($pergunta) {
    Update-CentralLanguage
    Write-Host "  $pergunta" -ForegroundColor White -NoNewline
    $resposta = Ler-Resposta
    return (([string]$resposta).Trim() -match '(?i)^(s|sim|y|yes|si|sí|oui)$')
}
function Get-DescricaoAcao($tipo) {
    switch ($tipo) {
        'registro-valor' { return 'remover o valor do Registro (backup no manifesto e .reg)' }
        'arquivo'        { return 'mover o arquivo para a quarentena' }
        'extensao'       { return 'mover a extensão para a quarentena' }
        'tarefa'         { return 'desativar a tarefa agendada (backup XML)' }
        'servico'        { return 'parar e desativar o serviço (estado original registrado)' }
        'hosts'          { return 'remover a linha do arquivo hosts (backup integral guardado)' }
        'proxy'          { return 'desativar o proxy (valores originais registrados)' }
        default          { return 'ação manual' }
    }
}
function Exportar-Reg($chaveLabel, $arquivo) {
    try {
        $chaveReg = ([string]$chaveLabel) -replace '^HKCU\\', 'HKEY_CURRENT_USER\' -replace '^HKLM\\', 'HKEY_LOCAL_MACHINE\'
        & reg.exe export $chaveReg $arquivo /y 2>$null | Out-Null
        return (Test-Path -LiteralPath $arquivo)
    } catch { return $false }
}
function Get-TipoValorRegistro($chavePath, $nome) {
    try { return (Get-Item -LiteralPath $chavePath -ErrorAction Stop).GetValueKind($nome).ToString() } catch { return 'String' }
}
function Set-ValorRegistro($chavePath, $nome, $valor, $tipoValor) {
    if (-not (Test-Path -LiteralPath $chavePath)) { New-Item -Path $chavePath -Force -ErrorAction Stop | Out-Null }
    $tipo = 'String'
    if ($tipoValor -in @('String', 'ExpandString', 'DWord', 'QWord', 'MultiString', 'Binary')) { $tipo = $tipoValor }
    $valorFinal = $valor
    if ($tipo -eq 'Binary' -and $valor -is [string]) { $valorFinal = [Convert]::FromBase64String($valor) }
    if ($tipo -eq 'MultiString') { $valorFinal = @(@($valor) | ForEach-Object { [string]$_ }) }
    if ($tipo -eq 'DWord') { $valorFinal = [int]$valor }
    if ($tipo -eq 'QWord') { $valorFinal = [long]$valor }
    New-ItemProperty -LiteralPath $chavePath -Name $nome -Value $valorFinal -PropertyType $tipo -Force -ErrorAction Stop | Out-Null
}
function Test-ItemMovivel($origem) {
    # Retorna $null se pode mover, ou o motivo (frase PT) para pular.
    if (-not $origem -or -not (Test-Path -LiteralPath $origem)) { return 'arquivo ou pasta não encontrado' }
    if (Test-CaminhoProtegido $origem) { return 'caminho protegido do Windows' }
    $item = Get-Item -LiteralPath $origem -Force -ErrorAction Stop
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { return 'link simbólico ou reparse point não é movido' }
    if ($item.PSIsContainer) {
        $arquivos = @(Get-ChildItem -LiteralPath $origem -Recurse -File -Force -ErrorAction SilentlyContinue | Select-Object -First 5001)
        if ($arquivos.Count -gt 5000) { return 'tamanho acima do limite de segurança' }
        $total = ($arquivos | Measure-Object Length -Sum).Sum
        if ($total -gt 500MB) { return 'tamanho acima do limite de segurança' }
        foreach ($arq in $arquivos) {
            if ($arq.Attributes -band [IO.FileAttributes]::ReparsePoint) { return 'link simbólico ou reparse point não é movido' }
        }
    } else {
        if ($item.Length -gt 100MB) { return 'tamanho acima do limite de segurança' }
    }
    return $null
}

function Test-TextoSeguro($valor, $max) {
    if ($null -eq $valor) { return $false }
    $t = [string]$valor
    return ($t.Length -le $max -and $t -notmatch '[\x00-\x1F\x7F]')
}
function Get-ItemEhSistema($dados) {
    # Deriva do conteúdo, nunca confia no campo Sistema do manifesto.
    switch ([string]$dados.Tipo) {
        'registro-valor' { return ([string]$dados.ChavePath) -match '(?i)^HKLM:' }
        'arquivo' {
            $origem = [string]$dados.Origem
            if ($env:ProgramData -and (Test-DentroDe $origem $env:ProgramData)) { return $true }
            if ($env:PUBLIC -and (Test-DentroDe $origem $env:PUBLIC)) { return $true }
            return $false
        }
        'extensao' { return $false }
        'tarefa'   { return $true }
        'servico'  { return $true }
        'hosts'    { return $true }
        'proxy'    { return $false }
        default    { return $true }
    }
}
function Test-ManifestoItemValido($itemManifesto, $sessaoDir) {
    # Allowlist por tipo: manifesto é dado não confiável (pode ter sido
    # forjado). Retorna $null se válido, ou o motivo da recusa.
    $recusa = 'item do manifesto recusado pela validação de segurança'
    $dados = $itemManifesto.dados
    if (-not $dados) { return $recusa }
    $destinoRel = [string]$dados.DestinoRelativo
    switch ([string]$dados.Tipo) {
        'registro-valor' {
            $chave = [string]$dados.ChavePath
            $padraoChave = '(?i)^HK(CU|LM):\\SOFTWARE\\((WOW6432Node\\)?Microsoft\\Windows\\CurrentVersion\\Run(Once)?|Policies\\(Google\\Chrome|Microsoft\\Edge|BraveSoftware\\Brave)(\\(ExtensionInstallForcelist|RestoreOnStartupURLs))?)$'
            if ($chave -notmatch $padraoChave) { return $recusa }
            if (-not (Test-TextoSeguro $dados.Nome 255) -or -not ([string]$dados.Nome)) { return $recusa }
            if ([string]$dados.Nome -match '\\') { return $recusa }
            $tipoValor = [string]$dados.TipoValor
            if ($tipoValor -and $tipoValor -notin @('String', 'ExpandString', 'DWord', 'QWord', 'MultiString', 'Binary')) { return $recusa }
            if ($tipoValor -eq 'MultiString') {
                $linhas = @($dados.Valor)
                if ($linhas.Count -gt 64) { return $recusa }
                foreach ($linha in $linhas) { if (-not (Test-TextoSeguro $linha 2048)) { return $recusa } }
            } elseif ($tipoValor -in @('DWord', 'QWord')) {
                if ([string]$dados.Valor -notmatch '^-?\d{1,19}$') { return $recusa }
            } else {
                if (-not (Test-TextoSeguro $dados.Valor 8192)) { return $recusa }
            }
            if ($destinoRel -notmatch '^itens\\[^\\/:*?"<>|]+\.reg$') { return $recusa }
        }
        { $_ -in @('arquivo', 'extensao') } {
            $origem = [string]$dados.Origem
            if ($origem -notmatch '^[A-Za-z]:\\' -or -not (Test-TextoSeguro $origem 1024)) { return $recusa }
            if (Test-CaminhoProtegido $origem) { return $recusa }
            foreach ($protegida in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
                if ($protegida -and (Test-DentroDe $origem $protegida)) { return $recusa }
            }
            if ($destinoRel -notmatch '^itens\\[^\\/:*?"<>|]+$') { return $recusa }
            if (-not (Test-DentroDe (Join-Path $sessaoDir $destinoRel) $sessaoDir)) { return $recusa }
        }
        'tarefa' {
            if ([string]$dados.Nome -notmatch '^[^\\/:*?"<>|]{1,255}$') { return $recusa }
            $caminhoTarefa = [string]$dados.CaminhoTarefa
            if ($caminhoTarefa -notmatch '^\\([^\\/:*?"<>|]+\\)*$') { return $recusa }
            if ($caminhoTarefa -match '(?i)\\Microsoft\\') { return $recusa }
            if ($destinoRel -notmatch '^itens\\[^\\/:*?"<>|]+\.xml$') { return $recusa }
            if (-not (Test-DentroDe (Join-Path $sessaoDir $destinoRel) $sessaoDir)) { return $recusa }
        }
        'servico' {
            $nomeServico = [string]$dados.Nome
            if ($nomeServico -notmatch '^[A-Za-z0-9_.\-]{1,255}$') { return $recusa }
            $criticos = @('WinDefend', 'WdNisSvc', 'SecurityHealthService', 'wuauserv', 'BITS', 'CryptSvc', 'TrustedInstaller', 'RpcSs', 'RpcEptMapper', 'DcomLaunch', 'LSM', 'PlugPlay', 'Power', 'ProfSvc', 'Schedule', 'SENS', 'EventLog', 'SamSs', 'LanmanServer', 'LanmanWorkstation', 'Dhcp', 'Dnscache', 'NlaSvc', 'netprofm', 'WlanSvc', 'mpssvc', 'BFE', 'Winmgmt', 'Themes', 'AudioSrv', 'Spooler', 'wscsvc', 'UsoSvc', 'sppsvc')
            if ($nomeServico -in $criticos) { return $recusa }
            if ([string]$dados.StartModeOriginal -notin @('Auto', 'Manual', 'Disabled')) { return $recusa }
            if ([string]$dados.EstadoOriginal -notin @('Running', 'Stopped', 'Paused', '')) { return $recusa }
        }
        'hosts' {
            $linha = [string]$dados.Linha
            if (-not (Test-TextoSeguro $linha 255)) { return $recusa }
            if ($linha -notmatch '^\s*(\d{1,3}\.){3}\d{1,3}\s+[A-Za-z0-9_.\-]+(\s+[A-Za-z0-9_.\-]+)*\s*$' -and
                $linha -notmatch '^\s*[0-9A-Fa-f:]*:[0-9A-Fa-f:]+\s+[A-Za-z0-9_.\-]+(\s+[A-Za-z0-9_.\-]+)*\s*$') { return $recusa }
            if ($destinoRel -notmatch '^itens\\[^\\/:*?"<>|]+\.txt$') { return $recusa }
        }
        'proxy' {
            if ([string]$dados.ProxyEnable -notmatch '^[01]$') { return $recusa }
            if (-not (Test-TextoSeguro $dados.ProxyServer 1024)) { return $recusa }
            if (-not (Test-TextoSeguro $dados.AutoConfigURL 1024)) { return $recusa }
        }
        default { return $recusa }
    }
    return $null
}
function Get-ValorRegistroBruto($chavePath, $nome) {
    # Valor bruto, sem expandir variáveis de ambiente: REG_EXPAND_SZ volta
    # como estava e MultiString continua várias linhas.
    $chave = Get-Item -LiteralPath $chavePath -ErrorAction Stop
    $tipo = $chave.GetValueKind($nome).ToString()
    $bruto = $chave.GetValue($nome, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
    $valor = switch ($tipo) {
        'Binary'      { [Convert]::ToBase64String([byte[]]$bruto) }
        'MultiString' { @([string[]]$bruto) }
        'DWord'       { [long]$bruto }
        'QWord'       { [long]$bruto }
        default       { [string]$bruto }
    }
    return @{ Tipo = $tipo; Valor = $valor }
}
function Invoke-AcaoQuarentena($itemManifesto, $sessaoDir, $manifesto) {
    # Retorna 'feito' ou 'pulado:motivo'. Lança exceção em falha.
    $dados = $itemManifesto.dados
    if ($dados.Sistema -and -not $isAdmin) { return 'pulado:precisa de administrador' }
    switch ([string]$dados.Tipo) {
        'registro-valor' {
            $brutoRegistro = Get-ValorRegistroBruto $dados.ChavePath $dados.Nome
            $dados['TipoValor'] = $brutoRegistro.Tipo
            $dados['Valor'] = $brutoRegistro.Valor
            Save-Manifesto $sessaoDir $manifesto
            $arquivoReg = Join-Path $sessaoDir $dados.DestinoRelativo
            $exportou = Exportar-Reg $dados.ChaveLabel $arquivoReg
            if (-not $exportou -or -not (Test-Path -LiteralPath $arquivoReg) -or (Get-Item -LiteralPath $arquivoReg).Length -eq 0) {
                return 'pulado:backup .reg falhou; o valor não foi removido'
            }
            Remove-ItemProperty -LiteralPath $dados.ChavePath -Name $dados.Nome -ErrorAction Stop
            return 'feito'
        }
        { $_ -in @('arquivo', 'extensao') } {
            $motivo = Test-ItemMovivel $dados.Origem
            if ($motivo) { return "pulado:$motivo" }
            $destino = Join-Path $sessaoDir $dados.DestinoRelativo
            if (Test-Path -LiteralPath $destino) { return 'pulado:já existe item no destino' }
            Save-Manifesto $sessaoDir $manifesto
            Move-Item -LiteralPath $dados.Origem -Destination $destino -ErrorAction Stop
            return 'feito'
        }
        'tarefa' {
            $tarefa = Get-ScheduledTask -TaskName $dados.Nome -TaskPath $dados.CaminhoTarefa -ErrorAction Stop
            $arquivoXml = Join-Path $sessaoDir $dados.DestinoRelativo
            Export-ScheduledTask -TaskName $dados.Nome -TaskPath $dados.CaminhoTarefa -ErrorAction Stop |
                Out-File -LiteralPath $arquivoXml -Encoding UTF8 -ErrorAction Stop
            Save-Manifesto $sessaoDir $manifesto
            Disable-ScheduledTask -TaskName $dados.Nome -TaskPath $dados.CaminhoTarefa -ErrorAction Stop | Out-Null
            return 'feito'
        }
        'servico' {
            $servico = Get-CimInstance Win32_Service -Filter "Name = '$($dados.Nome -replace "'", "''")'" -ErrorAction Stop
            if (-not $servico) { return 'pulado:arquivo ou pasta não encontrado' }
            $dados['StartModeOriginal'] = [string]$servico.StartMode
            $dados['EstadoOriginal'] = [string]$servico.State
            $dados['DelayedAutoStart'] = [bool]$servico.DelayedAutoStart
            Save-Manifesto $sessaoDir $manifesto
            if ($servico.State -eq 'Running') { Stop-Service -Name $dados.Nome -Force -ErrorAction Stop }
            Set-Service -Name $dados.Nome -StartupType Disabled -ErrorAction Stop
            return 'feito'
        }
        'hosts' {
            $hostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
            if (-not (Test-Path -LiteralPath $hostsPath)) { return 'pulado:arquivo ou pasta não encontrado' }
            $backup = Join-Path $sessaoDir $dados.DestinoRelativo
            Copy-Item -LiteralPath $hostsPath -Destination $backup -Force -ErrorAction Stop
            Save-Manifesto $sessaoDir $manifesto
            $linhas = @([IO.File]::ReadAllLines($hostsPath))
            $mantidas = @($linhas | Where-Object { (($_ -split '#')[0].Trim()) -ne ([string]$dados.Linha) })
            if ($mantidas.Count -eq $linhas.Count) { return 'pulado:arquivo ou pasta não encontrado' }
            [IO.File]::WriteAllLines($hostsPath, [string[]]$mantidas, (New-Object System.Text.UTF8Encoding($false)))
            return 'feito'
        }
        'proxy' {
            Save-Manifesto $sessaoDir $manifesto
            $proxyPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
            Set-ItemProperty -LiteralPath $proxyPath -Name 'ProxyEnable' -Value 0 -ErrorAction Stop
            Remove-ItemProperty -LiteralPath $proxyPath -Name 'ProxyServer' -ErrorAction SilentlyContinue
            Remove-ItemProperty -LiteralPath $proxyPath -Name 'AutoConfigURL' -ErrorAction SilentlyContinue
            return 'feito'
        }
        default { return 'pulado:ação manual' }
    }
}
function Invoke-RestaurarItem($itemManifesto, $sessaoDir) {
    # Retorna 'restaurado', 'ja-original' ou 'pulado:motivo'. Lança em falha.
    $dados = $itemManifesto.dados
    $invalido = Test-ManifestoItemValido $itemManifesto $sessaoDir
    if ($invalido) { return "pulado:$invalido" }
    if ((Get-ItemEhSistema $dados) -and -not $isAdmin) { return 'pulado:precisa de administrador' }
    switch ([string]$dados.Tipo) {
        'registro-valor' {
            # Interrompido/falhou pode não ter removido nada: se o valor atual
            # já é o original, não há o que fazer.
            try {
                $atual = Get-ValorRegistroBruto $dados.ChavePath $dados.Nome
                $igual = ($atual.Tipo -eq [string]$dados.TipoValor) -and
                    ((@($atual.Valor) -join "`n") -eq (@($dados.Valor) -join "`n"))
                if ($igual) { return 'ja-original' }
            } catch {}
            Set-ValorRegistro $dados.ChavePath $dados.Nome $dados.Valor $dados.TipoValor
            return 'restaurado'
        }
        { $_ -in @('arquivo', 'extensao') } {
            $fonte = Join-Path $sessaoDir ([string]$dados.DestinoRelativo)
            if (-not (Test-DentroDe $fonte $sessaoDir)) { throw 'Destino fora da quarentena.' }
            if (-not (Test-Path -LiteralPath $fonte)) {
                if (Test-Path -LiteralPath $dados.Origem) { return 'ja-original' }
                return 'pulado:Item não está mais na quarentena ou já foi restaurado.'
            }
            $itemFonte = Get-Item -LiteralPath $fonte -Force -ErrorAction Stop
            if ($itemFonte.Attributes -band [IO.FileAttributes]::ReparsePoint) { return 'pulado:link simbólico ou reparse point não é movido' }
            if (Test-CaminhoProtegido $dados.Origem) { return 'pulado:caminho protegido do Windows' }
            if (Test-Path -LiteralPath $dados.Origem) { return 'pulado:já existe item no destino' }
            $pai = Split-Path -Parent ([string]$dados.Origem)
            if ($pai -and -not (Test-Path -LiteralPath $pai)) { New-Item -ItemType Directory -Path $pai -Force -ErrorAction Stop | Out-Null }
            Move-Item -LiteralPath $fonte -Destination $dados.Origem -ErrorAction Stop
            return 'restaurado'
        }
        'tarefa' {
            $tarefa = Get-ScheduledTask -TaskName $dados.Nome -TaskPath $dados.CaminhoTarefa -ErrorAction SilentlyContinue
            if ($tarefa) {
                if ([string]$tarefa.State -ne 'Disabled') { return 'ja-original' }
                Enable-ScheduledTask -TaskName $dados.Nome -TaskPath $dados.CaminhoTarefa -ErrorAction Stop | Out-Null
            } else {
                $arquivoXml = Join-Path $sessaoDir ([string]$dados.DestinoRelativo)
                if (-not (Test-DentroDe $arquivoXml $sessaoDir) -or -not (Test-Path -LiteralPath $arquivoXml)) {
                    return 'pulado:Item não está mais na quarentena ou já foi restaurado.'
                }
                $xml = [IO.File]::ReadAllText($arquivoXml, [Text.Encoding]::UTF8)
                Register-ScheduledTask -TaskName $dados.Nome -TaskPath $dados.CaminhoTarefa -Xml $xml -ErrorAction Stop | Out-Null
            }
            return 'restaurado'
        }
        'servico' {
            $tipoInicio = switch ([string]$dados.StartModeOriginal) {
                'Auto' { 'Automatic' } 'Manual' { 'Manual' } 'Disabled' { 'Disabled' } default { 'Manual' }
            }
            $servicoAtual = Get-CimInstance Win32_Service -Filter "Name = '$($dados.Nome -replace "'", "''")'" -ErrorAction SilentlyContinue
            $jaOriginal = $servicoAtual -and ([string]$servicoAtual.StartMode -eq [string]$dados.StartModeOriginal) -and
                (([string]$dados.EstadoOriginal -ne 'Running') -or ([string]$servicoAtual.State -eq 'Running'))
            if ($jaOriginal) { return 'ja-original' }
            Set-Service -Name $dados.Nome -StartupType $tipoInicio -ErrorAction Stop
            if ($dados.DelayedAutoStart -and $tipoInicio -eq 'Automatic') {
                & sc.exe config $dados.Nome 'start=' 'delayed-auto' 2>$null | Out-Null
            }
            if ([string]$dados.EstadoOriginal -eq 'Running' -and (-not $servicoAtual -or [string]$servicoAtual.State -ne 'Running')) {
                Start-Service -Name $dados.Nome -ErrorAction Stop
            }
            return 'restaurado'
        }
        'hosts' {
            # Reinserir só a linha removida é mais seguro que sobrescrever o hosts
            # inteiro com o backup (que continua guardado na quarentena).
            $hostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
            $linhas = @([IO.File]::ReadAllLines($hostsPath))
            $jaExiste = @($linhas | Where-Object { (($_ -split '#')[0].Trim()) -eq ([string]$dados.Linha) }).Count -gt 0
            if ($jaExiste) { return 'ja-original' }
            [IO.File]::AppendAllText($hostsPath, ([string]$dados.Linha) + "`r`n", (New-Object System.Text.UTF8Encoding($false)))
            return 'restaurado'
        }
        'proxy' {
            $proxyPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
            try {
                $propsAtuais = Get-ItemProperty -LiteralPath $proxyPath -ErrorAction Stop
                $nomesAtuais = @($propsAtuais.PSObject.Properties.Name)
                $igualProxy = (($nomesAtuais -contains 'ProxyEnable') -eq [bool]$dados.ProxyEnablePresente) -and
                    ((-not $dados.ProxyEnablePresente) -or ([int]$propsAtuais.ProxyEnable -eq [int]$dados.ProxyEnable)) -and
                    (($nomesAtuais -contains 'ProxyServer') -eq [bool]$dados.ProxyServerPresente) -and
                    ((-not $dados.ProxyServerPresente) -or ([string]$propsAtuais.ProxyServer -eq [string]$dados.ProxyServer)) -and
                    (($nomesAtuais -contains 'AutoConfigURL') -eq [bool]$dados.AutoConfigPresente) -and
                    ((-not $dados.AutoConfigPresente) -or ([string]$propsAtuais.AutoConfigURL -eq [string]$dados.AutoConfigURL))
                if ($igualProxy) { return 'ja-original' }
            } catch {}
            if ($dados.ProxyEnablePresente) { Set-ValorRegistro $proxyPath 'ProxyEnable' ([int]$dados.ProxyEnable) 'DWord' }
            else { Remove-ItemProperty -LiteralPath $proxyPath -Name 'ProxyEnable' -ErrorAction SilentlyContinue }
            if ($dados.ProxyServerPresente) { Set-ValorRegistro $proxyPath 'ProxyServer' ([string]$dados.ProxyServer) 'String' }
            else { Remove-ItemProperty -LiteralPath $proxyPath -Name 'ProxyServer' -ErrorAction SilentlyContinue }
            if ($dados.AutoConfigPresente) { Set-ValorRegistro $proxyPath 'AutoConfigURL' ([string]$dados.AutoConfigURL) 'String' }
            else { Remove-ItemProperty -LiteralPath $proxyPath -Name 'AutoConfigURL' -ErrorAction SilentlyContinue }
            return 'restaurado'
        }
        default { return 'pulado:ação manual' }
    }
}
function Invoke-FluxoQuarentena($ordenados) {
    $acionaveis = @($ordenados | Where-Object { $_.Nivel -eq 'Remover recomendado' -and $_.Acao -and $_.Acao.Tipo -ne 'manual' })
    $manuais = @($ordenados | Where-Object { $_.Nivel -eq 'Remover recomendado' -and (-not $_.Acao -or $_.Acao.Tipo -eq 'manual') })
    Titulo "Quarentena reversível"
    Write-Host "  Só itens de padrão conhecido entram na quarentena. Itens «Verificar com atenção» nunca são removidos automaticamente." -ForegroundColor Gray
    if ($manuais.Count -gt 0) {
        Write-Host "  Itens de ação manual (não entram na quarentena): $($manuais.Count)" -ForegroundColor White
        foreach ($manual in $manuais) { Write-Host "    - [$($manual.Categoria)] $($manual.Item)" -ForegroundColor Gray }
    }
    if ($acionaveis.Count -eq 0) {
        Write-Host "  ✔ Nenhum item acionável para quarentena. Nada precisa ser feito." -ForegroundColor White
        return
    }
    Write-Host "  Itens acionáveis para quarentena: $($acionaveis.Count)" -ForegroundColor Red
    for ($i = 0; $i -lt $acionaveis.Count; $i++) {
        $a = $acionaveis[$i]
        Write-Host "    $($i + 1). [$($a.Categoria)] $($a.Item) — $(Get-DescricaoAcao $a.Acao.Tipo)" -ForegroundColor White
    }
    if (-not $isAdmin) {
        Write-Host "  Sem administrador: itens do sistema serão pulados. Rode pelo painel ou como administrador para incluí-los." -ForegroundColor Red
    }
    if (-not (Confirmar-SN "Quer colocar itens em quarentena reversível? (S/N) ")) {
        Write-Host "  Seleção cancelada. Nada foi alterado." -ForegroundColor White
        return
    }
    $selecao = $null
    for ($tentativa = 0; $tentativa -lt 3 -and -not $selecao; $tentativa++) {
        Update-CentralLanguage
        Write-Host "  Digite TODOS ou os números separados por vírgula (ex.: 1,3): " -ForegroundColor White -NoNewline
        $selecao = ConvertTo-Selecao (Ler-Resposta) $acionaveis.Count
        if (-not $selecao) { Write-Host "  Seleção inválida. Tente de novo." -ForegroundColor Red }
    }
    if (-not $selecao) { Write-Host "  Seleção cancelada. Nada foi alterado." -ForegroundColor White; return }
    $escolhidos = @($selecao | ForEach-Object { $acionaveis[$_ - 1] })
    Write-Host ""
    Write-Host "  Resumo do que será feito (tudo reversível, com backup):" -ForegroundColor White
    foreach ($a in $escolhidos) {
        Write-Host "    - [$($a.Categoria)] $($a.Item) — $(Get-DescricaoAcao $a.Acao.Tipo)" -ForegroundColor White
    }
    if (@($escolhidos | Where-Object { $_.Acao.Tipo -eq 'extensao' }).Count -gt 0) {
        Write-Host "  Feche o navegador antes de continuar, para as extensões não ficarem presas." -ForegroundColor Red
    }
    Update-CentralLanguage
    Write-Host "  Para confirmar, digite QUARENTENA (a mesma palavra nos quatro idiomas): " -ForegroundColor White -NoNewline
    if (([string](Ler-Resposta)).Trim() -ine 'QUARENTENA') {
        Write-Host "  Confirmação não confere. Nada foi alterado." -ForegroundColor White
        return
    }
    # Ponto de restauração (só admin); falhar não bloqueia, mas pergunta.
    if ($isAdmin) {
        Write-Host "  Tentando criar um ponto de restauração antes de agir..." -ForegroundColor Gray
        try {
            Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction SilentlyContinue
            Checkpoint-Computer -Description "Central do Pc Anti-PUP $(Get-Date -Format 'yyyyMMdd-HHmm')" -RestorePointType MODIFY_SETTINGS -ErrorAction Stop -WarningAction SilentlyContinue
            Write-Host "  ✔ Ponto de restauração criado." -ForegroundColor White
        } catch {
            Write-Host "  ▲ Não foi possível criar o ponto de restauração (pode estar desativado ou já existir um recente)." -ForegroundColor Red
            if (-not (Confirmar-SN "Continuar mesmo sem ponto de restauração? (S/N) ")) {
                Write-Host "  Seleção cancelada. Nada foi alterado." -ForegroundColor White
                return
            }
        }
    } else {
        Write-Host "  Sem administrador, o ponto de restauração não pode ser criado. A quarentena continua reversível pelo manifesto." -ForegroundColor Gray
    }
    # Sessão + manifesto write-ahead ANTES de qualquer ação.
    $raiz = Get-QuarentenaRaizAtual
    if ($isAdmin -and -not (Protect-PastaQuarentenaSistema $raiz)) {
        Write-Host "  ▲ Não foi possível restringir as permissões da pasta de quarentena do sistema. A validação do manifesto continua ativa." -ForegroundColor Red
    }
    $sessaoDir = Join-Path $raiz (Get-Date -Format 'yyyyMMdd-HHmmss')
    $pastaItens = Join-Path $sessaoDir 'itens'
    New-Item -ItemType Directory -Path $pastaItens -Force -ErrorAction Stop | Out-Null
    $itensManifesto = @()
    for ($i = 0; $i -lt $escolhidos.Count; $i++) {
        $a = $escolhidos[$i]
        $dados = [ordered]@{}
        foreach ($chave in $a.Acao.Keys) { $dados[$chave] = $a.Acao[$chave] }
        $prefixo = '{0:D3}' -f ($i + 1)
        $nomeBase = Get-NomeSeguro $a.Item
        switch ([string]$dados.Tipo) {
            'registro-valor' { $dados['DestinoRelativo'] = "itens\$prefixo-$nomeBase.reg" }
            'tarefa'         { $dados['DestinoRelativo'] = "itens\$prefixo-$nomeBase.xml" }
            'hosts'          { $dados['DestinoRelativo'] = "itens\$prefixo-hosts-backup.txt" }
            { $_ -in @('arquivo', 'extensao') } {
                $nomeOrigem = Get-NomeSeguro ([IO.Path]::GetFileName(([string]$dados.Origem).TrimEnd('\')))
                $dados['DestinoRelativo'] = "itens\$prefixo-$nomeOrigem"
            }
            default { $dados['DestinoRelativo'] = '' }
        }
        $itensManifesto += [ordered]@{
            id = $i + 1; categoria = $a.Categoria; nivel = $a.Nivel; item = $a.Item
            detalhe = $a.Detalhe; local = $a.Local; tipo = [string]$dados.Tipo
            status = 'pendente'; dados = $dados; erro = ''; atualizadoEm = ''
        }
    }
    $manifesto = [ordered]@{
        versao = $script:QuarentenaVersao; criadoEm = (Get-Date -Format 'yyyy-MM-ddTHH:mm:ss')
        usuario = $env:USERNAME; computador = $env:COMPUTERNAME; itens = $itensManifesto
    }
    Save-Manifesto $sessaoDir $manifesto
    Add-LogQuarentena $sessaoDir "Sessao criada com $($itensManifesto.Count) item(ns) selecionado(s)."
    Write-Host ""
    Write-Host "  Resultado da quarentena:" -ForegroundColor White
    foreach ($itemManifesto in $manifesto.itens) {
        $itemManifesto.status = 'executando'
        $itemManifesto.atualizadoEm = (Get-Date -Format 'yyyy-MM-ddTHH:mm:ss')
        Save-Manifesto $sessaoDir $manifesto
        try {
            $resultado = Invoke-AcaoQuarentena $itemManifesto $sessaoDir $manifesto
            if ($resultado -eq 'feito') {
                $itemManifesto.status = 'feito'
                Write-Host "    ✔ Quarentena feita: $($itemManifesto.item)" -ForegroundColor White
                Add-LogQuarentena $sessaoDir "FEITO: $($itemManifesto.item) [$($itemManifesto.tipo)]"
            } else {
                $motivo = ($resultado -replace '^pulado:', '')
                $itemManifesto.status = 'pulado'
                $itemManifesto.erro = $motivo
                Write-Host "    ▲ Pulado: $($itemManifesto.item) — $motivo" -ForegroundColor Red
                Add-LogQuarentena $sessaoDir "PULADO: $($itemManifesto.item) - $motivo"
            }
        } catch {
            $itemManifesto.status = 'falhou'
            $itemManifesto.erro = [string]$_.Exception.Message
            Write-Host "    ✖ Falhou: $($itemManifesto.item) — $($_.Exception.Message)" -ForegroundColor Red
            Add-LogQuarentena $sessaoDir "FALHOU: $($itemManifesto.item) - $($_.Exception.Message)"
        }
        $itemManifesto.atualizadoEm = (Get-Date -Format 'yyyy-MM-ddTHH:mm:ss')
        Save-Manifesto $sessaoDir $manifesto
    }
    Write-Host "  Quarentena guardada em: $sessaoDir" -ForegroundColor White
    Write-Host "  Para desfazer, use Restaurar-Quarentena.bat na pasta anti-pup." -ForegroundColor Gray
    Write-Host "  Nada foi apagado permanentemente." -ForegroundColor White
}
function Invoke-FluxoRestauracao {
    Titulo "Restaurar quarentena do Anti-PUP"
    if ($isAdmin) {
        Write-Host "  Com administrador, a restauração lê só a quarentena do sistema. A quarentena do usuário nunca é lida com elevação." -ForegroundColor Gray
    } else {
        Write-Host "  Sem administrador, a restauração lê só a quarentena do seu usuário. Sessões do sistema ficam escondidas e itens do sistema são recusados." -ForegroundColor Red
    }
    $sessoes = @()
    foreach ($raiz in (Get-QuarentenaRaizes)) {
        if (-not (Test-Path -LiteralPath $raiz)) { continue }
        foreach ($dir in @(Get-ChildItem -LiteralPath $raiz -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending)) {
            $arquivoManifesto = Join-Path $dir.FullName 'manifesto.json'
            if (-not (Test-Path -LiteralPath $arquivoManifesto)) { continue }
            try {
                $manifesto = [IO.File]::ReadAllText($arquivoManifesto, [Text.Encoding]::UTF8) | ConvertFrom-Json -ErrorAction Stop
                $sessoes += [pscustomobject]@{ Dir = $dir.FullName; Nome = $dir.Name; Manifesto = $manifesto }
            } catch {}
        }
    }
    if ($sessoes.Count -eq 0) {
        Write-Host "  ✔ Nenhuma sessão de quarentena foi encontrada. Nada para restaurar." -ForegroundColor White
        return
    }
    Write-Host "  Sessões de quarentena encontradas:" -ForegroundColor White
    for ($i = 0; $i -lt $sessoes.Count; $i++) {
        $itens = @($sessoes[$i].Manifesto.itens)
        $restauraveis = @($itens | Where-Object { $_.status -in @('feito', 'executando', 'falhou') }).Count
        Write-Host "    $($i + 1). $($sessoes[$i].Nome) — $($itens.Count) itens ($restauraveis restauráveis)" -ForegroundColor White
    }
    Update-CentralLanguage
    Write-Host "  Digite o número da sessão (ENTER cancela): " -ForegroundColor White -NoNewline
    $escolhaSessao = ConvertTo-Selecao (Ler-Resposta) $sessoes.Count
    if (-not $escolhaSessao -or $escolhaSessao.Count -ne 1) {
        Write-Host "  Seleção cancelada. Nada foi alterado." -ForegroundColor White
        return
    }
    $sessao = $sessoes[$escolhaSessao[0] - 1]
    $itens = @($sessao.Manifesto.itens)
    Write-Host "  Itens da sessão:" -ForegroundColor White
    for ($i = 0; $i -lt $itens.Count; $i++) {
        $estado = switch ([string]$itens[$i].status) {
            'feito'      { 'restaurável' }
            'executando' { 'interrompido (restaurável)' }
            'falhou'     { 'falhou (restaurável)' }
            'restaurado' { 'já restaurado' }
            default      { [string]$itens[$i].status }
        }
        Write-Host "    $($i + 1). [$($itens[$i].categoria)] $($itens[$i].item) — $estado" -ForegroundColor White
    }
    $selecao = $null
    for ($tentativa = 0; $tentativa -lt 3 -and -not $selecao; $tentativa++) {
        Update-CentralLanguage
        Write-Host "  Digite TODOS ou os números separados por vírgula (ex.: 1,3): " -ForegroundColor White -NoNewline
        $selecao = ConvertTo-Selecao (Ler-Resposta) $itens.Count
        if (-not $selecao) { Write-Host "  Seleção inválida. Tente de novo." -ForegroundColor Red }
    }
    if (-not $selecao) { Write-Host "  Seleção cancelada. Nada foi alterado." -ForegroundColor White; return }
    Update-CentralLanguage
    Write-Host "  Para confirmar a restauração, digite RESTAURAR: " -ForegroundColor White -NoNewline
    if (([string](Ler-Resposta)).Trim() -ine 'RESTAURAR') {
        Write-Host "  Confirmação não confere. Nada foi alterado." -ForegroundColor White
        return
    }
    foreach ($numero in $selecao) {
        $itemManifesto = $itens[$numero - 1]
        if ($itemManifesto.status -eq 'restaurado') {
            Write-Host "    ▲ Item já restaurado, ignorado: $($itemManifesto.item)" -ForegroundColor Gray
            continue
        }
        if ($itemManifesto.status -notin @('feito', 'executando', 'falhou')) {
            Write-Host "    ▲ Pulado: $($itemManifesto.item) — Item não está mais na quarentena ou já foi restaurado." -ForegroundColor Red
            continue
        }
        try {
            $resultado = Invoke-RestaurarItem $itemManifesto $sessao.Dir
            if ($resultado -in @('restaurado', 'ja-original')) {
                $itemManifesto.status = 'restaurado'
                $itemManifesto | Add-Member -NotePropertyName restauradoEm -NotePropertyValue (Get-Date -Format 'yyyy-MM-ddTHH:mm:ss') -Force
                if ($resultado -eq 'ja-original') {
                    Write-Host "    ✔ Já estava no estado original: $($itemManifesto.item)" -ForegroundColor White
                    Add-LogQuarentena $sessao.Dir "JA-ORIGINAL: $($itemManifesto.item)"
                } else {
                    Write-Host "    ✔ Restaurado: $($itemManifesto.item)" -ForegroundColor White
                    Add-LogQuarentena $sessao.Dir "RESTAURADO: $($itemManifesto.item)"
                }
            } else {
                $motivo = ($resultado -replace '^pulado:', '')
                Write-Host "    ▲ Pulado: $($itemManifesto.item) — $motivo" -ForegroundColor Red
                Add-LogQuarentena $sessao.Dir "RESTAURAR PULADO: $($itemManifesto.item) - $motivo"
            }
        } catch {
            Write-Host "    ✖ Falha ao restaurar: $($itemManifesto.item) — $($_.Exception.Message)" -ForegroundColor Red
            Add-LogQuarentena $sessao.Dir "RESTAURAR FALHOU: $($itemManifesto.item) - $($_.Exception.Message)"
        }
        Save-Manifesto $sessao.Dir $sessao.Manifesto
    }
    Write-Host "  Restauração concluída." -ForegroundColor White
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

Clear-Host
Write-Host ""
Write-Host "  ╔══════════════════════════════════════════════════╗" -ForegroundColor Red
Write-Host "  ║                  Central do Pc                   ║" -ForegroundColor White
Write-Host "  ║               DevFeraBoy < / >                   ║" -ForegroundColor Red
Write-Host "  ║          ANTI-PUP — QUARENTENA REVERSÍVEL        ║" -ForegroundColor White
Write-Host "  ╚══════════════════════════════════════════════════╝" -ForegroundColor Red
Write-Host "  A verificação só lê. Depois, itens de padrão conhecido podem ir para quarentena reversível, com backup e restauração. Nada é apagado permanentemente." -ForegroundColor White
Write-Host "  Ela procura padrões conhecidos de adware, programas potencialmente indesejados (PUP) e sequestro de navegador." -ForegroundColor Gray
Write-Host "  Isto não é um antivírus e não garante que o PC esteja limpo: a lista inicial é menor que a de um produto comercial." -ForegroundColor Gray
if ($isAdmin) {
    Write-Host "  ✔ Rodando com administrador: leitura completa e quarentena de itens do sistema liberada." -ForegroundColor White
} else {
    Write-Host "  ▲ Rodando sem administrador: a verificação continua; itens do sistema não entram na quarentena." -ForegroundColor Red
}

if ($Restaurar) {
    Invoke-FluxoRestauracao
    Write-Host ""
    if ($env:CENTRAL_PC_TOOL) { exit 0 }
    return
}

# ---------------------------------------------------------------- programas instalados
Titulo "Verificando programas instalados"
try {
    $chavesDesinstalar = @(
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'; Label = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall' }
        @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'; Label = 'HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall' }
        @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'; Label = 'HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall' }
        @{ Path = 'HKCU:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'; Label = 'HKCU\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall' }
    )
    $lidos = 0
    foreach ($chave in $chavesDesinstalar) {
        if (-not (Test-Path -LiteralPath $chave.Path)) { continue }
        foreach ($sub in @(Get-ChildItem -LiteralPath $chave.Path -ErrorAction SilentlyContinue)) {
            if ($lidos -ge 1500) { break }
            $lidos++
            try {
                $props = Get-ItemProperty -LiteralPath $sub.PSPath -ErrorAction Stop
                $nome = [string]$props.DisplayName
                if (-not $nome) { continue }
                $texto = "$nome $($props.Publisher) $($props.InstallLocation)"
                $padrao = Test-PadraoConhecido $texto
                if ($padrao) {
                    Add-Achado 'Programas instalados' 'Remover recomendado' $nome ((Detalhe-Padrao $padrao) + ' ' + 'Ação manual: desinstale em Configurações > Aplicativos. A Central não desinstala programas automaticamente.') "$($chave.Label)\$($sub.PSChildName)" @{ Tipo = 'manual'; Sistema = ($chave.Label -like 'HKLM*') }
                }
            } catch {}
        }
    }
} catch {}

# ---------------------------------------------------------------- inicialização
Titulo "Verificando inicialização"
try {
    $chavesRun = @(
        @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'; Label = 'HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' }
        @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce'; Label = 'HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce' }
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'; Label = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' }
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce'; Label = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce' }
        @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Label = 'HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run' }
    )
    foreach ($chave in $chavesRun) {
        if (-not (Test-Path -LiteralPath $chave.Path)) { continue }
        try {
            $props = Get-ItemProperty -LiteralPath $chave.Path -ErrorAction Stop
            foreach ($prop in $props.PSObject.Properties) {
                if ($prop.Name -like 'PS*') { continue }
                $valor = [string]$prop.Value
                if (-not $valor) { continue }
                $padrao = Test-PadraoConhecido "$($prop.Name) $valor"
                if ($padrao) {
                    Add-Achado 'Inicialização' 'Remover recomendado' $prop.Name (Detalhe-Padrao $padrao) $chave.Label @{ Tipo = 'registro-valor'; ChavePath = $chave.Path; ChaveLabel = $chave.Label; Nome = $prop.Name; Valor = $valor; Sistema = ($chave.Label -like 'HKLM*') }
                } elseif (Test-TempAppData $valor) {
                    $cls = Get-ClassificacaoHeuristica "$($prop.Name) $valor" 'Executável em pasta temporária ou do usuário (Temp/AppData): confira se você reconhece este item.'
                    Add-Achado 'Inicialização' $cls.Nivel $prop.Name $cls.Detalhe $chave.Label
                }
            }
        } catch {}
    }
    $pastasStartup = @([Environment]::GetFolderPath('Startup'), [Environment]::GetFolderPath('CommonStartup')) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique
    foreach ($pasta in $pastasStartup) {
        foreach ($arquivo in @(Get-ChildItem -LiteralPath $pasta -File -ErrorAction SilentlyContinue | Select-Object -First 100)) {
            try {
                if ($arquivo.Extension -ieq '.lnk') {
                    $info = Get-AtalhoInfo $arquivo.FullName
                    if (-not $info) { continue }
                    $texto = "$($arquivo.Name) $($info.Target) $($info.Arguments)"
                    $padrao = Test-PadraoConhecido $texto
                    if ($padrao) {
                        Add-Achado 'Inicialização' 'Remover recomendado' $arquivo.Name (Detalhe-Padrao $padrao) $arquivo.FullName @{ Tipo = 'arquivo'; Origem = $arquivo.FullName; Sistema = ($pasta -eq [Environment]::GetFolderPath('CommonStartup')) }
                    } elseif (Test-TempAppData $info.Target) {
                        $cls = Get-ClassificacaoHeuristica $texto 'Executável em pasta temporária ou do usuário (Temp/AppData): confira se você reconhece este item.'
                        Add-Achado 'Inicialização' $cls.Nivel $arquivo.Name $cls.Detalhe $arquivo.FullName
                    }
                } elseif ($arquivo.Extension -match '(?i)^\.(exe|bat|cmd|vbs|js|ps1|scr|com)$') {
                    $padrao = Test-PadraoConhecido $arquivo.Name
                    if ($padrao) {
                        Add-Achado 'Inicialização' 'Remover recomendado' $arquivo.Name (Detalhe-Padrao $padrao) $arquivo.FullName @{ Tipo = 'arquivo'; Origem = $arquivo.FullName; Sistema = ($pasta -eq [Environment]::GetFolderPath('CommonStartup')) }
                    } else {
                        $cls = Get-ClassificacaoHeuristica $arquivo.Name 'Arquivo executável ou script direto na pasta de inicialização: confira se você reconhece este item.'
                        Add-Achado 'Inicialização' $cls.Nivel $arquivo.Name $cls.Detalhe $arquivo.FullName
                    }
                }
            } catch {}
        }
    }
} catch {}

# ---------------------------------------------------------------- tarefas agendadas
Titulo "Verificando tarefas agendadas"
try {
    $tarefas = @(Get-ScheduledTask -ErrorAction Stop | Where-Object { $_.TaskPath -notlike '\Microsoft\*' } | Select-Object -First 1000)
    foreach ($tarefa in $tarefas) {
        try {
            foreach ($acao in @($tarefa.Actions)) {
                $texto = "$($tarefa.TaskName) $($acao.Execute) $($acao.Arguments)"
                $padrao = Test-PadraoConhecido $texto
                if ($padrao) {
                    Add-Achado 'Tarefas agendadas' 'Remover recomendado' $tarefa.TaskName (Detalhe-Padrao $padrao) "$($tarefa.TaskPath)$($tarefa.TaskName)" @{ Tipo = 'tarefa'; Nome = $tarefa.TaskName; CaminhoTarefa = $tarefa.TaskPath; Sistema = $true }
                } elseif (Test-TempAppData "$($acao.Execute) $($acao.Arguments)") {
                    $cls = Get-ClassificacaoHeuristica $texto 'Executável em pasta temporária ou do usuário (Temp/AppData): confira se você reconhece este item.'
                    Add-Achado 'Tarefas agendadas' $cls.Nivel $tarefa.TaskName $cls.Detalhe "$($tarefa.TaskPath)$($tarefa.TaskName)"
                }
            }
        } catch {}
    }
} catch {
    Add-Achado 'Tarefas agendadas' 'Informação' 'Tarefas agendadas' 'A lista de tarefas agendadas não pôde ser lida neste Windows.' '-'
}

# ---------------------------------------------------------------- serviços
Titulo "Verificando serviços"
try {
    $servicos = @(Get-CimInstance Win32_Service -ErrorAction Stop | Select-Object -First 1500)
    foreach ($servico in $servicos) {
        try {
            $texto = "$($servico.Name) $($servico.DisplayName) $($servico.PathName)"
            $padrao = Test-PadraoConhecido $texto
            $nomeServico = if ($servico.DisplayName) { $servico.DisplayName } else { $servico.Name }
            if ($padrao) {
                Add-Achado 'Serviços' 'Remover recomendado' $nomeServico (Detalhe-Padrao $padrao) $servico.Name @{ Tipo = 'servico'; Nome = $servico.Name; Sistema = $true }
            } elseif ((Test-TempAppData $servico.PathName) -and ([string]$servico.PathName) -notmatch '(?i)\\Windows\\System32\\') {
                $cls = Get-ClassificacaoHeuristica $texto 'Executável em pasta temporária ou do usuário (Temp/AppData): confira se você reconhece este item.'
                Add-Achado 'Serviços' $cls.Nivel $nomeServico $cls.Detalhe $servico.Name
            }
        } catch {}
    }
} catch {
    Add-Achado 'Serviços' 'Informação' 'Serviços' 'A lista de serviços não pôde ser lida neste Windows.' '-'
}

# ---------------------------------------------------------------- navegadores
Titulo "Verificando navegadores e extensões"
function Add-ConfigNavegador($Navegador, $DetalheConfig, $Valor, $Local) {
    $padrao = Test-PadraoConhecido $Valor
    if ($padrao) {
        Add-Achado 'Navegador' 'Remover recomendado' $Navegador ((Detalhe-Padrao $padrao) + ' ' + $DetalheConfig + ' ' + 'Correção manual no navegador: confira a página inicial, a página de abertura e o buscador nas configurações do navegador.') $Local @{ Tipo = 'manual'; Sistema = $false }
    } else {
        Add-Achado 'Navegador' 'Informação' $Navegador $DetalheConfig $Local
    }
}
function Get-NomeExtensaoChromium($Manifest, $PastaVersao, $Id) {
    $nome = [string]$Manifest.name
    if ($nome -match '^__MSG_(.+)__$') {
        $chaveMsg = $Matches[1]
        foreach ($locale in @('en', 'pt_BR', 'pt_PT')) {
            $arquivoMsg = Join-Path $PastaVersao "_locales\$locale\messages.json"
            if (Test-Path -LiteralPath $arquivoMsg) {
                try {
                    $msgs = Get-Content -LiteralPath $arquivoMsg -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
                    $prop = $msgs.PSObject.Properties[$chaveMsg]
                    if ($prop -and $prop.Value.message) { return [string]$prop.Value.message }
                } catch {}
            }
        }
        return $Id
    }
    if ($nome) { return $nome }
    return $Id
}

$navegadoresChromium = @(
    @{ Nome = 'Google Chrome'; UserData = (Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data'); PerfilUnico = $false
       Politicas = @(@{ Path = 'HKLM:\SOFTWARE\Policies\Google\Chrome'; Label = 'HKLM\SOFTWARE\Policies\Google\Chrome' }, @{ Path = 'HKCU:\SOFTWARE\Policies\Google\Chrome'; Label = 'HKCU\SOFTWARE\Policies\Google\Chrome' }) }
    @{ Nome = 'Microsoft Edge'; UserData = (Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\User Data'); PerfilUnico = $false
       Politicas = @(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'; Label = 'HKLM\SOFTWARE\Policies\Microsoft\Edge' }, @{ Path = 'HKCU:\SOFTWARE\Policies\Microsoft\Edge'; Label = 'HKCU\SOFTWARE\Policies\Microsoft\Edge' }) }
    @{ Nome = 'Brave'; UserData = (Join-Path $env:LOCALAPPDATA 'BraveSoftware\Brave-Browser\User Data'); PerfilUnico = $false
       Politicas = @(@{ Path = 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave'; Label = 'HKLM\SOFTWARE\Policies\BraveSoftware\Brave' }, @{ Path = 'HKCU:\SOFTWARE\Policies\BraveSoftware\Brave'; Label = 'HKCU\SOFTWARE\Policies\BraveSoftware\Brave' }) }
    @{ Nome = 'Opera'; UserData = (Join-Path $env:APPDATA 'Opera Software\Opera Stable'); PerfilUnico = $true; Politicas = @() }
    @{ Nome = 'Opera GX'; UserData = (Join-Path $env:APPDATA 'Opera Software\Opera GX Stable'); PerfilUnico = $true; Politicas = @() }
)
$lojasOficiais = 'clients2\.google\.com|edge\.microsoft\.com|addons\.opera\.com|extension-updates\.brave\.com'
foreach ($nav in $navegadoresChromium) {
    try {
        # políticas de registro (mesmo sem perfil legível)
        foreach ($politica in @($nav.Politicas)) {
            if (-not (Test-Path -LiteralPath $politica.Path)) { continue }
            try {
                $props = Get-ItemProperty -LiteralPath $politica.Path -ErrorAction Stop
                foreach ($prop in $props.PSObject.Properties) {
                    if ($prop.Name -like 'PS*') { continue }
                    if ($prop.Name -notin @('HomepageLocation', 'DefaultSearchProviderName', 'DefaultSearchProviderURL', 'HomepageIsNewTabPage')) { continue }
                    $valor = [string]$prop.Value
                    if (-not $valor) { continue }
                    $padrao = Test-PadraoConhecido $valor
                    if ($padrao) {
                        Add-Achado 'Políticas do navegador' 'Remover recomendado' "$($nav.Nome) — $($prop.Name)" ((Detalhe-Padrao $padrao) + ' ' + 'Política de navegador definida no Registro: confira se foi você ou a empresa que a definiu.') $politica.Label @{ Tipo = 'registro-valor'; ChavePath = $politica.Path; ChaveLabel = $politica.Label; Nome = $prop.Name; Valor = $valor; Sistema = ($politica.Label -like 'HKLM*') }
                    } else {
                        Add-Achado 'Políticas do navegador' 'Verificar com atenção' "$($nav.Nome) — $($prop.Name)" 'Política de navegador definida no Registro: confira se foi você ou a empresa que a definiu.' $politica.Label
                    }
                }
                foreach ($subNome in @('ExtensionInstallForcelist', 'RestoreOnStartupURLs')) {
                    $subPath = Join-Path $politica.Path $subNome
                    if (-not (Test-Path -LiteralPath $subPath)) { continue }
                    $subProps = Get-ItemProperty -LiteralPath $subPath -ErrorAction SilentlyContinue
                    if (-not $subProps) { continue }
                    foreach ($prop in $subProps.PSObject.Properties) {
                        if ($prop.Name -like 'PS*') { continue }
                        $valor = [string]$prop.Value
                        if (-not $valor) { continue }
                        $padrao = Test-PadraoConhecido $valor
                        if ($padrao) {
                            Add-Achado 'Políticas do navegador' 'Remover recomendado' "$($nav.Nome) — $($prop.Name)" ((Detalhe-Padrao $padrao) + ' ' + 'Política de navegador definida no Registro: confira se foi você ou a empresa que a definiu.') "$($politica.Label)\$subNome" @{ Tipo = 'registro-valor'; ChavePath = $subPath; ChaveLabel = "$($politica.Label)\$subNome"; Nome = $prop.Name; Valor = $valor; Sistema = ($politica.Label -like 'HKLM*') }
                        } else {
                            Add-Achado 'Políticas do navegador' 'Verificar com atenção' "$($nav.Nome) — $subNome" 'Política de navegador definida no Registro: confira se foi você ou a empresa que a definiu.' "$($politica.Label)\$subNome"
                        }
                    }
                }
            } catch {}
        }

        if (-not $nav.UserData -or -not (Test-Path -LiteralPath $nav.UserData)) { continue }
        $perfis = @()
        if ($nav.PerfilUnico) {
            $perfis = @(Get-Item -LiteralPath $nav.UserData -ErrorAction SilentlyContinue)
        } else {
            $perfis = @(Get-ChildItem -LiteralPath $nav.UserData -Directory -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' } | Select-Object -First 20)
        }
        $totalExtensoes = 0
        foreach ($perfil in $perfis) {
            if (-not $perfil) { continue }
            # extensões
            try {
                $pastaExt = Join-Path $perfil.FullName 'Extensions'
                if (Test-Path -LiteralPath $pastaExt) {
                    foreach ($pastaId in @(Get-ChildItem -LiteralPath $pastaExt -Directory -ErrorAction SilentlyContinue | Select-Object -First 200)) {
                        try {
                            $versao = Get-ChildItem -LiteralPath $pastaId.FullName -Directory -ErrorAction SilentlyContinue |
                                Sort-Object LastWriteTime -Descending | Select-Object -First 1
                            if (-not $versao) { continue }
                            $manifestPath = Join-Path $versao.FullName 'manifest.json'
                            if (-not (Test-Path -LiteralPath $manifestPath)) { continue }
                            $manifest = Get-Content -LiteralPath $manifestPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
                            $totalExtensoes++
                            $nomeExt = Get-NomeExtensaoChromium $manifest $versao.FullName $pastaId.Name
                            $padrao = Test-PadraoConhecido "$nomeExt $($manifest.homepage_url) $($manifest.update_url)"
                            if ($padrao) {
                                Add-Achado 'Extensões do navegador' 'Remover recomendado' "$($nav.Nome) — $nomeExt" (Detalhe-Padrao $padrao) $versao.FullName @{ Tipo = 'extensao'; Origem = $pastaId.FullName; Sistema = $false }
                            } elseif ($manifest.update_url -and ([string]$manifest.update_url) -notmatch $lojasOficiais) {
                                Add-Achado 'Extensões do navegador' 'Verificar com atenção' "$($nav.Nome) — $nomeExt" 'Extensão instalada fora da loja oficial do navegador (update_url diferente): confira se você a instalou.' $versao.FullName
                            }
                        } catch {
                            # Reserva por regex se o manifest.json não parsear.
                            try {
                                $manifestPathReserva = Join-Path $versao.FullName 'manifest.json'
                                if ($versao -and (Test-Path -LiteralPath $manifestPathReserva)) {
                                    $textoManifest = Get-Content -LiteralPath $manifestPathReserva -Raw -ErrorAction Stop
                                    $nomeReserva = $pastaId.Name
                                    if ($textoManifest -match '"name"\s*:\s*"([^"]+)"' -and $Matches[1] -notmatch '^__MSG_') { $nomeReserva = $Matches[1] }
                                    $totalExtensoes++
                                    $urlsReserva = ''
                                    if ($textoManifest -match '"homepage_url"\s*:\s*"([^"]+)"') { $urlsReserva += ' ' + $Matches[1] }
                                    if ($textoManifest -match '"update_url"\s*:\s*"([^"]+)"') { $urlsReserva += ' ' + $Matches[1] }
                                    $padraoReserva = Test-PadraoConhecido "$nomeReserva $urlsReserva"
                                    if ($padraoReserva) {
                                        Add-Achado 'Extensões do navegador' 'Remover recomendado' "$($nav.Nome) — $nomeReserva" (Detalhe-Padrao $padraoReserva) $versao.FullName @{ Tipo = 'extensao'; Origem = $pastaId.FullName; Sistema = $false }
                                    } elseif ($textoManifest -match '"update_url"\s*:\s*"([^"]+)"' -and $Matches[1] -notmatch $lojasOficiais) {
                                        Add-Achado 'Extensões do navegador' 'Verificar com atenção' "$($nav.Nome) — $nomeReserva" 'Extensão instalada fora da loja oficial do navegador (update_url diferente): confira se você a instalou.' $versao.FullName
                                    }
                                }
                            } catch {}
                        }
                    }
                }
            } catch {}
            # preferências: homepage, abertura e buscador
            try {
                $prefPath = Join-Path $perfil.FullName 'Preferences'
                if (Test-Path -LiteralPath $prefPath) {
                    $pref = Get-Content -LiteralPath $prefPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
                    if ($pref.homepage) {
                        Add-ConfigNavegador $nav.Nome "Página inicial configurada: $($pref.homepage)" ([string]$pref.homepage) $prefPath
                    }
                    if ($pref.session -and $pref.session.startup_urls) {
                        foreach ($urlAbertura in @($pref.session.startup_urls | Select-Object -First 5)) {
                            if ($urlAbertura) {
                                Add-ConfigNavegador $nav.Nome "Página de abertura configurada: $urlAbertura" ([string]$urlAbertura) $prefPath
                            }
                        }
                    }
                    $buscador = $null
                    if ($pref.default_search_provider_data -and $pref.default_search_provider_data.template_url_data) {
                        $dadosBuscador = $pref.default_search_provider_data.template_url_data
                        $buscador = if ($dadosBuscador.short_name) { $dadosBuscador.short_name } elseif ($dadosBuscador.name) { $dadosBuscador.name } else { $dadosBuscador.url }
                        if ($buscador) {
                            Add-ConfigNavegador $nav.Nome "Buscador configurado: $buscador" "$buscador $($dadosBuscador.url)" $prefPath
                        }
                    }
                }
            } catch {
                # Reserva: o ConvertFrom-Json do Windows PowerShell 5.1 pode falhar
                # em Preferences grandes; tenta ler os campos por regex.
                $leuReserva = $false
                try {
                    $prefPathReserva = Join-Path $perfil.FullName 'Preferences'
                    if (Test-Path -LiteralPath $prefPathReserva) {
                        $textoPref = Get-Content -LiteralPath $prefPathReserva -Raw -ErrorAction Stop
                        if ($textoPref -match '"homepage"\s*:\s*"([^"]+)"') {
                            $valorHome = $Matches[1] -replace '\\/', '/'
                            Add-ConfigNavegador $nav.Nome "Página inicial configurada: $valorHome" $valorHome $prefPathReserva
                            $leuReserva = $true
                        }
                        if ($textoPref -match '"startup_urls"\s*:\s*\[([^\]]*)\]') {
                            foreach ($mUrl in [regex]::Matches($Matches[1], '"([^"]+)"') | Select-Object -First 5) {
                                $valorUrl = $mUrl.Groups[1].Value -replace '\\/', '/'
                                Add-ConfigNavegador $nav.Nome "Página de abertura configurada: $valorUrl" $valorUrl $prefPathReserva
                                $leuReserva = $true
                            }
                        }
                        if ($textoPref -match '"default_search_provider_data"[\s\S]{0,2000}?"short_name"\s*:\s*"([^"]+)"') {
                            $valorBuscador = $Matches[1]
                            Add-ConfigNavegador $nav.Nome "Buscador configurado: $valorBuscador" $valorBuscador $prefPathReserva
                            $leuReserva = $true
                        }
                    }
                } catch {}
                if (-not $leuReserva) {
                    Add-Achado 'Navegador' 'Informação' $nav.Nome 'Não foi possível ler as preferências deste perfil (navegador aberto ou arquivo protegido).' $perfil.FullName
                }
            }
        }
        Add-Achado 'Extensões do navegador' 'Informação' $nav.Nome "$totalExtensoes extensões verificadas neste navegador." $nav.UserData
    } catch {}
}

# Firefox
try {
    $raizFirefox = Join-Path $env:APPDATA 'Mozilla\Firefox\Profiles'
    if (Test-Path -LiteralPath $raizFirefox) {
        $totalExtFirefox = 0
        $perfisFirefox = @(Get-ChildItem -LiteralPath $raizFirefox -Directory -ErrorAction SilentlyContinue | Select-Object -First 20)
        foreach ($perfil in $perfisFirefox) {
            try {
                $extJson = Join-Path $perfil.FullName 'extensions.json'
                if (Test-Path -LiteralPath $extJson) {
                    $dados = Get-Content -LiteralPath $extJson -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
                    foreach ($addon in @($dados.addons | Select-Object -First 200)) {
                        if ($addon.type -ne 'extension') { continue }
                        $totalExtFirefox++
                        $nomeExt = $null
                        if ($addon.defaultLocale -and $addon.defaultLocale.name) { $nomeExt = [string]$addon.defaultLocale.name }
                        elseif ($addon.name) { $nomeExt = [string]$addon.name }
                        else { $nomeExt = [string]$addon.id }
                        $padrao = Test-PadraoConhecido "$nomeExt $($addon.homepageURL) $($addon.updateURL)"
                        if ($padrao) {
                            $xpiFirefox = Join-Path $perfil.FullName ("extensions\" + [string]$addon.id + '.xpi')
                            if ($addon.id -and (Test-Path -LiteralPath $xpiFirefox)) {
                                Add-Achado 'Extensões do navegador' 'Remover recomendado' "Firefox — $nomeExt" (Detalhe-Padrao $padrao) $xpiFirefox @{ Tipo = 'extensao'; Origem = $xpiFirefox; Sistema = $false }
                            } else {
                                Add-Achado 'Extensões do navegador' 'Remover recomendado' "Firefox — $nomeExt" ((Detalhe-Padrao $padrao) + ' ' + 'Correção manual: remova a extensão nas configurações do navegador.') $extJson @{ Tipo = 'manual'; Sistema = $false }
                            }
                        } elseif ($null -ne $addon.signedState -and [int]$addon.signedState -eq 0) {
                            Add-Achado 'Extensões do navegador' 'Verificar com atenção' "Firefox — $nomeExt" 'Extensão sem assinatura do Firefox: confira se você a instalou.' $extJson
                        }
                    }
                }
            } catch {
                Add-Achado 'Extensões do navegador' 'Informação' 'Firefox' 'Não foi possível ler a lista de extensões deste perfil.' $perfil.FullName
            }
            try {
                $prefsJs = Join-Path $perfil.FullName 'prefs.js'
                if (Test-Path -LiteralPath $prefsJs) {
                    $conteudoPrefs = Get-Content -LiteralPath $prefsJs -Raw -ErrorAction Stop
                    if ($conteudoPrefs -match 'user_pref\("browser\.startup\.homepage",\s*"([^"]+)"\)') {
                        $homepageFirefox = $Matches[1]
                        Add-ConfigNavegador 'Firefox' "Página inicial configurada: $homepageFirefox" $homepageFirefox $prefsJs
                    }
                    $buscadorFirefox = $null
                    if ($conteudoPrefs -match 'user_pref\("browser\.search\.defaultenginename",\s*"([^"]+)"\)') { $buscadorFirefox = $Matches[1] }
                    elseif ($conteudoPrefs -match 'user_pref\("browser\.search\.selectedEngine",\s*"([^"]+)"\)') { $buscadorFirefox = $Matches[1] }
                    if ($buscadorFirefox) {
                        Add-ConfigNavegador 'Firefox' "Buscador configurado: $buscadorFirefox" $buscadorFirefox $prefsJs
                    }
                }
            } catch {
                Add-Achado 'Navegador' 'Informação' 'Firefox' 'Não foi possível ler as preferências deste perfil (navegador aberto ou arquivo protegido).' $perfil.FullName
            }
        }
        Add-Achado 'Extensões do navegador' 'Informação' 'Firefox' "$totalExtFirefox extensões verificadas neste navegador." $raizFirefox
    }
} catch {}

# ---------------------------------------------------------------- atalhos
Titulo "Verificando atalhos do navegador"
try {
    $pastasAtalhos = @(
        [Environment]::GetFolderPath('Desktop'),
        [Environment]::GetFolderPath('CommonDesktopDirectory'),
        [Environment]::GetFolderPath('Programs'),
        [Environment]::GetFolderPath('CommonPrograms')
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique
    $navegadoresExe = @('chrome.exe', 'msedge.exe', 'brave.exe', 'opera.exe', 'opera_gx.exe', 'firefox.exe', 'iexplore.exe')
    $lidosAtalhos = 0
    foreach ($pasta in $pastasAtalhos) {
        foreach ($atalhoArquivo in @(Get-ChildItem -LiteralPath $pasta -Recurse -Filter '*.lnk' -File -ErrorAction SilentlyContinue)) {
            if ($lidosAtalhos -ge 500) { break }
            $lidosAtalhos++
            try {
                $info = Get-AtalhoInfo $atalhoArquivo.FullName
                if (-not $info -or -not $info.Target) { continue }
                $exeNome = [IO.Path]::GetFileName($info.Target)
                if ($navegadoresExe -notcontains $exeNome.ToLowerInvariant()) { continue }
                if ($info.Arguments -match 'https?://') {
                    $padrao = Test-PadraoConhecido $info.Arguments
                    if ($padrao) {
                        Add-Achado 'Atalhos' 'Remover recomendado' $atalhoArquivo.Name ((Detalhe-Padrao $padrao) + ' ' + "Atalho do navegador abre um endereço automaticamente: $($info.Arguments)") $atalhoArquivo.FullName @{ Tipo = 'arquivo'; Origem = $atalhoArquivo.FullName; Sistema = ($atalhoArquivo.FullName -like "$([Environment]::GetFolderPath('CommonDesktopDirectory'))*" -or $atalhoArquivo.FullName -like "$([Environment]::GetFolderPath('CommonPrograms'))*") }
                    } else {
                        Add-Achado 'Atalhos' 'Verificar com atenção' $atalhoArquivo.Name "Atalho do navegador abre um endereço automaticamente: $($info.Arguments)" $atalhoArquivo.FullName
                    }
                }
            } catch {}
        }
    }
} catch {}

# ---------------------------------------------------------------- hosts, proxy e DNS
Titulo "Verificando hosts, proxy e DNS"
try {
    $hostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
    $entradasHosts = 0
    if (Test-Path -LiteralPath $hostsPath) {
        foreach ($linha in @(Get-Content -LiteralPath $hostsPath -ErrorAction SilentlyContinue | Select-Object -First 2000)) {
            $limpa = ($linha -split '#')[0].Trim()
            if (-not $limpa) { continue }
            $partes = $limpa -split '\s+'
            if ($partes.Count -lt 2) { continue }
            $nomes = @($partes[1..($partes.Count - 1)] | ForEach-Object { $_.ToLowerInvariant() })
            if ($nomes -contains 'localhost' -or $nomes -contains 'broadcasthost') { continue }
            if ($partes[0] -in @('127.0.0.1', '::1', '255.255.255.255')) { continue }
            $entradasHosts++
            if ($entradasHosts -le 50) {
                $padraoHosts = Test-PadraoConhecido $limpa
                if ($partes[1] -match '(?i)\.docker\.internal$') {
                    Add-Achado 'Rede e sistema' 'Informação' $partes[1] "Entrada conhecida do Docker Desktop no arquivo hosts: $limpa. É criada pelo Docker para os contêineres alcançarem o PC." $hostsPath
                } elseif ($padraoHosts) {
                    Add-Achado 'Rede e sistema' 'Remover recomendado' $partes[1] ((Detalhe-Padrao $padraoHosts) + ' ' + "Entrada ativa no arquivo hosts: $limpa.") $hostsPath @{ Tipo = 'hosts'; Linha = $limpa; Sistema = $true }
                } else {
                    Add-Achado 'Rede e sistema' 'Verificar com atenção' $partes[1] ("Entrada ativa no arquivo hosts: $limpa. " + 'Entradas no hosts podem redirecionar sites. Confira se você reconhece cada uma.') $hostsPath
                }
            }
        }
        if ($entradasHosts -gt 50) {
            Add-Achado 'Rede e sistema' 'Informação' 'hosts' 'Limite de leitura atingido nesta área; mostrando os primeiros 50 itens.' $hostsPath
        }
        if ($entradasHosts -eq 0) {
            Add-Achado 'Rede e sistema' 'Informação' 'hosts' 'Nenhuma entrada ativa fora do padrão foi encontrada no arquivo hosts.' $hostsPath
        }
    }
} catch {}
try {
    $proxyPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
    $proxyProps = Get-ItemProperty -LiteralPath $proxyPath -ErrorAction SilentlyContinue
    $proxyLigado = $false
    $nomesProxy = @()
    if ($proxyProps) { $nomesProxy = @($proxyProps.PSObject.Properties.Name) }
    $acaoProxy = @{ Tipo = 'proxy'; Sistema = $false
        ProxyEnablePresente = ($nomesProxy -contains 'ProxyEnable'); ProxyEnable = [int]$proxyProps.ProxyEnable
        ProxyServerPresente = ($nomesProxy -contains 'ProxyServer'); ProxyServer = [string]$proxyProps.ProxyServer
        AutoConfigPresente = ($nomesProxy -contains 'AutoConfigURL'); AutoConfigURL = [string]$proxyProps.AutoConfigURL }
    if ($proxyProps -and $proxyProps.ProxyEnable -eq 1 -and $proxyProps.ProxyServer) {
        $proxyLigado = $true
        $padraoProxy = Test-PadraoConhecido ([string]$proxyProps.ProxyServer)
        if ($padraoProxy) {
            Add-Achado 'Rede e sistema' 'Remover recomendado' 'Proxy' ((Detalhe-Padrao $padraoProxy) + ' ' + "Proxy do Windows ligado: $($proxyProps.ProxyServer).") 'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings' $acaoProxy
        } else {
            Add-Achado 'Rede e sistema' 'Verificar com atenção' 'Proxy' ("Proxy do Windows ligado: $($proxyProps.ProxyServer). " + 'Um proxy ligado pode redirecionar sua navegação. Confira se foi você ou a empresa que o ligou.') 'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
        }
    }
    if ($proxyProps -and $proxyProps.AutoConfigURL) {
        $proxyLigado = $true
        $padraoProxy = Test-PadraoConhecido ([string]$proxyProps.AutoConfigURL)
        if ($padraoProxy) {
            Add-Achado 'Rede e sistema' 'Remover recomendado' 'Proxy' ((Detalhe-Padrao $padraoProxy) + ' ' + "Proxy do Windows ligado: $($proxyProps.AutoConfigURL).") 'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings' $acaoProxy
        } else {
            Add-Achado 'Rede e sistema' 'Verificar com atenção' 'Proxy' ("Proxy do Windows ligado: $($proxyProps.AutoConfigURL). " + 'Um proxy ligado pode redirecionar sua navegação. Confira se foi você ou a empresa que o ligou.') 'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
        }
    }
    if (-not $proxyLigado) {
        Add-Achado 'Rede e sistema' 'Informação' 'Proxy' 'Proxy do Windows desligado.' 'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
    }
} catch {}
try {
    $dnsLidos = 0
    try {
        $dnsItens = @(Get-DnsClientServerAddress -ErrorAction Stop | Where-Object { $_.ServerAddresses -and $_.ServerAddresses.Count -gt 0 })
        $gruposDns = $dnsItens | Group-Object InterfaceAlias
        foreach ($grupo in $gruposDns) {
            if ($dnsLidos -ge 10) { break }
            $servidores = @($grupo.Group | ForEach-Object { $_.ServerAddresses } | Select-Object -Unique)
            if ($servidores.Count -eq 0) { continue }
            $dnsLidos++
            Add-Achado 'Rede e sistema' 'Informação' $grupo.Name ("Servidores DNS configurados: " + ($servidores -join ', ')) $grupo.Name
        }
    } catch {}
    if ($dnsLidos -eq 0) {
        $adaptadores = @(Get-CimInstance Win32_NetworkAdapterConfiguration -Filter 'IPEnabled = True' -ErrorAction SilentlyContinue)
        foreach ($adaptador in $adaptadores) {
            if ($dnsLidos -ge 10) { break }
            if (-not $adaptador.DNSServerSearchOrder) { continue }
            $dnsLidos++
            Add-Achado 'Rede e sistema' 'Informação' $adaptador.Description ("Servidores DNS configurados: " + (@($adaptador.DNSServerSearchOrder) -join ', ')) $adaptador.Description
        }
    }
} catch {}

# ---------------------------------------------------------------- resumo e relatórios
Update-CentralLanguage
$ordenados = @($script:Achados | Sort-Object Ordem, Categoria, Item)
$nRemover = @($ordenados | Where-Object { $_.Nivel -eq 'Remover recomendado' }).Count
$nVerificar = @($ordenados | Where-Object { $_.Nivel -eq 'Verificar com atenção' }).Count
$nInfo = @($ordenados | Where-Object { $_.Nivel -eq 'Informação' }).Count

Titulo "Resumo da verificação Anti-PUP"
Write-Host "  Remover recomendado: $nRemover" -ForegroundColor Red
Write-Host "  Verificar com atenção: $nVerificar" -ForegroundColor White
Write-Host "  Informação: $nInfo" -ForegroundColor Gray
Write-Host "  Total de achados: $($ordenados.Count)" -ForegroundColor White
if ($nRemover -eq 0 -and $nVerificar -eq 0) {
    Write-Host "  ✔ Nenhum padrão conhecido nem item suspeito foi encontrado nesta verificação. Isso não é garantia de que o PC esteja limpo." -ForegroundColor White
} else {
    Write-Host ""
    Write-Host "  Principais achados:" -ForegroundColor White
    $principais = @($ordenados | Where-Object { $_.Ordem -lt 2 } | Select-Object -First 15)
    foreach ($achado in $principais) {
        $cor = if ($achado.Nivel -eq 'Remover recomendado') { 'Red' } else { 'White' }
        Write-Host "    [$($achado.Nivel)] $($achado.Categoria) — $($achado.Item)" -ForegroundColor $cor
    }
    if (($nRemover + $nVerificar) -gt $principais.Count) {
        Write-Host "  Mostrando os primeiros $($principais.Count) achados. A lista completa está no relatório." -ForegroundColor Gray
    }
}

# Pasta propria de saida: todos os arquivos gerados ficam juntos em
# Documentos\DevFeraBoy\Central-do-Pc (criada automaticamente).
$pastaSaida = [Environment]::GetFolderPath('MyDocuments')
if (-not $pastaSaida -and $env:USERPROFILE) { $pastaSaida = Join-Path $env:USERPROFILE 'Documents' }
if ($pastaSaida) {
    $pastaSaida = Join-Path $pastaSaida 'DevFeraBoy\Central-do-Pc'
    try { New-Item -ItemType Directory -Path $pastaSaida -Force | Out-Null } catch {}
}
if (-not $pastaSaida -or -not (Test-Path -LiteralPath $pastaSaida)) { $pastaSaida = $env:USERPROFILE }
if (-not $pastaSaida -or -not (Test-Path -LiteralPath $pastaSaida)) { $pastaSaida = [IO.Path]::GetTempPath() }
$stamp = Get-Date -Format 'yyyyMMdd-HHmm'
$arquivoHtml = Join-Path $pastaSaida "Central-do-Pc-AntiPUP-$stamp.html"
$arquivoCsv = Join-Path $pastaSaida "Central-do-Pc-AntiPUP-$stamp.csv"

# CSV (categoria/nível/detalhe traduzidos; nomes e caminhos sem tradução)
try {
    if ($ordenados.Count -gt 0) {
        $linhasCsv = foreach ($achado in $ordenados) {
            [pscustomobject]@{
                Categoria = (ConvertTo-CentralText $achado.Categoria)
                Nivel     = (ConvertTo-CentralText $achado.Nivel)
                Item      = $achado.Item
                Detalhe   = (ConvertTo-CentralText $achado.Detalhe)
                Local     = $achado.Local
            }
        }
        $linhasCsv | Export-Csv -LiteralPath $arquivoCsv -NoTypeInformation -Encoding UTF8
    } else {
        [IO.File]::WriteAllText($arquivoCsv, '"Categoria","Nivel","Item","Detalhe","Local"' + "`r`n", (New-Object System.Text.UTF8Encoding($true)))
    }
    Convert-CentralCsvHeader $arquivoCsv
    Write-Host ""
    Write-Host "  ✔ CSV salvo em: $arquivoCsv" -ForegroundColor White
} catch {
    Write-Host "  ▲ Não foi possível salvar o CSV. O resumo acima continua válido." -ForegroundColor Red
}

# Relatório HTML
try {
    $css = @'
:root{--bg:#050505;--card:#101010;--card2:#171717;--line:#2b2b2b;--txt:#fff;--mut:#c9c9c9;--acc:#e10600;--acc2:#ff2b21}
*{box-sizing:border-box;margin:0}body{background:radial-gradient(900px 520px at 8% -12%,rgba(225,6,0,.28),transparent 58%),var(--bg);color:var(--txt);font-family:"Segoe UI",system-ui,sans-serif;line-height:1.55;padding:40px 20px 64px}
.wrap{width:min(1100px,100%);margin:0 auto}
.brand{display:flex;align-items:center;gap:14px;margin-bottom:22px}.brand-logo{width:64px;height:64px;border-radius:50%;object-fit:cover;border:2px solid var(--acc);box-shadow:0 0 24px rgba(225,6,0,.38);background:#000}
.brand-name{font-size:22px;font-weight:850;letter-spacing:-.4px}.brand-sub{color:var(--acc2);font-size:12px;font-weight:850;letter-spacing:.16em;text-transform:uppercase}
h1{font-size:30px;letter-spacing:-.5px}.sub{color:var(--mut);font-size:14px;margin-top:4px}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:14px;margin:26px 0}
.card{background:linear-gradient(180deg,var(--card2),var(--card));border:1px solid var(--line);border-radius:16px;padding:20px}
.k{color:var(--mut);font-size:12px;text-transform:uppercase;letter-spacing:.08em}.v{font-size:34px;font-weight:800;margin-top:4px}
.card.remover{border-color:#641319}.card.remover .v{color:var(--acc2)}
h2{font-size:13px;letter-spacing:.14em;text-transform:uppercase;color:var(--mut);margin:34px 0 14px}
.table-wrap{overflow-x:auto;border:1px solid var(--line);border-radius:16px;background:var(--card)}
table{width:100%;border-collapse:collapse;font-size:13.5px;min-width:760px}
th{text-align:left;color:var(--mut);font-size:11px;text-transform:uppercase;letter-spacing:.08em;padding:14px}
td{padding:12px 14px;border-top:1px solid var(--line);vertical-align:top;word-break:break-word}
.tag{display:inline-block;font-size:10px;font-weight:800;letter-spacing:.08em;text-transform:uppercase;padding:3px 9px;border-radius:99px;white-space:nowrap}
.tag.remover{background:rgba(225,6,0,.22);color:#ff8a84}.tag.verificar{background:rgba(225,6,0,.13);color:#ffb3ae}.tag.info{background:rgba(255,255,255,.10);color:#e8e8e8}
.note{border:1px solid #641319;background:rgba(225,6,0,.08);border-radius:16px;padding:18px;color:var(--mut);font-size:14px;margin-top:14px}
.note b{color:var(--txt)}
footer{margin-top:44px;color:var(--mut);font-size:12px;text-align:center}
'@
    $logo = Get-LogoDataUri
    $logoHtml = if ($logo) { "<img class=`"brand-logo`" src=`"$logo`" alt=`"Logo DevFeraBoy`">" } else { '' }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append("<!doctype html><html lang=`"pt-BR`"><head><meta charset=`"utf-8`"><meta name=`"viewport`" content=`"width=device-width,initial-scale=1`"><title>Verificação Anti-PUP — Central do Pc</title><style>$css</style></head><body><div class=`"wrap`">")
    [void]$sb.Append("<div class=`"brand`">$logoHtml<div><div class=`"brand-name`">Central do Pc</div><div class=`"brand-sub`">DevFeraBoy &lt; / &gt;</div></div></div>")
    [void]$sb.Append("<h1>Verificação Anti-PUP</h1><div class=`"sub`">$(HE $env:COMPUTERNAME) • Gerado em $(Get-Date -Format 'dd/MM/yyyy') às $(Get-Date -Format 'HH:mm')</div>")
    [void]$sb.Append("<div class=`"grid`"><div class=`"card remover`"><div class=`"k`">Remover recomendado</div><div class=`"v`">$nRemover</div></div><div class=`"card`"><div class=`"k`">Verificar com atenção</div><div class=`"v`">$nVerificar</div></div><div class=`"card`"><div class=`"k`">Informação</div><div class=`"v`">$nInfo</div></div></div>")
    [void]$sb.Append("<h2>Achados da verificação</h2><div class=`"table-wrap`"><table><tr><th>Categoria</th><th>Nível</th><th>Item encontrado</th><th>Detalhe</th><th>Local encontrado</th></tr>")
    if ($ordenados.Count -eq 0) {
        [void]$sb.Append("<tr><td colspan=`"5`">Nenhum achado registrado.</td></tr>")
    }
    foreach ($achado in $ordenados) {
        $classe = switch ($achado.Nivel) { 'Remover recomendado' { 'remover' } 'Verificar com atenção' { 'verificar' } default { 'info' } }
        [void]$sb.Append("<tr><td>$(HE $achado.Categoria)</td><td><span class=`"tag $classe`">$(HE $achado.Nivel)</span></td><td>$(HE $achado.Item)</td><td>$(HE $achado.Detalhe)</td><td>$(HE $achado.Local)</td></tr>")
    }
    [void]$sb.Append("</table></div>")
    [void]$sb.Append("<h2>Como ler este relatório</h2><div class=`"note`"><p>«Remover recomendado» significa padrão conhecido de adware/PUP. «Verificar com atenção» é heurística: pode ser legítimo, confira se você reconhece. «Informação» é só contexto.</p><p style=`"margin-top:10px`"><b>A verificação em si não apagou nem alterou nada. Itens de padrão conhecido podem ir para quarentena reversível, com backup e restauração. Ela não é um antivírus e não garante que o PC esteja limpo.</b></p></div>")
    [void]$sb.Append("<footer>Central do Pc • DevFeraBoy &lt; / &gt; • Gerado por AntiPUP-PC.ps1 • quarentena reversível</footer></div></body></html>")
    [IO.File]::WriteAllText($arquivoHtml, (ConvertTo-CentralText $sb.ToString()), (New-Object System.Text.UTF8Encoding($true)))
    Write-Host "  ✔ Relatório salvo em: $arquivoHtml" -ForegroundColor White
    try { Start-Process $arquivoHtml } catch {}
} catch {
    Write-Host "  ▲ Não foi possível salvar o relatório HTML. O resumo acima continua válido." -ForegroundColor Red
}

Write-Host ""
Write-Host "  A verificação em si não apagou nem alterou nada. Qualquer quarentena é reversível pelo Restaurar-Quarentena.bat." -ForegroundColor White

try { Invoke-FluxoQuarentena $ordenados } catch {
    Write-Host "  ✖ Falhou: quarentena — $($_.Exception.Message)" -ForegroundColor Red
}
Write-Host ""
if ($env:CENTRAL_PC_TOOL) { exit 0 }
