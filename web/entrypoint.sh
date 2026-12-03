set -eu
: "${WEB_PORT:=8080}"
sed "s/__WEB_PORT__/${WEB_PORT}/g" /etc/nginx/nginx.conf.template > /tmp/nginx.conf
exec nginx -c /tmp/nginx.conf -g 'daemon off;'
