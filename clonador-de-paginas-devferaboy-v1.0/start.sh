#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

# Não expor na rede sem chave de API.
HOST="${HOST:-127.0.0.1}"
case "$HOST" in
  127.*|localhost|::1) ;;
  *)
    if [ -z "${CLONEAGENT_API_KEY:-}" ]; then
      echo "[ERRO] HOST=$HOST expõe o Clonador fora deste computador, mas CLONEAGENT_API_KEY não foi definida." >&2
      echo "Defina CLONEAGENT_API_KEY (e CLONEAGENT_ALLOWED_HOSTS) ou use HOST=127.0.0.1." >&2
      exit 1
    fi
    ;;
esac
export HOST

# Ambiente virtual próprio: evita o erro "externally-managed-environment"
# (PEP 668) do Python do sistema em Debian/Ubuntu e o pip de outro Python.
if [ ! -x ".venv/bin/python" ]; then
  python3 -m venv .venv
fi
.venv/bin/python -m pip install --disable-pip-version-check -r requirements.txt
.venv/bin/python -m playwright install chromium || true
# Em Linux, se faltar biblioteca de sistema do Chromium, tente:
#   sudo .venv/bin/python -m playwright install-deps chromium
exec .venv/bin/python -m uvicorn app:app --host "$HOST" --port "${PORT:-8000}"
