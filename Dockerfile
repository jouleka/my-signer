# syntax=docker/dockerfile:1
ARG RUBY_VERSION=3.4.5
FROM ruby:${RUBY_VERSION}-alpine AS base
WORKDIR /rails
ENV RAILS_ENV=production \
    BUNDLE_DEPLOYMENT=1 \
    BUNDLE_PATH=/usr/local/bundle \
    BUNDLE_WITHOUT=development:test \
    DISABLE_BOOTSNAP=1
RUN apk add --no-cache bash curl jemalloc libpq vips tzdata

FROM base AS build
RUN apk add --no-cache build-base git yaml-dev libpq-dev linux-headers pkgconf
COPY Gemfile Gemfile.lock ./
RUN bundle install
COPY . .
RUN RAILS_GROUPS=assets SECRET_KEY_BASE_DUMMY=1 ./bin/rails assets:precompile && \
    BUNDLE_WITHOUT=development:test:assets bundle clean --force && \
    rm -rf /usr/local/bundle/ruby/*/cache /rails/tmp/cache /rails/tmp/local_secret.txt

FROM base
ENV BUNDLE_WITHOUT=development:test:assets
RUN addgroup -g 1000 rails && adduser -D -u 1000 -G rails rails
COPY --from=build /usr/local/bundle /usr/local/bundle
COPY --from=build /rails /rails
RUN chown -R rails:rails db log storage tmp
USER 1000:1000
ENTRYPOINT ["/rails/bin/docker-entrypoint"]
EXPOSE 80
CMD ["./bin/thrust", "./bin/rails", "server"]
