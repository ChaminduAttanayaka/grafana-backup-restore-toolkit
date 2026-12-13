#!/usr/bin/env bash
# Errexit (-e) is intentionally not set: the script keeps going when a single
# dashboard, folder or datasource fails, counts the failure and reports it in
# the summary. Arithmetic like ((count+=1)) also returns non-zero when the
# count starts at 0, which would abort the run under -e.
set -uo pipefail

GRAFANA_URL="${GRAFANA_URL:-}"
GRAFANA_TOKEN="${GRAFANA_TOKEN:-}"
BACKUP_ROOT="${BACKUP_ROOT:-./grafana-backups}"
GRAFANA_INSECURE_SKIP_VERIFY="${GRAFANA_INSECURE_SKIP_VERIFY:-false}"

TIMESTAMP="$(date '+%Y%m%d-%H%M%S')"
BACKUP_NAME="grafana-backup-${TIMESTAMP}"
BACKUP_DIR="${BACKUP_ROOT}/${BACKUP_NAME}"
ZIP_FILE="${BACKUP_ROOT}/${BACKUP_NAME}.zip"

for cmd in curl jq zip; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "ERROR: missing required command: $cmd" >&2; exit 1; }
done

[[ -n "$GRAFANA_URL" ]] || { echo 'ERROR: set GRAFANA_URL, e.g. export GRAFANA_URL="http://localhost:3000"' >&2; exit 1; }
[[ -n "$GRAFANA_TOKEN" ]] || { echo 'ERROR: set GRAFANA_TOKEN' >&2; exit 1; }

GRAFANA_URL="${GRAFANA_URL%/}"
CURL_OPTS=(--silent --show-error --fail --connect-timeout 15 --max-time 120 -H "Authorization: Bearer ${GRAFANA_TOKEN}" -H "Accept: application/json")
[[ "$GRAFANA_INSECURE_SKIP_VERIFY" == "true" ]] && CURL_OPTS+=(-k)

api_get() { curl "${CURL_OPTS[@]}" "${GRAFANA_URL}$1"; }
safe_name() { echo "$1" | sed 's#[/\\:*?"<>|]#_#g' | tr ' ' '_' | cut -c1-150; }

mkdir -p "$BACKUP_DIR"/{dashboards,folders,datasources,alerting,metadata}

echo "=== Grafana Backup ==="
echo "Grafana: $GRAFANA_URL"
echo "Backup : $BACKUP_DIR"

api_get "/api/health" | jq '.' > "$BACKUP_DIR/metadata/grafana-health.json"
GRAFANA_VERSION="$(jq -r '.version // "unknown"' "$BACKUP_DIR/metadata/grafana-health.json")"

DASHBOARD_LIST="$BACKUP_DIR/metadata/dashboard-search.json"
api_get "/api/search?type=dash-db&limit=5000" | jq '.' > "$DASHBOARD_LIST"
DASHBOARD_COUNT="$(jq 'length' "$DASHBOARD_LIST")"
DASHBOARD_SUCCESS=0
DASHBOARD_FAILED=0
while IFS=$'\t' read -r DASH_UID DASH_TITLE; do
  [[ -n "$DASH_UID" ]] || continue
  OUT="$BACKUP_DIR/dashboards/$(safe_name "$DASH_TITLE")-${DASH_UID}.json"
  if api_get "/api/dashboards/uid/${DASH_UID}" | jq '.' > "$OUT"; then
    ((DASHBOARD_SUCCESS+=1))
    echo "[OK] dashboard: $DASH_TITLE"
  else
    ((DASHBOARD_FAILED+=1)); rm -f "$OUT"; echo "[WARN] dashboard failed: $DASH_TITLE"
  fi
done < <(jq -r '.[] | [.uid,.title] | @tsv' "$DASHBOARD_LIST")

FOLDER_LIST="$BACKUP_DIR/metadata/folder-search.json"
api_get "/api/search?type=dash-folder&limit=5000" | jq '.' > "$FOLDER_LIST"
FOLDER_COUNT="$(jq 'length' "$FOLDER_LIST")"
FOLDER_SUCCESS=0
while IFS=$'\t' read -r FOLDER_UID FOLDER_TITLE; do
  [[ -n "$FOLDER_UID" ]] || continue
  OUT="$BACKUP_DIR/folders/$(safe_name "$FOLDER_TITLE")-${FOLDER_UID}.json"
  if api_get "/api/folders/${FOLDER_UID}" | jq '.' > "$OUT"; then
    ((FOLDER_SUCCESS+=1)); echo "[OK] folder: $FOLDER_TITLE"
  else
    rm -f "$OUT"; echo "[WARN] folder failed: $FOLDER_TITLE"
  fi
done < <(jq -r '.[] | [.uid,.title] | @tsv' "$FOLDER_LIST")

DATASOURCE_FILE="$BACKUP_DIR/datasources/all-datasources.json"
if api_get "/api/datasources" | jq '.' > "$DATASOURCE_FILE"; then
  DATASOURCE_COUNT="$(jq 'length' "$DATASOURCE_FILE")"
  while IFS=$'\t' read -r DS_UID DS_NAME; do
    [[ -n "$DS_UID" ]] || continue
    jq --arg uid "$DS_UID" '.[] | select(.uid == $uid)' "$DATASOURCE_FILE" > "$BACKUP_DIR/datasources/$(safe_name "$DS_NAME")-${DS_UID}.json"
    echo "[OK] datasource: $DS_NAME"
  done < <(jq -r '.[] | [.uid,.name] | @tsv' "$DATASOURCE_FILE")
else
  DATASOURCE_COUNT=0
fi

ALERT_COUNT=0
if api_get "/api/v1/provisioning/alert-rules" | jq '.' > "$BACKUP_DIR/alerting/alert-rules.json"; then
  ALERT_COUNT="$(jq 'length' "$BACKUP_DIR/alerting/alert-rules.json" 2>/dev/null || echo 0)"
else
  rm -f "$BACKUP_DIR/alerting/alert-rules.json"
fi

CONTACT_COUNT=0
if api_get "/api/v1/provisioning/contact-points" | jq '.' > "$BACKUP_DIR/alerting/contact-points.json"; then
  CONTACT_COUNT="$(jq 'length' "$BACKUP_DIR/alerting/contact-points.json" 2>/dev/null || echo 0)"
else
  rm -f "$BACKUP_DIR/alerting/contact-points.json"
fi

api_get "/api/v1/provisioning/policies" | jq '.' > "$BACKUP_DIR/alerting/notification-policies.json" 2>/dev/null || rm -f "$BACKUP_DIR/alerting/notification-policies.json"
api_get "/api/v1/provisioning/templates" | jq '.' > "$BACKUP_DIR/alerting/notification-templates.json" 2>/dev/null || rm -f "$BACKUP_DIR/alerting/notification-templates.json"
api_get "/api/v1/provisioning/mute-timings" | jq '.' > "$BACKUP_DIR/alerting/mute-timings.json" 2>/dev/null || rm -f "$BACKUP_DIR/alerting/mute-timings.json"

cat > "$BACKUP_DIR/metadata/backup-info.txt" <<META
Grafana Backup
==============
Timestamp: ${TIMESTAMP}
Grafana version: ${GRAFANA_VERSION}
Dashboards discovered: ${DASHBOARD_COUNT}
Dashboards exported: ${DASHBOARD_SUCCESS}
Dashboard failures: ${DASHBOARD_FAILED}
Folders discovered: ${FOLDER_COUNT}
Folders exported: ${FOLDER_SUCCESS}
Datasources: ${DATASOURCE_COUNT}
Grafana alert rules: ${ALERT_COUNT}
Contact points: ${CONTACT_COUNT}

Important: secure datasource values such as passwords, API tokens, OAuth secrets,
private keys, and secure headers are not exported in plaintext by Grafana APIs.
META

(cd "$BACKUP_DIR" && find . -type f | sort > manifest.txt)
(cd "$BACKUP_ROOT" && zip -rq "${BACKUP_NAME}.zip" "$BACKUP_NAME")

echo
echo "=== Backup Complete ==="
echo "Version    : $GRAFANA_VERSION"
echo "Dashboards : $DASHBOARD_SUCCESS/$DASHBOARD_COUNT"
echo "Folders    : $FOLDER_SUCCESS/$FOLDER_COUNT"
echo "Datasources: $DATASOURCE_COUNT"
echo "Alerts     : $ALERT_COUNT"
echo "Contacts   : $CONTACT_COUNT"
echo "ZIP        : $ZIP_FILE"
