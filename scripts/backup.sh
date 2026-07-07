#!/usr/bin/env bash
set -euo pipefail

# Dumps the running hotelapp-db container into ./backups/<timestamp>.dump
# Uses pg_dump's custom format so it can be restored with pg_restore
# (also plays nicer with -j parallel restore if the db ever gets big).

CONTAINER_NAME="${DB_CONTAINER:-hotelapp-db}"
DB_USER="${DB_USER:-app_admin}"
DB_NAME="${DB_NAME:-hotelapp}"
BACKUP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/backups"

mkdir -p "$BACKUP_DIR"

timestamp=$(date +%Y%m%d_%H%M%S)
out_file="${BACKUP_DIR}/hotelapp_${timestamp}.dump"

echo "==> Backing up ${DB_NAME} from container ${CONTAINER_NAME}"
echo "==> Output: ${out_file}"

docker exec -t "$CONTAINER_NAME" pg_dump -U "$DB_USER" -d "$DB_NAME" -F c -f "/tmp/backup.dump"
docker cp "${CONTAINER_NAME}:/tmp/backup.dump" "$out_file"
docker exec -t "$CONTAINER_NAME" rm -f /tmp/backup.dump

echo "==> Done. Backup saved to $out_file"
ls -lh "$out_file"
