# Segurança

O Clonador de Páginas roda localmente e o painel escuta somente em `127.0.0.1` por padrão. O token da extensão e os clones gerados ficam na sua máquina — nunca publique a pasta `jobs/`, o arquivo `.import_token` nem clones com dados privados em um repositório ou issue pública.

Se encontrar um problema de segurança, não publique dados pessoais, tokens, cookies ou capturas com informações privadas em uma issue pública. Descreva o problema de forma resumida e aguarde o contato do mantenedor.

Baixe o projeto somente do repositório oficial e confira o conteúdo antes de executar os arquivos `.bat`.

## Rede local e variáveis de ambiente

- `HOST` fora do loopback (ex.: `0.0.0.0`) só inicia com `CLONEAGENT_API_KEY` definida; sem chave, o servidor se recusa a subir.
- O header `Host` é validado contra `localhost`, `127.0.0.1`, `::1` e os hosts de `CLONEAGENT_ALLOWED_HOSTS` (separados por vírgula). Isso impede DNS rebinding de ler o token da extensão em `/api/config`.
- Arquivos do clone são servidos com `Content-Security-Policy: sandbox` (HTML mantém `allow-same-origin`/`allow-scripts` conforme o modo JS), então um SVG malicioso não executa script na origem da API.
- URLs clonadas que resolvem para IPs não-globais (incluindo CGNAT `100.64.0.0/10`) são bloqueadas como SSRF.
