<#
.SYNOPSIS
    Manutenção guiada da Central do Pc — DevFeraBoy < / >.
.DESCRIPTION
    Conduz a manutenção em sequência, pedindo confirmação antes de cada etapa
    importante e salvando um resumo final na pasta Documentos\DevFeraBoy\Central-do-Pc.
.PARAMETER Idioma
    pt | en | es | fr
#>
[CmdletBinding()]
param(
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
        ,@('exact', 'Nenhum ponto novo foi criado porque já existe um ponto recente. Seguindo com o ponto existente.', 'No new restore point was created because a recent one already exists. Continuing with the existing point.')
        ,@('exact', 'existente recente', 'recent existing')
        ,@('regex', 'AVISO: Um novo ponto de restauração do sistema não pode ser criado porque um já foi criado nos últimos (\d+) minutos\.', 'WARNING: A new system restore point cannot be created because one was already created within the last $1 minutes.')
        ,@('regex', 'Espaço livre no disco do sistema: (.+) GB antes • (.+) GB depois\.', 'Free space on the system drive: $1 GB before • $2 GB after.')
        ,@('regex', 'Não foi possível criar o ponto de restauração: (.+)', 'Could not create the restore point: $1')
        ,@('regex', 'Arquivo da etapa não encontrado: (.+)', 'Step file not found: $1')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4})', 'Generated on $2/$1/$3')
        ,@('regex', 'Arquivo não encontrado: (.+)', 'File not found: $1')
        ,@('regex', 'Resumo salvo em: (.+)', 'Summary saved to: $1')
        ,@('regex', 'Log salvo em: (.+)', 'Log saved to: $1')
        ,@('regex', '(.+) falhou: (.+)', '$1 failed: $2')
        ,@('regex', '(.+) concluída\.', '$1 completed.')
        ,@('exact', 'DISM e SFC podem demorar bastante. Faça isso se houver erros do Windows ou atualizações falhando.', 'DISM and SFC can take a long time. Do this if Windows has errors or updates are failing.')
        ,@('exact', 'Ordem: restauração, verificação rápida, diagnóstico, limpeza, rede/segurança e reparo opcional.', 'Order: restore point, quick check, diagnostics, cleanup, network/security, and optional repair.')
        ,@('exact', 'Vou conduzir a manutenção em etapas. Nada importante será feito sem a sua confirmação.', 'I will walk through maintenance step by step. Nothing important will be done without your confirmation.')
        ,@('exact', 'Há uma reinicialização pendente. Reiniciar antes do reparo é recomendado.', 'A restart is pending. Restarting before repair is recommended.')
        ,@('exact', 'A limpeza primeiro analisa. Leia cada confirmação antes de responder.', 'Cleanup analyzes first. Read each confirmation before answering.')
        ,@('exact', '[A] Apagar definitivamente (digite A e depois APAGAR para confirmar)', '[D] Delete permanently (type D and then DELETE to confirm)')
        ,@('exact', 'Ponto de restauração pulado: é preciso executar como administrador.', 'Restore point skipped: you must run as administrator.')
        ,@('exact', 'Relatórios e logs detalhados das etapas ficam na pasta Documentos\DevFeraBoy\Central-do-Pc.', 'Detailed step reports and logs are in the Documents\DevFeraBoy\Central-do-Pc folder.')
        ,@('exact', 'A medição leva cerca de 15 segundos e gera um relatório HTML.', 'Measurement takes about 15 seconds and generates an HTML report.')
        ,@('exact', 'Sem administrador: algumas etapas podem ficar indisponíveis.', 'Without administrator rights, some steps may be unavailable.')
        ,@('exact', 'Sistema, memória, disco e reinicialização verificados.', 'System, memory, disk, and restart status checked.')
        ,@('exact', '[Q] Mover para QUARENTENA (reversível, recomendado)', '[Q] Move to QUARANTINE (reversible, recommended)')
        ,@('exact', 'Digite APAGAR para confirmar a exclusão definitiva', 'Type DELETE to confirm permanent deletion')
        ,@('exact', 'Nenhuma reinicialização pendente foi detectada.', 'No pending restart was detected.')
        ,@('exact', 'Limpeza analisada e ações confirmadas por você.', 'Cleanup analyzed and actions confirmed by you.')
        ,@('exact', 'Adaptadores, gateway, DNS e HTTPS verificados.', 'Adapters, gateway, DNS, and HTTPS checked.')
        ,@('exact', 'Defender, firewall e proteções verificados.', 'Defender, firewall, and protections checked.')
        ,@('exact', 'Diagnóstico executado e relatório gerado.', 'Diagnostics run and report generated.')
        ,@('exact', 'Executar o reparo de integridade agora?', 'Run integrity repair now?')
        ,@('exact', 'Executar o diagnóstico completo agora?', 'Run full diagnostics now?')
        ,@('exact', 'Ponto de restauração pulado por você.', 'Restore point skipped by you.')
        ,@('exact', 'Criar um ponto de restauração agora?', 'Create a restore point now?')
        ,@('exact', 'Reinicialização pendente detectada.', 'Pending restart detected.')
        ,@('exact', 'DISM/SFC executados pelo reparador.', 'DISM/SFC run by the repair tool.')
        ,@('exact', 'Rede e segurança puladas por você.', 'Network and security skipped by you.')
        ,@('exact', 'Ponto criado antes da manutenção.', 'Point created before maintenance.')
        ,@('exact', 'Manutenção guiada — Central do Pc', 'Guided maintenance — Central do Pc')
        ,@('exact', 'Verificar rede e segurança agora?', 'Check network and security now?')
        ,@('exact', 'Sem permissão de administrador.', 'Without administrator permission.')
        ,@('exact', 'Etapa 6 — Reparo de integridade', 'Step 6 — Integrity repair')
        ,@('exact', 'Etapa 1 — Ponto de restauração', 'Step 1 — Restore point')
        ,@('exact', 'Etapa 3 — Diagnóstico completo', 'Step 3 — Full diagnostics')
        ,@('exact', 'Abrir a limpeza segura agora?', 'Open safe cleanup now?')
        ,@('exact', 'Começar a manutenção guiada?', 'Start guided maintenance?')
        ,@('exact', 'Manutenção guiada cancelada.', 'Guided maintenance canceled.')
        ,@('exact', 'Etapa 2 — Verificação rápida', 'Step 2 — Quick check')
        ,@('exact', 'Diagnóstico pulado por você.', 'Diagnostics skipped by you.')
        ,@('exact', 'Resumo da manutenção guiada', 'Guided maintenance summary')
        ,@('exact', 'Etapa 5 — Rede e segurança', 'Step 5 — Network and security')
        ,@('exact', 'Etapa 4 — Limpeza segura', 'Step 4 — Safe cleanup')
        ,@('exact', 'Limpeza pulada por você.', 'Cleanup skipped by you.')
        ,@('exact', 'Espaço livre no sistema', 'Free space on the system drive')
        ,@('exact', 'Reparo pulado por você.', 'Repair skipped by you.')
        ,@('exact', 'Reparo de integridade', 'Integrity repair')
        ,@('exact', 'Pulada pelo usuário.', 'Skipped by the user.')
        ,@('exact', 'Diagnóstico completo', 'Full diagnostics')
        ,@('exact', 'Verificação rápida', 'Quick check')
        ,@('exact', '[N] Não fazer nada', '[N] Do nothing')
        ,@('exact', 'MANUTENÇÃO GUIADA', 'GUIDED MAINTENANCE')
        ,@('exact', 'Rede e segurança', 'Network and security')
        ,@('exact', 'Logo DevFeraBoy', 'DevFeraBoy logo')
        ,@('exact', 'Rede e Internet', 'Network and Internet')
        ,@('exact', 'Limpeza segura', 'Safe cleanup')
        ,@('exact', 'GB livres de', 'GB free of')
        ,@('exact', 'Resumo final', 'Final summary')
        ,@('exact', 'Computador', 'Computer')
        ,@('exact', 'Versão 1.1.1', 'Version 1.1.1')
        ,@('exact', 'Ligado há', 'Uptime')
        ,@('exact', 'Concluída', 'Completed')
        ,@('exact', 'Gerado em', 'Generated on')
        ,@('exact', 'Segurança', 'Security')
        ,@('exact', 'Escolha:', 'Choose:')
        ,@('exact', 'Sistema', 'System')
        ,@('exact', 'Detalhe', 'Detail')
        ,@('exact', 'Status', 'Status')
        ,@('exact', 'Pulada', 'Skipped')
        ,@('exact', 'Falhou', 'Failed')
        ,@('exact', 'APAGAR', 'DELETE')
        ,@('exact', '[S/N]', '[Y/N]')
        ,@('exact', 'Aviso', 'Warning')
        ,@('exact', 'Etapa', 'Step')
    )
    es = @(
        ,@('exact', 'A permissão de administrador foi cancelada ou não pôde ser solicitada.', 'El permiso de administrador fue cancelado o no pudo solicitarse.')
        ,@('exact', 'ENTER para sair', 'Pulsa ENTER para salir')
        ,@('exact', 'Nenhum ponto novo foi criado porque já existe um ponto recente. Seguindo com o ponto existente.', 'No se creó un punto nuevo porque ya existe uno reciente. Continuando con el punto existente.')
        ,@('exact', 'existente recente', 'existente reciente')
        ,@('regex', 'AVISO: Um novo ponto de restauração do sistema não pode ser criado porque um já foi criado nos últimos (\d+) minutos\.', 'AVISO: No se puede crear un nuevo punto de restauración del sistema porque ya se creó uno en los últimos $1 minutos.')
        ,@('regex', 'Espaço livre no disco do sistema: (.+) GB antes • (.+) GB depois\.', 'Espacio libre en el disco del sistema: $1 GB antes • $2 GB después.')
        ,@('regex', 'Não foi possível criar o ponto de restauração: (.+)', 'No se pudo crear el punto de restauración: $1')
        ,@('regex', 'Arquivo da etapa não encontrado: (.+)', 'Archivo de la etapa no encontrado: $1')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4})', 'Generado el $1/$2/$3')
        ,@('regex', 'Arquivo não encontrado: (.+)', 'Archivo no encontrado: $1')
        ,@('regex', 'Resumo salvo em: (.+)', 'Resumen guardado en: $1')
        ,@('regex', 'Log salvo em: (.+)', 'Registro guardado en: $1')
        ,@('regex', '(.+) falhou: (.+)', '$1 falló: $2')
        ,@('regex', '(.+) concluída\.', '$1 completada.')
        ,@('exact', 'DISM e SFC podem demorar bastante. Faça isso se houver erros do Windows ou atualizações falhando.', 'DISM y SFC pueden tardar bastante. Hazlo si hay errores de Windows o actualizaciones fallando.')
        ,@('exact', 'Ordem: restauração, verificação rápida, diagnóstico, limpeza, rede/segurança e reparo opcional.', 'Orden: restauración, comprobación rápida, diagnóstico, limpieza, red/seguridad y reparación opcional.')
        ,@('exact', 'Vou conduzir a manutenção em etapas. Nada importante será feito sem a sua confirmação.', 'Guiaré el mantenimiento por etapas. Nada importante se hará sin tu confirmación.')
        ,@('exact', 'Há uma reinicialização pendente. Reiniciar antes do reparo é recomendado.', 'Hay un reinicio pendiente. Se recomienda reiniciar antes de reparar.')
        ,@('exact', 'A limpeza primeiro analisa. Leia cada confirmação antes de responder.', 'La limpieza primero analiza. Lee cada confirmación antes de responder.')
        ,@('exact', '[A] Apagar definitivamente (digite A e depois APAGAR para confirmar)', '[B] Borrar definitivamente (escribe B y después BORRAR para confirmar)')
        ,@('exact', 'Ponto de restauração pulado: é preciso executar como administrador.', 'Punto de restauración omitido: debes ejecutar como administrador.')
        ,@('exact', 'Relatórios e logs detalhados das etapas ficam na pasta Documentos\DevFeraBoy\Central-do-Pc.', 'Los informes y registros detallados de las etapas están en la carpeta Documentos\DevFeraBoy\Central-do-Pc.')
        ,@('exact', 'A medição leva cerca de 15 segundos e gera um relatório HTML.', 'La medición tarda unos 15 segundos y genera un informe HTML.')
        ,@('exact', 'Sem administrador: algumas etapas podem ficar indisponíveis.', 'Sin administrador, algunas etapas pueden no estar disponibles.')
        ,@('exact', 'Sistema, memória, disco e reinicialização verificados.', 'Sistema, memoria, disco y reinicio verificados.')
        ,@('exact', '[Q] Mover para QUARENTENA (reversível, recomendado)', '[C] Mover a CUARENTENA (reversible, recomendado)')
        ,@('exact', 'Digite APAGAR para confirmar a exclusão definitiva', 'Escribe BORRAR para confirmar la eliminación definitiva')
        ,@('exact', 'Nenhuma reinicialização pendente foi detectada.', 'No se detectó ningún reinicio pendiente.')
        ,@('exact', 'Limpeza analisada e ações confirmadas por você.', 'Limpieza analizada y acciones confirmadas por ti.')
        ,@('exact', 'Adaptadores, gateway, DNS e HTTPS verificados.', 'Adaptadores, puerta de enlace, DNS y HTTPS verificados.')
        ,@('exact', 'Defender, firewall e proteções verificados.', 'Defender, firewall y protecciones verificados.')
        ,@('exact', 'Diagnóstico executado e relatório gerado.', 'Diagnóstico ejecutado e informe generado.')
        ,@('exact', 'Executar o reparo de integridade agora?', '¿Ejecutar la reparación de integridad ahora?')
        ,@('exact', 'Executar o diagnóstico completo agora?', '¿Ejecutar el diagnóstico completo ahora?')
        ,@('exact', 'Ponto de restauração pulado por você.', 'Punto de restauración omitido por ti.')
        ,@('exact', 'Criar um ponto de restauração agora?', '¿Crear un punto de restauración ahora?')
        ,@('exact', 'Reinicialização pendente detectada.', 'Reinicio pendiente detectado.')
        ,@('exact', 'DISM/SFC executados pelo reparador.', 'DISM/SFC ejecutados por el reparador.')
        ,@('exact', 'Rede e segurança puladas por você.', 'Red y seguridad omitidas por ti.')
        ,@('exact', 'Ponto criado antes da manutenção.', 'Punto creado antes del mantenimiento.')
        ,@('exact', 'Manutenção guiada — Central do Pc', 'Mantenimiento guiado — Central do Pc')
        ,@('exact', 'Verificar rede e segurança agora?', '¿Verificar red y seguridad ahora?')
        ,@('exact', 'Sem permissão de administrador.', 'Sin permiso de administrador.')
        ,@('exact', 'Etapa 6 — Reparo de integridade', 'Etapa 6 — Reparación de integridad')
        ,@('exact', 'Etapa 1 — Ponto de restauração', 'Etapa 1 — Punto de restauración')
        ,@('exact', 'Etapa 3 — Diagnóstico completo', 'Etapa 3 — Diagnóstico completo')
        ,@('exact', 'Abrir a limpeza segura agora?', '¿Abrir la limpieza segura ahora?')
        ,@('exact', 'Começar a manutenção guiada?', '¿Empezar el mantenimiento guiado?')
        ,@('exact', 'Manutenção guiada cancelada.', 'Mantenimiento guiado cancelado.')
        ,@('exact', 'Etapa 2 — Verificação rápida', 'Etapa 2 — Comprobación rápida')
        ,@('exact', 'Diagnóstico pulado por você.', 'Diagnóstico omitido por ti.')
        ,@('exact', 'Resumo da manutenção guiada', 'Resumen del mantenimiento guiado')
        ,@('exact', 'Etapa 5 — Rede e segurança', 'Etapa 5 — Red y seguridad')
        ,@('exact', 'Etapa 4 — Limpeza segura', 'Etapa 4 — Limpieza segura')
        ,@('exact', 'Limpeza pulada por você.', 'Limpieza omitida por ti.')
        ,@('exact', 'Espaço livre no sistema', 'Espacio libre en el sistema')
        ,@('exact', 'Reparo pulado por você.', 'Reparación omitida por ti.')
        ,@('exact', 'Reparo de integridade', 'Reparación de integridad')
        ,@('exact', 'Pulada pelo usuário.', 'Omitida por el usuario.')
        ,@('exact', 'Diagnóstico completo', 'Diagnóstico completo')
        ,@('exact', 'Verificação rápida', 'Comprobación rápida')
        ,@('exact', '[N] Não fazer nada', '[N] No hacer nada')
        ,@('exact', 'MANUTENÇÃO GUIADA', 'MANTENIMIENTO GUIADO')
        ,@('exact', 'Rede e segurança', 'Red y seguridad')
        ,@('exact', 'Logo DevFeraBoy', 'Logotipo de DevFeraBoy')
        ,@('exact', 'Rede e Internet', 'Red e Internet')
        ,@('exact', 'Limpeza segura', 'Limpieza segura')
        ,@('exact', 'GB livres de', 'GB libres de')
        ,@('exact', 'Resumo final', 'Resumen final')
        ,@('exact', 'Computador', 'Equipo')
        ,@('exact', 'Versão 1.1.1', 'Versión 1.1.1')
        ,@('exact', 'Ligado há', 'Tiempo encendido')
        ,@('exact', 'Concluída', 'Completada')
        ,@('exact', 'Gerado em', 'Generado el')
        ,@('exact', 'Segurança', 'Seguridad')
        ,@('exact', 'Escolha:', 'Elige:')
        ,@('exact', 'Sistema', 'Sistema')
        ,@('exact', 'Detalhe', 'Detalle')
        ,@('exact', 'Status', 'Estado')
        ,@('exact', 'Pulada', 'Omitida')
        ,@('exact', 'Falhou', 'Falló')
        ,@('exact', 'APAGAR', 'BORRAR')
        ,@('exact', '[S/N]', '[S/N]')
        ,@('exact', 'Aviso', 'Aviso')
        ,@('exact', 'Etapa', 'Etapa')
    )
    fr = @(
        ,@('exact', 'A permissão de administrador foi cancelada ou não pôde ser solicitada.', 'L''autorisation d''administrateur a été annulée ou n''a pas pu être demandée.')
        ,@('exact', 'ENTER para sair', 'Appuyez sur ENTRÉE pour quitter')
        ,@('exact', 'Nenhum ponto novo foi criado porque já existe um ponto recente. Seguindo com o ponto existente.', 'Aucun nouveau point n’’a été créé car un point récent existe déjà. Poursuite avec le point existant.')
        ,@('exact', 'existente recente', 'existant récent')
        ,@('regex', 'AVISO: Um novo ponto de restauração do sistema não pode ser criado porque um já foi criado nos últimos (\d+) minutos\.', 'AVERTISSEMENT : un nouveau point de restauration système ne peut pas être créé car un point a déjà été créé au cours des $1 dernières minutes.')
        ,@('regex', 'Espaço livre no disco do sistema: (.+) GB antes • (.+) GB depois\.', 'Espace libre sur le disque système : $1 Go avant • $2 Go après.')
        ,@('regex', 'Não foi possível criar o ponto de restauração: (.+)', 'Impossible de créer le point de restauration : $1')
        ,@('regex', 'Arquivo da etapa não encontrado: (.+)', 'Fichier de l’’étape introuvable : $1')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4})', 'Généré le $1/$2/$3')
        ,@('regex', 'Arquivo não encontrado: (.+)', 'Fichier introuvable : $1')
        ,@('regex', 'Resumo salvo em: (.+)', 'Résumé enregistré dans : $1')
        ,@('regex', 'Log salvo em: (.+)', 'Journal enregistré dans : $1')
        ,@('regex', '(.+) falhou: (.+)', '$1 a échoué : $2')
        ,@('regex', '(.+) concluída\.', '$1 terminée.')
        ,@('exact', 'DISM e SFC podem demorar bastante. Faça isso se houver erros do Windows ou atualizações falhando.', 'DISM et SFC peuvent prendre beaucoup de temps. Faites-le si Windows a des erreurs ou si les mises à jour échouent.')
        ,@('exact', 'Ordem: restauração, verificação rápida, diagnóstico, limpeza, rede/segurança e reparo opcional.', 'Ordre : restauration, vérification rapide, diagnostic, nettoyage, réseau/sécurité et réparation facultative.')
        ,@('exact', 'Vou conduzir a manutenção em etapas. Nada importante será feito sem a sua confirmação.', 'Je guiderai la maintenance étape par étape. Rien d’’important ne sera fait sans votre confirmation.')
        ,@('exact', 'Há uma reinicialização pendente. Reiniciar antes do reparo é recomendado.', 'Un redémarrage est en attente. Il est recommandé de redémarrer avant la réparation.')
        ,@('exact', 'A limpeza primeiro analisa. Leia cada confirmação antes de responder.', 'Le nettoyage analyse d’’abord. Lisez chaque confirmation avant de répondre.')
        ,@('exact', '[A] Apagar definitivamente (digite A e depois APAGAR para confirmar)', '[E] Effacer définitivement (saisissez E puis EFFACER pour confirmer)')
        ,@('exact', 'Ponto de restauração pulado: é preciso executar como administrador.', 'Point de restauration ignoré : vous devez exécuter en tant qu’’administrateur.')
        ,@('exact', 'Relatórios e logs detalhados das etapas ficam na pasta Documentos\DevFeraBoy\Central-do-Pc.', 'Les rapports et journaux détaillés des étapes sont dans le dossier Documents\DevFeraBoy\Central-do-Pc.')
        ,@('exact', 'A medição leva cerca de 15 segundos e gera um relatório HTML.', 'La mesure prend environ 15 secondes et génère un rapport HTML.')
        ,@('exact', 'Sem administrador: algumas etapas podem ficar indisponíveis.', 'Sans droits administrateur, certaines étapes peuvent être indisponibles.')
        ,@('exact', 'Sistema, memória, disco e reinicialização verificados.', 'Système, mémoire, disque et redémarrage vérifiés.')
        ,@('exact', '[Q] Mover para QUARENTENA (reversível, recomendado)', '[Q] Déplacer en QUARANTAINE (réversible, recommandé)')
        ,@('exact', 'Digite APAGAR para confirmar a exclusão definitiva', 'Saisissez EFFACER pour confirmer la suppression définitive')
        ,@('exact', 'Nenhuma reinicialização pendente foi detectada.', 'Aucun redémarrage en attente n’’a été détecté.')
        ,@('exact', 'Limpeza analisada e ações confirmadas por você.', 'Nettoyage analysé et actions confirmées par vous.')
        ,@('exact', 'Adaptadores, gateway, DNS e HTTPS verificados.', 'Adaptateurs, passerelle, DNS et HTTPS vérifiés.')
        ,@('exact', 'Defender, firewall e proteções verificados.', 'Defender, pare-feu et protections vérifiés.')
        ,@('exact', 'Diagnóstico executado e relatório gerado.', 'Diagnostic exécuté et rapport généré.')
        ,@('exact', 'Executar o reparo de integridade agora?', 'Exécuter la réparation d’’intégrité maintenant ?')
        ,@('exact', 'Executar o diagnóstico completo agora?', 'Exécuter le diagnostic complet maintenant ?')
        ,@('exact', 'Ponto de restauração pulado por você.', 'Point de restauration ignoré par vous.')
        ,@('exact', 'Criar um ponto de restauração agora?', 'Créer un point de restauration maintenant ?')
        ,@('exact', 'Reinicialização pendente detectada.', 'Redémarrage en attente détecté.')
        ,@('exact', 'DISM/SFC executados pelo reparador.', 'DISM/SFC exécutés par l’’outil de réparation.')
        ,@('exact', 'Rede e segurança puladas por você.', 'Réseau et sécurité ignorés par vous.')
        ,@('exact', 'Ponto criado antes da manutenção.', 'Point créé avant la maintenance.')
        ,@('exact', 'Manutenção guiada — Central do Pc', 'Maintenance guidée — Central do Pc')
        ,@('exact', 'Verificar rede e segurança agora?', 'Vérifier le réseau et la sécurité maintenant ?')
        ,@('exact', 'Sem permissão de administrador.', 'Sans autorisation administrateur.')
        ,@('exact', 'Etapa 6 — Reparo de integridade', 'Étape 6 — Réparation d’’intégrité')
        ,@('exact', 'Etapa 1 — Ponto de restauração', 'Étape 1 — Point de restauration')
        ,@('exact', 'Etapa 3 — Diagnóstico completo', 'Étape 3 — Diagnostic complet')
        ,@('exact', 'Abrir a limpeza segura agora?', 'Ouvrir le nettoyage sûr maintenant ?')
        ,@('exact', 'Começar a manutenção guiada?', 'Commencer la maintenance guidée ?')
        ,@('exact', 'Manutenção guiada cancelada.', 'Maintenance guidée annulée.')
        ,@('exact', 'Etapa 2 — Verificação rápida', 'Étape 2 — Vérification rapide')
        ,@('exact', 'Diagnóstico pulado por você.', 'Diagnostic ignoré par vous.')
        ,@('exact', 'Resumo da manutenção guiada', 'Résumé de la maintenance guidée')
        ,@('exact', 'Etapa 5 — Rede e segurança', 'Étape 5 — Réseau et sécurité')
        ,@('exact', 'Etapa 4 — Limpeza segura', 'Étape 4 — Nettoyage sûr')
        ,@('exact', 'Limpeza pulada por você.', 'Nettoyage ignoré par vous.')
        ,@('exact', 'Espaço livre no sistema', 'Espace libre sur le disque système')
        ,@('exact', 'Reparo pulado por você.', 'Réparation ignorée par vous.')
        ,@('exact', 'Reparo de integridade', 'Réparation d’’intégrité')
        ,@('exact', 'Pulada pelo usuário.', 'Ignorée par l’’utilisateur.')
        ,@('exact', 'Diagnóstico completo', 'Diagnostic complet')
        ,@('exact', 'Verificação rápida', 'Vérification rapide')
        ,@('exact', '[N] Não fazer nada', '[N] Ne rien faire')
        ,@('exact', 'MANUTENÇÃO GUIADA', 'MAINTENANCE GUIDÉE')
        ,@('exact', 'Rede e segurança', 'Réseau et sécurité')
        ,@('exact', 'Logo DevFeraBoy', 'Logo DevFeraBoy')
        ,@('exact', 'Rede e Internet', 'Réseau et Internet')
        ,@('exact', 'Limpeza segura', 'Nettoyage sûr')
        ,@('exact', 'GB livres de', 'Go libres sur')
        ,@('exact', 'Resumo final', 'Résumé final')
        ,@('exact', 'Computador', 'Ordinateur')
        ,@('exact', 'Versão 1.1.1', 'Version 1.1.1')
        ,@('exact', 'Ligado há', 'Temps de fonctionnement')
        ,@('exact', 'Concluída', 'Terminée')
        ,@('exact', 'Gerado em', 'Généré le')
        ,@('exact', 'Segurança', 'Sécurité')
        ,@('exact', 'Escolha:', 'Choisissez :')
        ,@('exact', 'Sistema', 'Système')
        ,@('exact', 'Detalhe', 'Détail')
        ,@('exact', 'Status', 'Statut')
        ,@('exact', 'Pulada', 'Ignorée')
        ,@('exact', 'Falhou', 'Échoué')
        ,@('exact', 'APAGAR', 'EFFACER')
        ,@('exact', '[S/N]', '[O/N]')
        ,@('exact', 'Aviso', 'Avertissement')
        ,@('exact', 'Etapa', 'Étape')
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
$ProgressPreference = 'SilentlyContinue'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$script:Stamp = Get-Date -Format 'yyyyMMdd-HHmm'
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
$script:Etapas = New-Object System.Collections.ArrayList
$script:LogPath = Join-Path $script:PastaSaida "Central-do-Pc-Manutencao-Guiada-$script:Stamp.log"
$script:ResumoPath = Join-Path $script:PastaSaida "Central-do-Pc-Manutencao-Guiada-$script:Stamp.html"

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
function Info($t) { Write-Host "    $t" -ForegroundColor Gray }
function Bom($t) { Write-Host "    ✔ $t" -ForegroundColor White }
function Aviso($t) { Write-Host "    ▲ $t" -ForegroundColor Red }
function Falha($t) { Write-Host "    ✖ $t" -ForegroundColor Red }
function Linha($k, $v, $cor = 'White') {
    Write-Host ("    {0,-28}" -f $k) -NoNewline -ForegroundColor DarkGray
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
function Add-Etapa($nome, $status, $detalhe) {
    [void]$script:Etapas.Add([pscustomobject]@{ Nome = $nome; Status = $status; Detalhe = $detalhe })
}
function Get-RaizCentral {
    if ($env:CENTRAL_PC_ROOT -and (Test-Path -LiteralPath $env:CENTRAL_PC_ROOT)) { return $env:CENTRAL_PC_ROOT }
    if ($PSScriptRoot) { return (Split-Path -Parent $PSScriptRoot) }
    return $null
}
function Achar-Script($relativo) {
    $raiz = Get-RaizCentral
    if ($raiz) {
        $caminho = Join-Path $raiz $relativo
        if (Test-Path -LiteralPath $caminho) { return $caminho }
    }
    if ($PSScriptRoot) {
        $caminho = Join-Path $PSScriptRoot $relativo
        if (Test-Path -LiteralPath $caminho) { return $caminho }
    }
    return $null
}
function Get-EspacoLivreGB {
    try {
        $letra = $env:SystemDrive.TrimEnd(':')
        return [math]::Round((Get-PSDrive -Name $letra).Free / 1GB, 2)
    } catch { return $null }
}
function Test-ReinicializacaoPendente {
    return [bool](
        (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
        (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or
        (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\PostRebootReporting')
    )
}
function Mostrar-Cabecalho {
    Write-Host ""
    Write-Host "  ╔══════════════════════════════════════════════════╗" -ForegroundColor Red
    Write-Host "  ║                  Central do Pc                   ║" -ForegroundColor White
    Write-Host "  ║               DevFeraBoy < / >                   ║" -ForegroundColor Red
    Write-Host "  ║               MANUTENÇÃO GUIADA                  ║" -ForegroundColor White
    Write-Host "  ╚══════════════════════════════════════════════════╝" -ForegroundColor Red
    if (-not $script:IsAdmin) {
        Aviso "Sem administrador: algumas etapas podem ficar indisponíveis."
    }
}
function Criar-PontoRestauracao {
    if (-not $script:IsAdmin) {
        Aviso "Ponto de restauração pulado: é preciso executar como administrador."
        Add-Etapa "Ponto de restauração" "Pulada" "Sem permissão de administrador."
        return
    }
    try {
        Enable-ComputerRestore -Drive $env:SystemDrive -ErrorAction SilentlyContinue
        $antes = Get-ComputerRestorePoint -ErrorAction SilentlyContinue | Sort-Object SequenceNumber -Descending | Select-Object -First 1
        Checkpoint-Computer -Description 'Central do Pc - Manutenção guiada' -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop -WarningAction SilentlyContinue
        $depois = Get-ComputerRestorePoint -ErrorAction SilentlyContinue | Sort-Object SequenceNumber -Descending | Select-Object -First 1
        if ($depois -and (-not $antes -or $depois.SequenceNumber -gt $antes.SequenceNumber)) {
            Bom "Ponto de restauração criado."
            Add-Etapa "Ponto de restauração" "Concluída" "Ponto criado antes da manutenção."
        } else {
            Aviso "Nenhum ponto novo foi criado porque já existe um ponto recente. Seguindo com o ponto existente."
            Add-Etapa "Ponto de restauração" "Aviso" "Nenhum ponto novo foi criado porque já existe um ponto recente. Seguindo com o ponto existente."
        }
    } catch {
        Aviso "Não foi possível criar o ponto de restauração: $($_.Exception.Message)"
        Add-Etapa "Ponto de restauração" "Aviso" $_.Exception.Message
    }
}
function Verificacao-Rapida {
    Titulo "Verificação rápida"
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
    if ($os) {
        Linha "Sistema" "$($os.Caption) (build $($os.BuildNumber))"
        $uptime = (Get-Date) - $os.LastBootUpTime
        Linha "Ligado há" ("{0}d {1}h {2}min" -f $uptime.Days, $uptime.Hours, $uptime.Minutes)
        $ramTotal = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
        $ramLivre = [math]::Round($os.FreePhysicalMemory / 1MB, 1)
        Linha "Memória RAM" "$ramLivre GB livres de $ramTotal GB"
    }
    if ($cs) { Linha "Computador" "$($cs.Manufacturer) $($cs.Model)" }
    $livre = Get-EspacoLivreGB
    if ($null -ne $livre) { Linha "Espaço livre no sistema" "$livre GB" }
    if (Test-ReinicializacaoPendente) {
        Aviso "Há uma reinicialização pendente. Reiniciar antes do reparo é recomendado."
        Add-Etapa "Verificação rápida" "Aviso" "Reinicialização pendente detectada."
    } else {
        Bom "Nenhuma reinicialização pendente foi detectada."
        Add-Etapa "Verificação rápida" "Concluída" "Sistema, memória, disco e reinicialização verificados."
    }
}
function Executar-EtapaScript($nome, $relativo, $argumentos, $detalheOk) {
    $scriptPath = Achar-Script $relativo
    if (-not $scriptPath) {
        Aviso "Arquivo da etapa não encontrado: $relativo"
        Add-Etapa $nome "Pulada" "Arquivo não encontrado: $relativo"
        return
    }
    try {
        & $scriptPath @argumentos
        Bom "$nome concluída."
        Add-Etapa $nome "Concluída" $detalheOk
    } catch {
        Falha "$nome falhou: $($_.Exception.Message)"
        Add-Etapa $nome "Falhou" $_.Exception.Message
    }
}
function Salvar-Resumo($livreAntes, $livreDepois) {
    $logo = Get-LogoDataUri
    $logoHtml = if ($logo) { "<img class='logo' src='$logo' alt='Logo DevFeraBoy'>" } else { '' }
    $linhas = foreach ($etapa in $script:Etapas) {
        "<tr><td>$(HE $etapa.Nome)</td><td>$(HE $etapa.Status)</td><td>$(HE $etapa.Detalhe)</td></tr>"
    }
    $data = Get-Date -Format 'dd/MM/yyyy HH:mm'
    $html = @"
<!doctype html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Manutenção guiada — Central do Pc</title>
<style>
body{margin:0;background:#050505;color:#fff;font-family:'Segoe UI',system-ui,sans-serif}
main{width:min(920px,calc(100% - 32px));margin:0 auto;padding:42px 0}
.brand{display:flex;align-items:center;gap:16px;margin-bottom:30px}.logo{width:76px;height:76px;border-radius:50%;border:2px solid #e10600;object-fit:cover}
.brand h1{margin:0;font-size:30px}.brand p{margin:3px 0 0;color:#ff2b21;font-weight:800;letter-spacing:.14em;text-transform:uppercase}
.card{border:1px solid #2b2b2b;border-radius:18px;background:#101010;padding:24px;margin:16px 0}
table{width:100%;border-collapse:collapse}th,td{padding:12px;border-bottom:1px solid #2b2b2b;text-align:left;vertical-align:top}th{color:#ff2b21}
.muted{color:#c9c9c9}
</style>
</head>
<body>
<main>
  <div class="brand">$logoHtml<div><h1>Central do Pc</h1><p>DevFeraBoy &lt; / &gt;</p></div></div>
  <section class="card">
    <h2>Resumo da manutenção guiada</h2>
    <p class="muted">Gerado em $data</p>
    <p>Espaço livre no disco do sistema: $livreAntes GB antes • $livreDepois GB depois.</p>
  </section>
  <section class="card">
    <table>
      <thead><tr><th>Etapa</th><th>Status</th><th>Detalhe</th></tr></thead>
      <tbody>$($linhas -join "`n")</tbody>
    </table>
  </section>
  <p class="muted">Relatórios e logs detalhados das etapas ficam na pasta Documentos\DevFeraBoy\Central-do-Pc.</p>
</main>
</body>
</html>
"@
    if (Get-Command ConvertTo-CentralText -ErrorAction SilentlyContinue) {
        $html = ConvertTo-CentralText $html
        if ($script:CentralCulture) { $html = $html.Replace('lang="pt-BR"', ('lang="{0}"' -f $script:CentralCulture)) }
    }
    [IO.File]::WriteAllText($script:ResumoPath, $html, (New-Object System.Text.UTF8Encoding($true)))
}

try { Start-Transcript -LiteralPath $script:LogPath -Force | Out-Null } catch {}
try {
    Mostrar-Cabecalho
    Info "Vou conduzir a manutenção em etapas. Nada importante será feito sem a sua confirmação."
    Info "Ordem: restauração, verificação rápida, diagnóstico, limpeza, rede/segurança e reparo opcional."
    if (-not (Perguntar "Começar a manutenção guiada?")) {
        Aviso "Manutenção guiada cancelada."
        return
    }

    $livreAntes = Get-EspacoLivreGB

    Titulo "Etapa 1 — Ponto de restauração"
    if (Perguntar "Criar um ponto de restauração agora?") {
        Criar-PontoRestauracao
    } else {
        Info "Ponto de restauração pulado por você."
        Add-Etapa "Ponto de restauração" "Pulada" "Pulada pelo usuário."
    }

    Titulo "Etapa 2 — Verificação rápida"
    Verificacao-Rapida

    Titulo "Etapa 3 — Diagnóstico completo"
    Info "A medição leva cerca de 15 segundos e gera um relatório HTML."
    if (Perguntar "Executar o diagnóstico completo agora?") {
        Executar-EtapaScript "Diagnóstico completo" 'diagnostico\Diagnostico-PC.ps1' @{ Duracao = 15; Idioma = $script:CentralLang } "Diagnóstico executado e relatório gerado."
    } else {
        Info "Diagnóstico pulado por você."
        Add-Etapa "Diagnóstico completo" "Pulada" "Pulada pelo usuário."
    }

    Titulo "Etapa 4 — Limpeza segura"
    Info "A limpeza primeiro analisa. Leia cada confirmação antes de responder."
    if (Perguntar "Abrir a limpeza segura agora?") {
        Executar-EtapaScript "Limpeza segura" 'limpeza\Limpeza-PC.ps1' @{ Idioma = $script:CentralLang } "Limpeza analisada e ações confirmadas por você."
    } else {
        Info "Limpeza pulada por você."
        Add-Etapa "Limpeza segura" "Pulada" "Pulada pelo usuário."
    }

    Titulo "Etapa 5 — Rede e segurança"
    if (Perguntar "Verificar rede e segurança agora?") {
        Executar-EtapaScript "Rede e Internet" 'ferramentas\Ferramentas-PC.ps1' @{ Modo = 'Rede'; SomenteAnalise = $true; Idioma = $script:CentralLang } "Adaptadores, gateway, DNS e HTTPS verificados."
        Executar-EtapaScript "Segurança" 'ferramentas\Ferramentas-PC.ps1' @{ Modo = 'Seguranca'; SomenteAnalise = $true; Idioma = $script:CentralLang } "Defender, firewall e proteções verificados."
    } else {
        Info "Rede e segurança puladas por você."
        Add-Etapa "Rede e segurança" "Pulada" "Pulada pelo usuário."
    }

    Titulo "Etapa 6 — Reparo de integridade"
    Aviso "DISM e SFC podem demorar bastante. Faça isso se houver erros do Windows ou atualizações falhando."
    if (Perguntar "Executar o reparo de integridade agora?") {
        Executar-EtapaScript "Reparo de integridade" 'reparo-do-pc\Reparador-Windows.ps1' @{ Modo = 'Integridade'; Idioma = $script:CentralLang } "DISM/SFC executados pelo reparador."
    } else {
        Info "Reparo pulado por você."
        Add-Etapa "Reparo de integridade" "Pulada" "Pulada pelo usuário."
    }

    $livreDepois = Get-EspacoLivreGB
    Salvar-Resumo $livreAntes $livreDepois

    Titulo "Resumo final"
    foreach ($etapa in $script:Etapas) {
        Write-Host ("    {0,-28} {1}" -f $etapa.Nome, $etapa.Status)
    }
    Bom "Resumo salvo em: $script:ResumoPath"
    Bom "Log salvo em: $script:LogPath"
} finally {
    try { Stop-Transcript | Out-Null } catch {}
}
