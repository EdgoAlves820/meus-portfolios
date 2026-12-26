<#
.SYNOPSIS
    Servidor local da Central do Pc — DevFeraBoy < / >.
.DESCRIPTION
    Serve o painel em http://127.0.0.1:8787/ e executa as ferramentas em segundo plano,
    mostrando a saída no próprio painel. Pede permissão de administrador uma única vez.
    Só aceita conexões deste computador e usa um token temporário nas ações.
.PARAMETER Porta
    Porta local inicial. Se estiver ocupada, tenta as próximas 9 portas.
#>
[CmdletBinding()]
param(
    [ValidateRange(1024, 65535)]
    [int]$Porta = 8787,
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
        ,@('exact', 'O painel abriu automaticamente no navegador. Se fechar a aba, feche esta janela e abra a Central de novo pelo Iniciar-Central.bat.', 'The panel opened automatically in your browser. If you close the tab, close this window and open Central again via Iniciar-Central.bat.')
        ,@('regex', 'Pouco espaço livre em (.+?) \((.+?) GB\)\. Atualizações precisam de ao menos 15 GB\.', 'Low free space on $1 ($2 GB). Updates need at least 15 GB.')
        ,@('regex', 'As pastas \.bak-(.+?) podem ser apagadas depois que as atualizações funcionarem\.', 'The .bak-$1 folders can be deleted after updates are working.')
        ,@('regex', 'Não consegui renomear (.+?) \(arquivo em uso\)\. Reinicie o PC e rode de novo\.', 'I could not rename $1 (file in use). Restart the PC and run it again.')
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
        ,@('exact', 'Versão 1.1.0', 'Version 1.1.0')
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
        ,@('exact', 'O painel abriu automaticamente no navegador. Se fechar a aba, feche esta janela e abra a Central de novo pelo Iniciar-Central.bat.', 'El panel se abrió automáticamente en el navegador. Si cierras la pestaña, cierra esta ventana y abre la Central de nuevo con Iniciar-Central.bat.')
        ,@('regex', 'Pouco espaço livre em (.+?) \((.+?) GB\)\. Atualizações precisam de ao menos 15 GB\.', 'Poco espacio libre en $1 ($2 GB). Las actualizaciones necesitan al menos 15 GB.')
        ,@('regex', 'As pastas \.bak-(.+?) podem ser apagadas depois que as atualizações funcionarem\.', 'Las carpetas .bak-$1 pueden eliminarse cuando las actualizaciones funcionen.')
        ,@('regex', 'Não consegui renomear (.+?) \(arquivo em uso\)\. Reinicie o PC e rode de novo\.', 'No pude renombrar $1 (archivo en uso). Reinicia el PC y ejecútalo de nuevo.')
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
        ,@('exact', 'Versão 1.1.0', 'Versión 1.1.0')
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
        ,@('exact', 'O painel abriu automaticamente no navegador. Se fechar a aba, feche esta janela e abra a Central de novo pelo Iniciar-Central.bat.', 'Le panneau s''est ouvert automatiquement dans le navigateur. Si vous fermez l''onglet, fermez cette fenêtre et rouvrez la Central via Iniciar-Central.bat.')
        ,@('regex', 'Pouco espaço livre em (.+?) \((.+?) GB\)\. Atualizações precisam de ao menos 15 GB\.', 'Espace libre insuffisant sur $1 ($2 Go). Les mises à jour nécessitent au moins 15 Go.')
        ,@('regex', 'As pastas \.bak-(.+?) podem ser apagadas depois que as atualizações funcionarem\.', 'Les dossiers .bak-$1 pourront être supprimés une fois les mises à jour fonctionnelles.')
        ,@('regex', 'Não consegui renomear (.+?) \(arquivo em uso\)\. Reinicie o PC e rode de novo\.', 'Impossible de renommer $1 (fichier utilisé). Redémarrez le PC et relancez l''outil.')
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
        ,@('exact', 'Versão 1.1.0', 'Version 1.1.0')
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

try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
try { $Host.UI.RawUI.WindowTitle = 'Central do Pc - DevFeraBoy < / >' } catch {}

$dir  = Split-Path -Parent $PSCommandPath
$html = Join-Path $dir 'Central-PC.html'
if (-not (Test-Path -LiteralPath $html)) {
    Write-Host "  Central-PC.html não encontrado em $dir" -ForegroundColor Red
    Write-Host "  ENTER para sair" -ForegroundColor White
    Read-Host | Out-Null
    return
}

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    try {
        Start-Process powershell.exe -Verb RunAs -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $PSCommandPath), '-Porta', $Porta, '-Idioma', $script:CentralLang
        ) -ErrorAction Stop
    } catch {
        Write-Host "  A permissão de administrador foi cancelada ou não pôde ser solicitada." -ForegroundColor Red
        Write-Host "  ENTER para sair" -ForegroundColor White
        Read-Host | Out-Null
    }
    return
}

$token = [guid]::NewGuid().ToString('N')
$script:chaveUnica = [guid]::NewGuid().ToString('N')
$script:chaveUsada = $false
$script:segredoSessao = [guid]::NewGuid().ToString('N')
$script:CentralLangFile = Join-Path ([IO.Path]::GetTempPath()) ("central-do-pc-lang-{0}.txt" -f $token)
$env:CENTRAL_PC_LANG_FILE = $script:CentralLangFile
function Set-CentralLanguage($lang) {
    if ($lang -notin @('pt', 'en', 'es', 'fr')) { return }
    $script:CentralLang = $lang
    $script:CentralCulture = switch ($script:CentralLang) { 'en' { 'en-US' } 'es' { 'es-ES' } 'fr' { 'fr-FR' } default { 'pt-BR' } }
    $script:CentralTranslationCache = @{}
    try { [IO.File]::WriteAllText($script:CentralLangFile, $lang, (New-Object System.Text.UTF8Encoding($false))) } catch {}
}
Set-CentralLanguage $script:CentralLang
$tools = [ordered]@{
    guiada   = @{ File = 'Manutencao-Guiada.ps1';   Path = 'ferramentas\Manutencao-Guiada.ps1';       Args = '' }
    diag     = @{ File = 'Diagnostico-PC.ps1';      Path = 'diagnostico\Diagnostico-PC.ps1';          Args = '' }
    limpeza  = @{ File = 'Limpeza-PC.ps1';          Path = 'limpeza\Limpeza-PC.ps1';                  Args = '' }
    reparo   = @{ File = 'Reparador-Windows.ps1';   Path = 'reparo-do-pc\Reparador-Windows.ps1';      Args = '' }
    rede     = @{ File = 'Ferramentas-PC.ps1';      Path = 'ferramentas\Ferramentas-PC.ps1';          Args = '-Modo Rede' }
    seguranca= @{ File = 'Ferramentas-PC.ps1';      Path = 'ferramentas\Ferramentas-PC.ps1';          Args = '-Modo Seguranca' }
    antipup  = @{ File = 'AntiPUP-PC.ps1';          Path = 'anti-pup\AntiPUP-PC.ps1';                  Args = '' }
    inicio   = @{ File = 'Ferramentas-PC.ps1';      Path = 'ferramentas\Ferramentas-PC.ps1';          Args = '-Modo Inicio' }
    backup   = @{ File = 'Ferramentas-PC.ps1';      Path = 'ferramentas\Ferramentas-PC.ps1';          Args = '-Modo Backup' }
}
$downloadNames = @($tools.Values | ForEach-Object { $_.File } | Select-Object -Unique)
$assets = @{
    '/assets/devferaboy-logo.webp' = @{ Path = 'assets\devferaboy-logo.webp'; Type = 'image/webp' }
    '/assets/devferaboy-logo.png'  = @{ Path = 'assets\devferaboy-logo.png';  Type = 'image/png' }
    '/assets/devferaboy-logo.ico'  = @{ Path = 'assets\devferaboy-logo.ico';  Type = 'image/x-icon' }
    '/favicon.ico'                 = @{ Path = 'assets\devferaboy-logo.ico';  Type = 'image/x-icon' }
}
$script:jobs = @{}
$script:maxOutputChars = 3000000

function Add-SecurityHeaders($ctx, $csp = $null) {
    try {
        $ctx.Response.Headers.Add('Cache-Control', 'no-store')
        $ctx.Response.Headers.Add('X-Content-Type-Options', 'nosniff')
        $ctx.Response.Headers.Add('Referrer-Policy', 'no-referrer')
        # Padrao restritivo para API/assets/downloads/erros. A pagina do painel
        # recebe uma CSP propria com nonce, montada na rota GET /.
        if (-not $csp) { $csp = "default-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'" }
        $ctx.Response.Headers.Add('Content-Security-Policy', $csp)
    } catch {}
}

function Send-Bytes($ctx, $code, $type, $bytes, $downloadName = $null, $headersExtras = $null, $csp = $null) {
    if ($null -eq $bytes) { $bytes = New-Object byte[] 0 }
    Add-SecurityHeaders $ctx $csp
    $ctx.Response.StatusCode = $code
    $ctx.Response.ContentType = $type
    if ($downloadName) {
        $ctx.Response.AddHeader('Content-Disposition', ('attachment; filename="{0}"' -f $downloadName))
    }
    if ($headersExtras) {
        foreach ($nomeHeader in $headersExtras.Keys) {
            $ctx.Response.AddHeader($nomeHeader, [string]$headersExtras[$nomeHeader])
        }
    }
    $ctx.Response.ContentLength64 = $bytes.Length
    if ($bytes.Length -gt 0 -and $ctx.Request.HttpMethod -ne 'HEAD') { $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length) }
    $ctx.Response.Close()
}

function Send-Text($ctx, $code, $type, $body, $headersExtras = $null, $csp = $null) {
    Send-Bytes $ctx $code $type ([Text.Encoding]::UTF8.GetBytes([string]$body)) $null $headersExtras $csp
}

function Test-SessaoValida($request) {
    $cookie = [string]$request.Headers['Cookie']
    if (-not $cookie) { return $false }
    foreach ($parte in ($cookie -split ';')) {
        $kv = $parte.Trim() -split '=', 2
        if ($kv.Count -eq 2 -and $kv[0] -ceq 'CentralSessao' -and $kv[1] -ceq $script:segredoSessao) { return $true }
    }
    return $false
}

function Send-AcessoNegado($ctx) {
    $pagina = '<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><title>Central do Pc</title></head><body style="font-family:sans-serif;background:#111;color:#eee;padding:40px"><h1>Central do Pc</h1><p>Este painel so abre pelo atalho da Central. Feche esta aba e abra pelo arquivo <b>Iniciar-Central.bat</b>.</p><p lang="en">This panel only opens through the Central launcher. Close this tab and open it via <b>Iniciar-Central.bat</b>.</p></body></html>'
    Send-Text $ctx 403 'text/html; charset=utf-8' $pagina $null "default-src 'none'; style-src-attr 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'"
}

function Send-Json($ctx, $code, $object) {
    Send-Text $ctx $code 'application/json; charset=utf-8' ($object | ConvertTo-Json -Compress -Depth 5)
}

function Send-File($ctx, $caminho, $type, $downloadName = $null) {
    Send-Bytes $ctx 200 $type ([IO.File]::ReadAllBytes($caminho)) $downloadName
}

function Achar-Arquivo($relativo, $nome) {
    # So o caminho relativo exato da ferramenta vale: nada de procurar um arquivo
    # com o mesmo nome em outra pasta para executar como administrador.
    if ($relativo) {
        $conhecido = Join-Path $dir $relativo
        if (Test-Path -LiteralPath $conhecido) { return $conhecido }
    }
    return $null
}

function Achar-Ferramenta($tool) {
    return Achar-Arquivo $tool.Path $tool.File
}

function Achar-Download($nome) {
    foreach ($tool in $tools.Values) {
        if ($tool.File -ieq $nome) {
            $arquivo = Achar-Ferramenta $tool
            if ($arquivo) { return $arquivo }
        }
    }
    return $null
}

function Add-Saida($job, $buffer, $quantidade) {
    if ($job.Truncated) { return }
    $texto = [string]$job.MarkerTail + [string]::new($buffer, 0, $quantidade)
    $job.MarkerTail = ''
    $marker = '[[CENTRAL_PROMPT]]'
    if ($texto.Contains($marker)) {
        $job.AwaitingInput = $true
        $texto = $texto.Replace($marker, '')
    } else {
        $maxTail = [math]::Min($marker.Length - 1, $texto.Length)
        for ($len = $maxTail; $len -gt 0; $len--) {
            $suffix = $texto.Substring($texto.Length - $len)
            if ($marker.StartsWith($suffix)) {
                $job.MarkerTail = $suffix
                $texto = $texto.Substring(0, $texto.Length - $len)
                break
            }
        }
    }
    $restante = $script:maxOutputChars - $job.Sb.Length
    if ($restante -le 0) {
        [void]$job.Sb.Append("`n[Saída muito longa: o restante continua no log da ferramenta, quando ela gera um.]`n")
        $job.Truncated = $true
        return
    }
    $usar = [math]::Min($texto.Length, $restante)
    if ($usar -gt 0) { [void]$job.Sb.Append($texto.Substring(0, $usar)) }
    if ($usar -lt $texto.Length) {
        [void]$job.Sb.Append("`n[Saída muito longa: o restante continua no log da ferramenta, quando ela gera um.]`n")
        $job.Truncated = $true
    }
}

function Pump-Stream($job, $prefixo) {
    $taskKey = "${prefixo}Task"
    $bufferKey = "${prefixo}Buf"
    $stream = if ($prefixo -eq 'Out') { $job.Proc.StandardOutput } else { $job.Proc.StandardError }
    while ($job[$taskKey] -and $job[$taskKey].IsCompleted) {
        $quantidade = 0
        try { $quantidade = $job[$taskKey].Result } catch {}
        if ($quantidade -le 0) {
            $job[$taskKey] = $null
            break
        }
        Add-Saida $job $job[$bufferKey] $quantidade
        try {
            $job[$taskKey] = $stream.ReadAsync($job[$bufferKey], 0, $job[$bufferKey].Length)
        } catch {
            $job[$taskKey] = $null
        }
    }
}

function Pump {
    foreach ($job in @($script:jobs.Values)) {
        Pump-Stream $job 'Out'
        Pump-Stream $job 'Err'
        if ($job.Proc.HasExited -and $null -eq $job.ExitCode) {
            try { $job.ExitCode = $job.Proc.ExitCode } catch {}
        }
    }
}

function Rodando($job) {
    return [bool]($job -and (-not $job.Proc.HasExited -or $job.OutTask -or $job.ErrTask))
}

function AlgumaFerramentaRodando {
    Pump
    foreach ($job in @($script:jobs.Values)) {
        if (Rodando $job) { return $true }
    }
    return $false
}

function Iniciar-Ferramenta($id, $tool, $arquivo, $idioma) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'powershell.exe'
    $caminhoEscapado = $arquivo -replace "'", "''"
    $argsFerramenta = $tool.Args
    if ($argsFerramenta) { $argsFerramenta = "$argsFerramenta -Idioma $idioma" } else { $argsFerramenta = "-Idioma $idioma" }
    $psi.Arguments = '-NoProfile -ExecutionPolicy Bypass -Command "& ''{0}'' {1} *>&1"' -f $caminhoEscapado, $argsFerramenta
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
    $psi.WorkingDirectory = Split-Path -Parent $arquivo
    $psi.EnvironmentVariables['CENTRAL_PC_ROOT'] = $dir
    $psi.EnvironmentVariables['CENTRAL_PC_TOOL'] = $id
    $psi.EnvironmentVariables['CENTRAL_PC_LANG'] = $idioma
    $psi.EnvironmentVariables['CENTRAL_PC_LANG_FILE'] = $script:CentralLangFile

    $processo = [Diagnostics.Process]::Start($psi)
    $processo.StandardInput.AutoFlush = $true
    $outBuf = New-Object char[] 4096
    $errBuf = New-Object char[] 4096
    $script:jobs[$id] = @{
        Proc      = $processo
        Sb        = New-Object Text.StringBuilder
        OutBuf    = $outBuf
        ErrBuf    = $errBuf
        OutTask   = $processo.StandardOutput.ReadAsync($outBuf, 0, $outBuf.Length)
        ErrTask   = $processo.StandardError.ReadAsync($errBuf, 0, $errBuf.Length)
        Started   = Get-Date
        ExitCode  = $null
        Truncated = $false
        AwaitingInput = $false
        MarkerTail = ''
    }
}

function Parar-Job($job) {
    if (Rodando $job) {
        & taskkill.exe /PID $job.Proc.Id /T /F | Out-Null
    }
}

# Tenta a porta pedida e, se estiver ocupada, as próximas.
$listener = $null
$portaUsada = $null
$url = $null
$ultimaPorta = [math]::Min(65535, $Porta + 9)
for ($candidata = $Porta; $candidata -le $ultimaPorta; $candidata++) {
    $tentativa = New-Object System.Net.HttpListener
    $tentativa.Prefixes.Add("http://127.0.0.1:$candidata/")
    try {
        $tentativa.Start()
        $listener = $tentativa
        $portaUsada = $candidata
        $url = "http://127.0.0.1:$candidata/"
        break
    } catch {
        try { $tentativa.Close() } catch {}
    }
}

if (-not $listener) {
    Write-Host "  Não consegui abrir uma porta local entre $Porta e $ultimaPorta." -ForegroundColor Red
    Write-Host "  Feche outra Central aberta ou reinicie o PC e tente novamente." -ForegroundColor Gray
    Write-Host "  ENTER para sair" -ForegroundColor White
    Read-Host | Out-Null
    return
}

$hostsOk = @("127.0.0.1:$portaUsada", "localhost:$portaUsada")
$originsOk = @("http://127.0.0.1:$portaUsada", "http://localhost:$portaUsada")

Write-Host ""
Write-Host "  Central do Pc" -ForegroundColor White
Write-Host "  DevFeraBoy < / >" -ForegroundColor Red
Write-Host "  Painel ativo em $url" -ForegroundColor White
if ($portaUsada -ne $Porta) {
    Write-Host "  A porta $Porta estava ocupada; usei a $portaUsada." -ForegroundColor Gray
}
Write-Host "  O painel abriu automaticamente no navegador. Se fechar a aba, feche esta janela e abra a Central de novo pelo Iniciar-Central.bat." -ForegroundColor Gray
Write-Host "  Mantenha esta janela aberta enquanto usa o painel. Feche-a para encerrar." -ForegroundColor Gray
$urlAbertura = $url + '?chave=' + $script:chaveUnica
# Nao abrir via explorer.exe: com a chave na query string (?chave=...) ele trata
# o endereco como pasta e abre os Downloads em vez do navegador (testado no
# Windows em 2026-12-25). Start-Process no endereco usa o navegador padrao.
try {
    Start-Process $urlAbertura -ErrorAction Stop
} catch {}

$async = $listener.BeginGetContext($null, $null)
try {
    while ($listener.IsListening) {
        Pump
        if (-not $async.AsyncWaitHandle.WaitOne(100)) { continue }
        $ctx = $listener.EndGetContext($async)
        $async = $listener.BeginGetContext($null, $null)
        $request = $ctx.Request
        $path = $request.Url.AbsolutePath
        $method = $request.HttpMethod

        try {
            if ($hostsOk -notcontains $request.Headers['Host']) {
                Send-Text $ctx 403 'text/plain; charset=utf-8' 'proibido'
                continue
            }

            $sessaoValida = Test-SessaoValida $request

            if ($path -eq '/') {
                if ($method -ne 'GET' -and $method -ne 'HEAD') { Send-Text $ctx 405 'text/plain; charset=utf-8' 'metodo-invalido'; continue }
                $chave = [string]$request.QueryString['chave']
                if ($chave -and -not $script:chaveUsada -and $chave -ceq $script:chaveUnica) {
                    if ($method -eq 'HEAD') {
                        # HEAD nao consome a chave nem cria sessao.
                        Send-Text $ctx 200 'text/plain; charset=utf-8' ''
                        continue
                    }
                    $script:chaveUsada = $true
                    Send-Text $ctx 302 'text/html; charset=utf-8' '' @{
                        'Location'   = '/'
                        'Set-Cookie' = ("CentralSessao={0}; HttpOnly; SameSite=Strict; Path=/" -f $script:segredoSessao)
                    }
                    continue
                }
                if (-not $sessaoValida) {
                    Send-AcessoNegado $ctx
                    continue
                }
                # Nonce novo a cada resposta: libera so os <script>/<style>
                # embutidos desta pagina, sem 'unsafe-inline'. A injecao e
                # apenas na resposta; o arquivo em disco nao muda e o modo
                # offline (file://) continua funcionando sem nonce.
                $bytesNonce = New-Object byte[] 24
                $rng = New-Object System.Security.Cryptography.RNGCryptoServiceProvider
                try { $rng.GetBytes($bytesNonce) } finally { $rng.Dispose() }
                $nonce = [Convert]::ToBase64String($bytesNonce)
                $conteudo = [IO.File]::ReadAllText($html, [Text.Encoding]::UTF8).Replace('__TOKEN__', $token)
                $conteudo = $conteudo.Replace('<script>', ('<script nonce="{0}">' -f $nonce))
                $conteudo = $conteudo.Replace('<style>', ('<style nonce="{0}">' -f $nonce))
                $cspPainel = "default-src 'self' blob:; img-src 'self' data: blob:; script-src 'nonce-$nonce'; style-src 'nonce-$nonce'; style-src-attr 'unsafe-inline'; connect-src 'self'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'"
                Send-Text $ctx 200 'text/html; charset=utf-8' $conteudo $null $cspPainel
                continue
            }

            if (-not $sessaoValida) {
                Send-Text $ctx 403 'text/plain; charset=utf-8' 'sessao-invalida'
                continue
            }

            if ($assets.ContainsKey($path)) {
                if ($method -ne 'GET' -and $method -ne 'HEAD') { Send-Text $ctx 405 'text/plain; charset=utf-8' 'metodo-invalido'; continue }
                $asset = $assets[$path]
                $arquivoAsset = Join-Path $dir $asset.Path
                if (Test-Path -LiteralPath $arquivoAsset) {
                    Send-File $ctx $arquivoAsset $asset.Type
                } else {
                    Send-Text $ctx 404 'text/plain; charset=utf-8' 'arquivo-nao-encontrado'
                }
                continue
            }

            if ($path -eq '/api/download') {
                if ($method -ne 'GET' -and $method -ne 'HEAD') { Send-Text $ctx 405 'text/plain; charset=utf-8' 'metodo-invalido'; continue }
                $downloadId = [string]$request.QueryString['id']
                $downloadLang = [string]$request.QueryString['lang']
                if ($downloadLang -notin @('pt', 'en', 'es', 'fr')) { $downloadLang = 'pt' }
                if (-not $downloadId -or -not $tools.Contains($downloadId)) {
                    Send-Text $ctx 404 'text/plain; charset=utf-8' 'ferramenta-desconhecida'
                    continue
                }
                $arquivoDownload = Achar-Ferramenta $tools[$downloadId]
                if (-not $arquivoDownload) {
                    Send-Text $ctx 404 'text/plain; charset=utf-8' 'arquivo-ausente'
                    continue
                }
                $conteudoDownload = [IO.File]::ReadAllText($arquivoDownload, [Text.Encoding]::UTF8)
                $conteudoDownload = $conteudoDownload.Replace("`$script:CentralDefaultLang = 'pt'", "`$script:CentralDefaultLang = '$downloadLang'")
                $bytesDownload = (New-Object System.Text.UTF8Encoding($true)).GetBytes($conteudoDownload)
                Send-Bytes $ctx 200 'application/octet-stream' $bytesDownload $tools[$downloadId].File
                continue
            }

            if ($path -like '/api/*') {
                if ($request.Headers['X-Token'] -cne $token) {
                    Send-Text $ctx 403 'text/plain; charset=utf-8' 'token-invalido'
                    continue
                }
                $origin = $request.Headers['Origin']
                if ($method -eq 'POST' -and $origin -and $originsOk -notcontains $origin) {
                    Send-Text $ctx 403 'text/plain; charset=utf-8' 'origem-invalida'
                    continue
                }

                if ($path -eq '/api/tools') {
                    if ($method -ne 'GET') { Send-Text $ctx 405 'text/plain; charset=utf-8' 'metodo-invalido'; continue }
                    $langPedido = [string]$request.QueryString['lang']
                    if ($langPedido -in @('pt', 'en', 'es', 'fr')) { Set-CentralLanguage $langPedido }
                    $status = [ordered]@{}
                    foreach ($id in $tools.Keys) { $status[$id] = [bool](Achar-Ferramenta $tools[$id]) }
                    Send-Json $ctx 200 $status
                    continue
                }

                $id = $request.QueryString['id']
                if (-not $id -or -not $tools.Contains($id)) {
                    Send-Text $ctx 404 'text/plain; charset=utf-8' 'ferramenta-desconhecida'
                    continue
                }
                $job = $script:jobs[$id]

                switch ($path) {
                    '/api/run' {
                        if ($method -ne 'POST') { Send-Text $ctx 405 'text/plain; charset=utf-8' 'metodo-invalido'; break }
                        if (AlgumaFerramentaRodando) { Send-Text $ctx 409 'text/plain; charset=utf-8' 'ja-em-execucao'; break }
                        $arquivo = Achar-Ferramenta $tools[$id]
                        if (-not $arquivo) {
                            Send-Text $ctx 404 'text/plain; charset=utf-8' 'arquivo-ausente'
                        } else {
                            $langPedido = [string]$request.QueryString['lang']
                            if ($langPedido -notin @('pt', 'en', 'es', 'fr')) { $langPedido = $script:CentralLang }
                            Set-CentralLanguage $langPedido
                            Iniciar-Ferramenta $id $tools[$id] $arquivo $langPedido
                            Write-Host ("  {0}  iniciando {1}" -f (Get-Date -Format 'HH:mm:ss'), $id) -ForegroundColor DarkRed
                            Send-Json $ctx 200 @{ ok = $true }
                        }
                    }
                    '/api/out' {
                        if ($method -ne 'GET') { Send-Text $ctx 405 'text/plain; charset=utf-8' 'metodo-invalido'; break }
                        if (-not $job) {
                            Send-Json $ctx 200 @{ text = ''; next = 0; done = $true; exitCode = $null }
                            break
                        }
                        Pump
                        $from = 0
                        [void][int]::TryParse([string]$request.QueryString['from'], [ref]$from)
                        $length = $job.Sb.Length
                        if ($from -gt $length -or $from -lt 0) { $from = 0 }
                        $texto = $job.Sb.ToString($from, $length - $from)
                        $done = -not (Rodando $job)
                        Send-Json $ctx 200 @{
                            text          = $texto
                            next          = $length
                            done          = $done
                            awaitingInput = [bool]($job.AwaitingInput -and -not $done)
                            exitCode      = if ($done) { $job.ExitCode } else { $null }
                        }
                    }
                    '/api/input' {
                        if ($method -ne 'POST') { Send-Text $ctx 405 'text/plain; charset=utf-8' 'metodo-invalido'; break }
                        $texto = [string]$request.QueryString['text']
                        if ($texto.Length -gt 1000) { Send-Text $ctx 413 'text/plain; charset=utf-8' 'texto-muito-longo'; break }
                        Pump
                        if (-not (Rodando $job) -or -not $job.AwaitingInput) {
                            Send-Text $ctx 409 'text/plain; charset=utf-8' 'sem-pergunta'
                            break
                        }
                        $job.AwaitingInput = $false
                        try {
                            $eco = if ($texto) { $texto } else { 'ENTER' }
                            [void]$job.Sb.Append("> $eco`n")
                            $job.Proc.StandardInput.WriteLine($texto)
                            $job.Proc.StandardInput.Flush()
                            Send-Json $ctx 200 @{ ok = $true }
                        } catch {
                            $job.AwaitingInput = $true
                            Send-Text $ctx 500 'text/plain; charset=utf-8' 'erro-envio'
                        }
                    }
                    '/api/stop' {
                        if ($method -ne 'POST') { Send-Text $ctx 405 'text/plain; charset=utf-8' 'metodo-invalido'; break }
                        Parar-Job $job
                        Send-Json $ctx 200 @{ ok = $true }
                    }
                    default {
                        Send-Text $ctx 404 'text/plain; charset=utf-8' 'nao-encontrado'
                    }
                }
                continue
            }

            if (($method -eq 'GET' -or $method -eq 'HEAD') -and $path.Length -gt 1) {
                $nome = $path.Substring(1)
                $nomeCanonico = $downloadNames | Where-Object { $_ -ieq $nome } | Select-Object -First 1
                if ($nomeCanonico) {
                    $arquivo = Achar-Download $nomeCanonico
                    if ($arquivo) {
                        Send-File $ctx $arquivo 'application/octet-stream' $nomeCanonico
                    } else {
                        Send-Text $ctx 404 'text/plain; charset=utf-8' 'arquivo-nao-encontrado'
                    }
                    continue
                }
            }

            Send-Text $ctx 404 'text/plain; charset=utf-8' 'nao-encontrado'
        } catch {
            Write-Host ("  Erro ao atender {0}: {1}" -f $path, $_.Exception.Message) -ForegroundColor DarkRed
            try { Send-Text $ctx 500 'text/plain; charset=utf-8' 'erro' } catch {}
        }
    }
} finally {
    foreach ($job in @($script:jobs.Values)) { Parar-Job $job }
    try { $listener.Stop() } catch {}
    try { $listener.Close() } catch {}
    try { Remove-Item -LiteralPath $script:CentralLangFile -Force -ErrorAction SilentlyContinue } catch {}
}
