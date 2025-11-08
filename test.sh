#!/bin/sh -x

need_helper="no"

if [ "x$(podman images -q kazimsarikaya/csi-sharedhostpath-|wc -l|tr -d ' ')" != "x2" ]; then
  need_helper="yes"
elif [ "x$1" == "xhelper" ] && [ "x$2" == "xforce" ]; then
  need_helper="yes"
fi

if [ "x$need_helper" == "xyes" ]; then
  podman build -f container/builder.Dockerfile -t kazimsarikaya/csi-sharedhostpath-builder
  podman build -f container/runner.Dockerfile -t kazimsarikaya/csi-sharedhostpath-runner
fi

rm -fr tmp/*
if [ "x$1" == "xrun" ]; then
  podman stop testdb
  while [ "x$(podman ps -a -f "name=testdb" -q|wc -l|tr -d ' ')" != "x0" ]; do
    sleep 0.5
  done

  podman network create testdbnet --subnet 172.18.0.0/24 || true
  podman run -d --name testdb --rm -e POSTGRES_USER=sharedhostpath  -e POSTGRES_PASSWORD=sharedhostpath --network testdbnet docker.io/library/postgres:12-alpine

  while podman exec testdb pg_isready -U sharedhostpath | grep "no response" >/dev/null 2>&1; do
    sleep 0.5
  done
fi

find . -maxdepth 1 -name "*.test" -delete
REV=$(git describe --long --tags --match='v*' --dirty 2>/dev/null || git rev-list -n1 HEAD)
NOW=$(date +'%Y-%m-%d_%T')
go mod tidy
go mod vendor
for pkg in `go list ./...`;
do
  go test -cover -c $pkg
done

if [ "x$1" == "xrun" ]; then
  for tf in $(find . -type f -name "*.test");
  do
    podman run --privileged -ti --rm -v $tf:/app/$tf -v ./tmp:/app/tmp --network testdbnet kazimsarikaya/csi-sharedhostpath-runner /app/$tf -test.coverprofile /app/tmp/cover.out -dataroot "./tmp/" -dsn "user=sharedhostpath password=sharedhostpath dbname=sharedhostpath port=5432 host=testdb sslmode=disable" -ginkgo.v -test.v -v ${VERBOSE:-5} || true
    go tool cover -html tmp/cover.out -o tmp/cover.html || true
  done
  podman rm -f testdb
  podman network rm testdbnet
  rm -f $tf
fi
