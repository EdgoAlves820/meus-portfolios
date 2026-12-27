<#
.SYNOPSIS
    Reparador do Windows: arquivos do sistema, repositório de componentes (DISM/SFC),
    redefinição do Windows Update e correção do loop do KB5007651 (Windows Security).
.DESCRIPTION
    Precisa de administrador. Gera um log completo na pasta Documentos\DevFeraBoy\Central-do-Pc.
.PARAMETER Modo
    Menu (padrão) | Completo | Update | Integridade | Security | Iso
#>
[CmdletBinding()]
param(
    [ValidateSet('Menu', 'Completo', 'Update', 'Integridade', 'Security', 'Iso', 'Disco')]
    [string]$Modo = 'Menu',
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
        ,@('exact', 'Nenhum ponto novo foi criado porque já existe um ponto recente. Seguindo com o ponto existente.', 'No new restore point was created because a recent one already exists. Continuing with the existing point.')
        ,@('exact', 'existente recente', 'recent existing')
        ,@('regex', 'AVISO: Um novo ponto de restauração do sistema não pode ser criado porque um já foi criado nos últimos (\d+) minutos\.', 'WARNING: A new system restore point cannot be created because one was already created within the last $1 minutes.')
        ,@('exact', 'Deployment Image Servicing and Management tool', 'Deployment Image Servicing and Management tool')
        ,@('regex', 'Version: (.+)', 'Version: $1')
        ,@('regex', 'Image Version: (.+)', 'Image Version: $1')
        ,@('exact', 'The restore operation completed successfully.', 'The restore operation completed successfully.')
        ,@('exact', 'The operation completed successfully.', 'The operation completed successfully.')
        ,@('regex', 'DISM log file can be found at (.+)', 'DISM log file can be found at $1')
        ,@('regex', 'Error: (.+)', 'Error: $1')
        ,@('exact', 'Iniciando a verificação de arquivos do sistema. Esse processo levará alguns minutos.', 'Beginning system file scan. This process will take some time.')
        ,@('exact', 'Iniciando verificação de arquivos do sistema. Esse processo levará alguns minutos.', 'Beginning system file scan. This process will take some time.')
        ,@('exact', 'Iniciando a fase de verificação da verificação do sistema.', 'Beginning verification phase of system scan.')
        ,@('regex', 'Verificação de (.+)% concluída\.', 'Verification $1% complete.')
        ,@('exact', 'A Proteção de Recursos do Windows não encontrou nenhuma violação de integridade.', 'Windows Resource Protection did not find any integrity violations.')
        ,@('exact', 'A Proteção de Recursos do Windows encontrou arquivos corrompidos e os reparou com êxito.', 'Windows Resource Protection found corrupt files and successfully repaired them.')
        ,@('exact', 'A Proteção de Recursos do Windows encontrou arquivos corrompidos, mas não conseguiu corrigir alguns deles.', 'Windows Resource Protection found corrupt files but was unable to fix some of them.')
        ,@('exact', 'A Proteção de Recursos do Windows não pôde executar a operação solicitada.', 'Windows Resource Protection could not perform the requested operation.')
        ,@('exact', 'O tipo do sistema de arquivos é NTFS.', 'The type of the file system is NTFS.')
        ,@('exact', 'O Windows examinou o sistema de arquivos e não encontrou problemas.', 'Windows has scanned the file system and found no problems.')
        ,@('exact', 'Não é necessária nenhuma ação adicional.', 'No further action is required.')
        ,@('regex', 'Pouco espaço livre em (.+?) \((.+?) GB\)\. Atualizações precisam de ao menos 15 GB\.', 'Low free space on $1 ($2 GB). Updates need at least 15 GB.')
        ,@('regex', 'As pastas \.bak-(.+?) podem ser apagadas depois que as atualizações funcionarem\.', 'The .bak-$1 folders can be deleted after updates are working.')
        ,@('regex', 'Não consegui renomear (.+?) \(arquivo em uso\)\. Reinicie o PC e rode de novo\.', 'I could not rename $1 (file in use). Restart the PC and run it again.')
        ,@('regex', 'Serviço (.+?): estava ligado; será religado ao final\.', 'Service $1: was running; it will be restarted at the end.')
        ,@('regex', 'Serviço (.+?): já estava desligado; continuará desligado\.', 'Service $1: was already stopped; it will stay stopped.')
        ,@('regex', 'Serviço (.+?): não consegui parar; o reset pode ficar parcial\.', 'Service $1: could not stop it; the reset may be partial.')
        ,@('regex', 'Serviço (.+?): religado\.', 'Service $1: restarted.')
        ,@('regex', 'Serviço (.+?): NÃO consegui religar\. Ligue manualmente em services\.msc ou reinicie o PC\.', 'Service $1: could NOT restart it. Start it manually in services.msc or restart the PC.')
        ,@('regex', 'A verificação terminou com o código (.+?)\. Veja os detalhes acima e no log\.', 'The check finished with code $1. See the details above and in the log.')
        ,@('regex', 'O SFC encontrou (\d+) item\(ns\) que não conseguiu reparar\. Primeiros:', 'SFC found $1 item(s) it could not repair. First ones:')
        ,@('regex', 'Plataforma do Defender: (.+?)  •  antivírus do Defender ativo: False', 'Defender platform: $1  •  Defender antivirus active: False')
        ,@('regex', 'Plataforma do Defender: (.+?)  •  antivírus do Defender ativo: True', 'Defender platform: $1  •  Defender antivirus active: True')
        ,@('regex', 'Não encontrei install\.wim/install\.esd em (.+?):\\sources', 'I could not find install.wim/install.esd in $1:\sources')
        ,@('regex', 'Número do índice da MESMA edição do seu Windows \((.+?)\)', 'Index number for the SAME edition as your Windows ($1)')
        ,@('regex', 'Não consegui abrir uma porta local entre (\d+) e (\d+)\.', 'I could not open a local port between $1 and $2.')
        ,@('regex', 'Iniciar-Central\.bat não foi encontrado em (.+)', 'Iniciar-Central.bat was not found in $1')
        ,@('regex', 'A porta (\d+) estava ocupada; usei a (\d+)\.', 'Port $1 was busy; I used $2.')
        ,@('regex', 'App Windows Security instalado: versão (.+)', 'Windows Security app installed: version $1')
        ,@('regex', 'Central-PC\.html não encontrado em (.+)', 'Central-PC.html not found in $1')
        ,@('regex', 'Limpeza de componentes(\s+)código (.+)', 'Component cleanup$1code $2')
        ,@('regex', 'Não foi possível criar o atalho: (.+)', 'The shortcut could not be created: $1')
        ,@('regex', 'DISM terminou com o código 0x(.+?)\.', 'DISM finished with code 0x$1.')
        ,@('regex', 'Verificação de disco(\s+)código (.+)', 'Disk check$1code $2')
        ,@('regex', '(.+?) renomeada \(backup mantido\)\.', '$1 renamed (backup kept).')
        ,@('regex', 'Resultado indeterminado \((.+?)\)\.', 'Indeterminate result ($1).')
        ,@('regex', '(\d{2}:\d{2}:\d{2})  iniciando (.+)', '$1  starting $2')
        ,@('regex', 'A verificação retornou erro: (.+)', 'The check returned an error: $1')
        ,@('regex', 'A limpeza retornou código (.+?)\.', 'The cleanup returned code $1.')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4})', 'Generated on $2/$1/$3')
        ,@('regex', 'Espaço livre em (.+?) : (.+?) GB', 'Free space on $1: $2 GB')
        ,@('regex', 'Antes do Reparador-Windows (.+)', 'Before Reparador-Windows $1')
        ,@('regex', 'Detalhes do SFC salvos em: (.+)', 'SFC details saved to: $1')
        ,@('regex', 'Não consegui montar o ISO: (.+)', 'I could not mount the ISO: $1')
        ,@('regex', 'Antivírus registrados: (.+)', 'Registered antivirus programs: $1')
        ,@('regex', '(\d+) item\(ns\) sem reparo', '$1 unrepaired item(s)')
        ,@('regex', 'Erro ao atender (.+?): (.+)', 'Error handling $1: $2')
        ,@('regex', 'indeterminado \((.+?)\)', 'indeterminate ($1)')
        ,@('regex', 'Painel ativo em (.+)', 'Panel active at $1')
        ,@('regex', 'Atalho criado: (.+)', 'Shortcut created: $1')
        ,@('regex', 'falhou \(0x(.+?)\)', 'failed (0x$1)')
        ,@('regex', 'índice (\d+): (.+)', 'index $1: $2')
        ,@('regex', 'Log completo: (.+)', 'Full log: $1')
        ,@('regex', '\[S/N\]', '[Y/N]')
        ,@('exact', 'Não foi possível criar agora (o Windows limita a 1 ponto a cada 24 h ou a proteção está desligada). Seguindo mesmo assim.', 'It could not be created now (Windows limits this to 1 point every 24 hours, or protection is turned off). Continuing anyway.')
        ,@('exact', '3. Se uma atualização específica continuar falhando, anote o código do erro e rode a opção 2 novamente após reiniciar.', '3. If a specific update keeps failing, note the error code and run option 2 again after restarting.')
        ,@('exact', 'Compare a versão acima com a oferecida no Windows Update: se a instalada for igual ou maior, é só um aviso fantasma.', 'Compare the version above with the one offered in Windows Update: if the installed version is equal or higher, it is just a phantom warning.')
        ,@('exact', 'O ISO precisa ser da MESMA build, edição e idioma do seu Windows. Um ISO estável NÃO serve para uma build Insider.', 'The ISO must be from the SAME build, edition, and language as your Windows. A stable ISO does NOT work for an Insider build.')
        ,@('exact', 'Opções: usar um ISO da MESMA build (menu, opção 5), esperar a próxima build ou fazer uma instalação de reparo.', 'Options: use an ISO from the SAME build (menu, option 5), wait for the next build, or perform a repair installation.')
        ,@('exact', 'Com o Kaspersky ativo, o Defender fica desligado e é comum o KB5007651 reaparecer em loop mesmo já instalado.', 'With Kaspersky active, Defender stays off and KB5007651 commonly keeps reappearing in a loop even when already installed.')
        ,@('exact', 'Há uma REINICIALIZAÇÃO PENDENTE. Reinicie o PC antes de reparar; isso sozinho pode destravar atualizações.', 'A RESTART IS PENDING. Restart the PC before repairing; that alone may unblock updates.')
        ,@('exact', 'Reparando o repositório (DISM /RestoreHealth). Pode levar de 10 a 40 minutos; a barra pode parecer parada', 'Repairing the component store (DISM /RestoreHealth). This may take 10 to 40 minutes; the progress bar may appear stuck')
        ,@('exact', 'O reparo completo leva de 20 a 60 minutos. Não desligue o PC. O histórico do Windows Update será zerado.', 'The full repair takes 20 to 60 minutes. Do not turn off the PC. Windows Update history will be cleared.')
        ,@('exact', 'Versão Insider (pré-lançamento): falhas de atualização são mais comuns e nem sempre têm conserto local.', 'Insider version (pre-release): update failures are more common and cannot always be fixed locally.')
        ,@('exact', '3. Confira espaço livre, antivírus de terceiros e a data/hora do sistema antes de tentar novamente.', '3. Check free space, third-party antivirus software, and the system date/time before trying again.')
        ,@('exact', '3. Builds de prévia são opcionais: você pode aguardar a próxima build se o PC estiver funcionando.', '3. Preview builds are optional: you can wait for the next build if the PC is working.')
        ,@('exact', 'Foram encontrados erros. Agende uma correção com chkdsk /f e reinicie quando o Windows solicitar.', 'Errors were found. Schedule a repair with chkdsk /f and restart when Windows asks.')
        ,@('exact', '3. Se o KB5007651 ainda aparecer, pause o Kaspersky por alguns minutos só durante a instalação.', '3. If KB5007651 still appears, pause Kaspersky for a few minutes only during installation.')
        ,@('exact', '2. Se continuar, use a opção 5 com um ISO da mesma build Insider para reparar o repositório.', '2. If it continues, use option 5 with an ISO from the same Insider build to repair the component store.')
        ,@('exact', 'Esse código significa que o Windows Update não tem os arquivos de reparo para a sua build.', 'This code means Windows Update does not have the repair files for your build.')
        ,@('exact', 'É uma verificação online: o PC continua utilizável, mas evite desligar durante o processo.', 'This is an online check: the PC remains usable, but avoid turning it off during the process.')
        ,@('exact', '2. Abra Configurações > Windows Update > Verificar atualizações e instale uma de cada vez.', '2. Open Settings > Windows Update > Check for updates and install them one at a time.')
        ,@('exact', 'Verificando o repositório de componentes (DISM /ScanHealth). Pode levar vários minutos', 'Checking the component store (DISM /ScanHealth). This may take several minutes')
        ,@('exact', '2. Se continuar, use a opção 5 com um ISO da mesma versão, edição e idioma do Windows.', '2. If it continues, use option 5 with an ISO of the same Windows version, edition, and language.')
        ,@('exact', '4. Último recurso: instalação de reparo mantendo arquivos e apps. FAÇA BACKUP ANTES.', '4. Last resort: repair installation keeping files and apps. BACK UP FIRST.')
        ,@('exact', 'Reinicie o PC e rode o SFC de novo: alguns reparos só se completam após reiniciar.', 'Restart the PC and run SFC again: some repairs only complete after restarting.')
        ,@('exact', '[Saída muito longa: o restante continua no log da ferramenta, quando ela gera um.]', '[Output too long: the rest remains in the tool log, when it creates one.]')
        ,@('exact', 'O SFC não mostra progresso enquanto roda. Aguarde, ele ainda está trabalhando...', 'SFC does not show progress while it runs. Please wait, it is still working...')
        ,@('exact', 'Há reinicialização pendente. Continuar mesmo assim (recomendo reiniciar antes)?', 'A restart is pending. Continue anyway (I recommend restarting first)?')
        ,@('exact', 'Em versões Insider isso é comum e não prova que o Windows esteja danificado.', 'On Insider versions this is common and does not prove that Windows is damaged.')
        ,@('exact', 'Abra Configurações > Windows Update e clique em ''Verificar atualizações''.', 'Open Settings > Windows Update and click ''Check for updates''.')
        ,@('exact', 'Mantenha esta janela aberta enquanto usa o painel. Feche-a para encerrar.', 'Keep this window open while using the panel. Close it to finish.')
        ,@('exact', 'A permissão de administrador foi cancelada ou não pôde ser solicitada.', 'Administrator permission was cancelled or could not be requested.')
        ,@('exact', 'Limpando componentes antigos do Windows (DISM /StartComponentCleanup)', 'Cleaning up old Windows components (DISM /StartComponentCleanup)')
        ,@('exact', 'Caminho do arquivo .iso, ou letra de uma unidade já montada (ex.: E:)', 'Path to the .iso file, or letter of an already mounted drive (e.g. E:)')
        ,@('exact', '[A] Apagar definitivamente (digite A e depois APAGAR para confirmar)', '[D] Delete permanently (type D and then DELETE to confirm)')
        ,@('exact', 'Verificando arquivos do sistema (SFC). Pode levar de 5 a 20 minutos', 'Checking system files (SFC). This may take 5 to 20 minutes')
        ,@('exact', 'Use o arquivo Iniciar-Reparo.bat (ele pede a permissão sozinho).', 'Use the Iniciar-Reparo.bat file (it requests permission by itself).')
        ,@('exact', 'Feche outra Central aberta ou reinicie o PC e tente novamente.', 'Close any other open Central window or restart the PC and try again.')
        ,@('exact', 'Redefinindo o Windows Update (cache de download e catálogo)', 'Resetting Windows Update (download cache and catalog)')
        ,@('exact', 'Nenhuma falha de instalação registrada nos últimos 14 dias.', 'No installation failures recorded in the last 14 days.')
        ,@('exact', '[3] Só verificar/reparar arquivos do sistema (DISM + SFC)', '[3] Only check/repair system files (DISM + SFC)')
        ,@('exact', 'Este reparador precisa ser executado como ADMINISTRADOR.', 'This repair tool must be run as ADMINISTRATOR.')
        ,@('exact', 'Últimas falhas registradas pelo Windows Update (14 dias)', 'Latest failures recorded by Windows Update (14 days)')
        ,@('exact', 'Pedindo ao Windows para buscar atualizações novamente', 'Asking Windows to check for updates again')
        ,@('exact', 'Não foi possível re-registrar o app (não é crítico).', 'The app could not be re-registered (this is not critical).')
        ,@('exact', '[Q] Mover para QUARENTENA (reversível, recomendado)', '[Q] Move to QUARANTINE (reversible, recommended)')
        ,@('exact', 'Reparar usando um ISO / mídia do Windows como fonte', 'Repair using a Windows ISO / media as the source')
        ,@('exact', '[4] Corrigir o Windows Security (loop do KB5007651)', '[4] Fix Windows Security (KB5007651 loop)')
        ,@('exact', 'Digite APAGAR para confirmar a exclusão definitiva', 'Type DELETE to confirm permanent deletion')
        ,@('exact', 'Repositório saudável: nenhuma corrupção detectada.', 'Component store is healthy: no corruption detected.')
        ,@('exact', '1. Reinicie o PC e tente o Windows Update de novo.', '1. Restart the PC and try Windows Update again.')
        ,@('exact', 'Nenhum erro foi encontrado na unidade do sistema.', 'No errors were found on the system drive.')
        ,@('exact', '[6] Verificar a unidade do sistema (chkdsk /scan)', '[6] Check the system drive (chkdsk /scan)')
        ,@('exact', 'Verificando a unidade do sistema (chkdsk /scan)', 'Checking the system drive (chkdsk /scan)')
        ,@('exact', '[5] Reparar usando um ISO do Windows como fonte', '[5] Repair using a Windows ISO as the source')
        ,@('exact', 'Corrupção NÃO reparável pelos meios normais.', 'Corruption NOT repairable by normal means.')
        ,@('exact', 'PRÓXIMOS PASSOS (o reparo local não bastou):', 'NEXT STEPS (the local repair was not enough):')
        ,@('exact', '[2] Só redefinir o Windows Update (rápido)', '[2] Only reset Windows Update (quick)')
        ,@('exact', 'App Microsoft.SecHealthUI não encontrado.', 'Microsoft.SecHealthUI app not found.')
        ,@('exact', 'Criando ponto de restauração (segurança)', 'Creating a restore point (safety)')
        ,@('exact', 'Re-registrando o app Windows Security...', 'Re-registering the Windows Security app...')
        ,@('exact', 'Corrupção detectada, mas reparável.', 'Corruption detected, but repairable.')
        ,@('exact', 'DISM concluiu o reparo com sucesso.', 'DISM completed the repair successfully.')
        ,@('exact', 'O SFC reparou arquivos corrompidos.', 'SFC repaired corrupted files.')
        ,@('exact', 'Limpeza de componentes concluída.', 'Component cleanup completed.')
        ,@('exact', '[1] Reparo completo (recomendado)', '[1] Full repair (recommended)')
        ,@('exact', 'O SFC não encontrou problemas.', 'SFC found no problems.')
        ,@('exact', 'Windows Security (re-registro)', 'Windows Security (re-registration)')
        ,@('exact', 'Ponto de restauração criado.', 'Restore point created.')
        ,@('exact', 'Windows Security / KB5007651', 'Windows Security / KB5007651')
        ,@('exact', 'parcial (reinicie e repita)', 'partial (restart and repeat)')
        ,@('exact', 'Estado atual do sistema', 'Current system state')
        ,@('exact', 'Reset do Windows Update', 'Windows Update reset')
        ,@('exact', '1. REINICIE o PC agora.', '1. RESTART the PC now.')
        ,@('exact', 'Limpeza de componentes', 'Component cleanup')
        ,@('exact', 'Reiniciar o PC agora?', 'Restart the PC now?')
        ,@('exact', 'corrupção irreparável', 'irreparable corruption')
        ,@('exact', 'Ponto de restauração', 'Restore point')
        ,@('exact', 'Imagens disponíveis:', 'Available images:')
        ,@('exact', 'Verificação de disco', 'Disk check')
        ,@('exact', 'REPARADOR DO WINDOWS', 'WINDOWS REPAIR TOOL')
        ,@('exact', 'corrupção reparável', 'repairable corruption')
        ,@('exact', '[N] Não fazer nada', '[N] Do nothing')
        ,@('exact', 'arquivos reparados', 'files repaired')
        ,@('exact', 'App re-registrado.', 'App re-registered.')
        ,@('exact', 'Busca solicitada.', 'Update check requested.')
        ,@('exact', 'erros encontrados', 'errors found')
        ,@('exact', 'Índice inválido.', 'Invalid index.')
        ,@('exact', 'Resumo do reparo', 'Repair summary')
        ,@('exact', 'PRÓXIMOS PASSOS:', 'NEXT STEPS:')
        ,@('exact', 'Logo DevFeraBoy', 'DevFeraBoy logo')
        ,@('exact', 'ENTER para sair', 'Press ENTER to exit')
        ,@('exact', 'sem problemas', 'no problems')
        ,@('exact', 'não aplicado', 'not applied')
        ,@('exact', 'não criado', 'not created')
        ,@('exact', 'Continuar?', 'Continue?')
        ,@('exact', 'Versão 1.1.1', 'Version 1.1.1')
        ,@('exact', 'concluída', 'completed')
        ,@('exact', 'concluído', 'completed')
        ,@('exact', 'sem erros', 'no errors')
        ,@('exact', 'Escolha:', 'Choose:')
        ,@('exact', '[0] Sair', '[0] Exit')
        ,@('exact', 'saudável', 'healthy')
        ,@('exact', 'sucesso', 'success')
        ,@('exact', 'Saindo.', 'Exiting.')
        ,@('exact', 'APAGAR', 'DELETE')
        ,@('exact', 'criado', 'created')
        ,@('exact', '[S/N]', '[Y/N]')
    )
    es = @(
        ,@('exact', 'Nenhum ponto novo foi criado porque já existe um ponto recente. Seguindo com o ponto existente.', 'No se creó un punto nuevo porque ya existe uno reciente. Continuando con el punto existente.')
        ,@('exact', 'existente recente', 'existente reciente')
        ,@('regex', 'AVISO: Um novo ponto de restauração do sistema não pode ser criado porque um já foi criado nos últimos (\d+) minutos\.', 'AVISO: No se puede crear un nuevo punto de restauración del sistema porque ya se creó uno en los últimos $1 minutos.')
        ,@('exact', 'Deployment Image Servicing and Management tool', 'Herramienta de administración y mantenimiento de imágenes de implementación')
        ,@('regex', 'Version: (.+)', 'Versión: $1')
        ,@('regex', 'Image Version: (.+)', 'Versión de la imagen: $1')
        ,@('exact', 'The restore operation completed successfully.', 'La operación de restauración se completó correctamente.')
        ,@('exact', 'The operation completed successfully.', 'La operación se completó correctamente.')
        ,@('regex', 'DISM log file can be found at (.+)', 'El archivo de registro de DISM se encuentra en $1')
        ,@('regex', 'Error: (.+)', 'Error: $1')
        ,@('exact', 'Iniciando a verificação de arquivos do sistema. Esse processo levará alguns minutos.', 'Iniciando el examen de archivos del sistema. Este proceso tardará algunos minutos.')
        ,@('exact', 'Iniciando verificação de arquivos do sistema. Esse processo levará alguns minutos.', 'Iniciando el examen de archivos del sistema. Este proceso tardará algunos minutos.')
        ,@('exact', 'Iniciando a fase de verificação da verificação do sistema.', 'Iniciando la fase de verificación del examen del sistema.')
        ,@('regex', 'Verificação de (.+)% concluída\.', 'Verificación $1% completada.')
        ,@('exact', 'A Proteção de Recursos do Windows não encontrou nenhuma violação de integridade.', 'Protección de recursos de Windows no encontró ninguna infracción de integridad.')
        ,@('exact', 'A Proteção de Recursos do Windows encontrou arquivos corrompidos e os reparou com êxito.', 'Protección de recursos de Windows encontró archivos dañados y los reparó correctamente.')
        ,@('exact', 'A Proteção de Recursos do Windows encontrou arquivos corrompidos, mas não conseguiu corrigir alguns deles.', 'Protección de recursos de Windows encontró archivos dañados, pero no pudo corregir algunos de ellos.')
        ,@('exact', 'A Proteção de Recursos do Windows não pôde executar a operação solicitada.', 'Protección de recursos de Windows no pudo realizar la operación solicitada.')
        ,@('exact', 'O tipo do sistema de arquivos é NTFS.', 'El tipo del sistema de archivos es NTFS.')
        ,@('exact', 'O Windows examinou o sistema de arquivos e não encontrou problemas.', 'Windows examinó el sistema de archivos y no encontró problemas.')
        ,@('exact', 'Não é necessária nenhuma ação adicional.', 'No se requiere ninguna acción adicional.')
        ,@('regex', 'Pouco espaço livre em (.+?) \((.+?) GB\)\. Atualizações precisam de ao menos 15 GB\.', 'Poco espacio libre en $1 ($2 GB). Las actualizaciones necesitan al menos 15 GB.')
        ,@('regex', 'As pastas \.bak-(.+?) podem ser apagadas depois que as atualizações funcionarem\.', 'Las carpetas .bak-$1 pueden eliminarse cuando las actualizaciones funcionen.')
        ,@('regex', 'Não consegui renomear (.+?) \(arquivo em uso\)\. Reinicie o PC e rode de novo\.', 'No pude renombrar $1 (archivo en uso). Reinicia el PC y ejecútalo de nuevo.')
        ,@('regex', 'Serviço (.+?): estava ligado; será religado ao final\.', 'Servicio $1: estaba activo; se reactivará al final.')
        ,@('regex', 'Serviço (.+?): já estava desligado; continuará desligado\.', 'Servicio $1: ya estaba detenido; seguirá detenido.')
        ,@('regex', 'Serviço (.+?): não consegui parar; o reset pode ficar parcial\.', 'Servicio $1: no pude detenerlo; el restablecimiento puede quedar parcial.')
        ,@('regex', 'Serviço (.+?): religado\.', 'Servicio $1: reactivado.')
        ,@('regex', 'Serviço (.+?): NÃO consegui religar\. Ligue manualmente em services\.msc ou reinicie o PC\.', 'Servicio $1: NO pude reactivarlo. Actívalo manualmente en services.msc o reinicia el PC.')
        ,@('regex', 'A verificação terminou com o código (.+?)\. Veja os detalhes acima e no log\.', 'La comprobación terminó con el código $1. Consulta los detalles anteriores y el registro.')
        ,@('regex', 'O SFC encontrou (\d+) item\(ns\) que não conseguiu reparar\. Primeiros:', 'SFC encontró $1 elemento(s) que no pudo reparar. Primeros:')
        ,@('regex', 'Plataforma do Defender: (.+?)  •  antivírus do Defender ativo: False', 'Plataforma de Defender: $1  •  antivirus de Defender activo: Falso')
        ,@('regex', 'Plataforma do Defender: (.+?)  •  antivírus do Defender ativo: True', 'Plataforma de Defender: $1  •  antivirus de Defender activo: Verdadero')
        ,@('regex', 'Não encontrei install\.wim/install\.esd em (.+?):\\sources', 'No encontré install.wim/install.esd en $1:\sources')
        ,@('regex', 'Número do índice da MESMA edição do seu Windows \((.+?)\)', 'Número de índice de la MISMA edición de tu Windows ($1)')
        ,@('regex', 'Não consegui abrir uma porta local entre (\d+) e (\d+)\.', 'No pude abrir un puerto local entre $1 y $2.')
        ,@('regex', 'Iniciar-Central\.bat não foi encontrado em (.+)', 'Iniciar-Central.bat no se encontró en $1')
        ,@('regex', 'A porta (\d+) estava ocupada; usei a (\d+)\.', 'El puerto $1 estaba ocupado; usé el $2.')
        ,@('regex', 'App Windows Security instalado: versão (.+)', 'Aplicación Seguridad de Windows instalada: versión $1')
        ,@('regex', 'Central-PC\.html não encontrado em (.+)', 'Central-PC.html no encontrado en $1')
        ,@('regex', 'Limpeza de componentes(\s+)código (.+)', 'Limpieza de componentes$1código $2')
        ,@('regex', 'Não foi possível criar o atalho: (.+)', 'No se pudo crear el acceso directo: $1')
        ,@('regex', 'DISM terminou com o código 0x(.+?)\.', 'DISM terminó con el código 0x$1.')
        ,@('regex', 'Verificação de disco(\s+)código (.+)', 'Comprobación de disco$1código $2')
        ,@('regex', '(.+?) renomeada \(backup mantido\)\.', '$1 renombrada (copia de seguridad conservada).')
        ,@('regex', 'Resultado indeterminado \((.+?)\)\.', 'Resultado indeterminado ($1).')
        ,@('regex', '(\d{2}:\d{2}:\d{2})  iniciando (.+)', '$1  iniciando $2')
        ,@('regex', 'A verificação retornou erro: (.+)', 'La comprobación devolvió un error: $1')
        ,@('regex', 'A limpeza retornou código (.+?)\.', 'La limpieza devolvió el código $1.')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4})', 'Generado el $1/$2/$3')
        ,@('regex', 'Espaço livre em (.+?) : (.+?) GB', 'Espacio libre en $1: $2 GB')
        ,@('regex', 'Antes do Reparador-Windows (.+)', 'Antes de Reparador-Windows $1')
        ,@('regex', 'Detalhes do SFC salvos em: (.+)', 'Detalles de SFC guardados en: $1')
        ,@('regex', 'Não consegui montar o ISO: (.+)', 'No pude montar la ISO: $1')
        ,@('regex', 'Antivírus registrados: (.+)', 'Antivirus registrados: $1')
        ,@('regex', '(\d+) item\(ns\) sem reparo', '$1 elemento(s) sin reparar')
        ,@('regex', 'Erro ao atender (.+?): (.+)', 'Error al atender $1: $2')
        ,@('regex', 'indeterminado \((.+?)\)', 'indeterminado ($1)')
        ,@('regex', 'Painel ativo em (.+)', 'Panel activo en $1')
        ,@('regex', 'Atalho criado: (.+)', 'Acceso directo creado: $1')
        ,@('regex', 'falhou \(0x(.+?)\)', 'falló (0x$1)')
        ,@('regex', 'índice (\d+): (.+)', 'índice $1: $2')
        ,@('regex', 'Log completo: (.+)', 'Registro completo: $1')
        ,@('regex', '\[S/N\]', '[S/N]')
        ,@('exact', 'Não foi possível criar agora (o Windows limita a 1 ponto a cada 24 h ou a proteção está desligada). Seguindo mesmo assim.', 'No se pudo crear ahora (Windows lo limita a 1 punto cada 24 h o la protección está desactivada). Continuando de todos modos.')
        ,@('exact', '3. Se uma atualização específica continuar falhando, anote o código do erro e rode a opção 2 novamente após reiniciar.', '3. Si una actualización específica sigue fallando, anota el código de error y ejecuta la opción 2 de nuevo después de reiniciar.')
        ,@('exact', 'Compare a versão acima com a oferecida no Windows Update: se a instalada for igual ou maior, é só um aviso fantasma.', 'Compara la versión anterior con la ofrecida en Windows Update: si la instalada es igual o mayor, es solo un aviso fantasma.')
        ,@('exact', 'O ISO precisa ser da MESMA build, edição e idioma do seu Windows. Um ISO estável NÃO serve para uma build Insider.', 'La ISO debe ser de la MISMA compilación, edición e idioma que tu Windows. Una ISO estable NO sirve para una compilación Insider.')
        ,@('exact', 'Opções: usar um ISO da MESMA build (menu, opção 5), esperar a próxima build ou fazer uma instalação de reparo.', 'Opciones: usar una ISO de la MISMA compilación (menú, opción 5), esperar la próxima compilación o realizar una instalación de reparación.')
        ,@('exact', 'Com o Kaspersky ativo, o Defender fica desligado e é comum o KB5007651 reaparecer em loop mesmo já instalado.', 'Con Kaspersky activo, Defender permanece desactivado y es común que KB5007651 reaparezca en bucle aunque ya esté instalado.')
        ,@('exact', 'Há uma REINICIALIZAÇÃO PENDENTE. Reinicie o PC antes de reparar; isso sozinho pode destravar atualizações.', 'Hay un REINICIO PENDIENTE. Reinicia el PC antes de reparar; eso por sí solo puede desbloquear las actualizaciones.')
        ,@('exact', 'Reparando o repositório (DISM /RestoreHealth). Pode levar de 10 a 40 minutos; a barra pode parecer parada', 'Reparando el almacén de componentes (DISM /RestoreHealth). Puede tardar de 10 a 40 minutos; la barra puede parecer detenida')
        ,@('exact', 'O reparo completo leva de 20 a 60 minutos. Não desligue o PC. O histórico do Windows Update será zerado.', 'La reparación completa tarda de 20 a 60 minutos. No apagues el PC. El historial de Windows Update se borrará.')
        ,@('exact', 'Versão Insider (pré-lançamento): falhas de atualização são mais comuns e nem sempre têm conserto local.', 'Versión Insider (preliminar): los errores de actualización son más frecuentes y no siempre pueden corregirse localmente.')
        ,@('exact', '3. Confira espaço livre, antivírus de terceiros e a data/hora do sistema antes de tentar novamente.', '3. Comprueba el espacio libre, el antivirus de terceros y la fecha/hora del sistema antes de intentarlo de nuevo.')
        ,@('exact', '3. Builds de prévia são opcionais: você pode aguardar a próxima build se o PC estiver funcionando.', '3. Las compilaciones preliminares son opcionales: puedes esperar la próxima compilación si el PC funciona.')
        ,@('exact', 'Foram encontrados erros. Agende uma correção com chkdsk /f e reinicie quando o Windows solicitar.', 'Se encontraron errores. Programa una corrección con chkdsk /f y reinicia cuando Windows lo solicite.')
        ,@('exact', '3. Se o KB5007651 ainda aparecer, pause o Kaspersky por alguns minutos só durante a instalação.', '3. Si KB5007651 sigue apareciendo, pausa Kaspersky unos minutos solo durante la instalación.')
        ,@('exact', '2. Se continuar, use a opção 5 com um ISO da mesma build Insider para reparar o repositório.', '2. Si continúa, usa la opción 5 con una ISO de la misma compilación Insider para reparar el almacén de componentes.')
        ,@('exact', 'Esse código significa que o Windows Update não tem os arquivos de reparo para a sua build.', 'Este código significa que Windows Update no tiene los archivos de reparación para tu compilación.')
        ,@('exact', 'É uma verificação online: o PC continua utilizável, mas evite desligar durante o processo.', 'Es una comprobación en línea: el PC sigue utilizable, pero evita apagarlo durante el proceso.')
        ,@('exact', '2. Abra Configurações > Windows Update > Verificar atualizações e instale uma de cada vez.', '2. Abre Configuración > Windows Update > Buscar actualizaciones e instálalas una por una.')
        ,@('exact', 'Verificando o repositório de componentes (DISM /ScanHealth). Pode levar vários minutos', 'Comprobando el almacén de componentes (DISM /ScanHealth). Puede tardar varios minutos')
        ,@('exact', '2. Se continuar, use a opção 5 com um ISO da mesma versão, edição e idioma do Windows.', '2. Si continúa, usa la opción 5 con una ISO de la misma versión, edición e idioma de Windows.')
        ,@('exact', '4. Último recurso: instalação de reparo mantendo arquivos e apps. FAÇA BACKUP ANTES.', '4. Último recurso: instalación de reparación conservando archivos y aplicaciones. HAZ UNA COPIA DE SEGURIDAD ANTES.')
        ,@('exact', 'Reinicie o PC e rode o SFC de novo: alguns reparos só se completam após reiniciar.', 'Reinicia el PC y ejecuta SFC de nuevo: algunas reparaciones solo se completan después de reiniciar.')
        ,@('exact', '[Saída muito longa: o restante continua no log da ferramenta, quando ela gera um.]', '[Salida demasiado larga: el resto permanece en el registro de la herramienta, cuando genera uno.]')
        ,@('exact', 'O SFC não mostra progresso enquanto roda. Aguarde, ele ainda está trabalhando...', 'SFC no muestra el progreso mientras se ejecuta. Espera, sigue trabajando...')
        ,@('exact', 'Há reinicialização pendente. Continuar mesmo assim (recomendo reiniciar antes)?', 'Hay un reinicio pendiente. ¿Continuar de todos modos (recomiendo reiniciar antes)?')
        ,@('exact', 'Em versões Insider isso é comum e não prova que o Windows esteja danificado.', 'En versiones Insider esto es común y no demuestra que Windows esté dañado.')
        ,@('exact', 'Abra Configurações > Windows Update e clique em ''Verificar atualizações''.', 'Abre Configuración > Windows Update y haz clic en ''Buscar actualizaciones''.')
        ,@('exact', 'Mantenha esta janela aberta enquanto usa o painel. Feche-a para encerrar.', 'Mantén esta ventana abierta mientras usas el panel. Ciérrala para terminar.')
        ,@('exact', 'A permissão de administrador foi cancelada ou não pôde ser solicitada.', 'El permiso de administrador fue cancelado o no pudo solicitarse.')
        ,@('exact', 'Limpando componentes antigos do Windows (DISM /StartComponentCleanup)', 'Limpiando componentes antiguos de Windows (DISM /StartComponentCleanup)')
        ,@('exact', 'Caminho do arquivo .iso, ou letra de uma unidade já montada (ex.: E:)', 'Ruta del archivo .iso o letra de una unidad ya montada (ej.: E:)')
        ,@('exact', '[A] Apagar definitivamente (digite A e depois APAGAR para confirmar)', '[B] Borrar definitivamente (escribe B y después BORRAR para confirmar)')
        ,@('exact', 'Verificando arquivos do sistema (SFC). Pode levar de 5 a 20 minutos', 'Comprobando archivos del sistema (SFC). Puede tardar de 5 a 20 minutos')
        ,@('exact', 'Use o arquivo Iniciar-Reparo.bat (ele pede a permissão sozinho).', 'Usa el archivo Iniciar-Reparo.bat (solicita el permiso automáticamente).')
        ,@('exact', 'Feche outra Central aberta ou reinicie o PC e tente novamente.', 'Cierra cualquier otra Central abierta o reinicia el PC e inténtalo de nuevo.')
        ,@('exact', 'Redefinindo o Windows Update (cache de download e catálogo)', 'Restableciendo Windows Update (caché de descargas y catálogo)')
        ,@('exact', 'Nenhuma falha de instalação registrada nos últimos 14 dias.', 'No se registraron errores de instalación en los últimos 14 días.')
        ,@('exact', '[3] Só verificar/reparar arquivos do sistema (DISM + SFC)', '[3] Solo comprobar/reparar archivos del sistema (DISM + SFC)')
        ,@('exact', 'Este reparador precisa ser executado como ADMINISTRADOR.', 'Esta herramienta de reparación debe ejecutarse como ADMINISTRADOR.')
        ,@('exact', 'Últimas falhas registradas pelo Windows Update (14 dias)', 'Últimos errores registrados por Windows Update (14 días)')
        ,@('exact', 'Pedindo ao Windows para buscar atualizações novamente', 'Solicitando a Windows que busque actualizaciones de nuevo')
        ,@('exact', 'Não foi possível re-registrar o app (não é crítico).', 'No se pudo volver a registrar la aplicación (no es crítico).')
        ,@('exact', '[Q] Mover para QUARENTENA (reversível, recomendado)', '[C] Mover a CUARENTENA (reversible, recomendado)')
        ,@('exact', 'Reparar usando um ISO / mídia do Windows como fonte', 'Reparar usando una ISO / medio de Windows como fuente')
        ,@('exact', '[4] Corrigir o Windows Security (loop do KB5007651)', '[4] Corregir Seguridad de Windows (bucle de KB5007651)')
        ,@('exact', 'Digite APAGAR para confirmar a exclusão definitiva', 'Escribe BORRAR para confirmar la eliminación definitiva')
        ,@('exact', 'Repositório saudável: nenhuma corrupção detectada.', 'Almacén de componentes en buen estado: no se detectó corrupción.')
        ,@('exact', '1. Reinicie o PC e tente o Windows Update de novo.', '1. Reinicia el PC e intenta Windows Update de nuevo.')
        ,@('exact', 'Nenhum erro foi encontrado na unidade do sistema.', 'No se encontraron errores en la unidad del sistema.')
        ,@('exact', '[6] Verificar a unidade do sistema (chkdsk /scan)', '[6] Comprobar la unidad del sistema (chkdsk /scan)')
        ,@('exact', 'Verificando a unidade do sistema (chkdsk /scan)', 'Comprobando la unidad del sistema (chkdsk /scan)')
        ,@('exact', '[5] Reparar usando um ISO do Windows como fonte', '[5] Reparar usando una ISO de Windows como fuente')
        ,@('exact', 'Corrupção NÃO reparável pelos meios normais.', 'Corrupción NO reparable por los medios normales.')
        ,@('exact', 'PRÓXIMOS PASSOS (o reparo local não bastou):', 'PRÓXIMOS PASOS (la reparación local no fue suficiente):')
        ,@('exact', '[2] Só redefinir o Windows Update (rápido)', '[2] Solo restablecer Windows Update (rápido)')
        ,@('exact', 'App Microsoft.SecHealthUI não encontrado.', 'Aplicación Microsoft.SecHealthUI no encontrada.')
        ,@('exact', 'Criando ponto de restauração (segurança)', 'Creando un punto de restauración (seguridad)')
        ,@('exact', 'Re-registrando o app Windows Security...', 'Volviendo a registrar la aplicación Seguridad de Windows...')
        ,@('exact', 'Corrupção detectada, mas reparável.', 'Corrupción detectada, pero reparable.')
        ,@('exact', 'DISM concluiu o reparo com sucesso.', 'DISM completó la reparación correctamente.')
        ,@('exact', 'O SFC reparou arquivos corrompidos.', 'SFC reparó archivos dañados.')
        ,@('exact', 'Limpeza de componentes concluída.', 'Limpieza de componentes completada.')
        ,@('exact', '[1] Reparo completo (recomendado)', '[1] Reparación completa (recomendada)')
        ,@('exact', 'O SFC não encontrou problemas.', 'SFC no encontró problemas.')
        ,@('exact', 'Windows Security (re-registro)', 'Seguridad de Windows (nuevo registro)')
        ,@('exact', 'Ponto de restauração criado.', 'Punto de restauración creado.')
        ,@('exact', 'Windows Security / KB5007651', 'Seguridad de Windows / KB5007651')
        ,@('exact', 'parcial (reinicie e repita)', 'parcial (reinicia y repite)')
        ,@('exact', 'Estado atual do sistema', 'Estado actual del sistema')
        ,@('exact', 'Reset do Windows Update', 'Restablecimiento de Windows Update')
        ,@('exact', '1. REINICIE o PC agora.', '1. REINICIA el PC ahora.')
        ,@('exact', 'Limpeza de componentes', 'Limpieza de componentes')
        ,@('exact', 'Reiniciar o PC agora?', '¿Reiniciar el PC ahora?')
        ,@('exact', 'corrupção irreparável', 'corrupción irreparable')
        ,@('exact', 'Ponto de restauração', 'Punto de restauración')
        ,@('exact', 'Imagens disponíveis:', 'Imágenes disponibles:')
        ,@('exact', 'Verificação de disco', 'Comprobación de disco')
        ,@('exact', 'REPARADOR DO WINDOWS', 'REPARADOR DE WINDOWS')
        ,@('exact', 'corrupção reparável', 'corrupción reparable')
        ,@('exact', '[N] Não fazer nada', '[N] No hacer nada')
        ,@('exact', 'arquivos reparados', 'archivos reparados')
        ,@('exact', 'App re-registrado.', 'Aplicación registrada de nuevo.')
        ,@('exact', 'Busca solicitada.', 'Búsqueda solicitada.')
        ,@('exact', 'erros encontrados', 'errores encontrados')
        ,@('exact', 'Índice inválido.', 'Índice no válido.')
        ,@('exact', 'Resumo do reparo', 'Resumen de la reparación')
        ,@('exact', 'PRÓXIMOS PASSOS:', 'PRÓXIMOS PASOS:')
        ,@('exact', 'Logo DevFeraBoy', 'Logotipo de DevFeraBoy')
        ,@('exact', 'ENTER para sair', 'Pulsa ENTER para salir')
        ,@('exact', 'sem problemas', 'sin problemas')
        ,@('exact', 'não aplicado', 'no aplicado')
        ,@('exact', 'não criado', 'no creado')
        ,@('exact', 'Continuar?', '¿Continuar?')
        ,@('exact', 'Versão 1.1.1', 'Versión 1.1.1')
        ,@('exact', 'concluída', 'completada')
        ,@('exact', 'concluído', 'completado')
        ,@('exact', 'sem erros', 'sin errores')
        ,@('exact', 'Escolha:', 'Elige:')
        ,@('exact', '[0] Sair', '[0] Salir')
        ,@('exact', 'saudável', 'en buen estado')
        ,@('exact', 'sucesso', 'correcto')
        ,@('exact', 'Saindo.', 'Saliendo.')
        ,@('exact', 'APAGAR', 'BORRAR')
        ,@('exact', 'criado', 'creado')
        ,@('exact', '[S/N]', '[S/N]')
    )
    fr = @(
        ,@('exact', 'Nenhum ponto novo foi criado porque já existe um ponto recente. Seguindo com o ponto existente.', 'Aucun nouveau point n’’a été créé car un point récent existe déjà. Poursuite avec le point existant.')
        ,@('exact', 'existente recente', 'existant récent')
        ,@('regex', 'AVISO: Um novo ponto de restauração do sistema não pode ser criado porque um já foi criado nos últimos (\d+) minutos\.', 'AVERTISSEMENT : un nouveau point de restauration système ne peut pas être créé car un point a déjà été créé au cours des $1 dernières minutes.')
        ,@('exact', 'Deployment Image Servicing and Management tool', 'Outil de gestion et de maintenance des images de déploiement')
        ,@('regex', 'Version: (.+)', 'Version : $1')
        ,@('regex', 'Image Version: (.+)', 'Version de l’’image : $1')
        ,@('exact', 'The restore operation completed successfully.', 'L’’opération de restauration s’’est terminée avec succès.')
        ,@('exact', 'The operation completed successfully.', 'L’’opération s’’est terminée avec succès.')
        ,@('regex', 'DISM log file can be found at (.+)', 'Le fichier journal DISM se trouve dans $1')
        ,@('regex', 'Error: (.+)', 'Erreur : $1')
        ,@('exact', 'Iniciando a verificação de arquivos do sistema. Esse processo levará alguns minutos.', 'Début de l’’analyse des fichiers système. Ce processus prendra quelques minutes.')
        ,@('exact', 'Iniciando verificação de arquivos do sistema. Esse processo levará alguns minutos.', 'Début de l’’analyse des fichiers système. Ce processus prendra quelques minutes.')
        ,@('exact', 'Iniciando a fase de verificação da verificação do sistema.', 'Début de la phase de vérification de l’’analyse du système.')
        ,@('regex', 'Verificação de (.+)% concluída\.', 'Vérification $1 % terminée.')
        ,@('exact', 'A Proteção de Recursos do Windows não encontrou nenhuma violação de integridade.', 'La Protection des ressources Windows n’’a trouvé aucune violation d’’intégrité.')
        ,@('exact', 'A Proteção de Recursos do Windows encontrou arquivos corrompidos e os reparou com êxito.', 'La Protection des ressources Windows a trouvé des fichiers endommagés et les a réparés avec succès.')
        ,@('exact', 'A Proteção de Recursos do Windows encontrou arquivos corrompidos, mas não conseguiu corrigir alguns deles.', 'La Protection des ressources Windows a trouvé des fichiers endommagés, mais n’’a pas pu en réparer certains.')
        ,@('exact', 'A Proteção de Recursos do Windows não pôde executar a operação solicitada.', 'La Protection des ressources Windows n’’a pas pu effectuer l’’opération demandée.')
        ,@('exact', 'O tipo do sistema de arquivos é NTFS.', 'Le type du système de fichiers est NTFS.')
        ,@('exact', 'O Windows examinou o sistema de arquivos e não encontrou problemas.', 'Windows a analysé le système de fichiers et n’’a trouvé aucun problème.')
        ,@('exact', 'Não é necessária nenhuma ação adicional.', 'Aucune action supplémentaire n’’est requise.')
        ,@('regex', 'Pouco espaço livre em (.+?) \((.+?) GB\)\. Atualizações precisam de ao menos 15 GB\.', 'Espace libre insuffisant sur $1 ($2 Go). Les mises à jour nécessitent au moins 15 Go.')
        ,@('regex', 'As pastas \.bak-(.+?) podem ser apagadas depois que as atualizações funcionarem\.', 'Les dossiers .bak-$1 pourront être supprimés une fois les mises à jour fonctionnelles.')
        ,@('regex', 'Não consegui renomear (.+?) \(arquivo em uso\)\. Reinicie o PC e rode de novo\.', 'Impossible de renommer $1 (fichier utilisé). Redémarrez le PC et relancez l''outil.')
        ,@('regex', 'Serviço (.+?): estava ligado; será religado ao final\.', 'Service $1 : était actif ; il sera redémarré à la fin.')
        ,@('regex', 'Serviço (.+?): já estava desligado; continuará desligado\.', 'Service $1 : était déjà arrêté ; il restera arrêté.')
        ,@('regex', 'Serviço (.+?): não consegui parar; o reset pode ficar parcial\.', 'Service $1 : impossible de l’’arrêter ; la réinitialisation peut être partielle.')
        ,@('regex', 'Serviço (.+?): religado\.', 'Service $1 : redémarré.')
        ,@('regex', 'Serviço (.+?): NÃO consegui religar\. Ligue manualmente em services\.msc ou reinicie o PC\.', 'Service $1 : impossible de le redémarrer. Démarrez-le manuellement dans services.msc ou redémarrez le PC.')
        ,@('regex', 'A verificação terminou com o código (.+?)\. Veja os detalhes acima e no log\.', 'La vérification s''est terminée avec le code $1. Consultez les détails ci-dessus et dans le journal.')
        ,@('regex', 'O SFC encontrou (\d+) item\(ns\) que não conseguiu reparar\. Primeiros:', 'SFC a trouvé $1 élément(s) qu''il n''a pas pu réparer. Premiers :')
        ,@('regex', 'Plataforma do Defender: (.+?)  •  antivírus do Defender ativo: False', 'Plateforme Defender : $1  •  antivirus Defender actif : Faux')
        ,@('regex', 'Plataforma do Defender: (.+?)  •  antivírus do Defender ativo: True', 'Plateforme Defender : $1  •  antivirus Defender actif : Vrai')
        ,@('regex', 'Não encontrei install\.wim/install\.esd em (.+?):\\sources', 'Impossible de trouver install.wim/install.esd dans $1:\sources')
        ,@('regex', 'Número do índice da MESMA edição do seu Windows \((.+?)\)', 'Numéro d''index de la MÊME édition que votre Windows ($1)')
        ,@('regex', 'Não consegui abrir uma porta local entre (\d+) e (\d+)\.', 'Impossible d''ouvrir un port local entre $1 et $2.')
        ,@('regex', 'Iniciar-Central\.bat não foi encontrado em (.+)', 'Iniciar-Central.bat introuvable dans $1')
        ,@('regex', 'A porta (\d+) estava ocupada; usei a (\d+)\.', 'Le port $1 était occupé ; j''ai utilisé le $2.')
        ,@('regex', 'App Windows Security instalado: versão (.+)', 'Application Sécurité Windows installée : version $1')
        ,@('regex', 'Central-PC\.html não encontrado em (.+)', 'Central-PC.html introuvable dans $1')
        ,@('regex', 'Limpeza de componentes(\s+)código (.+)', 'Nettoyage des composants$1code $2')
        ,@('regex', 'Não foi possível criar o atalho: (.+)', 'Impossible de créer le raccourci : $1')
        ,@('regex', 'DISM terminou com o código 0x(.+?)\.', 'DISM s''est terminé avec le code 0x$1.')
        ,@('regex', 'Verificação de disco(\s+)código (.+)', 'Vérification du disque$1code $2')
        ,@('regex', '(.+?) renomeada \(backup mantido\)\.', '$1 renommé (sauvegarde conservée).')
        ,@('regex', 'Resultado indeterminado \((.+?)\)\.', 'Résultat indéterminé ($1).')
        ,@('regex', '(\d{2}:\d{2}:\d{2})  iniciando (.+)', '$1  démarrage de $2')
        ,@('regex', 'A verificação retornou erro: (.+)', 'La vérification a renvoyé une erreur : $1')
        ,@('regex', 'A limpeza retornou código (.+?)\.', 'Le nettoyage a renvoyé le code $1.')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4})', 'Généré le $1/$2/$3')
        ,@('regex', 'Espaço livre em (.+?) : (.+?) GB', 'Espace libre sur $1 : $2 Go')
        ,@('regex', 'Antes do Reparador-Windows (.+)', 'Avant Reparador-Windows $1')
        ,@('regex', 'Detalhes do SFC salvos em: (.+)', 'Détails SFC enregistrés dans : $1')
        ,@('regex', 'Não consegui montar o ISO: (.+)', 'Impossible de monter l''ISO : $1')
        ,@('regex', 'Antivírus registrados: (.+)', 'Antivirus enregistrés : $1')
        ,@('regex', '(\d+) item\(ns\) sem reparo', '$1 élément(s) non réparé(s)')
        ,@('regex', 'Erro ao atender (.+?): (.+)', 'Erreur lors du traitement de $1 : $2')
        ,@('regex', 'indeterminado \((.+?)\)', 'indéterminé ($1)')
        ,@('regex', 'Painel ativo em (.+)', 'Panneau actif à l''adresse $1')
        ,@('regex', 'Atalho criado: (.+)', 'Raccourci créé : $1')
        ,@('regex', 'falhou \(0x(.+?)\)', 'échec (0x$1)')
        ,@('regex', 'índice (\d+): (.+)', 'index $1 : $2')
        ,@('regex', 'Log completo: (.+)', 'Journal complet : $1')
        ,@('regex', '\[S/N\]', '[O/N]')
        ,@('exact', 'Não foi possível criar agora (o Windows limita a 1 ponto a cada 24 h ou a proteção está desligada). Seguindo mesmo assim.', 'Impossible de le créer maintenant (Windows limite à 1 point toutes les 24 h ou la protection est désactivée). Poursuite malgré tout.')
        ,@('exact', '3. Se uma atualização específica continuar falhando, anote o código do erro e rode a opção 2 novamente após reiniciar.', '3. Si une mise à jour spécifique continue d''échouer, notez le code d''erreur et relancez l''option 2 après le redémarrage.')
        ,@('exact', 'Compare a versão acima com a oferecida no Windows Update: se a instalada for igual ou maior, é só um aviso fantasma.', 'Comparez la version ci-dessus à celle proposée dans Windows Update : si la version installée est égale ou supérieure, il s''agit seulement d''un avertissement fantôme.')
        ,@('exact', 'O ISO precisa ser da MESMA build, edição e idioma do seu Windows. Um ISO estável NÃO serve para uma build Insider.', 'L''ISO doit correspondre à la MÊME build, édition et langue que votre Windows. Une ISO stable ne convient PAS à une build Insider.')
        ,@('exact', 'Opções: usar um ISO da MESMA build (menu, opção 5), esperar a próxima build ou fazer uma instalação de reparo.', 'Options : utiliser une ISO de la MÊME build (menu, option 5), attendre la prochaine build ou effectuer une installation de réparation.')
        ,@('exact', 'Com o Kaspersky ativo, o Defender fica desligado e é comum o KB5007651 reaparecer em loop mesmo já instalado.', 'Avec Kaspersky actif, Defender reste désactivé et KB5007651 réapparaît souvent en boucle même s''il est déjà installé.')
        ,@('exact', 'Há uma REINICIALIZAÇÃO PENDENTE. Reinicie o PC antes de reparar; isso sozinho pode destravar atualizações.', 'Un REDÉMARRAGE EST EN ATTENTE. Redémarrez le PC avant la réparation ; cela peut à lui seul débloquer les mises à jour.')
        ,@('exact', 'Reparando o repositório (DISM /RestoreHealth). Pode levar de 10 a 40 minutos; a barra pode parecer parada', 'Réparation du magasin de composants (DISM /RestoreHealth). Cela peut prendre de 10 à 40 minutes ; la barre peut sembler bloquée')
        ,@('exact', 'O reparo completo leva de 20 a 60 minutos. Não desligue o PC. O histórico do Windows Update será zerado.', 'La réparation complète prend de 20 à 60 minutes. N''éteignez pas le PC. L''historique de Windows Update sera effacé.')
        ,@('exact', 'Versão Insider (pré-lançamento): falhas de atualização são mais comuns e nem sempre têm conserto local.', 'Version Insider (préversion) : les échecs de mise à jour sont plus fréquents et ne peuvent pas toujours être corrigés localement.')
        ,@('exact', '3. Confira espaço livre, antivírus de terceiros e a data/hora do sistema antes de tentar novamente.', '3. Vérifiez l''espace libre, l''antivirus tiers et la date/heure du système avant de réessayer.')
        ,@('exact', '3. Builds de prévia são opcionais: você pode aguardar a próxima build se o PC estiver funcionando.', '3. Les builds de préversion sont facultatives : vous pouvez attendre la prochaine build si le PC fonctionne.')
        ,@('exact', 'Foram encontrados erros. Agende uma correção com chkdsk /f e reinicie quando o Windows solicitar.', 'Des erreurs ont été trouvées. Planifiez une réparation avec chkdsk /f et redémarrez lorsque Windows le demandera.')
        ,@('exact', '3. Se o KB5007651 ainda aparecer, pause o Kaspersky por alguns minutos só durante a instalação.', '3. Si KB5007651 apparaît toujours, mettez Kaspersky en pause quelques minutes uniquement pendant l''installation.')
        ,@('exact', '2. Se continuar, use a opção 5 com um ISO da mesma build Insider para reparar o repositório.', '2. Si le problème persiste, utilisez l''option 5 avec une ISO de la même build Insider pour réparer le magasin de composants.')
        ,@('exact', 'Esse código significa que o Windows Update não tem os arquivos de reparo para a sua build.', 'Ce code signifie que Windows Update ne dispose pas des fichiers de réparation pour votre build.')
        ,@('exact', 'É uma verificação online: o PC continua utilizável, mas evite desligar durante o processo.', 'Il s''agit d''une vérification en ligne : le PC reste utilisable, mais évitez de l''éteindre pendant le processus.')
        ,@('exact', '2. Abra Configurações > Windows Update > Verificar atualizações e instale uma de cada vez.', '2. Ouvrez Paramètres > Windows Update > Rechercher des mises à jour et installez-les une par une.')
        ,@('exact', 'Verificando o repositório de componentes (DISM /ScanHealth). Pode levar vários minutos', 'Vérification du magasin de composants (DISM /ScanHealth). Cela peut prendre plusieurs minutes')
        ,@('exact', '2. Se continuar, use a opção 5 com um ISO da mesma versão, edição e idioma do Windows.', '2. Si le problème persiste, utilisez l''option 5 avec une ISO de la même version, édition et langue de Windows.')
        ,@('exact', '4. Último recurso: instalação de reparo mantendo arquivos e apps. FAÇA BACKUP ANTES.', '4. Dernier recours : installation de réparation en conservant fichiers et applications. SAUVEGARDEZ D''ABORD.')
        ,@('exact', 'Reinicie o PC e rode o SFC de novo: alguns reparos só se completam após reiniciar.', 'Redémarrez le PC et relancez SFC : certaines réparations ne se terminent qu''après un redémarrage.')
        ,@('exact', '[Saída muito longa: o restante continua no log da ferramenta, quando ela gera um.]', '[Sortie trop longue : le reste se trouve dans le journal de l''outil, lorsqu''il en crée un.]')
        ,@('exact', 'O SFC não mostra progresso enquanto roda. Aguarde, ele ainda está trabalhando...', 'SFC n''affiche pas la progression pendant son exécution. Veuillez patienter, il travaille toujours...')
        ,@('exact', 'Há reinicialização pendente. Continuar mesmo assim (recomendo reiniciar antes)?', 'Un redémarrage est en attente. Continuer malgré tout (je recommande de redémarrer d''abord) ?')
        ,@('exact', 'Em versões Insider isso é comum e não prova que o Windows esteja danificado.', 'Sur les versions Insider, c''est courant et cela ne prouve pas que Windows est endommagé.')
        ,@('exact', 'Abra Configurações > Windows Update e clique em ''Verificar atualizações''.', 'Ouvrez Paramètres > Windows Update et cliquez sur « Rechercher des mises à jour ».')
        ,@('exact', 'Mantenha esta janela aberta enquanto usa o painel. Feche-a para encerrar.', 'Gardez cette fenêtre ouverte pendant l''utilisation du panneau. Fermez-la pour terminer.')
        ,@('exact', 'A permissão de administrador foi cancelada ou não pôde ser solicitada.', 'L''autorisation d''administrateur a été annulée ou n''a pas pu être demandée.')
        ,@('exact', 'Limpando componentes antigos do Windows (DISM /StartComponentCleanup)', 'Nettoyage des anciens composants Windows (DISM /StartComponentCleanup)')
        ,@('exact', 'Caminho do arquivo .iso, ou letra de uma unidade já montada (ex.: E:)', 'Chemin du fichier .iso ou lettre d''un lecteur déjà monté (ex. : E:)')
        ,@('exact', '[A] Apagar definitivamente (digite A e depois APAGAR para confirmar)', '[E] Effacer définitivement (saisissez E puis EFFACER pour confirmer)')
        ,@('exact', 'Verificando arquivos do sistema (SFC). Pode levar de 5 a 20 minutos', 'Vérification des fichiers système (SFC). Cela peut prendre de 5 à 20 minutes')
        ,@('exact', 'Use o arquivo Iniciar-Reparo.bat (ele pede a permissão sozinho).', 'Utilisez le fichier Iniciar-Reparo.bat (il demande l''autorisation automatiquement).')
        ,@('exact', 'Feche outra Central aberta ou reinicie o PC e tente novamente.', 'Fermez toute autre fenêtre Central ouverte ou redémarrez le PC et réessayez.')
        ,@('exact', 'Redefinindo o Windows Update (cache de download e catálogo)', 'Réinitialisation de Windows Update (cache de téléchargement et catalogue)')
        ,@('exact', 'Nenhuma falha de instalação registrada nos últimos 14 dias.', 'Aucun échec d''installation enregistré au cours des 14 derniers jours.')
        ,@('exact', '[3] Só verificar/reparar arquivos do sistema (DISM + SFC)', '[3] Vérifier/réparer uniquement les fichiers système (DISM + SFC)')
        ,@('exact', 'Este reparador precisa ser executado como ADMINISTRADOR.', 'Cet outil de réparation doit être exécuté en tant qu''ADMINISTRATEUR.')
        ,@('exact', 'Últimas falhas registradas pelo Windows Update (14 dias)', 'Derniers échecs enregistrés par Windows Update (14 jours)')
        ,@('exact', 'Pedindo ao Windows para buscar atualizações novamente', 'Demande à Windows de rechercher à nouveau des mises à jour')
        ,@('exact', 'Não foi possível re-registrar o app (não é crítico).', 'Impossible de réenregistrer l''application (ce n''est pas critique).')
        ,@('exact', '[Q] Mover para QUARENTENA (reversível, recomendado)', '[Q] Déplacer en QUARANTAINE (réversible, recommandé)')
        ,@('exact', 'Reparar usando um ISO / mídia do Windows como fonte', 'Réparer à l''aide d''une ISO / d''un support Windows comme source')
        ,@('exact', '[4] Corrigir o Windows Security (loop do KB5007651)', '[4] Corriger Sécurité Windows (boucle KB5007651)')
        ,@('exact', 'Digite APAGAR para confirmar a exclusão definitiva', 'Saisissez EFFACER pour confirmer la suppression définitive')
        ,@('exact', 'Repositório saudável: nenhuma corrupção detectada.', 'Magasin de composants sain : aucune corruption détectée.')
        ,@('exact', '1. Reinicie o PC e tente o Windows Update de novo.', '1. Redémarrez le PC et réessayez Windows Update.')
        ,@('exact', 'Nenhum erro foi encontrado na unidade do sistema.', 'Aucune erreur n''a été trouvée sur le lecteur système.')
        ,@('exact', '[6] Verificar a unidade do sistema (chkdsk /scan)', '[6] Vérifier le lecteur système (chkdsk /scan)')
        ,@('exact', 'Verificando a unidade do sistema (chkdsk /scan)', 'Vérification du lecteur système (chkdsk /scan)')
        ,@('exact', '[5] Reparar usando um ISO do Windows como fonte', '[5] Réparer à l''aide d''une ISO Windows comme source')
        ,@('exact', 'Corrupção NÃO reparável pelos meios normais.', 'Corruption NON réparable par les moyens normaux.')
        ,@('exact', 'PRÓXIMOS PASSOS (o reparo local não bastou):', 'PROCHAINES ÉTAPES (la réparation locale n''a pas suffi) :')
        ,@('exact', '[2] Só redefinir o Windows Update (rápido)', '[2] Réinitialiser uniquement Windows Update (rapide)')
        ,@('exact', 'App Microsoft.SecHealthUI não encontrado.', 'Application Microsoft.SecHealthUI introuvable.')
        ,@('exact', 'Criando ponto de restauração (segurança)', 'Création d''un point de restauration (sécurité)')
        ,@('exact', 'Re-registrando o app Windows Security...', 'Réenregistrement de l''application Sécurité Windows...')
        ,@('exact', 'Corrupção detectada, mas reparável.', 'Corruption détectée, mais réparable.')
        ,@('exact', 'DISM concluiu o reparo com sucesso.', 'DISM a terminé la réparation avec succès.')
        ,@('exact', 'O SFC reparou arquivos corrompidos.', 'SFC a réparé des fichiers corrompus.')
        ,@('exact', 'Limpeza de componentes concluída.', 'Nettoyage des composants terminé.')
        ,@('exact', '[1] Reparo completo (recomendado)', '[1] Réparation complète (recommandée)')
        ,@('exact', 'O SFC não encontrou problemas.', 'SFC n''a trouvé aucun problème.')
        ,@('exact', 'Windows Security (re-registro)', 'Sécurité Windows (réenregistrement)')
        ,@('exact', 'Ponto de restauração criado.', 'Point de restauration créé.')
        ,@('exact', 'Windows Security / KB5007651', 'Sécurité Windows / KB5007651')
        ,@('exact', 'parcial (reinicie e repita)', 'partiel (redémarrez et répétez)')
        ,@('exact', 'Estado atual do sistema', 'État actuel du système')
        ,@('exact', 'Reset do Windows Update', 'Réinitialisation de Windows Update')
        ,@('exact', '1. REINICIE o PC agora.', '1. REDÉMARREZ le PC maintenant.')
        ,@('exact', 'Limpeza de componentes', 'Nettoyage des composants')
        ,@('exact', 'Reiniciar o PC agora?', 'Redémarrer le PC maintenant ?')
        ,@('exact', 'corrupção irreparável', 'corruption irréparable')
        ,@('exact', 'Ponto de restauração', 'Point de restauration')
        ,@('exact', 'Imagens disponíveis:', 'Images disponibles :')
        ,@('exact', 'Verificação de disco', 'Vérification du disque')
        ,@('exact', 'REPARADOR DO WINDOWS', 'OUTIL DE RÉPARATION WINDOWS')
        ,@('exact', 'corrupção reparável', 'corruption réparable')
        ,@('exact', '[N] Não fazer nada', '[N] Ne rien faire')
        ,@('exact', 'arquivos reparados', 'fichiers réparés')
        ,@('exact', 'App re-registrado.', 'Application réenregistrée.')
        ,@('exact', 'Busca solicitada.', 'Recherche demandée.')
        ,@('exact', 'erros encontrados', 'erreurs trouvées')
        ,@('exact', 'Índice inválido.', 'Index non valide.')
        ,@('exact', 'Resumo do reparo', 'Résumé de la réparation')
        ,@('exact', 'PRÓXIMOS PASSOS:', 'PROCHAINES ÉTAPES :')
        ,@('exact', 'Logo DevFeraBoy', 'Logo DevFeraBoy')
        ,@('exact', 'ENTER para sair', 'Appuyez sur ENTRÉE pour quitter')
        ,@('exact', 'sem problemas', 'aucun problème')
        ,@('exact', 'não aplicado', 'non appliqué')
        ,@('exact', 'não criado', 'non créé')
        ,@('exact', 'Continuar?', 'Continuer ?')
        ,@('exact', 'Versão 1.1.1', 'Version 1.1.1')
        ,@('exact', 'concluída', 'terminé')
        ,@('exact', 'concluído', 'terminé')
        ,@('exact', 'sem erros', 'aucune erreur')
        ,@('exact', 'Escolha:', 'Choisissez :')
        ,@('exact', '[0] Sair', '[0] Quitter')
        ,@('exact', 'saudável', 'sain')
        ,@('exact', 'sucesso', 'succès')
        ,@('exact', 'Saindo.', 'Sortie.')
        ,@('exact', 'APAGAR', 'EFFACER')
        ,@('exact', 'criado', 'créé')
        ,@('exact', '[S/N]', '[O/N]')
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

try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
$ProgressPreference = 'SilentlyContinue'
$stamp = Get-Date -Format 'yyyyMMdd-HHmm'
# Pasta propria de saida: todos os arquivos gerados ficam juntos em
# Documentos\DevFeraBoy\Central-do-Pc (criada automaticamente).
$pastaSaida = [Environment]::GetFolderPath('MyDocuments')
if (-not $pastaSaida -and $env:USERPROFILE) { $pastaSaida = Join-Path $env:USERPROFILE 'Documents' }
if ($pastaSaida) {
    $pastaSaida = Join-Path $pastaSaida 'DevFeraBoy\Central-do-Pc'
    try { New-Item -ItemType Directory -Path $pastaSaida -Force | Out-Null } catch {}
}
if (-not $pastaSaida -or -not (Test-Path -LiteralPath $pastaSaida)) { $pastaSaida = $env:USERPROFILE }
$logPath = Join-Path $pastaSaida "Central-do-Pc-Reparo-$stamp.log"
$script:Resumo = New-Object System.Collections.ArrayList
$script:Insider = $false
$script:TemKaspersky = $false

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host ""
    Write-Host "  Este reparador precisa ser executado como ADMINISTRADOR." -ForegroundColor Red
    Write-Host "  Use o arquivo Iniciar-Reparo.bat (ele pede a permissão sozinho)." -ForegroundColor Red
    Write-Host "  ENTER para sair" -ForegroundColor White
    Read-Host | Out-Null
    return
}

# ------------------------------------------------------------ utilidades
function Titulo($t) { Write-Host ""; Write-Host "  ▌ $t" -ForegroundColor Red }
function Info($t)   { Write-Host "    $t" -ForegroundColor Gray }
function Bom($t)    { Write-Host "    ✔ $t" -ForegroundColor White }
function Aviso($t)  { Write-Host "    ▲ $t" -ForegroundColor Red }
function Falha($t)  { Write-Host "    ✖ $t" -ForegroundColor Red }
function Add-Resumo($etapa, $resultado, $tipo) { [void]$script:Resumo.Add([pscustomobject]@{ Etapa = $etapa; Resultado = $resultado; Tipo = $tipo }) }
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

# ------------------------------------------------------------ etapas
function Mostrar-Estado {
    Titulo "Estado atual do sistema"
    $os  = Get-CimInstance Win32_OperatingSystem
    $cv  = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
    $ins = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\WindowsSelfHost\Applicability' -ErrorAction SilentlyContinue
    Info "$($os.Caption) • build $($os.BuildNumber).$($cv.UBR)"
    if ($ins -and $ins.IsBuildFlightingEnabled -eq 1) { $script:Insider = $true; Aviso "Versão Insider (pré-lançamento): falhas de atualização são mais comuns e nem sempre têm conserto local." }
    $livre = [math]::Round((Get-PSDrive -Name $env:SystemDrive.TrimEnd(':')).Free / 1GB, 1)
    if ($livre -lt 15) { Aviso "Pouco espaço livre em $env:SystemDrive ($livre GB). Atualizações precisam de ao menos 15 GB." } else { Info "Espaço livre em $env:SystemDrive : $livre GB" }
    $av = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction SilentlyContinue | ForEach-Object { $_.displayName } | Select-Object -Unique)
    if ($av.Count) { Info "Antivírus registrados: $($av -join ', ')" }
    $pend = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
            (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')
    if ($pend) { Aviso "Há uma REINICIALIZAÇÃO PENDENTE. Reinicie o PC antes de reparar; isso sozinho pode destravar atualizações." }
    return $pend
}

function Criar-PontoRestauracao {
    Titulo "Criando ponto de restauração (segurança)"
    try {
        Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction SilentlyContinue
        $antes = Get-ComputerRestorePoint -ErrorAction SilentlyContinue | Sort-Object SequenceNumber -Descending | Select-Object -First 1
        Checkpoint-Computer -Description "Antes do Reparador-Windows $stamp" -RestorePointType MODIFY_SETTINGS -ErrorAction Stop -WarningAction SilentlyContinue
        $depois = Get-ComputerRestorePoint -ErrorAction SilentlyContinue | Sort-Object SequenceNumber -Descending | Select-Object -First 1
        if ($depois -and (-not $antes -or $depois.SequenceNumber -gt $antes.SequenceNumber)) {
            Bom "Ponto de restauração criado."
            Add-Resumo 'Ponto de restauração' 'criado' 'ok'
        } else {
            Aviso "Nenhum ponto novo foi criado porque já existe um ponto recente. Seguindo com o ponto existente."
            Add-Resumo 'Ponto de restauração' 'existente recente' 'warn'
        }
    } catch {
        Aviso "Não foi possível criar agora (o Windows limita a 1 ponto a cada 24 h ou a proteção está desligada). Seguindo mesmo assim."
        Add-Resumo 'Ponto de restauração' 'não criado' 'warn'
    }
}

function Verificar-Imagem {
    Titulo "Verificando o repositório de componentes (DISM /ScanHealth). Pode levar vários minutos"
    $st = 'Erro'
    try {
        $r  = Repair-WindowsImage -Online -ScanHealth -ErrorAction Stop
        $st = [string]$r.ImageHealthState
    } catch { Aviso "A verificação retornou erro: $($_.Exception.Message)" }
    switch ($st) {
        'Healthy'       { Bom "Repositório saudável: nenhuma corrupção detectada."; Add-Resumo 'DISM ScanHealth' 'saudável' 'ok' }
        'Repairable'    { Aviso "Corrupção detectada, mas reparável."; Add-Resumo 'DISM ScanHealth' 'corrupção reparável' 'warn' }
        'NonRepairable' { Falha "Corrupção NÃO reparável pelos meios normais."; Add-Resumo 'DISM ScanHealth' 'corrupção irreparável' 'crit' }
        default         { Aviso "Resultado indeterminado ($st)."; Add-Resumo 'DISM ScanHealth' "indeterminado ($st)" 'warn' }
    }
    return $st
}

function Restaurar-Imagem($extra = @()) {
    Titulo "Reparando o repositório (DISM /RestoreHealth). Pode levar de 10 a 40 minutos; a barra pode parecer parada"
    $idiomaDism = if ($script:CentralLang -eq 'pt') { @() } else { @('/English') }
    & dism.exe /Online /Cleanup-Image /RestoreHealth @extra @idiomaDism | ForEach-Object { Write-Host $_ -ForegroundColor Gray }
    $code = [int]$LASTEXITCODE
    $hex  = '{0:X8}' -f $code
    if ($code -eq 0) {
        Bom "DISM concluiu o reparo com sucesso."
        Add-Resumo 'DISM RestoreHealth' 'sucesso' 'ok'
    } else {
        Falha "DISM terminou com o código 0x$hex."
        if ($hex -in @('800F081F', '800F0915', '800F0906')) {
            Aviso "Esse código significa que o Windows Update não tem os arquivos de reparo para a sua build."
            Aviso "Em versões Insider isso é comum e não prova que o Windows esteja danificado."
            Aviso "Opções: usar um ISO da MESMA build (menu, opção 5), esperar a próxima build ou fazer uma instalação de reparo."
        }
        Add-Resumo 'DISM RestoreHealth' "falhou (0x$hex)" 'crit'
    }
    return $code
}

function Rodar-Sfc {
    Titulo "Verificando arquivos do sistema (SFC). Pode levar de 5 a 20 minutos"
    $inicio = Get-Date
    Info "O SFC não mostra progresso enquanto roda. Aguarde, ele ainda está trabalhando..."
    $codAntes = [Console]::OutputEncoding
    try { [Console]::OutputEncoding = [System.Text.Encoding]::Unicode } catch {}
    $saidaSfc = & sfc.exe /scannow
    try { [Console]::OutputEncoding = $codAntes } catch {}
    $saidaSfc | ForEach-Object { ($_ -replace "`0", '').Trim() } | Where-Object { $_ } | ForEach-Object { Write-Host "    $_" -ForegroundColor Gray }
    $cbs = "$env:WINDIR\Logs\CBS\CBS.log"
    $linhas = @()
    if (Test-Path $cbs) {
        $tmp = Join-Path $env:TEMP "cbs-copia-$stamp.log"
        $fonte = $cbs
        try { Copy-Item -LiteralPath $cbs -Destination $tmp -Force -ErrorAction Stop; $fonte = $tmp } catch {}
        $limite = $inicio.AddMinutes(-1)
        $linhas = @(Select-String -Path $fonte -Pattern '\[SR\]' -ErrorAction SilentlyContinue | ForEach-Object {
            $d = [datetime]::MinValue
            if ($_.Line.Length -ge 19 -and [datetime]::TryParseExact($_.Line.Substring(0, 19), 'yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d) -and $d -ge $limite) { $_.Line }
        })
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
    }
    $naoRep = @($linhas | Where-Object { $_ -match 'Cannot repair member file' })
    $rep    = @($linhas | Where-Object { $_ -match 'Repairing corrupted file|Repair complete' })
    if ($linhas.Count -gt 0) {
        $arq = Join-Path $pastaSaida "SFC-detalhes-$stamp.txt"
        $linhas | Out-File -FilePath $arq -Encoding UTF8
        Info "Detalhes do SFC salvos em: $arq"
    }
    if ($naoRep.Count -gt 0) {
        Falha "O SFC encontrou $($naoRep.Count) item(ns) que não conseguiu reparar. Primeiros:"
        foreach ($l in ($naoRep | Select-Object -First 8)) {
            $t = ($l -replace '^.*\[SR\]\s*', '')
            if ($t.Length -gt 170) { $t = $t.Substring(0, 170) + '…' }
            Write-Host "      $t" -ForegroundColor DarkGray
        }
        Aviso "Reinicie o PC e rode o SFC de novo: alguns reparos só se completam após reiniciar."
        Add-Resumo 'SFC' "$($naoRep.Count) item(ns) sem reparo" 'crit'
    }
    elseif ($rep.Count -gt 0) { Bom "O SFC reparou arquivos corrompidos."; Add-Resumo 'SFC' 'arquivos reparados' 'ok' }
    else { Bom "O SFC não encontrou problemas."; Add-Resumo 'SFC' 'sem problemas' 'ok' }
}

function Limpar-Componentes {
    Titulo "Limpando componentes antigos do Windows (DISM /StartComponentCleanup)"
    $idiomaDism = if ($script:CentralLang -eq 'pt') { @() } else { @('/English') }
    & dism.exe /Online /Cleanup-Image /StartComponentCleanup @idiomaDism | ForEach-Object { Write-Host $_ -ForegroundColor Gray }
    if ([int]$LASTEXITCODE -eq 0) { Bom "Limpeza de componentes concluída."; Add-Resumo 'Limpeza de componentes' 'concluída' 'ok' }
    else { Aviso "A limpeza retornou código $LASTEXITCODE."; Add-Resumo 'Limpeza de componentes' "código $LASTEXITCODE" 'warn' }
}

function Resetar-WindowsUpdate {
    Titulo "Redefinindo o Windows Update (cache de download e catálogo)"
    $svcs = 'wuauserv', 'bits', 'cryptSvc', 'msiserver', 'usosvc'
    # Estado inicial de cada servico: so para quem esta rodando e so religa
    # quem estava rodando. Servico que ja estava desligado continua desligado.
    $estavaLigado = @{}
    foreach ($s in $svcs) {
        $svc = Get-Service -Name $s -ErrorAction SilentlyContinue
        $estavaLigado[$s] = [bool]($svc -and $svc.Status -eq 'Running')
        if ($estavaLigado[$s]) { Info "Serviço ${s}: estava ligado; será religado ao final." }
        else { Info "Serviço ${s}: já estava desligado; continuará desligado." }
    }
    $ok = $true
    try {
        foreach ($s in $svcs) {
            if (-not $estavaLigado[$s]) { continue }
            try { Stop-Service -Name $s -Force -ErrorAction Stop }
            catch { Aviso "Serviço ${s}: não consegui parar; o reset pode ficar parcial."; $ok = $false }
        }
        Start-Sleep -Seconds 3
        $qmgr = Join-Path $env:ALLUSERSPROFILE 'Microsoft\Network\Downloader'
        Get-ChildItem -Path $qmgr -Filter 'qmgr*.dat' -Force -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
        foreach ($p in @("$env:WINDIR\SoftwareDistribution", "$env:WINDIR\System32\catroot2")) {
            if (Test-Path $p) {
                try { Rename-Item -LiteralPath $p -NewName ((Split-Path $p -Leaf) + ".bak-$stamp") -ErrorAction Stop; Bom "$([IO.Path]::GetFileName($p)) renomeada (backup mantido)." }
                catch { Falha "Não consegui renomear $p (arquivo em uso). Reinicie o PC e rode de novo."; $ok = $false }
            }
        }
    } finally {
        # Mesmo se uma etapa falhar no meio, tenta religar quem estava ligado.
        foreach ($s in $svcs) {
            if (-not $estavaLigado[$s]) { continue }
            try {
                Start-Service -Name $s -ErrorAction Stop
                Bom "Serviço ${s}: religado."
            } catch {
                Falha "Serviço ${s}: NÃO consegui religar. Ligue manualmente em services.msc ou reinicie o PC."
                $ok = $false
            }
        }
    }
    if ($ok) { Add-Resumo 'Reset do Windows Update' 'concluído' 'ok' } else { Add-Resumo 'Reset do Windows Update' 'parcial (reinicie e repita)' 'warn' }
    Info "As pastas .bak-$stamp podem ser apagadas depois que as atualizações funcionarem."
}

function Corrigir-Security {
    Titulo "Windows Security / KB5007651"
    $pkg = Get-AppxPackage -AllUsers Microsoft.SecHealthUI -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($pkg) { Info "App Windows Security instalado: versão $($pkg.Version)" } else { Aviso "App Microsoft.SecHealthUI não encontrado." }
    $mp = Get-MpComputerStatus -ErrorAction SilentlyContinue
    if ($mp) { Info "Plataforma do Defender: $($mp.AMProductVersion)  •  antivírus do Defender ativo: $($mp.AntivirusEnabled)" }
    $av = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction SilentlyContinue | ForEach-Object { $_.displayName } | Select-Object -Unique)
    if ($av -match 'Kaspersky') {
        $script:TemKaspersky = $true
        Aviso "Com o Kaspersky ativo, o Defender fica desligado e é comum o KB5007651 reaparecer em loop mesmo já instalado."
        Aviso "Compare a versão acima com a oferecida no Windows Update: se a instalada for igual ou maior, é só um aviso fantasma."
    }
    Info "Re-registrando o app Windows Security..."
    $feito = $false
    foreach ($p in @(Get-AppxPackage -AllUsers Microsoft.SecHealthUI -ErrorAction SilentlyContinue)) {
        try { Add-AppxPackage -DisableDevelopmentMode -Register (Join-Path $p.InstallLocation 'AppXManifest.xml') -ErrorAction Stop; $feito = $true } catch {}
    }
    if ($feito) { Bom "App re-registrado."; Add-Resumo 'Windows Security (re-registro)' 'concluído' 'ok' }
    else { Aviso "Não foi possível re-registrar o app (não é crítico)."; Add-Resumo 'Windows Security (re-registro)' 'não aplicado' 'warn' }
}

function Reparar-ComIso {
    Titulo "Reparar usando um ISO / mídia do Windows como fonte"
    Aviso "O ISO precisa ser da MESMA build, edição e idioma do seu Windows. Um ISO estável NÃO serve para uma build Insider."
    $entrada = (Ler-Resposta "Caminho do arquivo .iso, ou letra de uma unidade já montada (ex.: E:)").Trim().Trim('"')
    if (-not $entrada) { return }
    $letra = $null
    if ($entrada -match '\.iso$') {
        try {
            Mount-DiskImage -ImagePath $entrada -ErrorAction Stop | Out-Null
            $letra = (Get-DiskImage -ImagePath $entrada | Get-Volume).DriveLetter
        } catch { Falha "Não consegui montar o ISO: $($_.Exception.Message)"; return }
    } else { $letra = $entrada.TrimEnd(':', '\') }
    $wim = "${letra}:\sources\install.wim"
    $tipo = 'WIM'
    if (-not (Test-Path $wim)) { $wim = "${letra}:\sources\install.esd"; $tipo = 'ESD' }
    if (-not (Test-Path $wim)) { Falha "Não encontrei install.wim/install.esd em ${letra}:\sources"; return }
    Info "Imagens disponíveis:"
    Get-WindowsImage -ImagePath $wim | ForEach-Object { Info ("  índice {0}: {1}" -f $_.ImageIndex, $_.ImageName) }
    $os = Get-CimInstance Win32_OperatingSystem
    $idx = (Ler-Resposta "Número do índice da MESMA edição do seu Windows ($($os.Caption))").Trim()
    if ($idx -notmatch '^\d+$') { Falha "Índice inválido."; return }
    $src = "/Source:{0}:{1}:{2}" -f $tipo, $wim, $idx
    [void](Restaurar-Imagem @($src, '/LimitAccess'))
}

function Mostrar-FalhasUpdate {
    Titulo "Últimas falhas registradas pelo Windows Update (14 dias)"
    $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-WindowsUpdateClient/Operational'; Id = 20; StartTime = (Get-Date).AddDays(-14) } -MaxEvents 5 -ErrorAction SilentlyContinue)
    if ($ev.Count -eq 0) { Info "Nenhuma falha de instalação registrada nos últimos 14 dias."; return }
    foreach ($e in $ev) {
        $m = ([string]$e.Message -replace '\s+', ' ').Trim()
        if ($m.Length -gt 230) { $m = $m.Substring(0, 230) + '…' }
        Write-Host ("    {0}  {1}" -f $e.TimeCreated.ToString('dd/MM HH:mm'), $m) -ForegroundColor DarkGray
    }
}

function Iniciar-BuscaUpdates {
    Titulo "Pedindo ao Windows para buscar atualizações novamente"
    try { & "$env:WINDIR\System32\UsoClient.exe" StartScan; Bom "Busca solicitada." } catch { Aviso "Abra Configurações > Windows Update e clique em 'Verificar atualizações'." }
}


function Verificar-Disco {
    Titulo "Verificando a unidade do sistema (chkdsk /scan)"
    Info "É uma verificação online: o PC continua utilizável, mas evite desligar durante o processo."
    & chkdsk.exe $env:SystemDrive /scan | ForEach-Object { Write-Host $_ -ForegroundColor Gray }
    $code = [int]$LASTEXITCODE
    if ($code -eq 0) {
        Bom "Nenhum erro foi encontrado na unidade do sistema."
        Add-Resumo 'Verificação de disco' 'sem erros' 'ok'
    } elseif ($code -eq 1) {
        Aviso "Foram encontrados erros. Agende uma correção com chkdsk /f e reinicie quando o Windows solicitar."
        Add-Resumo 'Verificação de disco' 'erros encontrados' 'warn'
    } else {
        Aviso "A verificação terminou com o código $code. Veja os detalhes acima e no log."
        Add-Resumo 'Verificação de disco' "código $code" 'warn'
    }
}

function Mostrar-Resumo {
    Titulo "Resumo do reparo"
    foreach ($r in $script:Resumo) {
        $cor = switch ($r.Tipo) { 'ok' { 'White' } 'warn' { 'Red' } 'crit' { 'Red' } default { 'Gray' } }
        $ic  = switch ($r.Tipo) { 'ok' { '✔' } 'warn' { '▲' } 'crit' { '✖' } default { '•' } }
        Write-Host ("    {0} {1,-34} {2}" -f $ic, $r.Etapa, $r.Resultado) -ForegroundColor $cor
    }
    $criticos = @($script:Resumo | Where-Object { $_.Tipo -eq 'crit' })
    Write-Host ""
    if ($criticos.Count -gt 0) {
        Write-Host "    PRÓXIMOS PASSOS (o reparo local não bastou):" -ForegroundColor Red
        Info "1. Reinicie o PC e tente o Windows Update de novo."
        if ($script:Insider) {
            Info "2. Se continuar, use a opção 5 com um ISO da mesma build Insider para reparar o repositório."
            Info "3. Builds de prévia são opcionais: você pode aguardar a próxima build se o PC estiver funcionando."
        } else {
            Info "2. Se continuar, use a opção 5 com um ISO da mesma versão, edição e idioma do Windows."
            Info "3. Confira espaço livre, antivírus de terceiros e a data/hora do sistema antes de tentar novamente."
        }
        Info "4. Último recurso: instalação de reparo mantendo arquivos e apps. FAÇA BACKUP ANTES."
    } else {
        Write-Host "    PRÓXIMOS PASSOS:" -ForegroundColor White
        Info "1. REINICIE o PC agora."
        Info "2. Abra Configurações > Windows Update > Verificar atualizações e instale uma de cada vez."
        if ($script:TemKaspersky) {
            Info "3. Se o KB5007651 ainda aparecer, pause o Kaspersky por alguns minutos só durante a instalação."
        } else {
            Info "3. Se uma atualização específica continuar falhando, anote o código do erro e rode a opção 2 novamente após reiniciar."
        }
    }
    Write-Host ""
    Info "Log completo: $logPath"
}

# ------------------------------------------------------------ fluxos
function Fluxo-Completo {
    Write-Host ""
    Aviso "O reparo completo leva de 20 a 60 minutos. Não desligue o PC. O histórico do Windows Update será zerado."
    if (-not (Perguntar "Continuar?")) { return }
    $pend = Mostrar-Estado
    if ($pend) {
        if (-not (Perguntar "Há reinicialização pendente. Continuar mesmo assim (recomendo reiniciar antes)?")) { return }
    }
    Criar-PontoRestauracao
    $st = Verificar-Imagem
    if ($st -ne 'Healthy') { [void](Restaurar-Imagem) }
    Rodar-Sfc
    Limpar-Componentes
    Resetar-WindowsUpdate
    Corrigir-Security
    Iniciar-BuscaUpdates
    Mostrar-FalhasUpdate
    Mostrar-Resumo
    if (Perguntar "Reiniciar o PC agora?") { Restart-Computer -Force }
}
function Fluxo-Integridade {
    [void](Mostrar-Estado)
    Criar-PontoRestauracao
    $st = Verificar-Imagem
    if ($st -ne 'Healthy') { [void](Restaurar-Imagem) }
    Rodar-Sfc
    Mostrar-Resumo
}
function Fluxo-Update {
    [void](Mostrar-Estado)
    Resetar-WindowsUpdate
    Iniciar-BuscaUpdates
    Mostrar-FalhasUpdate
    Mostrar-Resumo
}
function Fluxo-Security { Corrigir-Security; Mostrar-Resumo }
function Fluxo-Iso { Criar-PontoRestauracao; Reparar-ComIso; Rodar-Sfc; Mostrar-Resumo }
function Fluxo-Disco { [void](Mostrar-Estado); Verificar-Disco; Mostrar-Resumo }

# ------------------------------------------------------------ principal
try { Start-Transcript -Path $logPath -Force | Out-Null } catch {}
try { Clear-Host } catch {}
Write-Host ""
Write-Host "  ╔══════════════════════════════════════════════════╗" -ForegroundColor Red
Write-Host "  ║                  Central do Pc                   ║" -ForegroundColor White
Write-Host "  ║               DevFeraBoy < / >                   ║" -ForegroundColor Red
Write-Host "  ║               REPARADOR DO WINDOWS               ║" -ForegroundColor White
Write-Host "  ╚══════════════════════════════════════════════════╝" -ForegroundColor Red

$m = $Modo
if ($m -eq 'Menu') {
    Write-Host ""
    Write-Host "    [1] Reparo completo (recomendado)"
    Write-Host "    [2] Só redefinir o Windows Update (rápido)"
    Write-Host "    [3] Só verificar/reparar arquivos do sistema (DISM + SFC)"
    Write-Host "    [4] Corrigir o Windows Security (loop do KB5007651)"
    Write-Host "    [5] Reparar usando um ISO do Windows como fonte"
    Write-Host "    [6] Verificar a unidade do sistema (chkdsk /scan)"
    Write-Host "    [0] Sair"
    $esc = (Ler-Resposta "Escolha:").Trim()
    $m = switch ($esc) { '1' { 'Completo' } '2' { 'Update' } '3' { 'Integridade' } '4' { 'Security' } '5' { 'Iso' } '6' { 'Disco' } default { 'Sair' } }
}
switch ($m) {
    'Completo'    { Fluxo-Completo }
    'Update'      { Fluxo-Update }
    'Integridade' { Fluxo-Integridade }
    'Security'    { Fluxo-Security }
    'Iso'         { Fluxo-Iso }
    'Disco'       { Fluxo-Disco }
    default       { Write-Host "    Saindo." -ForegroundColor DarkGray }
}
try { Stop-Transcript | Out-Null } catch {}
Write-Host ""
