#!/usr/bin/env sh
set -eu
repo_root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$repo_root"

if [ ! -f .env ]; then
    umask 077
    password=$(od -An -N32 -tx1 /dev/urandom | tr -d ' \n')
    cat > .env <<EOF
APP_PORT=8080
API_PORT=8000
DB_NAME=campusbite
DB_USER=campusbite
DB_PASSWORD=$password
DB_HOST=db
DB_PORT=5432
DB_CONNECT_TIMEOUT_SECONDS=5
CAJA_PORT=9001
COCINA_PORT=9002
COCINA_PREPARACION_SEGUNDOS=2
NOTIFICACIONES_PORT=9003
TCP_TIMEOUT_SECONDS=3
TCP_MAX_MESSAGE_BYTES=65536
RPC_TIMEOUT_SECONDS=15
NOTIFICACIONES_WS_TIMEOUT_SECONDS=3
EOF
    echo "Se creó .env con credenciales locales ignoradas por Git."
fi

docker compose up --build --detach --wait
