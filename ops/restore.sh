#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<EOF
Usage: $0 <s3-key-or-latest> [--namespace <ns>] [--bucket <s3-bucket>]
Restores the MySQL 8.4 database from an S3 backup archive.
Examples:
  $0 latest
  $0 mysql/mysql-campus-20261209T033800Z.sql.gz
EOF
}

if [[ $# -lt 1 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  [[ $# -lt 1 ]] && exit 1 || exit 0
fi

BACKUP_KEY="$1"
shift

NAMESPACE="${NAMESPACE:-dv-iassin-zinulla-5483}"
S3_BUCKET="${S3_BUCKET:-dv-iassin-zinulla-5483-backups}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --namespace) NAMESPACE="$2"; shift 2 ;;
    --bucket) S3_BUCKET="$2"; shift 2 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 1 ;;
  esac
done

command -v kubectl >/dev/null 2>&1 || { echo "Error: kubectl not found" >&2; exit 1; }
command -v aws >/dev/null 2>&1 || { echo "Error: aws cli not found" >&2; exit 1; }

if [[ "${BACKUP_KEY}" == "latest" ]]; then
  BACKUP_KEY="$(aws s3api list-objects-v2 --bucket "${S3_BUCKET}" --prefix "mysql/" \
    --query 'sort_by(Contents, &LastModified)[-1].Key' --output text)"
  if [[ -z "${BACKUP_KEY}" || "${BACKUP_KEY}" == "None" ]]; then
    echo "Error: no backups found in s3://${S3_BUCKET}/mysql/" >&2
    exit 1
  fi
fi

RESTORE_FILE="/tmp/restore-$(basename "${BACKUP_KEY}")"

echo "[1/3] Downloading s3://${S3_BUCKET}/${BACKUP_KEY}..."
aws s3 cp "s3://${S3_BUCKET}/${BACKUP_KEY}" "${RESTORE_FILE}"

echo "[2/3] Restoring archive into mysql-0 (namespace: ${NAMESPACE})..."
gunzip -c "${RESTORE_FILE}" | kubectl exec -i -n "${NAMESPACE}" mysql-0 -- sh -c \
  'mysql -u root -p"$MYSQL_ROOT_PASSWORD" campus'

echo "[3/3] Cleaning up temporary file..."
rm -f "${RESTORE_FILE}"
echo "Database restore from ${BACKUP_KEY} completed successfully."
