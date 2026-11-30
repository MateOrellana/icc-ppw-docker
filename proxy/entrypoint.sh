set -eu

: "${API_PORT:=8000}"
: "${NOTIFICACIONES_PORT:=9003}"

sed \
  -e "s/__API_PORT__/${API_PORT}/g" \
  -e "s/__NOTIFICACIONES_PORT__/${NOTIFICACIONES_PORT}/g" \
  /etc/nginx/nginx.conf.template > /tmp/nginx.conf

exec nginx -c /tmp/nginx.conf -g 'daemon off;'
