#!/bin/sh
set -eu

case "${PROFILE:-lite}" in
    lite) heap=384m; sources=1 ;;
    balanced) heap=768m; sources=2 ;;
    performance) heap=1536m; sources=4 ;;
    *) echo "PROFILE must be lite, balanced or performance" >&2; exit 1 ;;
esac

mkdir -p /data/downloads /data/backups /data/local
set -- java -Xms96m "-Xmx${JAVA_HEAP:-$heap}" -XX:+ExitOnOutOfMemoryError \
    -Duser.home=/data -Dsuwayomi.tachidesk.config.server.rootDir=/data \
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

if [ "$WEBVIEW" = true ]; then
    exec xvfb-run -a "$@"
fi
exec "$@"
