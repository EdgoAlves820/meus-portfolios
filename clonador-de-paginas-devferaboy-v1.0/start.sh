#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

# Ambiente virtual próprio: evita o erro "externally-managed-environment"
# (PEP 668) do Python do sistema em Debian/Ubuntu e o pip de outro Python.
if [ ! -x ".venv/bin/python" ]; then
  python3 -m venv .venv
fi
.venv/bin/python -m pip install --disable-pip-version-check -r requirements.txt
.venv/bin/python -m playwright install chromium || true
# Em Linux, se faltar biblioteca de sistema do Chromium, tente:
#   sudo .venv/bin/python -m playwright install-deps chromium
exec .venv/bin/python -m uvicorn app:app --host "${HOST:-127.0.0.1}" --port "${PORT:-8000}"
