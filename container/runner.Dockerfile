FROM docker.io/library/alpine:3.22 as runner
RUN apk add xfsprogs-extra e2fsprogs-extra util-linux --no-cache
