<#
.SYNOPSIS
    Limpeza segura do PC: temporários, caches, pastas vazias e arquivos duplicados.
.DESCRIPTION
    1) ANALISA tudo sem apagar nada e gera um relatório HTML.
    2) Só depois pergunta, categoria por categoria, o que você quer limpar.
    Duplicados vão por padrão para uma pasta de QUARENTENA (reversível).
.PARAMETER Pastas
    Pastas a verificar para duplicados e pastas vazias. Se omitido, o script sugere
    suas pastas pessoais e os discos de dados (diferentes do disco do Windows).
.PARAMETER TamanhoMinimoKB
    Ignora arquivos menores que isso na busca por duplicados (padrão 100 KB).
.PARAMETER IncluirProgramas
    Inclui .dll/.exe/.sys etc. na busca de duplicados (NÃO recomendado).
.PARAMETER SoSimular
    Apenas analisa e gera o relatório; nunca apaga nem move nada.
#>
[CmdletBinding()]
param(
    [string[]]$Pastas,
    [int]$TamanhoMinimoKB = 100,
    [switch]$IncluirProgramas,
    [switch]$SoSimular,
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
        ,@('regex', 'Duplicados: (\d+) cópias extras \((.+)\)\. Em cada grupo eu MANTENHO o arquivo mais antigo\.', 'Duplicates: $1 extra copies ($2). In each group, I KEEP the oldest file.')
        ,@('regex', '(\d+) grupos de duplicados • (\d+) cópias extras • (.+?) recuperáveis', '$1 duplicate groups • $2 extra copies • $3 recoverable')
        ,@('regex', '✔ (\d+) arquivo\(s\) apagado\(s\) \((.+?)\); (\d+) falha\(s\)\.', '✔ $1 file(s) deleted ($2); $3 failure(s).')
        ,@('regex', '✔ (\d+) arquivo\(s\) movido\(s\) \((.+?)\); (\d+) falha\(s\)\.', '✔ $1 file(s) moved ($2); $3 failure(s).')
        ,@('regex', '✔ (.+?) liberados \((\d+) arquivos em uso foram ignorados\)', '✔ $1 freed ($2 files in use were skipped)')
        ,@('regex', '(\d+) pastas / (\d+) arquivos analisados\.\.\.', '$1 folders / $2 files analyzed...')
        ,@('regex', '(\d+) pastas e (\d+) arquivos analisados\.', '$1 folders and $2 files analyzed.')
        ,@('regex', '✔ Concluído\. Espaço liberado agora: (.+)', '✔ Done. Space freed now: $1')
        ,@('regex', 'Remover (\d+) pasta\(s\) vazia\(s\)\?', 'Remove $1 empty folder(s)?')
        ,@('regex', 'comparando grupo (\d+) de (\d+)\.\.\.', 'comparing group $1 of $2...')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4})', 'Generated on $2/$1/$3')
        ,@('regex', '✔ (\d+) pasta\(s\) removida\(s\)', '✔ $1 folder(s) removed')
        ,@('regex', 'Esvaziar a Lixeira \((.+)\)\?', 'Empty the Recycle Bin ($1)?')
        ,@('regex', '✔ Lista de duplicados: (.+)', '✔ Duplicate list: $1')
        ,@('regex', 'Apagar ''(.+)'' \((.+)\)\?', 'Delete ''$1'' ($2)?')
        ,@('regex', 'Lista completa em: (.+)', 'Full list at: $1')
        ,@('regex', '\((\d+) cópias extras\)', '($1 extra copies)')
        ,@('regex', '(\d+) cópias idênticas', '$1 identical copies')
        ,@('regex', '✔ Log das ações: (.+)', '✔ Action log: $1')
        ,@('regex', '\.\.\. e mais (\d+)', '... and $1 more')
        ,@('regex', '• (\d+) cópias(?=<)', '• $1 copies')
        ,@('regex', '\((\d+) arquivos\)', '($1 files)')
        ,@('regex', '✔ Relatório: (.+)', '✔ Report: $1')
        ,@('exact', 'Pastas a verificar para duplicados e pastas vazias. Se omitido, o script sugere suas pastas pessoais e os discos de dados (diferentes do disco do Windows).', 'Folders to check for duplicates and empty folders. If omitted, the script suggests your personal folders and data drives (other than the Windows drive).')
        ,@('exact', 'Chrome, Edge, Brave, Vivaldi, Opera, Firefox e LibreWolf. Não apaga senhas, cookies nem histórico.', 'Chrome, Edge, Brave, Vivaldi, Opera, Firefox, and LibreWolf. Does not delete passwords, cookies, or history.')
        ,@('exact', 'O espaço só é liberado quando você apagar a pasta _Duplicados_Quarentena (na raiz de cada disco).', 'Space is only freed when you delete the _Duplicados_Quarentena folder (at the root of each drive).')
        ,@('exact', 'O Windows e os jogos recriam sozinhos; o primeiro carregamento pode ser um pouco mais lento.', 'Windows and games recreate it automatically; the first load may be a little slower.')
        ,@('exact', 'Varrendo pastas (pastas vazias, duplicados, maiores arquivos). Pode levar alguns minutos...', 'Scanning folders (empty folders, duplicates, largest files). This may take a few minutes...')
        ,@('exact', 'O Explorador de Arquivos recria automaticamente; alguns ícones podem demorar a reaparecer.', 'File Explorer recreates it automatically; some icons may take a while to reappear.')
        ,@('exact', 'Gerado por Limpeza-PC.ps1 • áreas do Windows, Program Files, AppData e .git são ignoradas', 'Generated by Limpeza-PC.ps1 • Windows, Program Files, AppData, and .git areas are ignored')
        ,@('exact', 'Só servem para diagnosticar tela azul. Se está investigando algum travamento, mantenha.', 'They are only useful for diagnosing blue screens. Keep them if you are investigating a crash.')
        ,@('exact', 'Sem administrador: temporários do Windows, relatórios de erro e dumps serão ignorados.', 'Without administrator rights: Windows temporary files, error reports, and dumps will be skipped.')
        ,@('exact', 'Dica: abra o CSV/relatório e confira antes. Evite mexer em pastas de jogos/programas.', 'Tip: open the CSV/report and check first. Avoid changing game/program folders.')
        ,@('exact', 'Limpeza segura do PC: temporários, caches, pastas vazias e arquivos duplicados.', 'Safe PC cleanup: temporary files, caches, empty folders, and duplicate files.')
        ,@('exact', 'Cópias locais usadas para compartilhar atualizações; itens com mais de 7 dias.', 'Local copies used to share updates; items older than 7 days.')
        ,@('exact', 'Análise concluída. Nada foi apagado ainda; volte ao terminal para confirmar.', 'Analysis complete. Nothing has been deleted yet; return to the terminal to confirm.')
        ,@('exact', 'Há navegadores abertos: feche-os antes de limpar o cache para liberar tudo.', 'Browsers are open: close them before cleaning the cache to free everything.')
        ,@('exact', 'Ignora arquivos menores que isso na busca por duplicados (padrão 100 KB).', 'Ignores files smaller than this when searching for duplicates (default 100 KB).')
        ,@('exact', 'Para desfazer, mova os arquivos de volta (origem e destino estão no log).', 'To undo, move the files back (source and destination are in the log).')
        ,@('exact', '2) Só depois pergunta, categoria por categoria, o que você quer limpar.', '2) Only then does it ask, category by category, what you want to clean.')
        ,@('exact', 'Pastas que vou verificar (duplicados, pastas vazias, maiores arquivos)', 'Folders I will check (duplicates, empty folders, largest files)')
        ,@('exact', 'Procurando arquivos duplicados (conteúdo idêntico, comparado por hash)', 'Searching for duplicate files (identical content, compared by hash)')
        ,@('exact', 'Duplicados vão por padrão para uma pasta de QUARENTENA (reversível).', 'Duplicates go to a QUARANTINE folder by default (reversible).')
        ,@('exact', 'Inclui .dll/.exe/.sys etc. na busca de duplicados (NÃO recomendado).', 'Includes .dll/.exe/.sys, etc. in the duplicate search (NOT recommended).')
        ,@('exact', '[A] Apagar definitivamente (digite A e depois APAGAR para confirmar)', '[D] Delete permanently (type D and then DELETE to confirm)')
        ,@('exact', 'ENTER para usar essas pastas, ou digite outras separadas por ;', 'Press ENTER to use these folders, or type others separated by ;')
        ,@('exact', 'Hora de limpar. Revise o relatório que abriu e responda abaixo', 'Time to clean. Review the report that opened and answer below')
        ,@('exact', 'Apenas analisa e gera o relatório; nunca apaga nem move nada.', 'Only analyzes and generates the report; never deletes or moves anything.')
        ,@('exact', 'Histórico de relatórios de travamento já enviados ou na fila.', 'History of crash reports already sent or queued.')
        ,@('exact', 'Primeiro eu só ANALISO. Nada é apagado sem a sua confirmação.', 'First, I only ANALYZE. Nothing is deleted without your confirmation.')
        ,@('exact', '1) ANALISA tudo sem apagar nada e gera um relatório HTML.', '1) ANALYZES everything without deleting anything and generates an HTML report.')
        ,@('exact', 'Arquivos duplicados (maiores desperdícios primeiro)', 'Duplicate files (largest waste first)')
        ,@('exact', '[Q] Mover para QUARENTENA (reversível, recomendado)', '[Q] Move to QUARANTINE (reversible, recommended)')
        ,@('exact', 'Digite APAGAR para confirmar a exclusão definitiva', 'Type DELETE to confirm permanent deletion')
        ,@('exact', 'Nenhum duplicado encontrado nas pastas analisadas.', 'No duplicates found in the analyzed folders.')
        ,@('exact', 'Modo simulação: nada será apagado ou movido.', 'Simulation mode: nothing will be deleted or moved.')
        ,@('exact', 'C:\Windows\Temp, itens com mais de 2 dias.', 'C:\Windows\Temp, items older than 2 days.')
        ,@('exact', 'Simulação concluída. Nada foi alterado.', 'Simulation complete. Nothing was changed.')
        ,@('exact', 'Arquivos em %TEMP% com mais de 2 dias.', 'Files in %TEMP% older than 2 days.')
        ,@('exact', '(responda N para pular qualquer item)', '(answer N to skip any item)')
        ,@('exact', 'Modo simulação: nada será alterado.', 'Simulation mode: nothing will be changed.')
        ,@('exact', 'Nenhuma pasta válida para analisar.', 'No valid folder to analyze.')
        ,@('exact', 'Analisando temporários e caches', 'Analyzing temporary files and caches')
        ,@('exact', 'Nenhuma pasta vazia encontrada.', 'No empty folder found.')
        ,@('exact', 'Cache de Otimização de Entrega', 'Delivery Optimization cache')
        ,@('exact', 'Cache de shaders (DirectX/GPU)', 'Shader cache (DirectX/GPU)')
        ,@('exact', 'Limpeza do PC — Central do Pc', 'PC Cleanup — Central do Pc')
        ,@('exact', 'Relatórios de erro do Windows', 'Windows error reports')
        ,@('exact', 'Temporários, caches e lixeira', 'Temporary files, caches, and Recycle Bin')
        ,@('exact', 'Cache de miniaturas e ícones', 'Thumbnail and icon cache')
        ,@('exact', 'Maiores arquivos encontrados', 'Largest files found')
        ,@('exact', 'Dumps de memória de falhas', 'Crash memory dumps')
        ,@('exact', 'Temporários do Windows', 'Windows temporary files')
        ,@('exact', 'Temporários do usuário', 'User temporary files')
        ,@('exact', 'Itens já descartados.', 'Items already discarded.')
        ,@('exact', 'Cache de navegadores', 'Browser cache')
        ,@('exact', 'PASTA_VAZIA_REMOVIDA', 'EMPTY_FOLDER_REMOVED')
        ,@('exact', 'Temporários e caches', 'Temporary files and caches')
        ,@('exact', 'requer administrador', 'requires administrator rights')
        ,@('exact', '✔ Lixeira esvaziada', '✔ Recycle Bin emptied')
        ,@('exact', '[N] Não fazer nada', '[N] Do nothing')
        ,@('exact', 'DUPLICADO_APAGADO', 'DUPLICATE_DELETED')
        ,@('exact', 'Resumo da análise', 'Analysis summary')
        ,@('exact', 'TOTAL RECUPERÁVEL', 'TOTAL RECOVERABLE')
        ,@('exact', 'Total recuperável', 'Total recoverable')
        ,@('exact', 'DUPLICADO_MOVIDO', 'DUPLICATE_MOVED')
        ,@('exact', 'Logo DevFeraBoy', 'DevFeraBoy logo')
        ,@('exact', 'LIMPEZA SEGURA', 'SAFE CLEANUP')
        ,@('exact', 'Limpeza do PC', 'PC Cleanup')
        ,@('exact', 'Pastas vazias', 'Empty folders')
        ,@('exact', 'Visão geral', 'Overview')
        ,@('exact', 'Cancelado.', 'Canceled.')
        ,@('exact', 'Duplicados', 'Duplicates')
        ,@('exact', 'Modificado', 'Modified')
        ,@('exact', '✖ remover:', '✖ remove:')
        ,@('exact', 'Versão 1.1.1', 'Version 1.1.1')
        ,@('exact', 'Categoria', 'Category')
        ,@('exact', '✔ manter:', '✔ keep:')
        ,@('exact', 'Escolha:', 'Choose:')
        ,@('exact', 'Arquivo', 'File')
        ,@('exact', 'Destino', 'Destination')
        ,@('exact', 'Lixeira', 'Recycle Bin')
        ,@('exact', 'O que é', 'What it is')
        ,@('exact', 'REMOVER', 'REMOVE')
        ,@('exact', 'Tamanho', 'Size')
        ,@('exact', 'Origem', 'Source')
        ,@('exact', 'APAGAR', 'DELETE')
        ,@('exact', 'MANTER', 'KEEP')
        ,@('exact', '[S/N]', '[Y/N]')
        ,@('exact', 'Acao', 'Action')
    )
    es = @(
        ,@('exact', 'A permissão de administrador foi cancelada ou não pôde ser solicitada.', 'El permiso de administrador fue cancelado o no pudo solicitarse.')
        ,@('exact', 'ENTER para sair', 'Pulsa ENTER para salir')
        ,@('regex', 'Duplicados: (\d+) cópias extras \((.+)\)\. Em cada grupo eu MANTENHO o arquivo mais antigo\.', 'Duplicados: $1 copias adicionales ($2). En cada grupo CONSERVO el archivo más antiguo.')
        ,@('regex', '(\d+) grupos de duplicados • (\d+) cópias extras • (.+?) recuperáveis', '$1 grupos de duplicados • $2 copias adicionales • $3 recuperables')
        ,@('regex', '✔ (\d+) arquivo\(s\) apagado\(s\) \((.+?)\); (\d+) falha\(s\)\.', '✔ $1 archivo(s) eliminado(s) ($2); $3 error(es).')
        ,@('regex', '✔ (\d+) arquivo\(s\) movido\(s\) \((.+?)\); (\d+) falha\(s\)\.', '✔ $1 archivo(s) movido(s) ($2); $3 error(es).')
        ,@('regex', '✔ (.+?) liberados \((\d+) arquivos em uso foram ignorados\)', '✔ $1 liberados ($2 archivos en uso fueron omitidos)')
        ,@('regex', '(\d+) pastas / (\d+) arquivos analisados\.\.\.', '$1 carpetas / $2 archivos analizados...')
        ,@('regex', '(\d+) pastas e (\d+) arquivos analisados\.', '$1 carpetas y $2 archivos analizados.')
        ,@('regex', '✔ Concluído\. Espaço liberado agora: (.+)', '✔ Completado. Espacio liberado ahora: $1')
        ,@('regex', 'Remover (\d+) pasta\(s\) vazia\(s\)\?', '¿Eliminar $1 carpeta(s) vacía(s)?')
        ,@('regex', 'comparando grupo (\d+) de (\d+)\.\.\.', 'comparando el grupo $1 de $2...')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4})', 'Generado el $1/$2/$3')
        ,@('regex', '✔ (\d+) pasta\(s\) removida\(s\)', '✔ $1 carpeta(s) eliminada(s)')
        ,@('regex', 'Esvaziar a Lixeira \((.+)\)\?', '¿Vaciar la Papelera de reciclaje ($1)?')
        ,@('regex', '✔ Lista de duplicados: (.+)', '✔ Lista de duplicados: $1')
        ,@('regex', 'Apagar ''(.+)'' \((.+)\)\?', '¿Eliminar ''$1'' ($2)?')
        ,@('regex', 'Lista completa em: (.+)', 'Lista completa en: $1')
        ,@('regex', '\((\d+) cópias extras\)', '($1 copias adicionales)')
        ,@('regex', '(\d+) cópias idênticas', '$1 copias idénticas')
        ,@('regex', '✔ Log das ações: (.+)', '✔ Registro de acciones: $1')
        ,@('regex', '\.\.\. e mais (\d+)', '... y $1 más')
        ,@('regex', '• (\d+) cópias(?=<)', '• $1 copias')
        ,@('regex', '\((\d+) arquivos\)', '($1 archivos)')
        ,@('regex', '✔ Relatório: (.+)', '✔ Informe: $1')
        ,@('exact', 'Pastas a verificar para duplicados e pastas vazias. Se omitido, o script sugere suas pastas pessoais e os discos de dados (diferentes do disco do Windows).', 'Carpetas que se comprobarán en busca de duplicados y carpetas vacías. Si se omite, el script sugiere tus carpetas personales y las unidades de datos (distintas de la unidad de Windows).')
        ,@('exact', 'Chrome, Edge, Brave, Vivaldi, Opera, Firefox e LibreWolf. Não apaga senhas, cookies nem histórico.', 'Chrome, Edge, Brave, Vivaldi, Opera, Firefox y LibreWolf. No borra contraseñas, cookies ni historial.')
        ,@('exact', 'O espaço só é liberado quando você apagar a pasta _Duplicados_Quarentena (na raiz de cada disco).', 'El espacio solo se libera cuando eliminas la carpeta _Duplicados_Quarentena (en la raíz de cada unidad).')
        ,@('exact', 'O Windows e os jogos recriam sozinhos; o primeiro carregamento pode ser um pouco mais lento.', 'Windows y los juegos lo recrean automáticamente; la primera carga puede ser un poco más lenta.')
        ,@('exact', 'Varrendo pastas (pastas vazias, duplicados, maiores arquivos). Pode levar alguns minutos...', 'Examinando carpetas (carpetas vacías, duplicados, archivos más grandes). Puede tardar unos minutos...')
        ,@('exact', 'O Explorador de Arquivos recria automaticamente; alguns ícones podem demorar a reaparecer.', 'El Explorador de archivos lo recrea automáticamente; algunos iconos pueden tardar en reaparecer.')
        ,@('exact', 'Gerado por Limpeza-PC.ps1 • áreas do Windows, Program Files, AppData e .git são ignoradas', 'Generado por Limpeza-PC.ps1 • se omiten las áreas de Windows, Program Files, AppData y .git')
        ,@('exact', 'Só servem para diagnosticar tela azul. Se está investigando algum travamento, mantenha.', 'Solo sirven para diagnosticar pantallas azules. Si estás investigando un fallo, consérvalos.')
        ,@('exact', 'Sem administrador: temporários do Windows, relatórios de erro e dumps serão ignorados.', 'Sin administrador: se omitirán los temporales de Windows, los informes de errores y los volcados.')
        ,@('exact', 'Dica: abra o CSV/relatório e confira antes. Evite mexer em pastas de jogos/programas.', 'Consejo: abre el CSV/informe y compruébalo antes. Evita modificar carpetas de juegos/programas.')
        ,@('exact', 'Limpeza segura do PC: temporários, caches, pastas vazias e arquivos duplicados.', 'Limpieza segura del PC: temporales, cachés, carpetas vacías y archivos duplicados.')
        ,@('exact', 'Cópias locais usadas para compartilhar atualizações; itens com mais de 7 dias.', 'Copias locales utilizadas para compartir actualizaciones; elementos con más de 7 días.')
        ,@('exact', 'Análise concluída. Nada foi apagado ainda; volte ao terminal para confirmar.', 'Análisis completado. Todavía no se ha borrado nada; vuelve al terminal para confirmar.')
        ,@('exact', 'Há navegadores abertos: feche-os antes de limpar o cache para liberar tudo.', 'Hay navegadores abiertos: ciérralos antes de limpiar la caché para liberar todo.')
        ,@('exact', 'Ignora arquivos menores que isso na busca por duplicados (padrão 100 KB).', 'Ignora los archivos más pequeños que este tamaño al buscar duplicados (predeterminado: 100 KB).')
        ,@('exact', 'Para desfazer, mova os arquivos de volta (origem e destino estão no log).', 'Para deshacerlo, mueve los archivos de vuelta (el origen y el destino están en el registro).')
        ,@('exact', '2) Só depois pergunta, categoria por categoria, o que você quer limpar.', '2) Solo después pregunta, categoría por categoría, qué quieres limpiar.')
        ,@('exact', 'Pastas que vou verificar (duplicados, pastas vazias, maiores arquivos)', 'Carpetas que comprobaré (duplicados, carpetas vacías, archivos más grandes)')
        ,@('exact', 'Procurando arquivos duplicados (conteúdo idêntico, comparado por hash)', 'Buscando archivos duplicados (contenido idéntico, comparado por hash)')
        ,@('exact', 'Duplicados vão por padrão para uma pasta de QUARENTENA (reversível).', 'Los duplicados van de forma predeterminada a una carpeta de CUARENTENA (reversible).')
        ,@('exact', 'Inclui .dll/.exe/.sys etc. na busca de duplicados (NÃO recomendado).', 'Incluye .dll/.exe/.sys, etc. en la búsqueda de duplicados (NO recomendado).')
        ,@('exact', '[A] Apagar definitivamente (digite A e depois APAGAR para confirmar)', '[B] Borrar definitivamente (escribe B y después BORRAR para confirmar)')
        ,@('exact', 'ENTER para usar essas pastas, ou digite outras separadas por ;', 'Pulsa ENTER para usar estas carpetas o escribe otras separadas por ;')
        ,@('exact', 'Hora de limpar. Revise o relatório que abriu e responda abaixo', 'Hora de limpiar. Revisa el informe que se abrió y responde a continuación')
        ,@('exact', 'Apenas analisa e gera o relatório; nunca apaga nem move nada.', 'Solo analiza y genera el informe; nunca borra ni mueve nada.')
        ,@('exact', 'Histórico de relatórios de travamento já enviados ou na fila.', 'Historial de informes de fallos ya enviados o en cola.')
        ,@('exact', 'Primeiro eu só ANALISO. Nada é apagado sem a sua confirmação.', 'Primero solo ANALIZO. No se borra nada sin tu confirmación.')
        ,@('exact', '1) ANALISA tudo sem apagar nada e gera um relatório HTML.', '1) ANALIZA todo sin borrar nada y genera un informe HTML.')
        ,@('exact', 'Arquivos duplicados (maiores desperdícios primeiro)', 'Archivos duplicados (mayor desperdicio primero)')
        ,@('exact', '[Q] Mover para QUARENTENA (reversível, recomendado)', '[C] Mover a CUARENTENA (reversible, recomendado)')
        ,@('exact', 'Digite APAGAR para confirmar a exclusão definitiva', 'Escribe BORRAR para confirmar la eliminación definitiva')
        ,@('exact', 'Nenhum duplicado encontrado nas pastas analisadas.', 'No se encontraron duplicados en las carpetas analizadas.')
        ,@('exact', 'Modo simulação: nada será apagado ou movido.', 'Modo de simulación: no se borrará ni se moverá nada.')
        ,@('exact', 'C:\Windows\Temp, itens com mais de 2 dias.', 'C:\Windows\Temp, elementos con más de 2 días.')
        ,@('exact', 'Simulação concluída. Nada foi alterado.', 'Simulación completada. No se cambió nada.')
        ,@('exact', 'Arquivos em %TEMP% com mais de 2 dias.', 'Archivos en %TEMP% con más de 2 días.')
        ,@('exact', '(responda N para pular qualquer item)', '(responde N para omitir cualquier elemento)')
        ,@('exact', 'Modo simulação: nada será alterado.', 'Modo de simulación: no se cambiará nada.')
        ,@('exact', 'Nenhuma pasta válida para analisar.', 'No hay ninguna carpeta válida para analizar.')
        ,@('exact', 'Analisando temporários e caches', 'Analizando temporales y cachés')
        ,@('exact', 'Nenhuma pasta vazia encontrada.', 'No se encontró ninguna carpeta vacía.')
        ,@('exact', 'Cache de Otimização de Entrega', 'Caché de Optimización de distribución')
        ,@('exact', 'Cache de shaders (DirectX/GPU)', 'Caché de shaders (DirectX/GPU)')
        ,@('exact', 'Limpeza do PC — Central do Pc', 'Limpieza del PC — Central do Pc')
        ,@('exact', 'Relatórios de erro do Windows', 'Informes de errores de Windows')
        ,@('exact', 'Temporários, caches e lixeira', 'Temporales, cachés y papelera de reciclaje')
        ,@('exact', 'Cache de miniaturas e ícones', 'Caché de miniaturas e iconos')
        ,@('exact', 'Maiores arquivos encontrados', 'Archivos más grandes encontrados')
        ,@('exact', 'Dumps de memória de falhas', 'Volcados de memoria por fallos')
        ,@('exact', 'Temporários do Windows', 'Temporales de Windows')
        ,@('exact', 'Temporários do usuário', 'Temporales del usuario')
        ,@('exact', 'Itens já descartados.', 'Elementos ya descartados.')
        ,@('exact', 'Cache de navegadores', 'Caché de navegadores')
        ,@('exact', 'PASTA_VAZIA_REMOVIDA', 'CARPETA_VACIA_ELIMINADA')
        ,@('exact', 'Temporários e caches', 'Temporales y cachés')
        ,@('exact', 'requer administrador', 'requiere administrador')
        ,@('exact', '✔ Lixeira esvaziada', '✔ Papelera de reciclaje vaciada')
        ,@('exact', '[N] Não fazer nada', '[N] No hacer nada')
        ,@('exact', 'DUPLICADO_APAGADO', 'DUPLICADO_ELIMINADO')
        ,@('exact', 'Resumo da análise', 'Resumen del análisis')
        ,@('exact', 'TOTAL RECUPERÁVEL', 'TOTAL RECUPERABLE')
        ,@('exact', 'Total recuperável', 'Total recuperable')
        ,@('exact', 'DUPLICADO_MOVIDO', 'DUPLICADO_MOVIDO')
        ,@('exact', 'Logo DevFeraBoy', 'Logotipo de DevFeraBoy')
        ,@('exact', 'LIMPEZA SEGURA', 'LIMPIEZA SEGURA')
        ,@('exact', 'Limpeza do PC', 'Limpieza del PC')
        ,@('exact', 'Pastas vazias', 'Carpetas vacías')
        ,@('exact', 'Visão geral', 'Resumen general')
        ,@('exact', 'Cancelado.', 'Cancelado.')
        ,@('exact', 'Duplicados', 'Duplicados')
        ,@('exact', 'Modificado', 'Modificado')
        ,@('exact', '✖ remover:', '✖ eliminar:')
        ,@('exact', 'Versão 1.1.1', 'Versión 1.1.1')
        ,@('exact', 'Categoria', 'Categoría')
        ,@('exact', '✔ manter:', '✔ mantener:')
        ,@('exact', 'Escolha:', 'Elige:')
        ,@('exact', 'Arquivo', 'Archivo')
        ,@('exact', 'Destino', 'Destino')
        ,@('exact', 'Lixeira', 'Papelera de reciclaje')
        ,@('exact', 'O que é', 'Qué es')
        ,@('exact', 'REMOVER', 'ELIMINAR')
        ,@('exact', 'Tamanho', 'Tamaño')
        ,@('exact', 'Origem', 'Origen')
        ,@('exact', 'APAGAR', 'BORRAR')
        ,@('exact', 'MANTER', 'MANTENER')
        ,@('exact', '[S/N]', '[S/N]')
        ,@('exact', 'Acao', 'Acción')
    )
    fr = @(
        ,@('exact', 'A permissão de administrador foi cancelada ou não pôde ser solicitada.', 'L''autorisation d''administrateur a été annulée ou n''a pas pu être demandée.')
        ,@('exact', 'ENTER para sair', 'Appuyez sur ENTRÉE pour quitter')
        ,@('regex', 'Duplicados: (\d+) cópias extras \((.+)\)\. Em cada grupo eu MANTENHO o arquivo mais antigo\.', 'Doublons : $1 copies supplémentaires ($2). Dans chaque groupe, je CONSERVE le fichier le plus ancien.')
        ,@('regex', '(\d+) grupos de duplicados • (\d+) cópias extras • (.+?) recuperáveis', '$1 groupes de doublons • $2 copies supplémentaires • $3 récupérables')
        ,@('regex', '✔ (\d+) arquivo\(s\) apagado\(s\) \((.+?)\); (\d+) falha\(s\)\.', '✔ $1 fichier(s) supprimé(s) ($2) ; $3 échec(s).')
        ,@('regex', '✔ (\d+) arquivo\(s\) movido\(s\) \((.+?)\); (\d+) falha\(s\)\.', '✔ $1 fichier(s) déplacé(s) ($2) ; $3 échec(s).')
        ,@('regex', '✔ (.+?) liberados \((\d+) arquivos em uso foram ignorados\)', '✔ $1 libérés ($2 fichiers utilisés ont été ignorés)')
        ,@('regex', '(\d+) pastas / (\d+) arquivos analisados\.\.\.', '$1 dossiers / $2 fichiers analysés...')
        ,@('regex', '(\d+) pastas e (\d+) arquivos analisados\.', '$1 dossiers et $2 fichiers analysés.')
        ,@('regex', '✔ Concluído\. Espaço liberado agora: (.+)', '✔ Terminé. Espace libéré maintenant : $1')
        ,@('regex', 'Remover (\d+) pasta\(s\) vazia\(s\)\?', 'Supprimer $1 dossier(s) vide(s) ?')
        ,@('regex', 'comparando grupo (\d+) de (\d+)\.\.\.', 'comparaison du groupe $1 sur $2...')
        ,@('regex', 'Gerado em (\d{2})/(\d{2})/(\d{4})', 'Généré le $1/$2/$3')
        ,@('regex', '✔ (\d+) pasta\(s\) removida\(s\)', '✔ $1 dossier(s) supprimé(s)')
        ,@('regex', 'Esvaziar a Lixeira \((.+)\)\?', 'Vider la Corbeille ($1) ?')
        ,@('regex', '✔ Lista de duplicados: (.+)', '✔ Liste des doublons : $1')
        ,@('regex', 'Apagar ''(.+)'' \((.+)\)\?', 'Supprimer ''$1'' ($2) ?')
        ,@('regex', 'Lista completa em: (.+)', 'Liste complète dans : $1')
        ,@('regex', '\((\d+) cópias extras\)', '($1 copies supplémentaires)')
        ,@('regex', '(\d+) cópias idênticas', '$1 copies identiques')
        ,@('regex', '✔ Log das ações: (.+)', '✔ Journal des actions : $1')
        ,@('regex', '\.\.\. e mais (\d+)', '... et $1 de plus')
        ,@('regex', '• (\d+) cópias(?=<)', '• $1 copies')
        ,@('regex', '\((\d+) arquivos\)', '($1 fichiers)')
        ,@('regex', '✔ Relatório: (.+)', '✔ Rapport : $1')
        ,@('exact', 'Pastas a verificar para duplicados e pastas vazias. Se omitido, o script sugere suas pastas pessoais e os discos de dados (diferentes do disco do Windows).', 'Dossiers à vérifier pour les doublons et les dossiers vides. Si ce paramètre est omis, le script propose vos dossiers personnels et les disques de données (autres que le disque Windows).')
        ,@('exact', 'Chrome, Edge, Brave, Vivaldi, Opera, Firefox e LibreWolf. Não apaga senhas, cookies nem histórico.', 'Chrome, Edge, Brave, Vivaldi, Opera, Firefox et LibreWolf. Ne supprime ni les mots de passe, ni les cookies, ni l’’historique.')
        ,@('exact', 'O espaço só é liberado quando você apagar a pasta _Duplicados_Quarentena (na raiz de cada disco).', 'L’’espace n’’est libéré que lorsque vous supprimez le dossier _Duplicados_Quarentena (à la racine de chaque disque).')
        ,@('exact', 'O Windows e os jogos recriam sozinhos; o primeiro carregamento pode ser um pouco mais lento.', 'Windows et les jeux le recréent automatiquement ; le premier chargement peut être un peu plus lent.')
        ,@('exact', 'Varrendo pastas (pastas vazias, duplicados, maiores arquivos). Pode levar alguns minutos...', 'Analyse des dossiers (dossiers vides, doublons, fichiers les plus volumineux). Cela peut prendre quelques minutes...')
        ,@('exact', 'O Explorador de Arquivos recria automaticamente; alguns ícones podem demorar a reaparecer.', 'L’’Explorateur de fichiers le recrée automatiquement ; certaines icônes peuvent mettre du temps à réapparaître.')
        ,@('exact', 'Gerado por Limpeza-PC.ps1 • áreas do Windows, Program Files, AppData e .git são ignoradas', 'Généré par Limpeza-PC.ps1 • les zones Windows, Program Files, AppData et .git sont ignorées')
        ,@('exact', 'Só servem para diagnosticar tela azul. Se está investigando algum travamento, mantenha.', 'Ils ne servent qu’’à diagnostiquer les écrans bleus. Conservez-les si vous enquêtez sur un plantage.')
        ,@('exact', 'Sem administrador: temporários do Windows, relatórios de erro e dumps serão ignorados.', 'Sans droits d’’administrateur : les fichiers temporaires Windows, les rapports d’’erreurs et les vidages seront ignorés.')
        ,@('exact', 'Dica: abra o CSV/relatório e confira antes. Evite mexer em pastas de jogos/programas.', 'Astuce : ouvrez le CSV/rapport et vérifiez d’’abord. Évitez de modifier les dossiers de jeux/programmes.')
        ,@('exact', 'Limpeza segura do PC: temporários, caches, pastas vazias e arquivos duplicados.', 'Nettoyage sûr du PC : fichiers temporaires, caches, dossiers vides et fichiers en double.')
        ,@('exact', 'Cópias locais usadas para compartilhar atualizações; itens com mais de 7 dias.', 'Copies locales utilisées pour partager les mises à jour ; éléments datant de plus de 7 jours.')
        ,@('exact', 'Análise concluída. Nada foi apagado ainda; volte ao terminal para confirmar.', 'Analyse terminée. Rien n’’a encore été supprimé ; revenez au terminal pour confirmer.')
        ,@('exact', 'Há navegadores abertos: feche-os antes de limpar o cache para liberar tudo.', 'Des navigateurs sont ouverts : fermez-les avant de nettoyer le cache afin de tout libérer.')
        ,@('exact', 'Ignora arquivos menores que isso na busca por duplicados (padrão 100 KB).', 'Ignore les fichiers plus petits que cette taille lors de la recherche de doublons (100 Ko par défaut).')
        ,@('exact', 'Para desfazer, mova os arquivos de volta (origem e destino estão no log).', 'Pour annuler, remettez les fichiers à leur place (la source et la destination sont dans le journal).')
        ,@('exact', '2) Só depois pergunta, categoria por categoria, o que você quer limpar.', '2) Ensuite seulement, il demande, catégorie par catégorie, ce que vous voulez nettoyer.')
        ,@('exact', 'Pastas que vou verificar (duplicados, pastas vazias, maiores arquivos)', 'Dossiers que je vérifierai (doublons, dossiers vides, fichiers les plus volumineux)')
        ,@('exact', 'Procurando arquivos duplicados (conteúdo idêntico, comparado por hash)', 'Recherche de fichiers en double (contenu identique, comparé par hachage)')
        ,@('exact', 'Duplicados vão por padrão para uma pasta de QUARENTENA (reversível).', 'Les doublons vont par défaut dans un dossier de QUARANTAINE (réversible).')
        ,@('exact', 'Inclui .dll/.exe/.sys etc. na busca de duplicados (NÃO recomendado).', 'Inclut les fichiers .dll/.exe/.sys, etc. dans la recherche de doublons (NON recommandé).')
        ,@('exact', '[A] Apagar definitivamente (digite A e depois APAGAR para confirmar)', '[E] Effacer définitivement (saisissez E puis EFFACER pour confirmer)')
        ,@('exact', 'ENTER para usar essas pastas, ou digite outras separadas por ;', 'Appuyez sur ENTRÉE pour utiliser ces dossiers, ou saisissez-en d’’autres séparés par ;')
        ,@('exact', 'Hora de limpar. Revise o relatório que abriu e responda abaixo', 'Il est temps de nettoyer. Consultez le rapport qui s’’est ouvert et répondez ci-dessous')
        ,@('exact', 'Apenas analisa e gera o relatório; nunca apaga nem move nada.', 'Analyse et génère uniquement le rapport ; ne supprime ni ne déplace jamais rien.')
        ,@('exact', 'Histórico de relatórios de travamento já enviados ou na fila.', 'Historique des rapports de plantage déjà envoyés ou en file d’’attente.')
        ,@('exact', 'Primeiro eu só ANALISO. Nada é apagado sem a sua confirmação.', 'D’’abord, j’’ANALYSE uniquement. Rien n’’est supprimé sans votre confirmation.')
        ,@('exact', '1) ANALISA tudo sem apagar nada e gera um relatório HTML.', '1) ANALYSE tout sans rien supprimer et génère un rapport HTML.')
        ,@('exact', 'Arquivos duplicados (maiores desperdícios primeiro)', 'Fichiers en double (plus grand gaspillage en premier)')
        ,@('exact', '[Q] Mover para QUARENTENA (reversível, recomendado)', '[Q] Déplacer en QUARANTAINE (réversible, recommandé)')
        ,@('exact', 'Digite APAGAR para confirmar a exclusão definitiva', 'Saisissez EFFACER pour confirmer la suppression définitive')
        ,@('exact', 'Nenhum duplicado encontrado nas pastas analisadas.', 'Aucun doublon trouvé dans les dossiers analysés.')
        ,@('exact', 'Modo simulação: nada será apagado ou movido.', 'Mode simulation : rien ne sera supprimé ni déplacé.')
        ,@('exact', 'C:\Windows\Temp, itens com mais de 2 dias.', 'C:\Windows\Temp, éléments datant de plus de 2 jours.')
        ,@('exact', 'Simulação concluída. Nada foi alterado.', 'Simulation terminée. Rien n’’a été modifié.')
        ,@('exact', 'Arquivos em %TEMP% com mais de 2 dias.', 'Fichiers dans %TEMP% datant de plus de 2 jours.')
        ,@('exact', '(responda N para pular qualquer item)', '(répondez N pour ignorer un élément)')
        ,@('exact', 'Modo simulação: nada será alterado.', 'Mode simulation : rien ne sera modifié.')
        ,@('exact', 'Nenhuma pasta válida para analisar.', 'Aucun dossier valide à analyser.')
        ,@('exact', 'Analisando temporários e caches', 'Analyse des fichiers temporaires et des caches')
        ,@('exact', 'Nenhuma pasta vazia encontrada.', 'Aucun dossier vide trouvé.')
        ,@('exact', 'Cache de Otimização de Entrega', 'Cache de l’’Optimisation de la distribution')
        ,@('exact', 'Cache de shaders (DirectX/GPU)', 'Cache des shaders (DirectX/GPU)')
        ,@('exact', 'Limpeza do PC — Central do Pc', 'Nettoyage du PC — Central do Pc')
        ,@('exact', 'Relatórios de erro do Windows', 'Rapports d’’erreurs Windows')
        ,@('exact', 'Temporários, caches e lixeira', 'Fichiers temporaires, caches et Corbeille')
        ,@('exact', 'Cache de miniaturas e ícones', 'Cache des miniatures et des icônes')
        ,@('exact', 'Maiores arquivos encontrados', 'Fichiers les plus volumineux trouvés')
        ,@('exact', 'Dumps de memória de falhas', 'Vidages mémoire après plantage')
        ,@('exact', 'Temporários do Windows', 'Fichiers temporaires de Windows')
        ,@('exact', 'Temporários do usuário', 'Fichiers temporaires de l’’utilisateur')
        ,@('exact', 'Itens já descartados.', 'Éléments déjà jetés.')
        ,@('exact', 'Cache de navegadores', 'Cache des navigateurs')
        ,@('exact', 'PASTA_VAZIA_REMOVIDA', 'DOSSIER_VIDE_SUPPRIME')
        ,@('exact', 'Temporários e caches', 'Fichiers temporaires et caches')
        ,@('exact', 'requer administrador', 'nécessite les droits d’’administrateur')
        ,@('exact', '✔ Lixeira esvaziada', '✔ Corbeille vidée')
        ,@('exact', '[N] Não fazer nada', '[N] Ne rien faire')
        ,@('exact', 'DUPLICADO_APAGADO', 'DOUBLON_SUPPRIME')
        ,@('exact', 'Resumo da análise', 'Résumé de l’’analyse')
        ,@('exact', 'TOTAL RECUPERÁVEL', 'TOTAL RÉCUPÉRABLE')
        ,@('exact', 'Total recuperável', 'Total récupérable')
        ,@('exact', 'DUPLICADO_MOVIDO', 'DOUBLON_DEPLACE')
        ,@('exact', 'Logo DevFeraBoy', 'Logo DevFeraBoy')
        ,@('exact', 'LIMPEZA SEGURA', 'NETTOYAGE SÛR')
        ,@('exact', 'Limpeza do PC', 'Nettoyage du PC')
        ,@('exact', 'Pastas vazias', 'Dossiers vides')
        ,@('exact', 'Visão geral', 'Aperçu général')
        ,@('exact', 'Cancelado.', 'Annulé.')
        ,@('exact', 'Duplicados', 'Doublons')
        ,@('exact', 'Modificado', 'Modifié')
        ,@('exact', '✖ remover:', '✖ supprimer :')
        ,@('exact', 'Versão 1.1.1', 'Version 1.1.1')
        ,@('exact', 'Categoria', 'Catégorie')
        ,@('exact', '✔ manter:', '✔ conserver :')
        ,@('exact', 'Escolha:', 'Choisissez :')
        ,@('exact', 'Arquivo', 'Fichier')
        ,@('exact', 'Destino', 'Destination')
        ,@('exact', 'Lixeira', 'Corbeille')
        ,@('exact', 'O que é', 'Description')
        ,@('exact', 'REMOVER', 'SUPPRIMER')
        ,@('exact', 'Tamanho', 'Taille')
        ,@('exact', 'Origem', 'Source')
        ,@('exact', 'APAGAR', 'EFFACER')
        ,@('exact', 'MANTER', 'CONSERVER')
        ,@('exact', '[S/N]', '[O/N]')
        ,@('exact', 'Acao', 'Action')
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

function Tam($b) {
    if ($b -ge 1GB) { return ('{0:N2} GB' -f ($b / 1GB)) }
    if ($b -ge 1MB) { return ('{0:N1} MB' -f ($b / 1MB)) }
    if ($b -ge 1KB) { return ('{0:N0} KB' -f ($b / 1KB)) }
    return "$b B"
}
function Titulo($t) { Write-Host ""; Write-Host "  ▌ $t" -ForegroundColor Red }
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
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

function Coletar-Categoria($cat) {
    $lista = New-Object System.Collections.Generic.List[object]
    $corte = (Get-Date).AddDays(-[int]$cat.Dias)
    if ($cat.Paths) {
        foreach ($d in @(Get-Item -Path $cat.Paths -Force -ErrorAction SilentlyContinue | Where-Object { $_.PSIsContainer -and (($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) })) {
            Get-ChildItem -LiteralPath $d.FullName -Recurse -File -Force -ErrorAction SilentlyContinue |
                Where-Object { $_.LastWriteTime -lt $corte -and (($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) } |
                ForEach-Object { $lista.Add($_) }
        }
    }
    if ($cat.Arquivos) {
        foreach ($x in $cat.Arquivos) {
            Get-Item -Path $x -Force -ErrorAction SilentlyContinue |
                Where-Object { -not $_.PSIsContainer -and (($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) } |
                ForEach-Object { $lista.Add($_) }
        }
    }
    return ,$lista
}

function Walk($dir, $ctx, $raiz = $false) {
    $vazia = $true
    $filhosVazios = New-Object System.Collections.Generic.List[string]
    try {
        $di   = New-Object System.IO.DirectoryInfo($dir)
        $arqs = $di.GetFiles()
        $subs = $di.GetDirectories()
    } catch { return $false }

    $ctx.Dirs++
    if (($ctx.Dirs % 300) -eq 0) {
        Write-Host ("`r    {0} pastas / {1} arquivos analisados..." -f $ctx.Dirs, $ctx.TotalArq) -NoNewline -ForegroundColor DarkRed
    }
    foreach ($f in $arqs) {
        $ctx.TotalArq++
        if ($ctx.Ignorar -contains $f.Name) { continue }
        $vazia = $false
        if ($f.Length -ge $ctx.MinBytes) { [void]$ctx.Arquivos.Add($f) }
    }
    foreach ($s in $subs) {
        if (($ctx.Excluir -contains $s.Name) -or (($s.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)) { $vazia = $false; continue }
        $r = Walk $s.FullName $ctx
        if ($r) { $filhosVazios.Add($s.FullName) } else { $vazia = $false }
    }
    if ((-not $vazia) -or $raiz) { foreach ($e in $filhosVazios) { [void]$ctx.Vazias.Add($e) } }
    return $vazia
}

function Get-HashParcial($path) {
    try {
        $fs = [System.IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
        try {
            $buf = New-Object byte[] 65536
            $n   = $fs.Read($buf, 0, $buf.Length)
            $sha = [System.Security.Cryptography.SHA1]::Create()
            return [BitConverter]::ToString($sha.ComputeHash($buf, 0, $n))
        } finally { $fs.Dispose() }
    } catch { return $null }
}

# ------------------------------------------------------------ cabeçalho
Clear-Host
Write-Host ""
Write-Host "  ╔══════════════════════════════════════════════════╗" -ForegroundColor Red
Write-Host "  ║                  Central do Pc                   ║" -ForegroundColor White
Write-Host "  ║               DevFeraBoy < / >                   ║" -ForegroundColor Red
Write-Host "  ║                  LIMPEZA SEGURA                  ║" -ForegroundColor White
Write-Host "  ╚══════════════════════════════════════════════════╝" -ForegroundColor Red
Write-Host "  Primeiro eu só ANALISO. Nada é apagado sem a sua confirmação." -ForegroundColor Gray
if ($SoSimular) { Write-Host "  Modo simulação: nada será apagado ou movido." -ForegroundColor Red }
if (-not $isAdmin) { Write-Host "  ▲ Sem administrador: temporários do Windows, relatórios de erro e dumps serão ignorados." -ForegroundColor Red }

# ------------------------------------------------------------ pastas alvo
if (-not $Pastas) {
    $padrao = @()
    foreach ($k in 'Desktop', 'MyDocuments', 'MyPictures', 'MyVideos', 'MyMusic') { $padrao += [Environment]::GetFolderPath($k) }
    $padrao += (Join-Path $env:USERPROFILE 'Downloads')
    $padrao += @(Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" | Where-Object { $_.DeviceID -ne $env:SystemDrive } | ForEach-Object { "$($_.DeviceID)\" })
    $padrao = @($padrao | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique)
    Titulo "Pastas que vou verificar (duplicados, pastas vazias, maiores arquivos)"
    foreach ($p in $padrao) { Write-Host "    • $p" }
    Write-Host ""
    $r = Ler-Resposta "ENTER para usar essas pastas, ou digite outras separadas por ;"
    if ($r.Trim()) { $Pastas = @($r -split ';' | ForEach-Object { $_.Trim().Trim('"') } | Where-Object { $_ }) } else { $Pastas = $padrao }
}
$roots = @()
$ordenadas = $Pastas | Where-Object { Test-Path -LiteralPath $_ -PathType Container } |
    ForEach-Object { (Resolve-Path -LiteralPath $_).ProviderPath.TrimEnd('\') + '\' } | Sort-Object -Unique | Sort-Object { $_.Length }
foreach ($p in $ordenadas) {
    if (-not ($roots | Where-Object { $p.StartsWith($_, [StringComparison]::OrdinalIgnoreCase) })) { $roots += $p }
}
if ($roots.Count -eq 0) { Write-Host "  Nenhuma pasta válida para analisar." -ForegroundColor Red; return }

# ------------------------------------------------------------ 1) temporários e caches
Titulo "Analisando temporários e caches"
$L = $env:LOCALAPPDATA
$cats = @(
    @{ Id = 'tmpU'; Nome = 'Temporários do usuário'; Desc = 'Arquivos em %TEMP% com mais de 2 dias.'; Paths = @($env:TEMP); Dias = 2; Admin = $false },
    @{ Id = 'tmpW'; Nome = 'Temporários do Windows'; Desc = 'C:\Windows\Temp, itens com mais de 2 dias.'; Paths = @("$env:WINDIR\Temp"); Dias = 2; Admin = $true },
    @{ Id = 'nav';  Nome = 'Cache de navegadores'; Desc = 'Chrome, Edge, Brave, Vivaldi, Opera, Firefox e LibreWolf. Não apaga senhas, cookies nem histórico.'; Dias = 0; Admin = $false
       Paths = @("$L\Google\Chrome\User Data\*\Cache", "$L\Google\Chrome\User Data\*\Code Cache", "$L\Google\Chrome\User Data\*\GPUCache",
                 "$L\Microsoft\Edge\User Data\*\Cache", "$L\Microsoft\Edge\User Data\*\Code Cache", "$L\Microsoft\Edge\User Data\*\GPUCache",
                 "$L\BraveSoftware\Brave-Browser\User Data\*\Cache", "$L\BraveSoftware\Brave-Browser\User Data\*\Code Cache", "$L\BraveSoftware\Brave-Browser\User Data\*\GPUCache",
                 "$L\Vivaldi\User Data\*\Cache", "$L\Vivaldi\User Data\*\Code Cache", "$L\Vivaldi\User Data\*\GPUCache",
                 "$env:APPDATA\Opera Software\Opera Stable\Cache", "$env:APPDATA\Opera Software\Opera GX Stable\Cache",
                 "$L\Mozilla\Firefox\Profiles\*\cache2", "$L\librewolf\Profiles\*\cache2") },
    @{ Id = 'gpu';  Nome = 'Cache de shaders (DirectX/GPU)'; Desc = 'O Windows e os jogos recriam sozinhos; o primeiro carregamento pode ser um pouco mais lento.'; Paths = @("$L\D3DSCache", "$L\AMD\DxCache", "$L\AMD\GLCache", "$L\NVIDIA\DXCache", "$L\NVIDIA\GLCache", "$L\Intel\ShaderCache"); Dias = 0; Admin = $false },
    @{ Id = 'mini'; Nome = 'Cache de miniaturas e ícones'; Desc = 'O Explorador de Arquivos recria automaticamente; alguns ícones podem demorar a reaparecer.'; Arquivos = @("$L\Microsoft\Windows\Explorer\thumbcache_*.db", "$L\Microsoft\Windows\Explorer\iconcache_*.db"); Dias = 0; Admin = $false },
    @{ Id = 'entrega'; Nome = 'Cache de Otimização de Entrega'; Desc = 'Cópias locais usadas para compartilhar atualizações; itens com mais de 7 dias.'; Paths = @("$env:WINDIR\SoftwareDistribution\DeliveryOptimization"); Dias = 7; Admin = $true },
    @{ Id = 'wer';  Nome = 'Relatórios de erro do Windows'; Desc = 'Histórico de relatórios de travamento já enviados ou na fila.'; Paths = @("$env:ProgramData\Microsoft\Windows\WER\ReportArchive", "$env:ProgramData\Microsoft\Windows\WER\ReportQueue"); Dias = 0; Admin = $true },
    @{ Id = 'dump'; Nome = 'Dumps de memória de falhas'; Desc = 'Só servem para diagnosticar tela azul. Se está investigando algum travamento, mantenha.'; Paths = @("$env:WINDIR\Minidump"); Arquivos = @("$env:WINDIR\MEMORY.DMP"); Dias = 0; Admin = $true }
)
$resultados = @()
foreach ($c in $cats) {
    if ($c.Admin -and -not $isAdmin) {
        $resultados += [pscustomobject]@{ Id = $c.Id; Nome = $c.Nome; Desc = $c.Desc; Arquivos = @(); Bytes = 0; Pulada = $true }
        Write-Host ("    {0,-36} requer administrador" -f $c.Nome) -ForegroundColor DarkGray
        continue
    }
    $arq   = Coletar-Categoria $c
    $bytes = [int64]0
    foreach ($a in $arq) { $bytes += $a.Length }
    $resultados += [pscustomobject]@{ Id = $c.Id; Nome = $c.Nome; Desc = $c.Desc; Arquivos = $arq; Bytes = $bytes; Pulada = $false }
    Write-Host ("    {0,-36} {1,12}   ({2} arquivos)" -f $c.Nome, (Tam $bytes), $arq.Count)
}
$lixBytes = [int64]0
try { $sh = New-Object -ComObject Shell.Application; foreach ($it in $sh.Namespace(0xA).Items()) { $lixBytes += [int64]$it.Size } } catch {}
Write-Host ("    {0,-36} {1,12}" -f 'Lixeira', (Tam $lixBytes))
$navAberto = @(Get-Process chrome, msedge, brave, vivaldi, opera, firefox, librewolf -ErrorAction SilentlyContinue)
if ($navAberto.Count -gt 0) { Write-Host "    ▲ Há navegadores abertos: feche-os antes de limpar o cache para liberar tudo." -ForegroundColor Red }

# ------------------------------------------------------------ 2) varredura de pastas
Titulo "Varrendo pastas (pastas vazias, duplicados, maiores arquivos). Pode levar alguns minutos..."
$ctx = @{
    Arquivos = New-Object 'System.Collections.Generic.List[System.IO.FileInfo]'
    Vazias   = New-Object 'System.Collections.Generic.List[string]'
    MinBytes = [int64]$TamanhoMinimoKB * 1KB
    Excluir  = @('$RECYCLE.BIN', 'System Volume Information', 'AppData', '.git', 'node_modules', 'Windows', 'Program Files', 'Program Files (x86)', 'ProgramData', '_Duplicados_Quarentena')
    Ignorar  = @('desktop.ini', 'Thumbs.db')
    Dirs = 0; TotalArq = 0
}
foreach ($r in $roots) { [void](Walk $r $ctx $true) }
Write-Host ("`r    {0} pastas e {1} arquivos analisados.                    " -f $ctx.Dirs, $ctx.TotalArq) -ForegroundColor White

# ------------------------------------------------------------ 3) duplicados
Titulo "Procurando arquivos duplicados (conteúdo idêntico, comparado por hash)"
$extProg = @('.dll', '.exe', '.sys', '.msi', '.ocx', '.drv', '.cpl', '.ax')
$cand = @($ctx.Arquivos | Where-Object { $IncluirProgramas -or ($extProg -notcontains $_.Extension.ToLower()) })
$porTam = @($cand | Group-Object Length | Where-Object { $_.Count -gt 1 })
$gruposDup = New-Object System.Collections.Generic.List[object]
$i = 0
foreach ($g in $porTam) {
    $i++
    if (($i % 20) -eq 0) { Write-Host ("`r    comparando grupo {0} de {1}..." -f $i, $porTam.Count) -NoNewline -ForegroundColor DarkRed }
    $parc = @{}
    foreach ($f in $g.Group) {
        $h = Get-HashParcial $f.FullName
        if ($h) {
            if (-not $parc.ContainsKey($h)) { $parc[$h] = New-Object System.Collections.Generic.List[object] }
            $parc[$h].Add($f)
        }
    }
    foreach ($k in @($parc.Keys)) {
        if ($parc[$k].Count -lt 2) { continue }
        $full = @{}
        foreach ($f in $parc[$k]) {
            $hh = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256 -ErrorAction SilentlyContinue).Hash
            if ($hh) {
                if (-not $full.ContainsKey($hh)) { $full[$hh] = New-Object System.Collections.Generic.List[object] }
                $full[$hh].Add($f)
            }
        }
        foreach ($hh in @($full.Keys)) {
            if ($full[$hh].Count -ge 2) {
                $ord = @($full[$hh] | Sort-Object CreationTime, @{ e = { $_.FullName.Length } })
                $gruposDup.Add([pscustomobject]@{ Hash = $hh; Tamanho = [int64]$ord[0].Length; Manter = $ord[0]; Remover = @($ord | Select-Object -Skip 1) })
            }
        }
    }
}
$nDupArq = 0; $espDup = [int64]0
foreach ($g in $gruposDup) { $nDupArq += $g.Remover.Count; $espDup += ($g.Tamanho * $g.Remover.Count) }
Write-Host ("`r    {0} grupos de duplicados • {1} cópias extras • {2} recuperáveis            " -f $gruposDup.Count, $nDupArq, (Tam $espDup)) -ForegroundColor White

$maiores = @($ctx.Arquivos | Sort-Object Length -Descending | Select-Object -First 25)
$vazias  = @($ctx.Vazias | Sort-Object)
$bytesTemp = [int64]0
foreach ($r in $resultados) { $bytesTemp += $r.Bytes }
$totalRec = $bytesTemp + $lixBytes + $espDup

# ------------------------------------------------------------ resumo
Titulo "Resumo da análise"
Write-Host ("    Temporários e caches : {0}" -f (Tam $bytesTemp))
Write-Host ("    Lixeira              : {0}" -f (Tam $lixBytes))
Write-Host ("    Duplicados           : {0}  ({1} cópias extras)" -f (Tam $espDup), $nDupArq)
Write-Host ("    Pastas vazias        : {0}" -f $vazias.Count)
Write-Host ("    TOTAL RECUPERÁVEL    : {0}" -f (Tam $totalRec)) -ForegroundColor White

# ------------------------------------------------------------ relatório + CSV
# Pasta propria de saida: todos os arquivos gerados ficam juntos em
# Documentos\DevFeraBoy\Central-do-Pc (criada automaticamente).
$pastaSaida = [Environment]::GetFolderPath('MyDocuments')
if (-not $pastaSaida -and $env:USERPROFILE) { $pastaSaida = Join-Path $env:USERPROFILE 'Documents' }
if ($pastaSaida) {
    $pastaSaida = Join-Path $pastaSaida 'DevFeraBoy\Central-do-Pc'
    try { New-Item -ItemType Directory -Path $pastaSaida -Force | Out-Null } catch {}
}
if (-not $pastaSaida -or -not (Test-Path -LiteralPath $pastaSaida)) { $pastaSaida = $env:USERPROFILE }
$stamp = Get-Date -Format 'yyyyMMdd-HHmm'

$csvDup = Join-Path $pastaSaida "Central-do-Pc-Duplicados-$stamp.csv"
$linhasCsv = foreach ($g in $gruposDup) {
    [pscustomobject]@{ Acao = 'MANTER'; Tamanho = (Tam $g.Tamanho); Arquivo = $g.Manter.FullName; Hash = $g.Hash }
    foreach ($f in $g.Remover) { [pscustomobject]@{ Acao = 'REMOVER'; Tamanho = (Tam $g.Tamanho); Arquivo = $f.FullName; Hash = $g.Hash } }
}
if ($linhasCsv) { $linhasCsv | Export-Csv -Path $csvDup -NoTypeInformation -Encoding UTF8; Convert-CentralCsvHeader $csvDup }

$css = @'
:root{--bg:#050505;--card:#101010;--card2:#171717;--line:#2b2b2b;--txt:#ffffff;--mut:#bdbdbd;--ok:#ffffff;--warn:#ff2b21;--crit:#ff2b21;--acc:#e10600}
*{box-sizing:border-box;margin:0}
body{background:radial-gradient(1200px 600px at 10% -10%,rgba(225,6,0,.28) 0,transparent 60%),var(--bg);color:var(--txt);font-family:'Segoe UI',system-ui,sans-serif;padding:40px 24px 80px;line-height:1.5}
.wrap{max-width:1100px;margin:0 auto}
h1{font-size:30px;font-weight:700;letter-spacing:-.5px}.sub{color:var(--mut);font-size:14px;margin-top:4px}
h2{font-size:13px;letter-spacing:.14em;text-transform:uppercase;color:var(--mut);margin:36px 0 14px;font-weight:600}
.grid{display:grid;gap:14px}.g4{grid-template-columns:repeat(auto-fit,minmax(230px,1fr))}
.card{background:linear-gradient(180deg,var(--card2),var(--card));border:1px solid var(--line);border-radius:16px;padding:20px}
.k{color:var(--mut);font-size:12px;text-transform:uppercase;letter-spacing:.08em}
.v{font-size:28px;font-weight:700;margin-top:4px}.v small{font-size:13px;color:var(--mut);font-weight:500}
.hero .v{font-size:40px;color:var(--ok)}
table{width:100%;border-collapse:collapse;font-size:13.5px}
th{text-align:left;color:var(--mut);font-weight:600;font-size:11px;text-transform:uppercase;letter-spacing:.08em;padding:0 0 10px}
td{padding:9px 12px 9px 0;border-top:1px solid var(--line);vertical-align:top;word-break:break-all}td.n{text-align:right;white-space:nowrap;font-variant-numeric:tabular-nums}
.keep{color:var(--ok)}.rem{color:var(--crit)}.mut{color:var(--mut)}
.grp{border-top:1px solid var(--line);padding:12px 0;font-size:13px}.grp:first-child{border-top:0}
footer{margin-top:48px;color:var(--mut);font-size:12px;text-align:center}
.brand{display:flex;align-items:center;gap:14px;margin-bottom:22px}.brand-logo{width:64px;height:64px;border-radius:50%;object-fit:cover;border:2px solid var(--acc);box-shadow:0 0 24px rgba(225,6,0,.38);background:#000}.brand-name{font-size:22px;font-weight:850;letter-spacing:-.4px}.brand-sub{color:var(--acc);font-size:12px;font-weight:850;letter-spacing:.16em;text-transform:uppercase}

'@
$logo = Get-LogoDataUri
$logoHtml = if ($logo) { "<div class='brand'><img class='brand-logo' src='$logo' alt='Logo DevFeraBoy'><div><div class='brand-name'>Central do Pc</div><div class='brand-sub'>DevFeraBoy &lt; / &gt;</div></div></div>" } else { "<div class='brand'><div><div class='brand-name'>Central do Pc</div><div class='brand-sub'>DevFeraBoy &lt; / &gt;</div></div></div>" }
$sb = New-Object System.Text.StringBuilder
$modo = if ($SoSimular) { 'Modo simulação: nada será alterado.' } else { 'Análise concluída. Nada foi apagado ainda; volte ao terminal para confirmar.' }
[void]$sb.Append("<!doctype html><html lang='pt-BR'><head><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'><title>Limpeza do PC — Central do Pc</title><style>$css</style></head><body><div class='wrap'>")
[void]$sb.Append("$logoHtml<h1>Limpeza do PC</h1><div class='sub'>$(HE (Get-Date -Format 'dd/MM/yyyy HH:mm')) • $(HE $modo)</div>")
[void]$sb.Append("<h2>Visão geral</h2><div class='grid g4'>")
[void]$sb.Append("<div class='card hero'><div class='k'>Total recuperável</div><div class='v'>$(HE (Tam $totalRec))</div></div>")
[void]$sb.Append("<div class='card'><div class='k'>Temporários e caches</div><div class='v'>$(HE (Tam $bytesTemp))</div></div>")
[void]$sb.Append("<div class='card'><div class='k'>Duplicados</div><div class='v'>$(HE (Tam $espDup))<small> • $nDupArq cópias</small></div></div>")
[void]$sb.Append("<div class='card'><div class='k'>Pastas vazias</div><div class='v'>$($vazias.Count)</div></div></div>")

[void]$sb.Append("<h2>Temporários, caches e lixeira</h2><div class='card'><table><tr><th>Categoria</th><th>O que é</th><th class='n'>Tamanho</th></tr>")
foreach ($r in $resultados) {
    $t = if ($r.Pulada) { 'requer administrador' } else { Tam $r.Bytes }
    [void]$sb.Append("<tr><td>$(HE $r.Nome)</td><td class='mut'>$(HE $r.Desc)</td><td class='n'>$(HE $t)</td></tr>")
}
[void]$sb.Append("<tr><td>Lixeira</td><td class='mut'>Itens já descartados.</td><td class='n'>$(HE (Tam $lixBytes))</td></tr></table></div>")

[void]$sb.Append("<h2>Arquivos duplicados (maiores desperdícios primeiro)</h2><div class='card'>")
if ($gruposDup.Count -eq 0) { [void]$sb.Append("<div class='mut'>Nenhum duplicado encontrado nas pastas analisadas.</div>") }
else {
    $topDup = $gruposDup | Sort-Object { $_.Tamanho * $_.Remover.Count } -Descending | Select-Object -First 40
    foreach ($g in $topDup) {
        [void]$sb.Append("<div class='grp'><b>$(HE (Tam $g.Tamanho))</b> <span class='mut'>• $($g.Remover.Count + 1) cópias idênticas</span><div class='keep'>✔ manter: $(HE $g.Manter.FullName)</div>")
        foreach ($f in ($g.Remover | Select-Object -First 6)) { [void]$sb.Append("<div class='rem'>✖ remover: $(HE $f.FullName)</div>") }
        if ($g.Remover.Count -gt 6) { [void]$sb.Append("<div class='mut'>... e mais $($g.Remover.Count - 6)</div>") }
        [void]$sb.Append("</div>")
    }
    [void]$sb.Append("<div class='mut' style='margin-top:12px'>Lista completa em: $(HE $csvDup)</div>")
}
[void]$sb.Append("</div>")

[void]$sb.Append("<h2>Pastas vazias</h2><div class='card'>")
if ($vazias.Count -eq 0) { [void]$sb.Append("<div class='mut'>Nenhuma pasta vazia encontrada.</div>") }
else {
    foreach ($d in ($vazias | Select-Object -First 200)) { [void]$sb.Append("<div class='grp'>$(HE $d)</div>") }
    if ($vazias.Count -gt 200) { [void]$sb.Append("<div class='mut'>... e mais $($vazias.Count - 200)</div>") }
}
[void]$sb.Append("</div>")

[void]$sb.Append("<h2>Maiores arquivos encontrados</h2><div class='card'><table><tr><th>Arquivo</th><th class='n'>Tamanho</th><th class='n'>Modificado</th></tr>")
foreach ($f in $maiores) { [void]$sb.Append("<tr><td>$(HE $f.FullName)</td><td class='n'>$(HE (Tam $f.Length))</td><td class='n'>$(HE $f.LastWriteTime.ToString('dd/MM/yyyy'))</td></tr>") }
[void]$sb.Append("</table></div><footer>Central do Pc • DevFeraBoy &lt; / &gt; • Gerado por Limpeza-PC.ps1 • áreas do Windows, Program Files, AppData e .git são ignoradas</footer></div></body></html>")

$arquivoHtml = Join-Path $pastaSaida "Central-do-Pc-Limpeza-$stamp.html"
[System.IO.File]::WriteAllText($arquivoHtml, (ConvertTo-CentralText $sb.ToString()), (New-Object System.Text.UTF8Encoding($true)))
Write-Host ""
Write-Host "  ✔ Relatório: $arquivoHtml" -ForegroundColor White
if ($linhasCsv) { Write-Host "  ✔ Lista de duplicados: $csvDup" -ForegroundColor White }
Start-Process $arquivoHtml

if ($SoSimular) { Write-Host ""; Write-Host "  Simulação concluída. Nada foi alterado." -ForegroundColor Red; return }

# ------------------------------------------------------------ 4) limpeza com confirmação
Titulo "Hora de limpar. Revise o relatório que abriu e responda abaixo"
Write-Host "    (responda N para pular qualquer item)" -ForegroundColor DarkGray
Write-Host ""
$liberado = [int64]0
$log = New-Object System.Collections.Generic.List[object]

foreach ($r in $resultados) {
    if ($r.Pulada -or $r.Bytes -le 0) { continue }
    if (Perguntar ("Apagar '{0}' ({1})?" -f $r.Nome, (Tam $r.Bytes))) {
        $ok = [int64]0; $falhas = 0
        foreach ($f in $r.Arquivos) {
            try { $len = $f.Length; Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop; $ok += $len } catch { $falhas++ }
        }
        $liberado += $ok
        Write-Host ("      ✔ {0} liberados ({1} arquivos em uso foram ignorados)" -f (Tam $ok), $falhas) -ForegroundColor White
    }
}

if ($lixBytes -gt 0 -and (Perguntar ("Esvaziar a Lixeira ({0})?" -f (Tam $lixBytes)))) {
    Clear-RecycleBin -Force -ErrorAction SilentlyContinue
    $liberado += $lixBytes
    Write-Host "      ✔ Lixeira esvaziada" -ForegroundColor White
}

if ($vazias.Count -gt 0 -and (Perguntar ("Remover {0} pasta(s) vazia(s)?" -f $vazias.Count))) {
    $n = 0
    foreach ($d in $vazias) {
        if (-not (Test-Path -LiteralPath $d)) { continue }
        $reais = @(Get-ChildItem -LiteralPath $d -Recurse -File -Force -ErrorAction SilentlyContinue | Where-Object { $ctx.Ignorar -notcontains $_.Name })
        if ($reais.Count -eq 0) {
            try { Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction Stop; $n++; $log.Add([pscustomobject]@{ Acao = 'PASTA_VAZIA_REMOVIDA'; Origem = $d; Destino = '' }) } catch {}
        }
    }
    Write-Host "      ✔ $n pasta(s) removida(s)" -ForegroundColor White
}

if ($gruposDup.Count -gt 0) {
    Write-Host ""
    Write-Host ("    Duplicados: {0} cópias extras ({1}). Em cada grupo eu MANTENHO o arquivo mais antigo." -f $nDupArq, (Tam $espDup)) -ForegroundColor White
    Write-Host "    Dica: abra o CSV/relatório e confira antes. Evite mexer em pastas de jogos/programas." -ForegroundColor DarkGray
    Write-Host "      [Q] Mover para QUARENTENA (reversível, recomendado)" -ForegroundColor Gray
    Write-Host "      [A] Apagar definitivamente (digite A e depois APAGAR para confirmar)" -ForegroundColor Gray
    Write-Host "      [N] Não fazer nada" -ForegroundColor Gray
    $op = (Ler-Resposta "Escolha:").Trim().ToUpper()
    if ($op -in @('Q', 'C')) { $op = 'Q' }
    elseif ($op -in @('A', 'D', 'B', 'E')) { $op = 'A' }
    if ($op -eq 'Q') {
        $qBase = "_Duplicados_Quarentena\$stamp"
        $ok = 0; $falhas = 0; $bq = [int64]0
        foreach ($g in $gruposDup) {
            foreach ($f in $g.Remover) {
                $raizDrv = [System.IO.Path]::GetPathRoot($f.FullName)
                $rel  = $f.FullName.Substring($raizDrv.Length)
                $dest = Join-Path (Join-Path $raizDrv $qBase) $rel
                if (Test-Path -LiteralPath $dest) {
                    $dest = Join-Path (Split-Path $dest) ([System.IO.Path]::GetFileNameWithoutExtension($dest) + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + [System.IO.Path]::GetExtension($dest))
                }
                try {
                    New-Item -ItemType Directory -Path (Split-Path $dest) -Force -ErrorAction Stop | Out-Null
                    Move-Item -LiteralPath $f.FullName -Destination $dest -Force -ErrorAction Stop
                    $ok++; $bq += $g.Tamanho
                    $log.Add([pscustomobject]@{ Acao = 'DUPLICADO_MOVIDO'; Origem = $f.FullName; Destino = $dest })
                } catch { $falhas++ }
            }
        }
        Write-Host ("      ✔ {0} arquivo(s) movido(s) ({1}); {2} falha(s)." -f $ok, (Tam $bq), $falhas) -ForegroundColor White
        Write-Host "      O espaço só é liberado quando você apagar a pasta _Duplicados_Quarentena (na raiz de cada disco)." -ForegroundColor Red
        Write-Host "      Para desfazer, mova os arquivos de volta (origem e destino estão no log)." -ForegroundColor DarkGray
    }
    elseif ($op -eq 'A') {
        $conf = Ler-Resposta "Digite APAGAR para confirmar a exclusão definitiva"
        if ($conf.Trim().ToUpperInvariant() -in @('APAGAR', 'DELETE', 'BORRAR', 'EFFACER')) {
            $ok = 0; $falhas = 0; $bq = [int64]0
            foreach ($g in $gruposDup) {
                foreach ($f in $g.Remover) {
                    try { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop; $ok++; $bq += $g.Tamanho; $log.Add([pscustomobject]@{ Acao = 'DUPLICADO_APAGADO'; Origem = $f.FullName; Destino = '' }) } catch { $falhas++ }
                }
            }
            $liberado += $bq
            Write-Host ("      ✔ {0} arquivo(s) apagado(s) ({1}); {2} falha(s)." -f $ok, (Tam $bq), $falhas) -ForegroundColor White
        } else { Write-Host "      Cancelado." -ForegroundColor Red }
    }
}

if ($log.Count -gt 0) {
    $arqLog = Join-Path $pastaSaida "Central-do-Pc-Limpeza-log-$stamp.csv"
    $log | Export-Csv -Path $arqLog -NoTypeInformation -Encoding UTF8
    Convert-CentralCsvHeader $arqLog
    Write-Host ""
    Write-Host "  ✔ Log das ações: $arqLog" -ForegroundColor White
}
Write-Host ""
Write-Host ("  ✔ Concluído. Espaço liberado agora: {0}" -f (Tam $liberado)) -ForegroundColor White
Write-Host ""
