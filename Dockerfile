FROM nginxinc/nginx-unprivileged:stable-alpine@sha256:f5116ed4606f3eb015dd4a8e28cb9b351476dc0ad4bc6e9f93b19cec130cdf03

ARG REVISION=local
LABEL org.opencontainers.image.revision=$REVISION

USER root
COPY deploy/nginx-container.conf /etc/nginx/conf.d/default.conf
COPY index.html styles.css radio.js /usr/share/nginx/html/
COPY assets/ /usr/share/nginx/html/assets/
RUN printf '%s\n' "$REVISION" > /usr/share/nginx/html/revision.txt

USER 101
