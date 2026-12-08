#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<EOF
Usage: $0 [--url <base-url>]
Verifies /healthz, /readyz, /info, and /metrics endpoints of the Bike Sharing service.
Default URL: http://localhost:8000
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

BASE_URL="${BASE_URL:-http://localhost:8000}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --url) BASE_URL="$2"; shift 2 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 1 ;;
  esac
done

command -v curl >/dev/null 2>&1 || { echo "Error: curl not found" >&2; exit 1; }

check_endpoint() {
  local path="$1"
  local expected_code="${2:-200}"
  local code
  code="$(curl -sS -o /dev/null -w "%{http_code}" --max-time 5 "${BASE_URL}${path}")"
  if [[ "${code}" != "${expected_code}" ]]; then
    echo "FAIL: ${BASE_URL}${path} returned HTTP ${code} (expected ${expected_code})" >&2
    exit 1
  fi
  echo "OK:   ${BASE_URL}${path} -> HTTP ${code}"
}

check_endpoint "/healthz" 200
check_endpoint "/readyz" 200
check_endpoint "/info" 200
check_endpoint "/metrics" 200

echo "All health checks passed for ${BASE_URL}."
