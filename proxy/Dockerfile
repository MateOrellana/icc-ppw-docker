FROM nginx:1.30.8-alpine3.24

COPY nginx.conf.template /etc/nginx/nginx.conf.template
COPY entrypoint.sh /usr/local/bin/campusbite-proxy

RUN mkdir -p /tmp/nginx/client_temp /tmp/nginx/proxy_temp \
             /tmp/nginx/fastcgi_temp /tmp/nginx/uwsgi_temp /tmp/nginx/scgi_temp \
    && chown -R nginx:nginx /tmp/nginx

USER nginx
EXPOSE 8080
ENTRYPOINT ["sh", "/usr/local/bin/campusbite-proxy"]
