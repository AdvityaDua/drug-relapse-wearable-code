#!/bin/sh
# Local research demo only: a separate SQLite database and loopback ports.
set -eu
DASH_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BACKEND_DIR=$(CDPATH= cd -- "$DASH_DIR/.." && pwd)
cd "$BACKEND_DIR"
# Prefer the project virtualenv. The global site path makes the existing local
# scientific packages available if they have not yet been installed via uv.
VENV_SITE=$(.venv/bin/python -c 'import sysconfig; print(sysconfig.get_path("purelib"))')
GLOBAL_SITE=$(python3 -c 'import sysconfig; print(sysconfig.get_path("purelib"))')
export PYTHONPATH="$VENV_SITE:$GLOBAL_SITE${PYTHONPATH:+:$PYTHONPATH}"
.venv/bin/python -c 'import sklearn; assert sklearn.__version__ == "1.7.2", "Install project dependencies with uv sync (scikit-learn 1.7.2 required)"'
.venv/bin/python manage.py runserver 127.0.0.1:8766 --noreload --settings=backend.adarp_local_settings &
BACKEND_PID=$!
trap 'kill "$BACKEND_PID" 2>/dev/null || true' EXIT HUP INT TERM
cd "$DASH_DIR"
API_PROXY_TARGET=http://127.0.0.1:8766 ./node_modules/.bin/vite --host 127.0.0.1 --port 5176 --strictPort
