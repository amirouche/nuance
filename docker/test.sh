#!/bin/sh
# docker/test.sh IMAGE: every supported stable Scheme is installed in
# IMAGE and passes the self test there.
set -eu
cd "$(dirname "$0")/.."
docker run --rm -v "$PWD/tests:/src/tests:ro" -w /src -e NUANCE=/usr/local/bin/nuance "$1" sh -c '
    [ "$(nuance installed | wc -l)" -eq "$(nuance available | wc -l)" ] \
        || { echo "missing from the image:"; nuance installed; exit 1; }
    sh tests/selftest.sh'
