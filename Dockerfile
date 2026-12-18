FROM node:26.15.1 AS base

ENV PNPM_HOME="/pnpm"
ENV PATH="$PNPM_HOME:$PATH"
RUN npm install --global corepack@0.37.0 && corepack enable

FROM base AS builder

# Production uses the Chromium of the Alpine image.
ENV PUPPETEER_SKIP_DOWNLOAD="true"

COPY . /usr/src/app
WORKDIR /usr/src/app
RUN --mount=type=cache,id=pnpm,target=/pnpm/store pnpm install --frozen-lockfile

FROM builder AS backend-builder

WORKDIR /usr/src/app/packages/backend

RUN pnpm --filter @bbat/backend... run build
RUN --mount=type=cache,id=pnpm,target=/pnpm/store pnpm --filter @bbat/backend deploy /prod

FROM builder AS frontend-builder

ARG APP_URL
ENV VITE_APP_URL ${APP_URL}

RUN pnpm --filter @bbat/frontend... run build

FROM node:26.15.1-alpine AS alpine-node-base

RUN apk update && apk add chromium

# node-canvas dependencies
RUN apk add --no-cache --virtual .build-deps \
  gcompat \
  git \
  build-base \
  g++ \
  cairo-dev \
  jpeg-dev \
  pango-dev \
  giflib-dev \
  && apk add --no-cache --virtual .runtime-deps \
  cairo \
  jpeg \
  pango \
  giflib

ENV PUPPETEER_SKIP_DOWNLOAD true
ENV PUPPETEER_EXECUTABLE_PATH /usr/bin/chromium-browser

FROM alpine-node-base AS production-backend

ENV ASSET_PATH /app/assets

# Node 26 images no longer ship Yarn, but the deployment's migration
# initContainer runs `yarn migrate`.
RUN npm install --global yarn@1.22.22

COPY --from=backend-builder /prod /app
RUN mv /app/build/src /app/src
COPY --from=backend-builder /prod/node_modules /app/node_modules

WORKDIR /app

CMD ["yarn", "start"]

FROM alpine-node-base AS development

ENV PNPM_HOME="/pnpm"
ENV PATH="$PNPM_HOME:$PATH"
ENV ASSET_PATH /usr/src/app/packages/backend/assets

RUN apk add bash
RUN npm install --global corepack@0.37.0 && corepack enable

WORKDIR /usr/src/app
COPY . /usr/src/app
RUN --mount=type=cache,id=pnpm,target=/pnpm/store pnpm install
CMD ["sh", "-c", "pnpm run --recursive build && pnpm run --filter=@bbat/backend... --filter=@bbat/frontend... --recursive --stream --parallel start:dev"]

FROM nginx:1.31.11-alpine AS production-nginx 

COPY --from=frontend-builder /usr/src/app/packages/frontend/dist /usr/share/nginx/html
COPY ./packages/frontend/docker/nginx.conf /etc/nginx/nginx.conf
