#!/bin/sh
set -eu

profile=${PROFILE:-lite}
if [ "$profile" = auto ]; then
    limit=$(cat /sys/fs/cgroup/memory.max 2>/dev/null || echo max)
    available=$(awk '/MemAvailable/ {print int($2/1024)}' /proc/meminfo)
    if [ "$limit" != max ] && [ "$((limit / 1048576))" -lt "$available" ]; then
        available=$((limit / 1048576))
    fi
    profile=lite
    if [ "$available" -ge 2800 ]; then
        profile=performance
    elif [ "$available" -ge 1500 ]; then
        profile=balanced
    fi
fi
case "$profile" in
    lite) heap=384m; sources=1 ;;
    balanced) heap=768m; sources=2 ;;
    performance) heap=1536m; sources=4 ;;
    *) echo "PROFILE must be auto, lite, balanced or performance" >&2; exit 1 ;;
esac

mkdir -p /data/tmp /data/downloads /data/backups /data/local
# Only evict regenerable thumbnails before the server starts.
thumbs=/data/tmp/Tachidesk/thumbnails
if [ -d "$thumbs" ]; then
    find "$thumbs" -type f -mtime +"${THUMBNAIL_DAYS:-14}" -delete
    budget=${THUMBNAIL_MIB:-128}
    used=$(du -sm "$thumbs" | cut -f1)
    if [ "$budget" -gt 0 ] && [ "$used" -gt "$budget" ]; then
        find "$thumbs" -type f -delete
    fi
fi
set -- -Xms96m "-Xmx${JAVA_HEAP:-$heap}" -XX:+ExitOnOutOfMemoryError \
    -Djava.io.tmpdir=/data/tmp -Duser.home=/data -Dsuwayomi.tachidesk.config.server.rootDir=/data \
    -Dsuwayomi.tachidesk.config.server.systemTrayEnabled=false \
    -Dsuwayomi.tachidesk.config.server.initialOpenInBrowserEnabled=false \
    "-Dsuwayomi.tachidesk.config.server.kcefEnabled=$WEBVIEW" \
    "-Dsuwayomi.tachidesk.config.server.maxSourcesInParallel=${MAX_SOURCES:-$sources}" \
    -Dsuwayomi.tachidesk.config.server.downloadsPath=/data/downloads \
    -Dsuwayomi.tachidesk.config.server.backupPath=/data/backups \
    -Dsuwayomi.tachidesk.config.server.localSourcePath=/data/local \
    "-Dsuwayomi.tachidesk.config.server.backupInterval=${BACKUP_DAYS:-1}" \
    "-Dsuwayomi.tachidesk.config.server.backupTTL=${BACKUP_RETENTION:-14}" \
    -jar /opt/server.jar

if [ -n "${DATABASE_URL:-}" ]; then
    set -- -Dsuwayomi.tachidesk.config.server.databaseType=POSTGRESQL \
        "-Dsuwayomi.tachidesk.config.server.databaseUrl=$DATABASE_URL" \
        -Dsuwayomi.tachidesk.config.server.databaseUsername=suwayomi \
        "-Dsuwayomi.tachidesk.config.server.databasePassword=${POSTGRES_PASSWORD:?Set POSTGRES_PASSWORD}" "$@"
fi

set -- java "$@"
if [ "$WEBVIEW" = true ]; then
    export DISPLAY=:99
    Xvfb "$DISPLAY" -screen 0 1280x720x24 -nolisten tcp &
    display_pid=$!
    for attempt in 1 2 3 4 5 6 7 8 9 10; do
        kill -0 "$display_pid"
        if [ -S /tmp/.X11-unix/X99 ]; then break; fi
        sleep 1
    done
    test -S /tmp/.X11-unix/X99
fi
exec "$@"
