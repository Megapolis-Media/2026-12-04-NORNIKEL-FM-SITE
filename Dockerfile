FROM node:24-bookworm-slim@sha256:dc26ae92c9fb15cf6b1d63e20f0944b2efe0f115b20e00be48fb23fceb061c54 AS support

WORKDIR /app
COPY package.json pnpm-lock.yaml ./
RUN corepack enable && pnpm install --prod --frozen-lockfile --ignore-scripts
COPY server/ ./server/
ARG REVISION=local
LABEL org.opencontainers.image.revision=$REVISION
ENV NODE_ENV=production
USER node
EXPOSE 8081
CMD ["node", "server/support.mjs"]

FROM node:24-bookworm-slim@sha256:dc26ae92c9fb15cf6b1d63e20f0944b2efe0f115b20e00be48fb23fceb061c54 AS admin

WORKDIR /app
RUN install -d -o node -g node -m 0700 /app/data
COPY metrika/ ./metrika/
ARG REVISION=local
LABEL org.opencontainers.image.revision=$REVISION
ENV NODE_ENV=production NORNICKEL_ADMIN_HOST=0.0.0.0 NORNICKEL_ADMIN_DATA_DIR=/app/data
USER node
EXPOSE 8082
CMD ["node", "metrika/server.mjs"]

FROM nginxinc/nginx-unprivileged:stable-alpine@sha256:f5116ed4606f3eb015dd4a8e28cb9b351476dc0ad4bc6e9f93b19cec130cdf03 AS web

ARG REVISION=local
LABEL org.opencontainers.image.revision=$REVISION

USER root
COPY deploy/nginx-container.conf /etc/nginx/conf.d/default.conf
COPY index.html styles.css radio.js metrika.js support-init.js support-widget.js support-colors.js /usr/share/nginx/html/
COPY assets/ /usr/share/nginx/html/assets/
RUN printf '%s\n' "$REVISION" > /usr/share/nginx/html/revision.txt

USER 101
