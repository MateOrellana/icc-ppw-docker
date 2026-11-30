FROM nginx:1.30.8-alpine3.24

COPY nginx.conf /etc/nginx/nginx.conf
COPY --chown=nginx:nginx index.html app.js estilos.css /usr/share/nginx/html/

RUN mkdir -p /tmp/nginx/client_temp /tmp/nginx/proxy_temp \
             /tmp/nginx/fastcgi_temp /tmp/nginx/uwsgi_temp /tmp/nginx/scgi_temp \
    && chown -R nginx:nginx /tmp/nginx

USER nginx
EXPOSE 8080
ENTRYPOINT ["nginx"]
CMD ["-g", "daemon off;"]
