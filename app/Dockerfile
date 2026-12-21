FROM nginx:1.31.11-alpine
ARG BUILD_SHA=unknown
COPY index.html /usr/share/nginx/html/
COPY nginx.conf /etc/nginx/nginx.conf
RUN sed -i "s/__BUILD_SHA__/${BUILD_SHA}/g" /etc/nginx/nginx.conf \
    && nginx -t && rm -rf /tmp/*
USER nginx
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=30s --start-period=5s --retries=3 CMD wget -q -O /dev/null http://127.0.0.1:8080/healthz || exit 1
CMD [ "nginx", "-g", "daemon off;"]
