#!/usr/bin/env bash
set -euo pipefail

# Restores a backup produced by backup.sh into a fresh database.
# By default it restores into a throwaway DB (hotelapp_restore_test) inside
# the same running container so you don't clobber your working data -
# pass RESTORE_DB_NAME=hotelapp if you actually want to overwrite it.

CONTAINER_NAME="${DB_CONTAINER:-hotelapp-db}"
DB_USER="${DB_USER:-app_admin}"
RESTORE_DB_NAME="${RESTORE_DB_NAME:-hotelapp_restore_test}"
BACKUP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/backups"

if [[ $# -lt 1 ]]; then
    echo "Usage: $0 <path-to-backup-file>"
    echo "   or: $0 latest   (restores the most recent backup in ./backups)"
    exit 1
fi

if [[ "$1" == "latest" ]]; then
    backup_file=$(ls -t "${BACKUP_DIR}"/hotelapp_*.dump 2>/dev/null | head -n1)
    if [[ -z "$backup_file" ]]; then
        echo "No backups found in ${BACKUP_DIR}"
        exit 1
    fi
else
    backup_file="$1"
fi

if [[ ! -f "$backup_file" ]]; then
    echo "Backup file not found: $backup_file"
    exit 1
fi

echo "==> Restoring $backup_file into database '${RESTORE_DB_NAME}'"

# drop + recreate so we're restoring into a genuinely fresh db each time
docker exec -t "$CONTAINER_NAME" psql -U "$DB_USER" -d postgres -c \
    "DROP DATABASE IF EXISTS ${RESTORE_DB_NAME};"
docker exec -t "$CONTAINER_NAME" psql -U "$DB_USER" -d postgres -c \
    "CREATE DATABASE ${RESTORE_DB_NAME};"

docker cp "$backup_file" "${CONTAINER_NAME}:/tmp/restore.dump"
docker exec -t "$CONTAINER_NAME" pg_restore -U "$DB_USER" -d "$RESTORE_DB_NAME" /tmp/restore.dump
docker exec -t "$CONTAINER_NAME" rm -f /tmp/restore.dump

echo "==> Restore complete. Verifying row counts in ${RESTORE_DB_NAME}:"
docker exec -t "$CONTAINER_NAME" psql -U "$DB_USER" -d "$RESTORE_DB_NAME" -c \
    "SELECT (SELECT count(*) FROM hotel_bookings) AS bookings, (SELECT count(*) FROM booking_events) AS events;"
