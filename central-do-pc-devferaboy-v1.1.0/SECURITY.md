# Segurança

A Central do Pc roda localmente e o painel escuta somente em `127.0.0.1`. A restauração da quarentena do Anti-PUP, quando elevada, lê somente a quarentena do sistema em `ProgramData` (pasta restrita a administradores) e valida cada item do manifesto contra uma lista permitida antes de agir; a quarentena do usuário nunca é lida com elevação.

Se encontrar um problema de segurança, não publique dados pessoais, relatórios, logs com caminhos do seu computador nem capturas com informações privadas em uma issue pública. Descreva o problema de forma resumida e aguarde o contato do mantenedor.

Baixe o projeto somente do repositório oficial e confira o conteúdo antes de executar scripts com permissão de administrador.
