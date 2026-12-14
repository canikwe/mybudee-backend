# syntax=docker/dockerfile:1
# check=skip=InvalidDefaultArgInFrom

# Container images of the myBudee API.
#
#   base  The API on its own, production-style: production gems only, no
#         specs, no database. Nothing deploys it yet (Heroku builds with
#         buildpacks). It is here so a containerized deploy can build it, and
#         so the e2e image stays a thin layer on top of what would be deployed.
#   e2e   base plus the test gems, a bundled Postgres and spec/e2e/seed.rb, for
#         other repos' end-to-end tests. CI publishes it as
#         ghcr.io/canikwe/mybudee-api. The contract is in docs/e2e-image.md.
#
# Ruby comes from .ruby-version, the e2e stage's Postgres from
# .postgres-version and the gems from Gemfile.lock, so none needs an edit here:
#
#   docker build --platform linux/amd64 --target e2e \
#     --build-arg RUBY_VERSION="$(cat .ruby-version)" \
#     --build-arg POSTGRES_MAJOR="$(cat .postgres-version)" -t mybudee-api:e2e .
#
# linux/amd64 only: Gemfile.lock lists x86_64-linux but not aarch64-linux.

# No default: the version comes from .ruby-version.
ARG RUBY_VERSION

# OS packages, user and settings shared by every stage.
FROM ruby:${RUBY_VERSION}-slim AS runtime
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update -qq \
 && apt-get install -y --no-install-recommends libpq5 \
 && rm -rf /var/lib/apt/lists/* \
 && groupadd --gid 1000 rails \
 && useradd --uid 1000 --gid rails --create-home rails
WORKDIR /app
ENV BUNDLE_DEPLOYMENT=1 \
    BUNDLE_PATH=/usr/local/bundle \
    BUNDLE_WITHOUT=development:test \
    RAILS_ENV=production

# Compiles the production gems. Only Gemfile and Gemfile.lock are copied, so
# this layer is rebuilt only when they change.
FROM runtime AS gems
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update -qq \
 && apt-get install -y --no-install-recommends build-essential git libpq-dev \
 && rm -rf /var/lib/apt/lists/*
COPY Gemfile Gemfile.lock ./
RUN bundle install --jobs 4 --retry 3 \
 && rm -rf "$BUNDLE_PATH"/ruby/*/cache

# The app's files without the specs.
FROM runtime AS source
COPY . .
RUN rm -rf spec

FROM runtime AS base
COPY --from=gems /usr/local/bundle /usr/local/bundle
COPY --from=source --chown=rails:rails /app /app
USER rails
EXPOSE 3000
CMD ["bin/rails", "server", "-b", "0.0.0.0"]

# Adds the test gems to the production ones.
FROM gems AS e2e-gems
ENV BUNDLE_WITHOUT=development
RUN bundle install --jobs 4 --retry 3 \
 && rm -rf "$BUNDLE_PATH"/ruby/*/cache

FROM base AS e2e
USER root
ARG DEBIAN_FRONTEND=noninteractive

# Postgres from apt.postgresql.org, at production's major version. No
# default: the version comes from .postgres-version, which CI's RSpec job
# reads too.
ARG POSTGRES_MAJOR
RUN test -n "$POSTGRES_MAJOR" || { echo "Pass --build-arg POSTGRES_MAJOR=\"\$(cat .postgres-version)\"" >&2; exit 1; } \
 && apt-get update -qq \
 && apt-get install -y --no-install-recommends postgresql-common tini \
 && /usr/share/postgresql-common/pgdg/apt.postgresql.org.sh -y \
 && mkdir -p /etc/postgresql-common/createcluster.d \
 && echo 'create_main_cluster = false' > /etc/postgresql-common/createcluster.d/no-main-cluster.conf \
 && apt-get install -y --no-install-recommends "postgresql-${POSTGRES_MAJOR}" \
 && rm -rf /var/lib/apt/lists/* \
 && install -d -o rails -g rails /var/lib/mybudee-e2e

COPY --from=e2e-gems /usr/local/bundle /usr/local/bundle
COPY --chown=rails:rails spec/e2e/seed.rb spec/e2e/seed.rb

USER rails
ENV PATH=/usr/lib/postgresql/${POSTGRES_MAJOR}/bin:$PATH \
    PGDATA=/var/lib/mybudee-e2e/pgdata

# The database only lives as long as the container, and nothing outside the
# container connects to it: trust auth on 127.0.0.1, and no fsync.
RUN initdb --auth=trust --username=rails --encoding=UTF8 --locale=C.UTF-8 >/dev/null \
 && printf '%s\n' \
      "listen_addresses = '127.0.0.1'" \
      "unix_socket_directories = '/tmp'" \
      "fsync = off" \
      "synchronous_commit = off" \
      "full_page_writes = off" \
      >> "$PGDATA/postgresql.conf"

ENV RAILS_ENV=test \
    BUNDLE_WITHOUT=development \
    DATABASE_URL=postgres://rails@127.0.0.1:5432/mybudee_e2e \
    PORT=3001
EXPOSE 3001
ENTRYPOINT ["tini", "--", "bin/e2e-start"]
