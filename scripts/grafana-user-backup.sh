#!/usr/bin/env bash
# Errexit (-e) is intentionally not set so that one failed API call does not
# stop the remaining exports; each step reports its own result instead.
set -uo pipefail

GRAFANA_URL="${GRAFANA_URL:-}"
GRAFANA_ADMIN_USER="${GRAFANA_ADMIN_USER:-}"
GRAFANA_ADMIN_PASSWORD="${GRAFANA_ADMIN_PASSWORD:-}"
OUTPUT_DIR="${OUTPUT_DIR:-./grafana-user-backup}"

for cmd in curl jq; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "ERROR: missing required command: $cmd" >&2; exit 1; }
done
[[ -n "$GRAFANA_URL" ]] || { echo "ERROR: GRAFANA_URL is not set" >&2; exit 1; }
[[ -n "$GRAFANA_ADMIN_USER" ]] || { echo "ERROR: GRAFANA_ADMIN_USER is not set" >&2; exit 1; }
[[ -n "$GRAFANA_ADMIN_PASSWORD" ]] || { echo "ERROR: GRAFANA_ADMIN_PASSWORD is not set" >&2; exit 1; }

GRAFANA_URL="${GRAFANA_URL%/}"
mkdir -p "$OUTPUT_DIR"

curl -sS --fail -u "$GRAFANA_ADMIN_USER:$GRAFANA_ADMIN_PASSWORD" "$GRAFANA_URL/api/admin/users" | jq '.' > "$OUTPUT_DIR/users.json"
curl -sS --fail -u "$GRAFANA_ADMIN_USER:$GRAFANA_ADMIN_PASSWORD" "$GRAFANA_URL/api/org/users" | jq '.' > "$OUTPUT_DIR/org-users.json"

jq -r '.[] | [.id,.name,.login,.email,.isAdmin,.isDisabled] | @tsv' "$OUTPUT_DIR/users.json" > "$OUTPUT_DIR/users.tsv"
jq -r '.[] | [.userId,.name,.login,.email,.role] | @tsv' "$OUTPUT_DIR/org-users.json" > "$OUTPUT_DIR/org-users.tsv"

echo "User metadata exported to: $OUTPUT_DIR"
echo "Passwords are not exported."
