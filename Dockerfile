ARG ALPINE_VERSION=3.24
ARG GO_VERSION=1.27
ARG MARIADB_SERIES=11.4

FROM --platform=$BUILDPLATFORM golang:${GO_VERSION}-alpine${ALPINE_VERSION} AS build
ARG TARGETOS
ARG TARGETARCH
WORKDIR /src

COPY go.mod go.sum ./
RUN go mod download
COPY cmd/ cmd/
COPY internal/ internal/
RUN CGO_ENABLED=0 GOOS=${TARGETOS:-linux} GOARCH=${TARGETARCH} \
    go build -trimpath -ldflags='-s -w' -o /out/mariadb-backup-s3 ./cmd/mariadb-backup-s3

FROM mariadb:10.11.20@sha256:aed943ea1f5904cc600bc1459fb25fe09b1a4cf76b6c1ef9a65af57a8b9f1738 AS client-10.11
FROM mariadb:11.4.14@sha256:3142de550b6cd60c30636e2b260eb2f923fe10a5675e88dc86a8ea09eacda8c5 AS client-11.4
FROM mariadb:11.8.10@sha256:73c35e8483b56390cc98f8d6d9840244bd03c929aea7109490641b9389a18088 AS client-11.8
FROM mariadb:12.3.3@sha256:4aaf88b3106382c8c18e49f0cec60267be618fc22f858c4503afb2a2555afed3 AS client-12.3

FROM client-${MARIADB_SERIES} AS runtime-files
COPY src/install.sh /install.sh
RUN sh /install.sh && rm /install.sh
# Copy the client filesystem without retaining server layers or the database volume.
FROM scratch
COPY --from=runtime-files / /
COPY --from=build /out/mariadb-backup-s3 /usr/local/bin/mariadb-backup-s3

ENV MARIADB_DATABASE=''
ENV MARIADB_DATABASES=''
ENV MARIADB_BACKUP_ALL='false'
ENV MARIADB_DATABASES_EXCLUDE=''
ENV MARIADB_HOST=''
ENV MARIADB_PORT=3306
ENV MARIADB_USER=''
ENV MARIADB_PASSWORD=''
ENV MARIADB_DUMP_EXTRA_OPTS=''
ENV MARIADB_SSL_CA=''
ENV BACKUP_MODE='per-database'
ENV S3_ACCESS_KEY_ID=''
ENV S3_SECRET_ACCESS_KEY=''
ENV S3_BUCKET=''
ENV S3_REGION='us-west-1'
ENV S3_PREFIX='backup'
ENV S3_ENDPOINT=''
ENV S3_UPLOAD_PART_SIZE_MB=8
ENV SCHEDULE=''
ENV PASSPHRASE=''
ENV BACKUP_KEEP_DAYS=''
ENV BACKUP_FILENAME_MODE='timestamp'
ENV BACKUP_ALLOW_UNVERSIONED_OVERWRITE='false'

COPY --chmod=755 src/run.sh src/backup.sh src/restore.sh /
COPY LICENSE LICENSE.txt /usr/share/licenses/mariadb-backup-s3/

ENV HOME=/home/mariadb-backup
USER 10001:10001
CMD ["mariadb-backup-s3", "run"]
