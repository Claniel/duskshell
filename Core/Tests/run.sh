#!/bin/sh
# Runs all tests of this package on Linux, those against real servers too. Needs only Docker.
#   Tests/run.sh                    everything
#   Tests/run.sh --filter Tmux      only a part, as with `swift test`
#   KEEP=1 Tests/run.sh             leaves servers and images for the next run
# Nothing is published to the outside, the servers are only seen in their own network.
set -e
here=$(cd "$(dirname "$0")/.." && pwd)
image=${SWIFT_IMAGE:-swift:6.2-bookworm}
net=terminalcore-tests
cache=${CACHE:-$here/.build/linux}
mkdir -p "$cache/build" "$cache/packages"

for which in new old; do
  docker image inspect terminalcore-ssh-$which >/dev/null 2>&1 \
    || docker build -q -t terminalcore-ssh-$which "$here/Tests/servers/$which" >/dev/null
done
docker network inspect $net >/dev/null 2>&1 || docker network create $net >/dev/null
for which in new old; do
  docker container inspect terminalcore-ssh-$which >/dev/null 2>&1 && continue
  docker run -d --init --rm --name terminalcore-ssh-$which --network $net --network-alias ssh-$which \
    --cpus 2 --memory 1g terminalcore-ssh-$which >/dev/null
done
finish() {
  [ -n "$KEEP" ] && return
  docker rm -f terminalcore-ssh-new terminalcore-ssh-old >/dev/null 2>&1 || true
  docker network rm $net >/dev/null 2>&1 || true
  docker rmi terminalcore-ssh-new terminalcore-ssh-old >/dev/null 2>&1 || true
}
trap finish EXIT

swift_test() {
  docker run --rm --cpus 3 --memory 6g "$@"
}
swift_test --network $net -e SSH_NEW=ssh-new -e SSH_OLD=ssh-old \
  -v "$here:/package" -v "$cache/build:/build" -v "$cache/packages:/root/.cache" -w /package \
  "$image" nice -n 10 swift test --scratch-path /build -j 3 "$@"

# Once more without any network.
if [ $# -eq 0 ]; then
  swift_test --network none -e NO_NETWORK=1 \
    -v "$here:/package" -v "$cache/build:/build" -v "$cache/packages:/root/.cache" -w /package \
    "$image" nice -n 10 swift test --scratch-path /build --skip-build --filter FlightModeTests
fi
