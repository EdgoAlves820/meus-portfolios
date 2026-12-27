<#
.SYNOPSIS
    Diagnóstico profundo de desempenho do Windows com relatório HTML.
.DESCRIPTION
    Coleta hardware, mede CPU/RAM/disco em tempo real, identifica processos pesados,
    verifica energia, temperatura, SMART, erros de eventos e gera um relatório visual.
.PARAMETER Duracao
    Segundos de medição ao vivo (padrão 30). Quanto maior, mais preciso.
.EXAMPLE
    .\Diagnostico-PC.ps1 -Duracao 60
#>
[CmdletBinding()]
param(
    [ValidateRange(5, 300)]
    [int]$Duracao = 30,
    [switch]$SemRelatorio,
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
        ,@('regex', '^Disco do sistema: (.+)\. HDDs são muito mais lentos que SSDs para iniciar o Windows e abrir programas\.$', 'System drive: $1. HDDs are much slower than SSDs for starting Windows and opening programs.')
        ,@('regex', '^Uso médio de (.+)% de (.+) GB\. O Windows precisa usar o disco como memória, o que deixa tudo lento\.$', 'Average use of $1% of $2 GB. Windows has to use the disk as memory, which makes everything slow.')
        ,@('regex', '^Ocupação média de (.+)% e fila de (.+)\. Típico de HD lento ou de atividade pesada em segundo plano\.$', 'Average utilization of $1% and a queue of $2. Typical of a slow HDD or heavy background activity.')
        ,@('regex', '^Detectado: (.+)\. Isso não significa que o Windows esteja lento se o sistema estiver em SSD\.$', 'Detected: $1. This does not mean Windows is slow if the system is on an SSD.')
        ,@('regex', '^(\d+) vez\(es\) em 7 dias \(Kernel-Power 41\)\. Pode ser fonte, energia ou superaquecimento\.$', '$1 time(s) in 7 days (Kernel-Power 41). It may be the power supply, power, or overheating.')
        ,@('regex', '^(\d+) ocorrências\. Podem indicar CPU/RAM instáveis ou superaquecimento\.$', '$1 occurrences. They may indicate an unstable CPU/RAM or overheating.')
        ,@('regex', '^Medindo desempenho ao vivo por (.+) segundos \(use o PC normalmente\)$', 'Measuring live performance for $1 seconds (use the PC normally)')
        ,@('regex', '^Clock médio de (.+) MHz sob carga, bem abaixo do máximo de (.+) MHz\.$', 'Average clock of $1 MHz under load, well below the maximum of $2 MHz.')
        ,@('regex', '^Apenas (.+) GB\. Windows 10/11 trabalha melhor com 8 GB ou mais\.$', 'Only $1 GB. Windows 10/11 works better with 8 GB or more.')
        ,@('regex', '^(.+) • (\d{2})/(\d{2})/(\d{4}) (\d{2}:\d{2}) • medição de (.+) s$', '$1 • $3/$2/$4 $5 • $6 s measurement')
        ,@('regex', '^Plano ativo: (.+)\. Isso limita o clock do processador\.$', 'Active plan: $1. This limits the processor clock.')
        ,@('regex', '^(\d+) núcleos / (\d+) threads  •  clock máx\. (.+) MHz$', '$1 cores / $2 threads  •  max clock $3 MHz')
        ,@('regex', '^média (.+)%  •  pico (.+)%  •  P95 (.+)%$', 'average $1%  •  peak $2%  •  P95 $3%')
        ,@('regex', '^ocupação média (.+)%  •  fila média (.+)$', 'average utilization $1%  •  average queue $2')
        ,@('regex', '^Consumiu em média (.+)% do processador\.$', 'It used an average of $1% of the processor.')
        ,@('regex', '^Média de (.+)% durante a medição\.$', 'Average of $1% during measurement.')
        ,@('regex', '^Unidade (\S+)(?! quase cheia$)(.*)$', 'Drive $1$2')
        ,@('regex', '^Disco com problema de saúde: (.+)$', 'Drive with a health problem: $1')
        ,@('regex', '^(\d+) erros nos últimos 7 dias\.$', '$1 errors in the last 7 days.')
        ,@('regex', '^Média de (.+)% \(pico (.+)%\)\.$', 'Average of $1% (peak $2%).')
        ,@('regex', '^Uso médio de (.+)% de (.+) GB\.$', 'Average use of $1% of $2 GB.')
        ,@('regex', '^Status reportado: (.+) / (.+)\.$', 'Reported status: $1 / $2.')
        ,@('regex', '^(.+) • (.+) • medição de (.+) s$', '$1 • $2 • $3 s measurement')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4})', 'Generated on $2/$1/$3')
        ,@('regex', '^(\d+) itens de inicialização\.$', '$1 startup items.')
        ,@('regex', '^Um processo domina a CPU: (.+)$', 'One process is dominating the CPU: $1')
        ,@('regex', '^(\d+) núcleos / (\d+) threads$', '$1 cores / $2 threads')
        ,@('regex', '^\s*NOTA DE SAÚDE:\s+(.+)/100$', 'HEALTH SCORE:  $1/100')
        ,@('regex', '^(.+) GB em (\d+) pente\(s\)$', '$1 GB across $2 stick(s)')
        ,@('regex', '^média (.+)%  •  pico (.+)%$', 'average $1%  •  peak $2%')
        ,@('regex', '^Pouco espaço livre em (.+)$', 'Little free space on $1')
        ,@('regex', '^✔ Relatório salvo em: (.+)$', '✔ Report saved to: $1')
        ,@('regex', '^Ocupação média de (.+)%\.$', 'Average utilization of $1%.')
        ,@('regex', '^(.+) GB livres de (.+) GB$', '$1 GB free of $2 GB')
        ,@('regex', '^Unidade (.+) quase cheia$', 'Drive $1 is almost full')
        ,@('regex', '^Sem reiniciar há (.+)\.$', 'No restart for $1.')
        ,@('regex', '^máximo nominal (.+) MHz$', 'nominal maximum $1 MHz')
        ,@('regex', '^pico (.+)% • P95 (.+)%$', 'peak $1% • P95 $2%')
        ,@('regex', '^(\d+)d (\d+)h (\d+)min$', '$1d $2h $3min')
        ,@('regex', '^(?!Só )(.+)% livre\.$', '$1% free.')
        ,@('regex', '^(.+) °C detectados\.$', '$1 °C detected.')
        ,@('regex', '^Só (.+)% livre\.$', 'Only $1% free.')
        ,@('regex', '^(\d+) programas$', '$1 programs')
        ,@('regex', '^(\d+) itens\.$', '$1 items.')
        ,@('regex', '• saúde: (.+)$', '• health: $1')
        ,@('exact', 'Libere espaço (Limpeza de Disco, desinstalar programas, mover arquivos). Disco cheio derruba o desempenho.', 'Free up space (Disk Cleanup, uninstall programs, move files). A full disk hurts performance.')
        ,@('exact', 'Troque o HD por um SSD, desative indexação/SysMain se for HD e verifique antivírus/atualizações rodando.', 'Replace the HDD with an SSD, disable indexing/SysMain if it is an HDD, and check for antivirus/updates running.')
        ,@('exact', 'Reinicie (não apenas desligar com Inicialização Rápida) para liberar memória e aplicar atualizações.', 'Restart (do not just shut down with Fast Startup) to free memory and apply updates.')
        ,@('exact', 'Veja os processos que mais consomem CPU abaixo; encerre ou desinstale o que não for essencial.', 'See the processes using the most CPU below; close or uninstall anything that is not essential.')
        ,@('exact', 'Atualize, reinstale ou remova esse programa; se for do sistema, rode uma varredura de vírus.', 'Update, reinstall, or remove that program; if it is a system program, run a virus scan.')
        ,@('exact', 'Se a lentidão persistir, rode novamente com -Duracao 90 durante o momento em que o PC trava.', 'If the slowness persists, run it again with -Duracao 90 while the PC is freezing.')
        ,@('exact', 'verifica energia, temperatura, SMART, erros de eventos e gera um relatório visual.', 'checks power, temperature, SMART, event errors, and generates a visual report.')
        ,@('exact', 'Mude para Alto desempenho ou Equilibrado (Painel de Controle > Opções de Energia).', 'Change to High performance or Balanced (Control Panel > Power Options).')
        ,@('exact', 'Coleta hardware, mede CPU/RAM/disco em tempo real, identifica processos pesados,', 'Collects hardware, measures CPU/RAM/disk in real time, identifies heavy processes,')
        ,@('exact', 'Rodando sem administrador: temperatura e alguns dados podem ficar indisponíveis.', 'Running without administrator rights: temperature and some data may be unavailable.')
        ,@('exact', 'Feche programas/abas pesadas e considere aumentar a RAM (16 GB é o ideal hoje).', 'Close heavy programs/tabs and consider increasing the RAM (16 GB is ideal today).')
        ,@('exact', 'Verifique temperatura, limpeza dos coolers/pasta térmica e plano de energia.', 'Check the temperature, cooler/thermal paste cleaning, and power plan.')
        ,@('exact', 'Investigue os principais processos e programas que iniciam com o Windows.', 'Investigate the main processes and programs that start with Windows.')
        ,@('exact', 'Abra o Gerenciador de Tarefas > Inicializar e desative o que não precisa.', 'Open Task Manager > Startup and disable what you do not need.')
        ,@('exact', 'Teste a memória (mdsched.exe), retire overclock e verifique temperaturas.', 'Test the memory (mdsched.exe), remove overclocking, and check temperatures.')
        ,@('exact', 'Migrar o Windows para um SSD costuma ser a maior melhoria de desempenho.', 'Migrating Windows to an SSD is usually the biggest performance improvement.')
        ,@('exact', 'Use o HDD para arquivos grandes e mantenha programas principais no SSD.', 'Use the HDD for large files and keep main programs on the SSD.')
        ,@('exact', 'Rode "chkdsk /f" e faça backup. Pode indicar disco ou cabo defeituoso.', 'Run "chkdsk /f" and make a backup. It may indicate a faulty drive or cable.')
        ,@('exact', 'Segundos de medição ao vivo (padrão 30). Quanto maior, mais preciso.', 'Seconds of live measurement (default 30). The longer it is, the more accurate it is.')
        ,@('exact', '[A] Apagar definitivamente (digite A e depois APAGAR para confirmar)', '[D] Delete permanently (type D and then DELETE to confirm)')
        ,@('exact', 'Diagnóstico profundo de desempenho do Windows com relatório HTML.', 'Deep Windows performance diagnostic with an HTML report.')
        ,@('exact', 'Um upgrade de RAM costuma ser o ganho mais barato em velocidade.', 'A RAM upgrade is usually the cheapest speed improvement.')
        ,@('exact', 'Reduza programas abertos e abas do navegador; avalie mais RAM.', 'Reduce open programs and browser tabs; consider more RAM.')
        ,@('exact', 'Verifique atualizações, backups e antivírus em segundo plano.', 'Check for updates, backups, and antivirus activity in the background.')
        ,@('exact', 'O Defender está sem proteção ativa (ou há outro antivírus).', 'Defender has no active protection (or there is another antivirus).')
        ,@('exact', 'Limpe o PC, troque a pasta térmica e verifique ventoinhas.', 'Clean the PC, replace the thermal paste, and check the fans.')
        ,@('exact', 'Mantenha ao menos 15% livre para o Windows trabalhar bem.', 'Keep at least 15% free so Windows can work properly.')
        ,@('exact', '[Q] Mover para QUARENTENA (reversível, recomendado)', '[Q] Move to QUARANTINE (reversible, recommended)')
        ,@('exact', 'Digite APAGAR para confirmar a exclusão definitiva', 'Type DELETE to confirm permanent deletion')
        ,@('exact', 'Os indicadores medidos estão dentro do esperado.', 'The measured indicators are within the expected range.')
        ,@('exact', 'Faça backup IMEDIATAMENTE e substitua o disco.', 'Back up IMMEDIATELY and replace the drive.')
        ,@('exact', 'Erros de disco/armazenamento no log do Windows', 'Disk/storage errors in the Windows log')
        ,@('exact', 'Desativar os desnecessários acelera o boot.', 'Disabling unnecessary ones speeds up boot.')
        ,@('exact', 'Verifique fonte de energia e temperaturas.', 'Check the power supply and temperatures.')
        ,@('exact', 'Disco sobrecarregado (gargalo principal)', 'Overloaded disk (main bottleneck)')
        ,@('exact', 'Possível limitação de clock (throttling)', 'Possible clock throttling')
        ,@('exact', 'Limpeza interna e boa ventilação ajudam.', 'Internal cleaning and good ventilation help.')
        ,@('exact', 'Confirme que existe um antivírus ativo.', 'Confirm that an antivirus is active.')
        ,@('exact', 'Muitos programas iniciam com o Windows', 'Many programs start with Windows')
        ,@('exact', 'indisponível (rode como administrador)', 'unavailable (run as administrator)')
        ,@('exact', 'para uma amostra mais fiel, rode com', 'for a more accurate sample, run with')
        ,@('exact', 'Erros do Windows nos últimos 7 dias', 'Windows errors in the last 7 days')
        ,@('exact', 'O Windows está instalado em um HDD', 'Windows is installed on an HDD')
        ,@('exact', 'Nenhum gargalo evidente encontrado', 'No obvious bottleneck found')
        ,@('exact', 'Executando verificações avançadas', 'Running advanced checks')
        ,@('exact', 'Plano de energia em modo economia', 'Power plan in power-saving mode')
        ,@('exact', 'Vários programas na inicialização', 'Several programs at startup')
        ,@('exact', 'Proteção em tempo real desativada', 'Real-time protection disabled')
        ,@('exact', 'Diagnóstico do PC — Central do Pc', 'PC Diagnostic — Central do Pc')
        ,@('exact', 'Coletando informações do sistema', 'Collecting system information')
        ,@('exact', 'Gerado por Diagnostico-PC.ps1', 'Generated by Diagnostico-PC.ps1')
        ,@('exact', 'Pouca memória RAM instalada', 'Little RAM installed')
        ,@('exact', 'Diagnóstico e recomendações', 'Diagnosis and recommendations')
        ,@('exact', 'enquanto o PC estiver lento', 'while the PC is slow')
        ,@('exact', 'CPU praticamente saturada', 'CPU almost saturated')
        ,@('exact', 'Desligamentos inesperados', 'Unexpected shutdowns')
        ,@('exact', 'Memória ao longo do tempo', 'Memory over time')
        ,@('exact', 'PC ligado há muito tempo', 'PC on for a long time')
        ,@('exact', 'Erros de hardware (WHEA)', 'Hardware errors (WHEA)')
        ,@('exact', 'Memória RAM quase cheia', 'RAM almost full')
        ,@('exact', 'Há HDD usado para dados', 'An HDD is used for data')
        ,@('exact', 'Disco ao longo do tempo', 'Disk over time')
        ,@('exact', 'Mais pesados em memória', 'Heaviest by memory')
        ,@('exact', 'Top processos por CPU:', 'Top processes by CPU:')
        ,@('exact', 'Disco bastante ocupado', 'Disk quite busy')
        ,@('exact', 'CPU ao longo do tempo', 'CPU over time')
        ,@('exact', 'DIAGNÓSTICO COMPLETO', 'FULL DIAGNOSTIC')
        ,@('exact', 'Resultado da medição', 'Measurement result')
        ,@('exact', 'Memória RAM esgotada', 'RAM exhausted')
        ,@('exact', 'CPU com uso elevado', 'High CPU usage')
        ,@('exact', 'Temperatura crítica', 'Critical temperature')
        ,@('exact', 'Mais pesados em CPU', 'Heaviest by CPU')
        ,@('exact', 'Economia de energia', 'Power saver')
        ,@('exact', '[N] Não fazer nada', '[N] Do nothing')
        ,@('exact', 'Diagnóstico do PC', 'PC Diagnostic')
        ,@('exact', 'Desempenho medido', 'Measured performance')
        ,@('exact', 'Ocupação do disco', 'Disk utilization')
        ,@('exact', 'Temperatura alta', 'High temperature')
        ,@('exact', 'DevFeraBoy < / >', 'DevFeraBoy < / >')
        ,@('exact', 'Logo DevFeraBoy', 'DevFeraBoy logo')
        ,@('exact', 'Alto desempenho', 'High performance')
        ,@('exact', 'Placa de vídeo', 'Graphics card')
        ,@('exact', 'Central do Pc', 'Central do Pc')
        ,@('exact', 'Plano energia', 'Power plan')
        ,@('exact', 'Clock da CPU', 'CPU clock')
        ,@('exact', 'Disco físico', 'Physical disk')
        ,@('exact', 'Temperatura', 'Temperature')
        ,@('exact', 'Diagnóstico', 'Diagnosis')
        ,@('exact', 'Memória RAM', 'RAM memory')
        ,@('exact', 'Ocorrências', 'Occurrences')
        ,@('exact', 'Equilibrado', 'Balanced')
        ,@('exact', 'Unspecified', 'Unspecified')
        ,@('exact', 'Versão 1.1.1', 'Version 1.1.1')
        ,@('exact', 'Processos', 'Processes')
        ,@('exact', 'Unhealthy', 'Unhealthy')
        ,@('exact', 'Saudável', 'Healthy')
        ,@('exact', 'Processo', 'Process')
        ,@('exact', 'Escolha:', 'Choose:')
        ,@('exact', '% média', '% average')
        ,@('exact', '% usado', '% used')
        ,@('exact', 'Núcleos', 'Cores')
        ,@('exact', 'Atenção', 'Warning')
        ,@('exact', 'Crítico', 'Critical')
        ,@('exact', 'Healthy', 'Healthy')
        ,@('exact', 'Warning', 'Warning')
        ,@('exact', 'saúde:', 'health:')
        ,@('exact', 'APAGAR', 'DELETE')
        ,@('exact', 'Disco', 'Disk')
        ,@('exact', '[S/N]', '[Y/N]')
        ,@('exact', 'Dica', 'Tip')
    )
    es = @(
        ,@('exact', 'A permissão de administrador foi cancelada ou não pôde ser solicitada.', 'El permiso de administrador fue cancelado o no pudo solicitarse.')
        ,@('exact', 'ENTER para sair', 'Pulsa ENTER para salir')
        ,@('regex', '^Disco do sistema: (.+)\. HDDs são muito mais lentos que SSDs para iniciar o Windows e abrir programas\.$', 'Disco del sistema: $1. Los HDD son mucho más lentos que los SSD para iniciar Windows y abrir programas.')
        ,@('regex', '^Uso médio de (.+)% de (.+) GB\. O Windows precisa usar o disco como memória, o que deixa tudo lento\.$', 'Uso medio de $1% de $2 GB. Windows debe usar el disco como memoria, lo que vuelve todo lento.')
        ,@('regex', '^Ocupação média de (.+)% e fila de (.+)\. Típico de HD lento ou de atividade pesada em segundo plano\.$', 'Ocupación media de $1% y cola de $2. Típico de un HDD lento o de actividad pesada en segundo plano.')
        ,@('regex', '^Detectado: (.+)\. Isso não significa que o Windows esteja lento se o sistema estiver em SSD\.$', 'Detectado: $1. Esto no significa que Windows sea lento si el sistema está en un SSD.')
        ,@('regex', '^(\d+) vez\(es\) em 7 dias \(Kernel-Power 41\)\. Pode ser fonte, energia ou superaquecimento\.$', '$1 vez/veces en 7 días (Kernel-Power 41). Puede ser la fuente, la energía o el sobrecalentamiento.')
        ,@('regex', '^(\d+) ocorrências\. Podem indicar CPU/RAM instáveis ou superaquecimento\.$', '$1 casos. Pueden indicar CPU/RAM inestables o sobrecalentamiento.')
        ,@('regex', '^Medindo desempenho ao vivo por (.+) segundos \(use o PC normalmente\)$', 'Midiendo el rendimiento en vivo durante $1 segundos (use la PC normalmente)')
        ,@('regex', '^Clock médio de (.+) MHz sob carga, bem abaixo do máximo de (.+) MHz\.$', 'Frecuencia media de $1 MHz bajo carga, muy por debajo del máximo de $2 MHz.')
        ,@('regex', '^Apenas (.+) GB\. Windows 10/11 trabalha melhor com 8 GB ou mais\.$', 'Solo $1 GB. Windows 10/11 funciona mejor con 8 GB o más.')
        ,@('regex', '^(.+) • (\d{2})/(\d{2})/(\d{4}) (\d{2}:\d{2}) • medição de (.+) s$', '$1 • $2/$3/$4 $5 • medición de $6 s')
        ,@('regex', '^Plano ativo: (.+)\. Isso limita o clock do processador\.$', 'Plan activo: $1. Esto limita la frecuencia del procesador.')
        ,@('regex', '^(\d+) núcleos / (\d+) threads  •  clock máx\. (.+) MHz$', '$1 núcleos / $2 hilos  •  frecuencia máx. $3 MHz')
        ,@('regex', '^média (.+)%  •  pico (.+)%  •  P95 (.+)%$', 'promedio $1%  •  pico $2%  •  P95 $3%')
        ,@('regex', '^ocupação média (.+)%  •  fila média (.+)$', 'ocupación media $1%  •  cola media $2')
        ,@('regex', '^Consumiu em média (.+)% do processador\.$', 'Consumió en promedio $1% del procesador.')
        ,@('regex', '^Média de (.+)% durante a medição\.$', 'Promedio de $1% durante la medición.')
        ,@('regex', '^Unidade (\S+)(?! quase cheia$)(.*)$', 'Unidad $1$2')
        ,@('regex', '^Disco com problema de saúde: (.+)$', 'Disco con problema de salud: $1')
        ,@('regex', '^(\d+) erros nos últimos 7 dias\.$', '$1 errores en los últimos 7 días.')
        ,@('regex', '^Média de (.+)% \(pico (.+)%\)\.$', 'Promedio de $1% (pico $2%).')
        ,@('regex', '^Uso médio de (.+)% de (.+) GB\.$', 'Uso medio de $1% de $2 GB.')
        ,@('regex', '^Status reportado: (.+) / (.+)\.$', 'Estado informado: $1 / $2.')
        ,@('regex', '^(.+) • (.+) • medição de (.+) s$', '$1 • $2 • medición de $3 s')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4})', 'Generado el $1/$2/$3')
        ,@('regex', '^(\d+) itens de inicialização\.$', '$1 elementos de inicio.')
        ,@('regex', '^Um processo domina a CPU: (.+)$', 'Un proceso domina la CPU: $1')
        ,@('regex', '^(\d+) núcleos / (\d+) threads$', '$1 núcleos / $2 hilos')
        ,@('regex', '^\s*NOTA DE SAÚDE:\s+(.+)/100$', 'PUNTUACIÓN DE SALUD:  $1/100')
        ,@('regex', '^(.+) GB em (\d+) pente\(s\)$', '$1 GB en $2 módulo(s)')
        ,@('regex', '^média (.+)%  •  pico (.+)%$', 'promedio $1%  •  pico $2%')
        ,@('regex', '^Pouco espaço livre em (.+)$', 'Poco espacio libre en $1')
        ,@('regex', '^✔ Relatório salvo em: (.+)$', '✔ Informe guardado en: $1')
        ,@('regex', '^Ocupação média de (.+)%\.$', 'Ocupación media de $1%.')
        ,@('regex', '^(.+) GB livres de (.+) GB$', '$1 GB libres de $2 GB')
        ,@('regex', '^Unidade (.+) quase cheia$', 'La unidad $1 está casi llena')
        ,@('regex', '^Sem reiniciar há (.+)\.$', 'Sin reiniciar desde hace $1.')
        ,@('regex', '^máximo nominal (.+) MHz$', 'máximo nominal $1 MHz')
        ,@('regex', '^pico (.+)% • P95 (.+)%$', 'pico $1% • P95 $2%')
        ,@('regex', '^(\d+)d (\d+)h (\d+)min$', '$1d $2h $3min')
        ,@('regex', '^(?!Só )(.+)% livre\.$', '$1% libre.')
        ,@('regex', '^(.+) °C detectados\.$', 'Se detectaron $1 °C.')
        ,@('regex', '^Só (.+)% livre\.$', 'Solo $1% libre.')
        ,@('regex', '^(\d+) programas$', '$1 programas')
        ,@('regex', '^(\d+) itens\.$', '$1 elementos.')
        ,@('regex', '• saúde: (.+)$', '• salud: $1')
        ,@('exact', 'Libere espaço (Limpeza de Disco, desinstalar programas, mover arquivos). Disco cheio derruba o desempenho.', 'Libere espacio (Liberador de espacio en disco, desinstalar programas, mover archivos). Un disco lleno perjudica el rendimiento.')
        ,@('exact', 'Troque o HD por um SSD, desative indexação/SysMain se for HD e verifique antivírus/atualizações rodando.', 'Cambie el HDD por un SSD, desactive la indexación/SysMain si es un HDD y verifique si hay antivirus/actualizaciones en ejecución.')
        ,@('exact', 'Reinicie (não apenas desligar com Inicialização Rápida) para liberar memória e aplicar atualizações.', 'Reinicie (no solo apague con Inicio rápido) para liberar memoria y aplicar actualizaciones.')
        ,@('exact', 'Veja os processos que mais consomem CPU abaixo; encerre ou desinstale o que não for essencial.', 'Vea abajo los procesos que más CPU consumen; cierre o desinstale lo que no sea esencial.')
        ,@('exact', 'Atualize, reinstale ou remova esse programa; se for do sistema, rode uma varredura de vírus.', 'Actualice, reinstale o elimine ese programa; si es del sistema, ejecute un análisis de virus.')
        ,@('exact', 'Se a lentidão persistir, rode novamente com -Duracao 90 durante o momento em que o PC trava.', 'Si la lentitud persiste, ejecútelo de nuevo con -Duracao 90 mientras la PC se congela.')
        ,@('exact', 'verifica energia, temperatura, SMART, erros de eventos e gera um relatório visual.', 'verifica energía, temperatura, SMART, errores de eventos y genera un informe visual.')
        ,@('exact', 'Mude para Alto desempenho ou Equilibrado (Painel de Controle > Opções de Energia).', 'Cambie a Alto rendimiento o Equilibrado (Panel de control > Opciones de energía).')
        ,@('exact', 'Coleta hardware, mede CPU/RAM/disco em tempo real, identifica processos pesados,', 'Recopila hardware, mide CPU/RAM/disco en tiempo real, identifica procesos pesados,')
        ,@('exact', 'Rodando sem administrador: temperatura e alguns dados podem ficar indisponíveis.', 'Ejecutándose sin administrador: la temperatura y algunos datos pueden no estar disponibles.')
        ,@('exact', 'Feche programas/abas pesadas e considere aumentar a RAM (16 GB é o ideal hoje).', 'Cierre programas/pestañas pesadas y considere aumentar la RAM (16 GB es lo ideal hoy).')
        ,@('exact', 'Verifique temperatura, limpeza dos coolers/pasta térmica e plano de energia.', 'Verifique la temperatura, la limpieza de los ventiladores/pasta térmica y el plan de energía.')
        ,@('exact', 'Investigue os principais processos e programas que iniciam com o Windows.', 'Investigue los principales procesos y programas que se inician con Windows.')
        ,@('exact', 'Abra o Gerenciador de Tarefas > Inicializar e desative o que não precisa.', 'Abra el Administrador de tareas > Inicio y desactive lo que no necesite.')
        ,@('exact', 'Teste a memória (mdsched.exe), retire overclock e verifique temperaturas.', 'Pruebe la memoria (mdsched.exe), quite el overclock y verifique las temperaturas.')
        ,@('exact', 'Migrar o Windows para um SSD costuma ser a maior melhoria de desempenho.', 'Migrar Windows a un SSD suele ser la mayor mejora de rendimiento.')
        ,@('exact', 'Use o HDD para arquivos grandes e mantenha programas principais no SSD.', 'Use el HDD para archivos grandes y mantenga los programas principales en el SSD.')
        ,@('exact', 'Rode "chkdsk /f" e faça backup. Pode indicar disco ou cabo defeituoso.', 'Ejecute "chkdsk /f" y haga una copia de seguridad. Puede indicar un disco o cable defectuoso.')
        ,@('exact', 'Segundos de medição ao vivo (padrão 30). Quanto maior, mais preciso.', 'Segundos de medición en vivo (predeterminado 30). Cuanto mayor sea, más preciso será.')
        ,@('exact', '[A] Apagar definitivamente (digite A e depois APAGAR para confirmar)', '[B] Borrar definitivamente (escribe B y después BORRAR para confirmar)')
        ,@('exact', 'Diagnóstico profundo de desempenho do Windows com relatório HTML.', 'Diagnóstico profundo del rendimiento de Windows con informe HTML.')
        ,@('exact', 'Um upgrade de RAM costuma ser o ganho mais barato em velocidade.', 'Una ampliación de RAM suele ser la mejora de velocidad más barata.')
        ,@('exact', 'Reduza programas abertos e abas do navegador; avalie mais RAM.', 'Reduzca los programas abiertos y las pestañas del navegador; evalúe más RAM.')
        ,@('exact', 'Verifique atualizações, backups e antivírus em segundo plano.', 'Verifique actualizaciones, copias de seguridad y antivirus en segundo plano.')
        ,@('exact', 'O Defender está sem proteção ativa (ou há outro antivírus).', 'Defender no tiene protección activa (o hay otro antivirus).')
        ,@('exact', 'Limpe o PC, troque a pasta térmica e verifique ventoinhas.', 'Limpie la PC, cambie la pasta térmica y verifique los ventiladores.')
        ,@('exact', 'Mantenha ao menos 15% livre para o Windows trabalhar bem.', 'Mantenga al menos 15% libre para que Windows funcione bien.')
        ,@('exact', '[Q] Mover para QUARENTENA (reversível, recomendado)', '[C] Mover a CUARENTENA (reversible, recomendado)')
        ,@('exact', 'Digite APAGAR para confirmar a exclusão definitiva', 'Escribe BORRAR para confirmar la eliminación definitiva')
        ,@('exact', 'Os indicadores medidos estão dentro do esperado.', 'Los indicadores medidos están dentro de lo esperado.')
        ,@('exact', 'Faça backup IMEDIATAMENTE e substitua o disco.', 'Haga una copia de seguridad INMEDIATAMENTE y sustituya el disco.')
        ,@('exact', 'Erros de disco/armazenamento no log do Windows', 'Errores de disco/almacenamiento en el registro de Windows')
        ,@('exact', 'Desativar os desnecessários acelera o boot.', 'Desactivar los innecesarios acelera el arranque.')
        ,@('exact', 'Verifique fonte de energia e temperaturas.', 'Verifique la fuente de alimentación y las temperaturas.')
        ,@('exact', 'Disco sobrecarregado (gargalo principal)', 'Disco sobrecargado (cuello de botella principal)')
        ,@('exact', 'Possível limitação de clock (throttling)', 'Posible limitación de frecuencia (throttling)')
        ,@('exact', 'Limpeza interna e boa ventilação ajudam.', 'La limpieza interna y una buena ventilación ayudan.')
        ,@('exact', 'Confirme que existe um antivírus ativo.', 'Confirme que haya un antivirus activo.')
        ,@('exact', 'Muitos programas iniciam com o Windows', 'Muchos programas se inician con Windows')
        ,@('exact', 'indisponível (rode como administrador)', 'no disponible (ejecute como administrador)')
        ,@('exact', 'para uma amostra mais fiel, rode com', 'para una muestra más fiel, ejecute con')
        ,@('exact', 'Erros do Windows nos últimos 7 dias', 'Errores de Windows en los últimos 7 días')
        ,@('exact', 'O Windows está instalado em um HDD', 'Windows está instalado en un HDD')
        ,@('exact', 'Nenhum gargalo evidente encontrado', 'No se encontró ningún cuello de botella evidente')
        ,@('exact', 'Executando verificações avançadas', 'Ejecutando comprobaciones avanzadas')
        ,@('exact', 'Plano de energia em modo economia', 'Plan de energía en modo de ahorro')
        ,@('exact', 'Vários programas na inicialização', 'Varios programas al inicio')
        ,@('exact', 'Proteção em tempo real desativada', 'Protección en tiempo real desactivada')
        ,@('exact', 'Diagnóstico do PC — Central do Pc', 'Diagnóstico de la PC — Central do Pc')
        ,@('exact', 'Coletando informações do sistema', 'Recopilando información del sistema')
        ,@('exact', 'Gerado por Diagnostico-PC.ps1', 'Generado por Diagnostico-PC.ps1')
        ,@('exact', 'Pouca memória RAM instalada', 'Poca memoria RAM instalada')
        ,@('exact', 'Diagnóstico e recomendações', 'Diagnóstico y recomendaciones')
        ,@('exact', 'enquanto o PC estiver lento', 'mientras la PC esté lenta')
        ,@('exact', 'CPU praticamente saturada', 'CPU prácticamente saturada')
        ,@('exact', 'Desligamentos inesperados', 'Apagados inesperados')
        ,@('exact', 'Memória ao longo do tempo', 'Memoria a lo largo del tiempo')
        ,@('exact', 'PC ligado há muito tempo', 'PC encendida desde hace mucho tiempo')
        ,@('exact', 'Erros de hardware (WHEA)', 'Errores de hardware (WHEA)')
        ,@('exact', 'Memória RAM quase cheia', 'Memoria RAM casi llena')
        ,@('exact', 'Há HDD usado para dados', 'Hay un HDD usado para datos')
        ,@('exact', 'Disco ao longo do tempo', 'Disco a lo largo del tiempo')
        ,@('exact', 'Mais pesados em memória', 'Más pesados en memoria')
        ,@('exact', 'Top processos por CPU:', 'Procesos principales por CPU:')
        ,@('exact', 'Disco bastante ocupado', 'Disco bastante ocupado')
        ,@('exact', 'CPU ao longo do tempo', 'CPU a lo largo del tiempo')
        ,@('exact', 'DIAGNÓSTICO COMPLETO', 'DIAGNÓSTICO COMPLETO')
        ,@('exact', 'Resultado da medição', 'Resultado de la medición')
        ,@('exact', 'Memória RAM esgotada', 'Memoria RAM agotada')
        ,@('exact', 'CPU com uso elevado', 'Uso elevado de CPU')
        ,@('exact', 'Temperatura crítica', 'Temperatura crítica')
        ,@('exact', 'Mais pesados em CPU', 'Más pesados en CPU')
        ,@('exact', 'Economia de energia', 'Economizador de energía')
        ,@('exact', '[N] Não fazer nada', '[N] No hacer nada')
        ,@('exact', 'Diagnóstico do PC', 'Diagnóstico de la PC')
        ,@('exact', 'Desempenho medido', 'Rendimiento medido')
        ,@('exact', 'Ocupação do disco', 'Ocupación del disco')
        ,@('exact', 'Temperatura alta', 'Temperatura alta')
        ,@('exact', 'DevFeraBoy < / >', 'DevFeraBoy < / >')
        ,@('exact', 'Logo DevFeraBoy', 'Logotipo de DevFeraBoy')
        ,@('exact', 'Alto desempenho', 'Alto rendimiento')
        ,@('exact', 'Placa de vídeo', 'Tarjeta gráfica')
        ,@('exact', 'Central do Pc', 'Central do Pc')
        ,@('exact', 'Plano energia', 'Plan de energía')
        ,@('exact', 'Clock da CPU', 'Frecuencia de la CPU')
        ,@('exact', 'Disco físico', 'Disco físico')
        ,@('exact', 'Temperatura', 'Temperatura')
        ,@('exact', 'Diagnóstico', 'Diagnóstico')
        ,@('exact', 'Memória RAM', 'Memoria RAM')
        ,@('exact', 'Ocorrências', 'Casos')
        ,@('exact', 'Equilibrado', 'Equilibrado')
        ,@('exact', 'Unspecified', 'No especificado')
        ,@('exact', 'Versão 1.1.1', 'Versión 1.1.1')
        ,@('exact', 'Processos', 'Procesos')
        ,@('exact', 'Unhealthy', 'No saludable')
        ,@('exact', 'Saudável', 'Saludable')
        ,@('exact', 'Processo', 'Proceso')
        ,@('exact', 'Escolha:', 'Elige:')
        ,@('exact', '% média', '% promedio')
        ,@('exact', '% usado', '% usado')
        ,@('exact', 'Núcleos', 'Núcleos')
        ,@('exact', 'Atenção', 'Atención')
        ,@('exact', 'Crítico', 'Crítico')
        ,@('exact', 'Healthy', 'Saludable')
        ,@('exact', 'Warning', 'Advertencia')
        ,@('exact', 'saúde:', 'salud:')
        ,@('exact', 'APAGAR', 'BORRAR')
        ,@('exact', 'Disco', 'Disco')
        ,@('exact', '[S/N]', '[S/N]')
        ,@('exact', 'Dica', 'Consejo')
    )
    fr = @(
        ,@('exact', 'A permissão de administrador foi cancelada ou não pôde ser solicitada.', 'L''autorisation d''administrateur a été annulée ou n''a pas pu être demandée.')
        ,@('exact', 'ENTER para sair', 'Appuyez sur ENTRÉE pour quitter')
        ,@('regex', '^Disco do sistema: (.+)\. HDDs são muito mais lentos que SSDs para iniciar o Windows e abrir programas\.$', 'Disque système : $1. Les disques durs sont beaucoup plus lents que les SSD pour démarrer Windows et ouvrir des programmes.')
        ,@('regex', '^Uso médio de (.+)% de (.+) GB\. O Windows precisa usar o disco como memória, o que deixa tudo lento\.$', 'Utilisation moyenne de $1 % de $2 Go. Windows doit utiliser le disque comme mémoire, ce qui ralentit tout.')
        ,@('regex', '^Ocupação média de (.+)% e fila de (.+)\. Típico de HD lento ou de atividade pesada em segundo plano\.$', 'Occupation moyenne de $1 % et file de $2. Typique d’’un disque dur lent ou d’’une activité lourde en arrière-plan.')
        ,@('regex', '^Detectado: (.+)\. Isso não significa que o Windows esteja lento se o sistema estiver em SSD\.$', 'Détecté : $1. Cela ne signifie pas que Windows est lent si le système est sur un SSD.')
        ,@('regex', '^(\d+) vez\(es\) em 7 dias \(Kernel-Power 41\)\. Pode ser fonte, energia ou superaquecimento\.$', '$1 fois en 7 jours (Kernel-Power 41). Cela peut venir de l’’alimentation, du courant ou d’’une surchauffe.')
        ,@('regex', '^(\d+) ocorrências\. Podem indicar CPU/RAM instáveis ou superaquecimento\.$', '$1 occurrences. Elles peuvent indiquer un processeur/une RAM instables ou une surchauffe.')
        ,@('regex', '^Medindo desempenho ao vivo por (.+) segundos \(use o PC normalmente\)$', 'Mesure des performances en direct pendant $1 secondes (utilisez le PC normalement)')
        ,@('regex', '^Clock médio de (.+) MHz sob carga, bem abaixo do máximo de (.+) MHz\.$', 'Fréquence moyenne de $1 MHz en charge, bien inférieure au maximum de $2 MHz.')
        ,@('regex', '^Apenas (.+) GB\. Windows 10/11 trabalha melhor com 8 GB ou mais\.$', 'Seulement $1 Go. Windows 10/11 fonctionne mieux avec 8 Go ou plus.')
        ,@('regex', '^(.+) • (\d{2})/(\d{2})/(\d{4}) (\d{2}:\d{2}) • medição de (.+) s$', '$1 • $2/$3/$4 $5 • mesure de $6 s')
        ,@('regex', '^Plano ativo: (.+)\. Isso limita o clock do processador\.$', 'Mode actif : $1. Cela limite la fréquence du processeur.')
        ,@('regex', '^(\d+) núcleos / (\d+) threads  •  clock máx\. (.+) MHz$', '$1 cœurs / $2 threads  •  fréquence max. $3 MHz')
        ,@('regex', '^média (.+)%  •  pico (.+)%  •  P95 (.+)%$', 'moyenne $1 %  •  pic $2 %  •  P95 $3 %')
        ,@('regex', '^ocupação média (.+)%  •  fila média (.+)$', 'occupation moyenne $1 %  •  file moyenne $2')
        ,@('regex', '^Consumiu em média (.+)% do processador\.$', 'Il a utilisé en moyenne $1 % du processeur.')
        ,@('regex', '^Média de (.+)% durante a medição\.$', 'Moyenne de $1 % pendant la mesure.')
        ,@('regex', '^Unidade (\S+)(?! quase cheia$)(.*)$', 'Lecteur $1$2')
        ,@('regex', '^Disco com problema de saúde: (.+)$', 'Disque présentant un problème de santé : $1')
        ,@('regex', '^(\d+) erros nos últimos 7 dias\.$', '$1 erreurs au cours des 7 derniers jours.')
        ,@('regex', '^Média de (.+)% \(pico (.+)%\)\.$', 'Moyenne de $1 % (pic $2 %).')
        ,@('regex', '^Uso médio de (.+)% de (.+) GB\.$', 'Utilisation moyenne de $1 % de $2 Go.')
        ,@('regex', '^Status reportado: (.+) / (.+)\.$', 'État signalé : $1 / $2.')
        ,@('regex', '^(.+) • (.+) • medição de (.+) s$', '$1 • $2 • mesure de $3 s')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4})', 'Généré le $1/$2/$3')
        ,@('regex', '^(\d+) itens de inicialização\.$', '$1 éléments de démarrage.')
        ,@('regex', '^Um processo domina a CPU: (.+)$', 'Un processus domine le processeur : $1')
        ,@('regex', '^(\d+) núcleos / (\d+) threads$', '$1 cœurs / $2 threads')
        ,@('regex', '^\s*NOTA DE SAÚDE:\s+(.+)/100$', 'NOTE DE SANTÉ :  $1/100')
        ,@('regex', '^(.+) GB em (\d+) pente\(s\)$', '$1 Go sur $2 barrette(s)')
        ,@('regex', '^média (.+)%  •  pico (.+)%$', 'moyenne $1 %  •  pic $2 %')
        ,@('regex', '^Pouco espaço livre em (.+)$', 'Peu d’’espace libre sur $1')
        ,@('regex', '^✔ Relatório salvo em: (.+)$', '✔ Rapport enregistré dans : $1')
        ,@('regex', '^Ocupação média de (.+)%\.$', 'Occupation moyenne de $1 %.')
        ,@('regex', '^(.+) GB livres de (.+) GB$', '$1 Go libres sur $2 Go')
        ,@('regex', '^Unidade (.+) quase cheia$', 'Le lecteur $1 est presque plein')
        ,@('regex', '^Sem reiniciar há (.+)\.$', 'Aucun redémarrage depuis $1.')
        ,@('regex', '^máximo nominal (.+) MHz$', 'maximum nominal $1 MHz')
        ,@('regex', '^pico (.+)% • P95 (.+)%$', 'pic $1 % • P95 $2 %')
        ,@('regex', '^(\d+)d (\d+)h (\d+)min$', '$1 j $2 h $3 min')
        ,@('regex', '^(?!Só )(.+)% livre\.$', '$1 % libre.')
        ,@('regex', '^(.+) °C detectados\.$', '$1 °C détectés.')
        ,@('regex', '^Só (.+)% livre\.$', 'Seulement $1 % libre.')
        ,@('regex', '^(\d+) programas$', '$1 programmes')
        ,@('regex', '^(\d+) itens\.$', '$1 éléments.')
        ,@('regex', '• saúde: (.+)$', '• état : $1')
        ,@('exact', 'Libere espaço (Limpeza de Disco, desinstalar programas, mover arquivos). Disco cheio derruba o desempenho.', 'Libérez de l’’espace (Nettoyage de disque, désinstaller des programmes, déplacer des fichiers). Un disque plein nuit aux performances.')
        ,@('exact', 'Troque o HD por um SSD, desative indexação/SysMain se for HD e verifique antivírus/atualizações rodando.', 'Remplacez le disque dur par un SSD, désactivez l’’indexation/SysMain s’’il s’’agit d’’un disque dur et vérifiez l’’antivirus/les mises à jour en cours.')
        ,@('exact', 'Reinicie (não apenas desligar com Inicialização Rápida) para liberar memória e aplicar atualizações.', 'Redémarrez (ne vous contentez pas d’’arrêter avec le Démarrage rapide) pour libérer de la mémoire et appliquer les mises à jour.')
        ,@('exact', 'Veja os processos que mais consomem CPU abaixo; encerre ou desinstale o que não for essencial.', 'Consultez ci-dessous les processus qui consomment le plus de processeur ; fermez ou désinstallez ce qui n’’est pas essentiel.')
        ,@('exact', 'Atualize, reinstale ou remova esse programa; se for do sistema, rode uma varredura de vírus.', 'Mettez à jour, réinstallez ou supprimez ce programme ; s’’il s’’agit d’’un programme système, lancez une analyse antivirus.')
        ,@('exact', 'Se a lentidão persistir, rode novamente com -Duracao 90 durante o momento em que o PC trava.', 'Si la lenteur persiste, relancez avec -Duracao 90 pendant que le PC se bloque.')
        ,@('exact', 'verifica energia, temperatura, SMART, erros de eventos e gera um relatório visual.', 'vérifie l’’alimentation, la température, SMART, les erreurs d’’événements et génère un rapport visuel.')
        ,@('exact', 'Mude para Alto desempenho ou Equilibrado (Painel de Controle > Opções de Energia).', 'Passez à Performances élevées ou Utilisation normale (Panneau de configuration > Options d’’alimentation).')
        ,@('exact', 'Coleta hardware, mede CPU/RAM/disco em tempo real, identifica processos pesados,', 'Collecte le matériel, mesure le processeur/la RAM/le disque en temps réel, identifie les processus lourds,')
        ,@('exact', 'Rodando sem administrador: temperatura e alguns dados podem ficar indisponíveis.', 'Exécution sans droits d’’administrateur : la température et certaines données peuvent être indisponibles.')
        ,@('exact', 'Feche programas/abas pesadas e considere aumentar a RAM (16 GB é o ideal hoje).', 'Fermez les programmes/onglets lourds et envisagez d’’augmenter la RAM (16 Go est l’’idéal aujourd’’hui).')
        ,@('exact', 'Verifique temperatura, limpeza dos coolers/pasta térmica e plano de energia.', 'Vérifiez la température, le nettoyage des ventilateurs/de la pâte thermique et le mode d’’alimentation.')
        ,@('exact', 'Investigue os principais processos e programas que iniciam com o Windows.', 'Examinez les principaux processus et programmes qui démarrent avec Windows.')
        ,@('exact', 'Abra o Gerenciador de Tarefas > Inicializar e desative o que não precisa.', 'Ouvrez le Gestionnaire des tâches > Démarrage et désactivez ce dont vous n’’avez pas besoin.')
        ,@('exact', 'Teste a memória (mdsched.exe), retire overclock e verifique temperaturas.', 'Testez la mémoire (mdsched.exe), retirez l’’overclocking et vérifiez les températures.')
        ,@('exact', 'Migrar o Windows para um SSD costuma ser a maior melhoria de desempenho.', 'Migrer Windows vers un SSD est généralement la plus grande amélioration des performances.')
        ,@('exact', 'Use o HDD para arquivos grandes e mantenha programas principais no SSD.', 'Utilisez le disque dur pour les fichiers volumineux et gardez les programmes principaux sur le SSD.')
        ,@('exact', 'Rode "chkdsk /f" e faça backup. Pode indicar disco ou cabo defeituoso.', 'Lancez « chkdsk /f » et faites une sauvegarde. Cela peut indiquer un disque ou un câble défectueux.')
        ,@('exact', 'Segundos de medição ao vivo (padrão 30). Quanto maior, mais preciso.', 'Secondes de mesure en direct (30 par défaut). Plus elle est longue, plus elle est précise.')
        ,@('exact', '[A] Apagar definitivamente (digite A e depois APAGAR para confirmar)', '[E] Effacer définitivement (saisissez E puis EFFACER pour confirmer)')
        ,@('exact', 'Diagnóstico profundo de desempenho do Windows com relatório HTML.', 'Diagnostic approfondi des performances de Windows avec rapport HTML.')
        ,@('exact', 'Um upgrade de RAM costuma ser o ganho mais barato em velocidade.', 'Une augmentation de la RAM est généralement l’’amélioration de vitesse la moins coûteuse.')
        ,@('exact', 'Reduza programas abertos e abas do navegador; avalie mais RAM.', 'Réduisez les programmes ouverts et les onglets du navigateur ; envisagez plus de RAM.')
        ,@('exact', 'Verifique atualizações, backups e antivírus em segundo plano.', 'Vérifiez les mises à jour, les sauvegardes et l’’antivirus en arrière-plan.')
        ,@('exact', 'O Defender está sem proteção ativa (ou há outro antivírus).', 'Defender n’’a pas de protection active (ou il y a un autre antivirus).')
        ,@('exact', 'Limpe o PC, troque a pasta térmica e verifique ventoinhas.', 'Nettoyez le PC, remplacez la pâte thermique et vérifiez les ventilateurs.')
        ,@('exact', 'Mantenha ao menos 15% livre para o Windows trabalhar bem.', 'Gardez au moins 15 % libres pour que Windows fonctionne correctement.')
        ,@('exact', '[Q] Mover para QUARENTENA (reversível, recomendado)', '[Q] Déplacer en QUARANTAINE (réversible, recommandé)')
        ,@('exact', 'Digite APAGAR para confirmar a exclusão definitiva', 'Saisissez EFFACER pour confirmer la suppression définitive')
        ,@('exact', 'Os indicadores medidos estão dentro do esperado.', 'Les indicateurs mesurés sont dans la plage attendue.')
        ,@('exact', 'Faça backup IMEDIATAMENTE e substitua o disco.', 'Sauvegardez IMMÉDIATEMENT et remplacez le disque.')
        ,@('exact', 'Erros de disco/armazenamento no log do Windows', 'Erreurs de disque/stockage dans le journal Windows')
        ,@('exact', 'Desativar os desnecessários acelera o boot.', 'Désactiver ceux qui sont inutiles accélère le démarrage.')
        ,@('exact', 'Verifique fonte de energia e temperaturas.', 'Vérifiez l’’alimentation et les températures.')
        ,@('exact', 'Disco sobrecarregado (gargalo principal)', 'Disque surchargé (goulot d’’étranglement principal)')
        ,@('exact', 'Possível limitação de clock (throttling)', 'Limitation possible de la fréquence (throttling)')
        ,@('exact', 'Limpeza interna e boa ventilação ajudam.', 'Un nettoyage interne et une bonne ventilation aident.')
        ,@('exact', 'Confirme que existe um antivírus ativo.', 'Confirmez qu’’un antivirus est actif.')
        ,@('exact', 'Muitos programas iniciam com o Windows', 'De nombreux programmes démarrent avec Windows')
        ,@('exact', 'indisponível (rode como administrador)', 'indisponible (exécutez en tant qu’’administrateur)')
        ,@('exact', 'para uma amostra mais fiel, rode com', 'pour un échantillon plus fidèle, lancez avec')
        ,@('exact', 'Erros do Windows nos últimos 7 dias', 'Erreurs Windows au cours des 7 derniers jours')
        ,@('exact', 'O Windows está instalado em um HDD', 'Windows est installé sur un disque dur')
        ,@('exact', 'Nenhum gargalo evidente encontrado', 'Aucun goulot d’’étranglement évident trouvé')
        ,@('exact', 'Executando verificações avançadas', 'Exécution des vérifications avancées')
        ,@('exact', 'Plano de energia em modo economia', 'Mode d’’alimentation en économie d’’énergie')
        ,@('exact', 'Vários programas na inicialização', 'Plusieurs programmes au démarrage')
        ,@('exact', 'Proteção em tempo real desativada', 'Protection en temps réel désactivée')
        ,@('exact', 'Diagnóstico do PC — Central do Pc', 'Diagnostic du PC — Central do Pc')
        ,@('exact', 'Coletando informações do sistema', 'Collecte des informations système')
        ,@('exact', 'Gerado por Diagnostico-PC.ps1', 'Généré par Diagnostico-PC.ps1')
        ,@('exact', 'Pouca memória RAM instalada', 'Peu de RAM installée')
        ,@('exact', 'Diagnóstico e recomendações', 'Diagnostic et recommandations')
        ,@('exact', 'enquanto o PC estiver lento', 'pendant que le PC est lent')
        ,@('exact', 'CPU praticamente saturada', 'Processeur presque saturé')
        ,@('exact', 'Desligamentos inesperados', 'Arrêts inattendus')
        ,@('exact', 'Memória ao longo do tempo', 'Mémoire au fil du temps')
        ,@('exact', 'PC ligado há muito tempo', 'PC allumé depuis longtemps')
        ,@('exact', 'Erros de hardware (WHEA)', 'Erreurs matérielles (WHEA)')
        ,@('exact', 'Memória RAM quase cheia', 'RAM presque pleine')
        ,@('exact', 'Há HDD usado para dados', 'Un disque dur est utilisé pour les données')
        ,@('exact', 'Disco ao longo do tempo', 'Disque au fil du temps')
        ,@('exact', 'Mais pesados em memória', 'Les plus lourds en mémoire')
        ,@('exact', 'Top processos por CPU:', 'Principaux processus par processeur :')
        ,@('exact', 'Disco bastante ocupado', 'Disque très occupé')
        ,@('exact', 'CPU ao longo do tempo', 'Processeur au fil du temps')
        ,@('exact', 'DIAGNÓSTICO COMPLETO', 'DIAGNOSTIC COMPLET')
        ,@('exact', 'Resultado da medição', 'Résultat de la mesure')
        ,@('exact', 'Memória RAM esgotada', 'RAM épuisée')
        ,@('exact', 'CPU com uso elevado', 'Utilisation élevée du processeur')
        ,@('exact', 'Temperatura crítica', 'Température critique')
        ,@('exact', 'Mais pesados em CPU', 'Les plus lourds en processeur')
        ,@('exact', 'Economia de energia', 'Économie d’’énergie')
        ,@('exact', '[N] Não fazer nada', '[N] Ne rien faire')
        ,@('exact', 'Diagnóstico do PC', 'Diagnostic du PC')
        ,@('exact', 'Desempenho medido', 'Performances mesurées')
        ,@('exact', 'Ocupação do disco', 'Occupation du disque')
        ,@('exact', 'Temperatura alta', 'Température élevée')
        ,@('exact', 'DevFeraBoy < / >', 'DevFeraBoy < / >')
        ,@('exact', 'Logo DevFeraBoy', 'Logo DevFeraBoy')
        ,@('exact', 'Alto desempenho', 'Performances élevées')
        ,@('exact', 'Placa de vídeo', 'Carte graphique')
        ,@('exact', 'Central do Pc', 'Central do Pc')
        ,@('exact', 'Plano energia', 'Mode d’’alimentation')
        ,@('exact', 'Clock da CPU', 'Fréquence du processeur')
        ,@('exact', 'Disco físico', 'Disque physique')
        ,@('exact', 'Temperatura', 'Température')
        ,@('exact', 'Diagnóstico', 'Diagnostic')
        ,@('exact', 'Memória RAM', 'Mémoire RAM')
        ,@('exact', 'Ocorrências', 'Occurrences')
        ,@('exact', 'Equilibrado', 'Utilisation normale')
        ,@('exact', 'Unspecified', 'Non spécifié')
        ,@('exact', 'Versão 1.1.1', 'Version 1.1.1')
        ,@('exact', 'Processos', 'Processus')
        ,@('exact', 'Unhealthy', 'En mauvais état')
        ,@('exact', 'Saudável', 'En bon état')
        ,@('exact', 'Processo', 'Processus')
        ,@('exact', 'Escolha:', 'Choisissez :')
        ,@('exact', '% média', '% en moyenne')
        ,@('exact', '% usado', '% utilisé')
        ,@('exact', 'Núcleos', 'Cœurs')
        ,@('exact', 'Atenção', 'Attention')
        ,@('exact', 'Crítico', 'Critique')
        ,@('exact', 'Healthy', 'En bon état')
        ,@('exact', 'Warning', 'Avertissement')
        ,@('exact', 'saúde:', 'état :')
        ,@('exact', 'APAGAR', 'EFFACER')
        ,@('exact', 'Disco', 'Disque')
        ,@('exact', '[S/N]', '[O/N]')
        ,@('exact', 'Dica', 'Conseil')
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

function Titulo($t) { Write-Host ""; Write-Host "  ▌ $t" -ForegroundColor Red }
function Linha($k, $v, $cor = 'White') { Write-Host ("    {0,-22}" -f $k) -NoNewline -ForegroundColor DarkGray; Write-Host $v -ForegroundColor $cor }

function Get-Stat($arr) {
    if (-not $arr -or $arr.Count -eq 0) { return [pscustomobject]@{ Avg = 0; Max = 0; P95 = 0 } }
    $s   = @($arr | Sort-Object)
    $idx = [math]::Min($s.Count - 1, [math]::Floor($s.Count * 0.95))
    [pscustomobject]@{
        Avg = [math]::Round(($arr | Measure-Object -Average).Average, 1)
        Max = [math]::Round(($arr | Measure-Object -Maximum).Maximum, 1)
        P95 = [math]::Round($s[$idx], 1)
    }
}

function New-Spark($vals, $color) {
    $n = @($vals).Count
    if ($n -lt 2) { return '' }
    $w = 600; $h = 80
    $pts = for ($i = 0; $i -lt $n; $i++) {
        $x = [math]::Round($i * ($w / ($n - 1)), 1)
        $y = [math]::Round($h - ([math]::Min(100, $vals[$i]) / 100 * $h), 1)
        "$x,$y"
    }
    $p = $pts -join ' '
    "<svg viewBox=`"0 0 $w $h`" preserveAspectRatio=`"none`" class=`"spark`"><polyline points=`"0,$h $p $w,$h`" fill=`"$color`" fill-opacity=`"0.12`" stroke=`"none`"/><polyline fill=`"none`" stroke=`"$color`" stroke-width=`"2`" stroke-linejoin=`"round`" points=`"$p`"/></svg>"
}

$script:Pontos  = 100
$Achados        = New-Object System.Collections.ArrayList
function Add-Achado($Sev, $Titulo, $Detalhe, $Acao, $Pen) {
    [void]$Achados.Add([pscustomobject]@{ Sev = $Sev; Titulo = $Titulo; Detalhe = $Detalhe; Acao = $Acao })
    $script:Pontos -= $Pen
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

Clear-Host
Write-Host ""
Write-Host "  ╔══════════════════════════════════════════════════╗" -ForegroundColor Red
Write-Host "  ║                  Central do Pc                   ║" -ForegroundColor White
Write-Host "  ║               DevFeraBoy < / >                   ║" -ForegroundColor Red
Write-Host "  ║               DIAGNÓSTICO COMPLETO               ║" -ForegroundColor White
Write-Host "  ╚══════════════════════════════════════════════════╝" -ForegroundColor Red
if (-not $isAdmin) {
    Write-Host "  ▲ Rodando sem administrador: temperatura e alguns dados podem ficar indisponíveis." -ForegroundColor Red
}

# ---------------------------------------------------------------- hardware
Titulo "Coletando informações do sistema"
$os      = Get-CimInstance Win32_OperatingSystem
$cs      = Get-CimInstance Win32_ComputerSystem
$cpus    = @(Get-CimInstance Win32_Processor)
$cpu     = $cpus[0]
$bios    = Get-CimInstance Win32_BIOS
$board   = Get-CimInstance Win32_BaseBoard
$ramMods = @(Get-CimInstance Win32_PhysicalMemory)
$gpus    = @(Get-CimInstance Win32_VideoController)
$logDisk = @(Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3")
$phys    = @(Get-PhysicalDisk)

$nucleos  = ($cpus | Measure-Object NumberOfCores -Sum).Sum
$threads  = ($cpus | Measure-Object NumberOfLogicalProcessors -Sum).Sum
if (-not $threads) { $threads = 1 }
$ramTotal = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
$uptime   = (Get-Date) - $os.LastBootUpTime
$uptimeTxt = "{0}d {1}h {2}min" -f $uptime.Days, $uptime.Hours, $uptime.Minutes
$planoEnergia = ((powercfg /getactivescheme) -join ' ') -replace '.*\((.*)\).*', '$1'

Linha "Computador"  "$($cs.Manufacturer) $($cs.Model)"
Linha "Sistema"     "$($os.Caption) (build $($os.BuildNumber))"
Linha "Processador" "$($cpu.Name.Trim())"
Linha "Núcleos"     "$nucleos núcleos / $threads threads  •  clock máx. $($cpu.MaxClockSpeed) MHz"
Linha "Memória"     "$ramTotal GB em $($ramMods.Count) pente(s)"
Linha "Placa de vídeo" (($gpus | ForEach-Object { $_.Name }) -join ' | ')
Linha "Ligado há"   $uptimeTxt
Linha "Plano energia" $planoEnergia

# ---------------------------------------------------------------- medição ao vivo
Titulo "Medindo desempenho ao vivo por $Duracao segundos (use o PC normalmente)"
$serieCpu  = New-Object 'System.Collections.Generic.List[double]'
$serieRam  = New-Object 'System.Collections.Generic.List[double]'
$serieDisk = New-Object 'System.Collections.Generic.List[double]'
$serieFila = New-Object 'System.Collections.Generic.List[double]'
$serieClk  = New-Object 'System.Collections.Generic.List[double]'
$acumCpu   = @{}
$memProc   = @{}
$nAmostras = 0

for ($i = 1; $i -le $Duracao; $i++) {
    $c = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'"
    $d = Get-CimInstance Win32_PerfFormattedData_PerfDisk_PhysicalDisk -Filter "Name='_Total'"
    $o = Get-CimInstance Win32_OperatingSystem
    $p = Get-CimInstance Win32_Processor | Select-Object -First 1

    if ($c) { $serieCpu.Add([double]$c.PercentProcessorTime) }
    if ($d) { $serieDisk.Add([math]::Min(100, [double]$d.PercentDiskTime)); $serieFila.Add([double]$d.AvgDiskQueueLength) }
    if ($o) { $serieRam.Add([math]::Round(100 - ($o.FreePhysicalMemory / $o.TotalVisibleMemorySize * 100), 1)) }
    if ($p) { $serieClk.Add([double]$p.CurrentClockSpeed) }

    $tmpMem = @{}
    $procs = Get-CimInstance Win32_PerfFormattedData_PerfProc_Process | Where-Object { $_.Name -ne '_Total' -and $_.Name -ne 'Idle' }
    foreach ($pr in $procs) {
        $nome = $pr.Name -replace '#\d+$', ''
        if (-not $acumCpu.ContainsKey($nome)) { $acumCpu[$nome] = 0.0 }
        $acumCpu[$nome] += [double]$pr.PercentProcessorTime
        if (-not $tmpMem.ContainsKey($nome)) { $tmpMem[$nome] = 0.0 }
        $tmpMem[$nome] += [double]$pr.WorkingSet / 1MB
    }
    $memProc = $tmpMem
    $nAmostras++

    $pct = [int](($i / $Duracao) * 30)
    $barra = ('█' * $pct) + ('░' * (30 - $pct))
    $cpuAgora = if ($c) { $c.PercentProcessorTime } else { 0 }
    Write-Host ("`r    {0} {1,3}%   CPU {2,3}%   RAM {3,5}%   " -f $barra, [int](($i / $Duracao) * 100), $cpuAgora, $serieRam[$serieRam.Count - 1]) -NoNewline -ForegroundColor DarkRed
    Start-Sleep -Milliseconds 600
}
Write-Host ""

$stCpu  = Get-Stat $serieCpu
$stRam  = Get-Stat $serieRam
$stDisk = Get-Stat $serieDisk
$stFila = Get-Stat $serieFila
$stClk  = Get-Stat $serieClk

$topCpu = $acumCpu.GetEnumerator() | ForEach-Object {
    [pscustomobject]@{ Nome = $_.Key; Cpu = [math]::Round($_.Value / $nAmostras / $threads, 1); Ram = [math]::Round($memProc[$_.Key], 0) }
} | Sort-Object Cpu -Descending | Select-Object -First 10

$topRam = $memProc.GetEnumerator() | ForEach-Object {
    [pscustomobject]@{ Nome = $_.Key; Ram = [math]::Round($_.Value, 0) }
} | Sort-Object Ram -Descending | Select-Object -First 10

Titulo "Resultado da medição"
$corCpu  = if ($stCpu.Avg -gt 80) { 'Red' } elseif ($stCpu.Avg -gt 55) { 'Red' } else { 'White' }
$corRam  = if ($stRam.Avg -gt 90) { 'Red' } elseif ($stRam.Avg -gt 80) { 'Red' } else { 'White' }
$corDisk = if ($stDisk.Avg -gt 80) { 'Red' } elseif ($stDisk.Avg -gt 50) { 'Red' } else { 'White' }
Linha "CPU"   "média $($stCpu.Avg)%  •  pico $($stCpu.Max)%  •  P95 $($stCpu.P95)%" $corCpu
Linha "RAM"   "média $($stRam.Avg)%  •  pico $($stRam.Max)%" $corRam
Linha "Disco" "ocupação média $($stDisk.Avg)%  •  fila média $($stFila.Avg)" $corDisk
Write-Host ""
Write-Host "    Top processos por CPU:" -ForegroundColor DarkGray
foreach ($t in ($topCpu | Select-Object -First 5)) { Write-Host ("      {0,-28} {1,5}% CPU   {2,6} MB" -f $t.Nome, $t.Cpu, $t.Ram) }

# ---------------------------------------------------------------- verificações
Titulo "Executando verificações avançadas"

# CPU / RAM / Disco sob carga
if ($stCpu.Avg -gt 90)     { Add-Achado 'crit' 'CPU praticamente saturada' "Média de $($stCpu.Avg)% durante a medição." 'Veja os processos que mais consomem CPU abaixo; encerre ou desinstale o que não for essencial.' 25 }
elseif ($stCpu.Avg -gt 65) { Add-Achado 'warn' 'CPU com uso elevado' "Média de $($stCpu.Avg)% (pico $($stCpu.Max)%)." 'Investigue os principais processos e programas que iniciam com o Windows.' 12 }

if ($stRam.Avg -gt 92)     { Add-Achado 'crit' 'Memória RAM esgotada' "Uso médio de $($stRam.Avg)% de $ramTotal GB. O Windows precisa usar o disco como memória, o que deixa tudo lento." 'Feche programas/abas pesadas e considere aumentar a RAM (16 GB é o ideal hoje).' 25 }
elseif ($stRam.Avg -gt 80) { Add-Achado 'warn' 'Memória RAM quase cheia' "Uso médio de $($stRam.Avg)% de $ramTotal GB." 'Reduza programas abertos e abas do navegador; avalie mais RAM.' 12 }

if ($ramTotal -lt 7.5)     { Add-Achado 'warn' 'Pouca memória RAM instalada' "Apenas $ramTotal GB. Windows 10/11 trabalha melhor com 8 GB ou mais." 'Um upgrade de RAM costuma ser o ganho mais barato em velocidade.' 10 }

if ($stDisk.Avg -gt 80)    { Add-Achado 'crit' 'Disco sobrecarregado (gargalo principal)' "Ocupação média de $($stDisk.Avg)% e fila de $($stFila.Avg). Típico de HD lento ou de atividade pesada em segundo plano." 'Troque o HD por um SSD, desative indexação/SysMain se for HD e verifique antivírus/atualizações rodando.' 25 }
elseif ($stDisk.Avg -gt 50){ Add-Achado 'warn' 'Disco bastante ocupado' "Ocupação média de $($stDisk.Avg)%." 'Verifique atualizações, backups e antivírus em segundo plano.' 10 }

# Tipo de disco do sistema
$sistemaLetra = $env:SystemDrive.TrimEnd(':')
$hdd = @($phys | Where-Object { $_.MediaType -eq 'HDD' })
$discoSistema = $null
try {
    $partSistema = Get-Partition -DriveLetter $sistemaLetra -ErrorAction Stop
    $discoSistema = $phys | Where-Object { [string]$_.DeviceId -eq [string]$partSistema.DiskNumber } | Select-Object -First 1
} catch {}
if ($discoSistema -and $discoSistema.MediaType -eq 'HDD') {
    Add-Achado 'warn' 'O Windows está instalado em um HDD' "Disco do sistema: $($discoSistema.FriendlyName). HDDs são muito mais lentos que SSDs para iniciar o Windows e abrir programas." 'Migrar o Windows para um SSD costuma ser a maior melhoria de desempenho.' 15
} elseif ($hdd.Count -gt 0) {
    $nomes = ($hdd | ForEach-Object { $_.FriendlyName }) -join ', '
    Add-Achado 'info' 'Há HDD usado para dados' "Detectado: $nomes. Isso não significa que o Windows esteja lento se o sistema estiver em SSD." 'Use o HDD para arquivos grandes e mantenha programas principais no SSD.' 3
}

# Saúde SMART
foreach ($pd in $phys) {
    if ($pd.HealthStatus -and $pd.HealthStatus -ne 'Healthy') {
        Add-Achado 'crit' "Disco com problema de saúde: $($pd.FriendlyName)" "Status reportado: $($pd.HealthStatus) / $($pd.OperationalStatus)." 'Faça backup IMEDIATAMENTE e substitua o disco.' 30
    }
}

# Espaço livre
foreach ($ld in $logDisk) {
    if ($ld.Size -gt 0) {
        $livrePct = [math]::Round($ld.FreeSpace / $ld.Size * 100, 1)
        if ($livrePct -lt 8)       { Add-Achado 'crit' "Unidade $($ld.DeviceID) quase cheia" "Só $livrePct% livre." 'Libere espaço (Limpeza de Disco, desinstalar programas, mover arquivos). Disco cheio derruba o desempenho.' 15 }
        elseif ($livrePct -lt 15)  { Add-Achado 'warn' "Pouco espaço livre em $($ld.DeviceID)" "$livrePct% livre." 'Mantenha ao menos 15% livre para o Windows trabalhar bem.' 6 }
    }
}

# Plano de energia
if ($planoEnergia -match 'Power saver|Economia|Economiz') {
    Add-Achado 'warn' 'Plano de energia em modo economia' "Plano ativo: $planoEnergia. Isso limita o clock do processador." 'Mude para Alto desempenho ou Equilibrado (Painel de Controle > Opções de Energia).' 10
}

# Throttling
if ($stCpu.Avg -gt 40 -and $cpu.MaxClockSpeed -gt 0 -and $stClk.Avg -lt ($cpu.MaxClockSpeed * 0.6)) {
    Add-Achado 'warn' 'Possível limitação de clock (throttling)' "Clock médio de $($stClk.Avg) MHz sob carga, bem abaixo do máximo de $($cpu.MaxClockSpeed) MHz." 'Verifique temperatura, limpeza dos coolers/pasta térmica e plano de energia.' 10
}

# Temperatura
$tempC = $null
$tz = Get-CimInstance -Namespace root/wmi -ClassName MSAcpi_ThermalZoneTemperature
if ($tz) {
    $tempC = [math]::Round((($tz | Measure-Object CurrentTemperature -Maximum).Maximum / 10) - 273.15, 1)
    if ($tempC -lt 0 -or $tempC -gt 120) {
        $tempC = $null
    } else {
        if ($tempC -gt 85)      { Add-Achado 'crit' 'Temperatura crítica' "$tempC °C detectados." 'Limpe o PC, troque a pasta térmica e verifique ventoinhas.' 20 }
        elseif ($tempC -gt 75)  { Add-Achado 'warn' 'Temperatura alta' "$tempC °C detectados." 'Limpeza interna e boa ventilação ajudam.' 8 }
        Linha "Temperatura" "$tempC °C" $(if ($tempC -gt 75) { 'Red' } else { 'White' })
    }
}

# Programas de inicialização
$inicio = @(Get-CimInstance Win32_StartupCommand)
if ($inicio.Count -gt 18)     { Add-Achado 'warn' 'Muitos programas iniciam com o Windows' "$($inicio.Count) itens de inicialização." 'Abra o Gerenciador de Tarefas > Inicializar e desative o que não precisa.' 10 }
elseif ($inicio.Count -gt 10) { Add-Achado 'info' 'Vários programas na inicialização' "$($inicio.Count) itens." 'Desativar os desnecessários acelera o boot.' 4 }

# Uptime
if ($uptime.TotalDays -gt 14) { Add-Achado 'info' 'PC ligado há muito tempo' "Sem reiniciar há $uptimeTxt." 'Reinicie (não apenas desligar com Inicialização Rápida) para liberar memória e aplicar atualizações.' 4 }

# Processo dominante
$dom = $topCpu | Select-Object -First 1
if ($dom -and $dom.Cpu -gt 25) {
    Add-Achado 'warn' "Um processo domina a CPU: $($dom.Nome)" "Consumiu em média $($dom.Cpu)% do processador." 'Atualize, reinstale ou remova esse programa; se for do sistema, rode uma varredura de vírus.' 8
}

# Eventos críticos / erros dos últimos 7 dias
$eventos = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Level = 1, 2; StartTime = (Get-Date).AddDays(-7) } -MaxEvents 800)
$grupoEv = $eventos | Group-Object ProviderName | Sort-Object Count -Descending | Select-Object -First 8
$provDisco = $eventos | Where-Object { $_.ProviderName -match '^(disk|Ntfs|storahci|stornvme|iaStor|volmgr|Microsoft-Windows-Ntfs)' }
if ($provDisco.Count -gt 3) { Add-Achado 'crit' 'Erros de disco/armazenamento no log do Windows' "$($provDisco.Count) erros nos últimos 7 dias." 'Rode "chkdsk /f" e faça backup. Pode indicar disco ou cabo defeituoso.' 20 }
$whea = $eventos | Where-Object { $_.ProviderName -match 'WHEA' }
if ($whea.Count -gt 0) { Add-Achado 'crit' 'Erros de hardware (WHEA)' "$($whea.Count) ocorrências. Podem indicar CPU/RAM instáveis ou superaquecimento." 'Teste a memória (mdsched.exe), retire overclock e verifique temperaturas.' 20 }
$kp = $eventos | Where-Object { $_.ProviderName -match 'Kernel-Power' -and $_.Id -eq 41 }
if ($kp.Count -gt 0) { Add-Achado 'warn' 'Desligamentos inesperados' "$($kp.Count) vez(es) em 7 dias (Kernel-Power 41). Pode ser fonte, energia ou superaquecimento." 'Verifique fonte de energia e temperaturas.' 8 }

# Integridade do Windows (leve): estado do Defender e atualizações pendentes
$def = Get-MpComputerStatus
if ($def -and -not $def.RealTimeProtectionEnabled) { Add-Achado 'info' 'Proteção em tempo real desativada' 'O Defender está sem proteção ativa (ou há outro antivírus).' 'Confirme que existe um antivírus ativo.' 2 }

if ($script:Pontos -lt 0) { $script:Pontos = 0 }
$nota = $script:Pontos
if ($Achados.Count -eq 0) {
    Add-Achado 'ok' 'Nenhum gargalo evidente encontrado' 'Os indicadores medidos estão dentro do esperado.' 'Se a lentidão persistir, rode novamente com -Duracao 90 durante o momento em que o PC trava.' 0
}

# ---------------------------------------------------------------- resumo console
Titulo "Diagnóstico"
$corNota = if ($nota -ge 80) { 'White' } elseif ($nota -ge 55) { 'Red' } else { 'Red' }
Write-Host ""
Write-Host ("    NOTA DE SAÚDE:  {0}/100" -f $nota) -ForegroundColor $corNota
Write-Host ""
foreach ($a in $Achados) {
    $cor = switch ($a.Sev) { 'crit' { 'Red' } 'warn' { 'Red' } 'ok' { 'White' } default { 'Gray' } }
    $ic  = switch ($a.Sev) { 'crit' { '✖' } 'warn' { '▲' } 'ok' { '✔' } default { '•' } }
    Write-Host "    $ic $($a.Titulo)" -ForegroundColor $cor
    Write-Host "       $($a.Detalhe)" -ForegroundColor Gray
    Write-Host "       → $($a.Acao)" -ForegroundColor DarkGray
}

# ---------------------------------------------------------------- relatório HTML
if (-not $SemRelatorio) {
    $css = @'
:root{--bg:#050505;--card:#101010;--card2:#171717;--line:#2b2b2b;--txt:#ffffff;--mut:#bdbdbd;--ok:#ffffff;--warn:#ff2b21;--crit:#e10600;--info:#d9d9d9;--acc:#e10600}
*{box-sizing:border-box;margin:0}
body{background:radial-gradient(1200px 600px at 10% -10%,rgba(225,6,0,.28) 0,transparent 60%),var(--bg);color:var(--txt);font-family:'Segoe UI',system-ui,sans-serif;padding:40px 24px 80px;line-height:1.5}
.wrap{max-width:1100px;margin:0 auto}
header{display:flex;align-items:center;justify-content:space-between;gap:24px;flex-wrap:wrap;margin-bottom:32px}
h1{font-size:30px;font-weight:700;letter-spacing:-.5px}
.sub{color:var(--mut);font-size:14px;margin-top:4px}
.score{--p:0;--c:var(--ok);width:130px;height:130px;border-radius:50%;background:conic-gradient(var(--c) calc(var(--p)*1%),var(--line) 0);display:grid;place-items:center;flex:none}
.score div{width:104px;height:104px;border-radius:50%;background:var(--bg);display:grid;place-items:center;text-align:center}
.score b{font-size:34px;line-height:1}.score small{display:block;color:var(--mut);font-size:11px;letter-spacing:.1em;text-transform:uppercase}
h2{font-size:13px;letter-spacing:.14em;text-transform:uppercase;color:var(--mut);margin:36px 0 14px;font-weight:600}
.grid{display:grid;gap:14px}.g4{grid-template-columns:repeat(auto-fit,minmax(230px,1fr))}.g2{grid-template-columns:repeat(auto-fit,minmax(420px,1fr))}
.card{background:linear-gradient(180deg,var(--card2),var(--card));border:1px solid var(--line);border-radius:16px;padding:20px}
.k{color:var(--mut);font-size:12px;text-transform:uppercase;letter-spacing:.08em}
.v{font-size:28px;font-weight:700;margin-top:4px}.v small{font-size:13px;color:var(--mut);font-weight:500}
.bar{height:8px;background:var(--line);border-radius:99px;overflow:hidden;margin-top:12px}.bar i{display:block;height:100%;border-radius:99px}
.spark{width:100%;height:80px;margin-top:10px;display:block}
.find{display:flex;gap:14px;border-left:4px solid var(--info);padding:16px 18px;margin-bottom:10px;background:var(--card);border-radius:12px;border:1px solid var(--line);border-left-width:4px}
.find.crit{border-left-color:var(--crit)}.find.warn{border-left-color:var(--warn)}.find.ok{border-left-color:var(--ok)}
.find h3{font-size:15px;margin-bottom:2px}.find p{color:var(--mut);font-size:13.5px}.find .a{color:var(--txt);margin-top:6px;font-size:13.5px}
.tag{font-size:10px;font-weight:700;letter-spacing:.1em;text-transform:uppercase;padding:3px 8px;border-radius:99px;height:fit-content;white-space:nowrap}
.tag.crit{background:rgba(225,6,0,.18);color:#ff6b64}.tag.warn{background:rgba(225,6,0,.13);color:var(--warn)}.tag.ok{background:rgba(255,255,255,.13);color:var(--ok)}.tag.info{background:rgba(255,255,255,.09);color:var(--info)}
table{width:100%;border-collapse:collapse;font-size:13.5px}
th{text-align:left;color:var(--mut);font-weight:600;font-size:11px;text-transform:uppercase;letter-spacing:.08em;padding:0 0 10px}
td{padding:9px 0;border-top:1px solid var(--line)}td.n{text-align:right;font-variant-numeric:tabular-nums}
.mini{display:inline-block;width:70px;height:6px;background:var(--line);border-radius:9px;overflow:hidden;vertical-align:middle;margin-right:8px}.mini i{display:block;height:100%;background:var(--acc)}
dl{display:grid;grid-template-columns:150px 1fr;gap:8px 12px;font-size:13.5px}dt{color:var(--mut)}
footer{margin-top:48px;color:var(--mut);font-size:12px;text-align:center}
.brand{display:flex;align-items:center;gap:14px;margin-bottom:22px}.brand-logo{width:64px;height:64px;border-radius:50%;object-fit:cover;border:2px solid var(--acc);box-shadow:0 0 24px rgba(225,6,0,.38);background:#000}.brand-name{font-size:22px;font-weight:850;letter-spacing:-.4px}.brand-sub{color:var(--acc);font-size:12px;font-weight:850;letter-spacing:.16em;text-transform:uppercase}

'@
    function CorPct($v, $w, $c) { if ($v -ge $c) { 'var(--crit)' } elseif ($v -ge $w) { 'var(--warn)' } else { 'var(--ok)' } }
    function Metrica($titulo, $st, $w, $c, $cor) {
        $barCor = CorPct $st.Avg $w $c
        "<div class=`"card`"><div class=`"k`">$titulo</div><div class=`"v`">$($st.Avg)<small>% média</small></div><div class=`"k`" style=`"margin-top:4px;text-transform:none`">pico $($st.Max)% • P95 $($st.P95)%</div><div class=`"bar`"><i style=`"width:$([math]::Min(100,$st.Avg))%;background:$barCor`"></i></div></div>"
    }

    $logo = Get-LogoDataUri
    $logoHtml = if ($logo) { "<img class=`"brand-logo`" src=`"$logo`" alt=`"Logo DevFeraBoy`">" } else { '' }
    $sb = New-Object System.Text.StringBuilder
    $corScore = if ($nota -ge 80) { 'var(--ok)' } elseif ($nota -ge 55) { 'var(--warn)' } else { 'var(--crit)' }
    $veredito = if ($nota -ge 80) { 'Saudável' } elseif ($nota -ge 55) { 'Atenção' } else { 'Crítico' }
    [void]$sb.Append("<!doctype html><html lang=`"pt-BR`"><head><meta charset=`"utf-8`"><meta name=`"viewport`" content=`"width=device-width,initial-scale=1`"><title>Diagnóstico do PC — Central do Pc</title><style>$css</style></head><body><div class=`"wrap`">")
    [void]$sb.Append("<header><div><div class=`"brand`">$logoHtml<div><div class=`"brand-name`">Central do Pc</div><div class=`"brand-sub`">DevFeraBoy &lt; / &gt;</div></div></div><h1>Diagnóstico do PC</h1><div class=`"sub`">$(HE $cs.Manufacturer) $(HE $cs.Model) • $(HE (Get-Date -Format 'dd/MM/yyyy HH:mm')) • medição de $Duracao s</div></div><div class=`"score`" style=`"--p:$nota;--c:$corScore`"><div><span><b>$nota</b><small>$veredito</small></span></div></div></header>")

    [void]$sb.Append("<h2>Desempenho medido</h2><div class=`"grid g4`">")
    [void]$sb.Append((Metrica 'CPU' $stCpu 65 90))
    [void]$sb.Append((Metrica 'Memória RAM' $stRam 80 92))
    [void]$sb.Append((Metrica 'Ocupação do disco' $stDisk 50 80))
    [void]$sb.Append("<div class=`"card`"><div class=`"k`">Clock da CPU</div><div class=`"v`">$([math]::Round($stClk.Avg))<small> MHz</small></div><div class=`"k`" style=`"margin-top:4px;text-transform:none`">máximo nominal $($cpu.MaxClockSpeed) MHz</div><div class=`"bar`"><i style=`"width:$([math]::Min(100,[math]::Round($stClk.Avg / [math]::Max(1,$cpu.MaxClockSpeed) * 100)))%;background:var(--acc)`"></i></div></div>")
    [void]$sb.Append("</div>")

    [void]$sb.Append("<div class=`"grid g2`" style=`"margin-top:14px`">")
    [void]$sb.Append("<div class=`"card`"><div class=`"k`">CPU ao longo do tempo</div>$(New-Spark $serieCpu '#ff2b21')</div>")
    [void]$sb.Append("<div class=`"card`"><div class=`"k`">Memória ao longo do tempo</div>$(New-Spark $serieRam '#ffffff')</div>")
    [void]$sb.Append("<div class=`"card`"><div class=`"k`">Disco ao longo do tempo</div>$(New-Spark $serieDisk '#8f8f8f')</div>")
    [void]$sb.Append("</div>")

    [void]$sb.Append("<h2>Diagnóstico e recomendações</h2>")
    $rot = @{ crit = 'Crítico'; warn = 'Atenção'; ok = 'OK'; info = 'Dica' }
    foreach ($a in $Achados) {
        [void]$sb.Append("<div class=`"find $($a.Sev)`"><div style=`"flex:1`"><h3>$(HE $a.Titulo)</h3><p>$(HE $a.Detalhe)</p><div class=`"a`">→ $(HE $a.Acao)</div></div><span class=`"tag $($a.Sev)`">$($rot[$a.Sev])</span></div>")
    }

    [void]$sb.Append("<h2>Processos</h2><div class=`"grid g2`">")
    [void]$sb.Append("<div class=`"card`"><div class=`"k`" style=`"margin-bottom:12px`">Mais pesados em CPU</div><table><tr><th>Processo</th><th class=`"n`">CPU</th><th class=`"n`">RAM</th></tr>")
    $maxC = [math]::Max(1, ($topCpu | Measure-Object Cpu -Maximum).Maximum)
    foreach ($t in $topCpu) { [void]$sb.Append("<tr><td>$(HE $t.Nome)</td><td class=`"n`"><span class=`"mini`"><i style=`"width:$([math]::Round($t.Cpu/$maxC*100))%`"></i></span>$($t.Cpu)%</td><td class=`"n`">$($t.Ram) MB</td></tr>") }
    [void]$sb.Append("</table></div>")
    [void]$sb.Append("<div class=`"card`"><div class=`"k`" style=`"margin-bottom:12px`">Mais pesados em memória</div><table><tr><th>Processo</th><th class=`"n`">RAM</th></tr>")
    $maxR = [math]::Max(1, ($topRam | Measure-Object Ram -Maximum).Maximum)
    foreach ($t in $topRam) { [void]$sb.Append("<tr><td>$(HE $t.Nome)</td><td class=`"n`"><span class=`"mini`"><i style=`"width:$([math]::Round($t.Ram/$maxR*100))%`"></i></span>$($t.Ram) MB</td></tr>") }
    [void]$sb.Append("</table></div></div>")

    [void]$sb.Append("<h2>Armazenamento</h2><div class=`"grid g2`">")
    foreach ($ld in $logDisk) {
        if ($ld.Size -gt 0) {
            $usoPct = [math]::Round(($ld.Size - $ld.FreeSpace) / $ld.Size * 100, 1)
            $corU = CorPct $usoPct 85 92
            [void]$sb.Append("<div class=`"card`"><div class=`"k`">Unidade $($ld.DeviceID) $(HE $ld.VolumeName)</div><div class=`"v`">$usoPct<small>% usado</small></div><div class=`"k`" style=`"text-transform:none;margin-top:4px`">$([math]::Round($ld.FreeSpace/1GB,1)) GB livres de $([math]::Round($ld.Size/1GB,1)) GB</div><div class=`"bar`"><i style=`"width:$usoPct%;background:$corU`"></i></div></div>")
        }
    }
    foreach ($pd in $phys) {
        [void]$sb.Append("<div class=`"card`"><div class=`"k`">Disco físico</div><div class=`"v`" style=`"font-size:17px`">$(HE $pd.FriendlyName)</div><div class=`"k`" style=`"text-transform:none;margin-top:6px`">$(HE $pd.MediaType) • $([math]::Round($pd.Size/1GB)) GB • saúde: $(HE $pd.HealthStatus)</div></div>")
    }
    [void]$sb.Append("</div>")

    [void]$sb.Append("<h2>Hardware e sistema</h2><div class=`"card`"><dl>")
    $hw = [ordered]@{
        'Sistema'      = "$($os.Caption) (build $($os.BuildNumber))"
        'Processador'  = $cpu.Name.Trim()
        'Núcleos'      = "$nucleos núcleos / $threads threads"
        'Memória'      = "$ramTotal GB • " + (($ramMods | ForEach-Object { "$([math]::Round($_.Capacity/1GB)) GB $($_.Speed) MHz" }) -join ' + ')
        'Vídeo'        = (($gpus | ForEach-Object { "$($_.Name) (driver $($_.DriverVersion))" }) -join ' | ')
        'Placa-mãe'    = "$($board.Manufacturer) $($board.Product)"
        'BIOS'         = "$($bios.SMBIOSBIOSVersion)"
        'Plano energia'= $planoEnergia
        'Ligado há'    = $uptimeTxt
        'Inicialização'= "$($inicio.Count) programas"
        'Temperatura'  = $(if ($tempC) { "$tempC °C" } else { 'indisponível (rode como administrador)' })
    }
    foreach ($k in $hw.Keys) { [void]$sb.Append("<dt>$(HE $k)</dt><dd>$(HE $hw[$k])</dd>") }
    [void]$sb.Append("</dl></div>")

    if ($grupoEv) {
        [void]$sb.Append("<h2>Erros do Windows nos últimos 7 dias</h2><div class=`"card`"><table><tr><th>Origem</th><th class=`"n`">Ocorrências</th></tr>")
        foreach ($g in $grupoEv) { [void]$sb.Append("<tr><td>$(HE $g.Name)</td><td class=`"n`">$($g.Count)</td></tr>") }
        [void]$sb.Append("</table></div>")
    }

    [void]$sb.Append("<footer>Central do Pc • DevFeraBoy &lt; / &gt; • Gerado por Diagnostico-PC.ps1 • para uma amostra mais fiel, rode com <code>-Duracao 90</code> enquanto o PC estiver lento</footer></div></body></html>")

    # Pasta propria de saida: todos os arquivos gerados ficam juntos em
    # Documentos\DevFeraBoy\Central-do-Pc (criada automaticamente).
    $pastaSaida = [Environment]::GetFolderPath('MyDocuments')
    if (-not $pastaSaida -and $env:USERPROFILE) { $pastaSaida = Join-Path $env:USERPROFILE 'Documents' }
    if ($pastaSaida) {
        $pastaSaida = Join-Path $pastaSaida 'DevFeraBoy\Central-do-Pc'
        try { New-Item -ItemType Directory -Path $pastaSaida -Force | Out-Null } catch {}
    }
    if (-not $pastaSaida -or -not (Test-Path -LiteralPath $pastaSaida)) { $pastaSaida = $env:USERPROFILE }
    $arquivo = Join-Path $pastaSaida ("Central-do-Pc-Diagnostico-{0}.html" -f (Get-Date -Format 'yyyyMMdd-HHmm'))
    [System.IO.File]::WriteAllText($arquivo, (ConvertTo-CentralText $sb.ToString()), (New-Object System.Text.UTF8Encoding($true)))
    Write-Host ""
    Write-Host "  ✔ Relatório salvo em: $arquivo" -ForegroundColor White
    Start-Process $arquivo
}
Write-Host ""
