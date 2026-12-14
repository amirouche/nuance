#!/bin/sh
# First stage of the image: install every stable Scheme this system
# supports into $NUANCE_PREFIX, with `nuance` already on PATH.
set -eu

apt-get update -q
# shellcheck disable=SC2046
apt-get install -qy --no-install-recommends $(nuance deps $(nuance available))
# shellcheck disable=SC2046
nuance install $(nuance available) || {
    tail -n 50 "$NUANCE_PREFIX"/log/*.log
    exit 1
}
rm -rf "$NUANCE_PREFIX/log" "$NUANCE_PREFIX/build"
sh "$(dirname "$0")/runtime-packages.sh" "$NUANCE_PREFIX" >"$NUANCE_PREFIX/runtime-packages"
