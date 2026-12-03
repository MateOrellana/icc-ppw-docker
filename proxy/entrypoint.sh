set -eu

: "${API_HOST:=api}"
: "${API_PORT:=8000}"
: "${WEB_HOST:=web}"
: "${WEB_PORT:=8080}"
: "${PROXY_PORT:=8080}"
: "${NOTIFICACIONES_HOST:=notificaciones}"
: "${NOTIFICACIONES_PORT:=9003}"

sed \
  -e "s/__API_HOST__/${API_HOST}/g" \
  -e "s/__API_PORT__/${API_PORT}/g" \
  -e "s/__WEB_HOST__/${WEB_HOST}/g" \
  -e "s/__WEB_PORT__/${WEB_PORT}/g" \
  -e "s/__PROXY_PORT__/${PROXY_PORT}/g" \
  -e "s/__NOTIFICACIONES_HOST__/${NOTIFICACIONES_HOST}/g" \
  -e "s/__NOTIFICACIONES_PORT__/${NOTIFICACIONES_PORT}/g" \
  /etc/nginx/nginx.conf.template > /tmp/nginx.conf

exec nginx -c /tmp/nginx.conf -g 'daemon off;'
