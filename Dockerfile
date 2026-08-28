# Multi-stage build for iron-proxy, consumed by
# .github/workflows/docker-image.yaml. Each native-arch runner builds its own
# image and the workflow merges them into a multi-arch manifest on GHCR.
#
# For the upstream goreleaser release flow, see Dockerfile.release instead, which
# copies a pre-built binary rather than compiling from source.

FROM golang:1.26-alpine AS build
WORKDIR /src

# Download modules first so the layer is cached across source-only changes.
COPY go.mod go.sum ./
RUN go mod download

COPY . .

ARG VERSION=dev
ARG TARGETOS
ARG TARGETARCH
RUN CGO_ENABLED=0 GOOS=${TARGETOS} GOARCH=${TARGETARCH} \
    go build \
    -trimpath \
    -ldflags="-s -w -X github.com/ironsh/iron-proxy/internal/version.Version=${VERSION}" \
    -o /out/iron-proxy ./cmd/iron-proxy

FROM alpine:latest

# Run as a non-root user whose uid/gid the caller can pin (e.g. to match the
# ownership of a bind-mounted Unix socket directory). Reuse an existing
# group/user if the numeric id is already present in the base image.
ARG APP_UID=1000
ARG APP_GID=1000
RUN set -eux; \
    apk add --no-cache ca-certificates openssl; \
    if ! getent group "${APP_GID}" >/dev/null; then addgroup -g "${APP_GID}" app; fi; \
    if ! getent passwd "${APP_UID}" >/dev/null; then \
        adduser -D -H -u "${APP_UID}" -G "$(getent group "${APP_GID}" | cut -d: -f1)" app; \
    fi

COPY --from=build /out/iron-proxy /usr/local/bin/iron-proxy
USER ${APP_UID}:${APP_GID}
ENTRYPOINT ["iron-proxy"]
