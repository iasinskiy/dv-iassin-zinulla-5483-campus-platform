#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<EOF
Usage: $0 [--namespace <ns>] [--bucket <s3-bucket>]
Creates a consistent MySQL 8.4 dump and uploads it to S3 (retention: 14 days).
Environment variables:
  NAMESPACE   Kubernetes namespace (default: dv-iassin-zinulla-5483)
  S3_BUCKET   Target S3 bucket (default: dv-iassin-zinulla-5483-backups)
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

NAMESPACE="${NAMESPACE:-dv-iassin-zinulla-5483}"
S3_BUCKET="${S3_BUCKET:-dv-iassin-zinulla-5483-backups}"
TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
DUMP_FILE="/tmp/mysql-campus-${TIMESTAMP}.sql.gz"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --namespace) NAMESPACE="$2"; shift 2 ;;
    --bucket) S3_BUCKET="$2"; shift 2 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 1 ;;
  esac
done

command -v kubectl >/dev/null 2>&1 || { echo "Error: kubectl not found" >&2; exit 1; }
command -v aws >/dev/null 2>&1 || { echo "Error: aws cli not found" >&2; exit 1; }

echo "[1/3] Dumping MySQL database from pod mysql-0 in namespace ${NAMESPACE}..."
kubectl exec -n "${NAMESPACE}" mysql-0 -- sh -c \
  'mysqldump -u root -p"$MYSQL_ROOT_PASSWORD" --single-transaction --routines --triggers campus' \
  | gzip > "${DUMP_FILE}"

if [[ ! -s "${DUMP_FILE}" ]]; then
  echo "Error: generated dump file ${DUMP_FILE} is empty" >&2
  rm -f "${DUMP_FILE}"
  exit 1
fi

echo "[2/3] Uploading ${DUMP_FILE} to s3://${S3_BUCKET}/mysql/..."
aws s3 cp "${DUMP_FILE}" "s3://${S3_BUCKET}/mysql/mysql-campus-${TIMESTAMP}.sql.gz" --sse AES256

echo "[3/3] Cleaning up temporary file..."
rm -f "${DUMP_FILE}"
echo "Backup completed successfully: s3://${S3_BUCKET}/mysql/mysql-campus-${TIMESTAMP}.sql.gz"
