#!/usr/bin/env bash
set -euo pipefail
image=$1
volume=$(docker volume create)
name=profile-test-$$
cleanup() {
    docker logs "$name" 2>&1 | tail -30 || true
    docker rm -f "$name" >/dev/null 2>&1 || true
    docker volume rm "$volume"
}
trap cleanup EXIT
run_server() {
    docker run --init --name "$name" -d --hostname "$1" -v "$volume:/data" -p 127.0.0.1:4567:4567 "$image"
    for attempt in {1..120}; do
        if docker logs "$name" 2>&1 | grep 'CEF will start' >/dev/null && curl -fsS http://127.0.0.1:4567/health; then
            node orangepi/webview.mjs
            docker exec "$name" sh -ec 'test "$(readlink /data/cache/kcef/SingletonLock)" = "$(cat /data/.suwayomi-full.owner)"'
            return
        fi
        sleep 2
    done
    exit 1
}
reject() {
    if output=$(timeout 20 docker run --rm -v "$volume:/data" "$image" 2>&1); then exit 1; fi
    grep -F "$1" <<<"$output"
}
run_server first
docker exec "$name" sh -c 'echo persistent > /data/cache/kcef/profile-test'
reject "Full profile already in use"
docker stop -t 60 "$name"
docker rm "$name"
run_server second
docker kill "$name"
docker rm "$name"
run_server third
docker exec "$name" grep persistent /data/cache/kcef/profile-test
docker kill "$name"
docker rm "$name"
docker run --rm -v "$volume:/data" --entrypoint sh "$image" -ec 'cd /data/cache/kcef; ln -sfn unrelated-123 SingletonLock'
reject "Unknown Chromium profile owner"
docker run --rm -v "$volume:/data" --entrypoint sh "$image" -ec 'test "$(readlink /data/cache/kcef/SingletonLock)" = unrelated-123'
