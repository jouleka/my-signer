# syntax=docker/dockerfile:1
# Keep the production PostgreSQL binaries, glibc, locale archive and data format.
ARG POSTGRES_IMAGE=postgres:16@sha256:f992505e18f114c1e5102ac4dcf00f791b44462f6a423d899320f0bbf80e386f
FROM ${POSTGRES_IMAGE} AS build
COPY rootfs.sh /tmp/rootfs.sh
RUN bash /tmp/rootfs.sh

FROM scratch
COPY --from=build /runtime/ /
ENV PATH=/usr/lib/postgresql/16/bin:/usr/local/bin:/usr/bin:/bin \
    LANG=en_US.utf8 PG_MAJOR=16 PGDATA=/var/lib/postgresql/data
VOLUME /var/lib/postgresql/data
EXPOSE 5432
STOPSIGNAL SIGINT
ENTRYPOINT ["docker-entrypoint.sh"]
CMD ["postgres"]
