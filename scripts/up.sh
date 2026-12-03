#!/usr/bin/env sh
set -eu
repo_root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$repo_root"

new_password() {
    od -An -N32 -tx1 /dev/urandom | tr -d ' \n'
}

if [ ! -f .env ]; then
    umask 077
    password=$(new_password)
    cat > .env <<EOF_ENV
APP_PORT=8080
PROXY_PORT=8080
WEB_PORT=8080
API_REPLICAS=2
API_HOST=api
API_PORT=8000
WEB_HOST=web
CAJA_HOST=caja
CAJA_PORT=9001
COCINA_HOST=cocina
COCINA_PORT=9002
NOTIFICACIONES_HOST=notificaciones
NOTIFICACIONES_PORT=9003
DB_HOST=db
DB_PORT=5432
DB_NAME=campusbite
DB_USER=campusbite
DB_PASSWORD=$password
DB_CONNECT_TIMEOUT_SECONDS=5
COCINA_PREPARACION_SEGUNDOS=2
TCP_TIMEOUT_SECONDS=3
TCP_MAX_MESSAGE_BYTES=65536
RPC_TIMEOUT_SECONDS=15
NOTIFICACIONES_WS_TIMEOUT_SECONDS=3
EOF_ENV
    echo 'Se creó .env con una contraseña aleatoria local (no se sube a Git).'
else
    if ! grep -Eq '^DB_PASSWORD=.+$' .env; then
        password=$(new_password)
        if grep -q '^DB_PASSWORD=' .env; then
            awk -v password="$password" '
                BEGIN { replaced = 0 }
                /^DB_PASSWORD=/ { print "DB_PASSWORD=" password; replaced = 1; next }
                { print }
                END { if (!replaced) print "DB_PASSWORD=" password }
            ' .env > .env.tmp
            mv .env.tmp .env
        else
            printf '\nDB_PASSWORD=%s\n' "$password" >> .env
        fi
        chmod 600 .env
        echo 'Se generó DB_PASSWORD porque estaba ausente o vacío en .env.'
    fi
fi

docker compose up --build --detach --wait
