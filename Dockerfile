FROM ruby:4.0.7-alpine3.23 AS ruby-builder

# https://github.com/jekyll/jekyll/issues/7801
ENV BUNDLE_FORCE_RUBY_PLATFORM=true

RUN apk add --no-cache \
    build-base \
    libffi-dev

WORKDIR /root/build
COPY Gemfile Gemfile.lock ./

RUN bundle install


FROM ruby-builder AS jekyll-builder

# Build from the whole repo (filtered by .dockerignore), the same way the
# GitHub Actions workflow builds from its checkout. Jekyll copies static
# files (img/, js/, stylesheets/, favicon.ico etc.) into _site itself.
COPY . .

RUN JEKYLL_ENV=production bundle exec jekyll build


FROM node:24.21.0-alpine3.23 AS node-builder

WORKDIR /home/node

RUN apk add --no-cache \
    build-base \
    python3

COPY package-lock.json package.json ./
RUN npm install

FROM node-builder AS tina-builder

WORKDIR /home/node

COPY tina tina

RUN --mount=type=secret,id=env,target=/home/node/.env \
    if [ -f /home/node/.env ]; then \
        export $(grep -v '^#' /home/node/.env | xargs); \
    fi && \
    npx tinacms build --skip-search-index --noTelemetry --skip-indexing --skip-cloud-checks


FROM nginx:alpine3.23-slim AS http-server

WORKDIR /usr/share/nginx/html

COPY --from=jekyll-builder /root/build/_site .
COPY --from=tina-builder /home/node/admin admin


FROM ruby-builder AS github-builder

LABEL org.opencontainers.image.source=https://github.com/zen-ireland/zenireland.github.io

RUN apk add --no-cache git tar

COPY --from=tina-builder /home/node/admin admin
# /root/build, ownded by root


FROM github-builder AS github-builder-run

RUN bundle exec jekyll build
