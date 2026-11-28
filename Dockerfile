# Image published by the Release workflow with GoReleaser (see the dockers_v2
# section of .goreleaser.yaml). GoReleaser builds the binary and places it in
# the build context under the target platform, for example linux/amd64/ghoti,
# so this file only assembles the image.
#
# The base image is pinned by digest, Dependabot keeps it up to date.
FROM gcr.io/distroless/static-debian13:nonroot@sha256:8ce6dd87e9823c5b48dcfb2c8604714ccb351ce59607327bcc4957448da279b5

ARG TARGETPLATFORM

COPY ${TARGETPLATFORM}/ghoti /usr/bin/ghoti

# A small default configuration so `docker run` works without any setup. Mount
# your own file over it, or point --config somewhere else.
COPY docker/config.yaml /etc/ghoti/config.yaml

# The server default is localhost:9090, which cannot be reached from outside
# the container. Container logs are usually collected as JSON.
ENV GHOTI_ADDR=:9090 \
    GHOTI_LOG_FORMAT=json

EXPOSE 9090

ENTRYPOINT ["/usr/bin/ghoti"]
CMD ["run"]
