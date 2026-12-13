#!/usr/bin/env bash
# Errexit (-e) is intentionally not set: the script keeps going when a single
# dashboard, folder or datasource fails, counts the failure and reports it in
# the summary. Arithmetic like ((count+=1)) also returns non-zero when the
# count starts at 0, which would abort the run under -e.
set -uo pipefail

NEW_GRAFANA_URL="${NEW_GRAFANA_URL:-}"
NEW_GRAFANA_TOKEN="${NEW_GRAFANA_TOKEN:-}"
BACKUP_DIR="${BACKUP_DIR:-}"
DRY_RUN="${DRY_RUN:-true}"
RESTORE_ALERTING="${RESTORE_ALERTING:-false}"

for cmd in curl jq; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "ERROR: missing required command: $cmd" >&2; exit 1; }
done
[[ -n "$NEW_GRAFANA_URL" ]] || { echo "ERROR: NEW_GRAFANA_URL is not set" >&2; exit 1; }
[[ -n "$NEW_GRAFANA_TOKEN" ]] || { echo "ERROR: NEW_GRAFANA_TOKEN is not set" >&2; exit 1; }
[[ -d "$BACKUP_DIR" ]] || { echo "ERROR: BACKUP_DIR not found: $BACKUP_DIR" >&2; exit 1; }

NEW_GRAFANA_URL="${NEW_GRAFANA_URL%/}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

api_get() { curl -sS --fail -H "Authorization: Bearer ${NEW_GRAFANA_TOKEN}" -H "Accept: application/json" "${NEW_GRAFANA_URL}$1"; }
api_post() { curl -sS --fail -X POST -H "Authorization: Bearer ${NEW_GRAFANA_TOKEN}" -H "Content-Type: application/json" --data-binary "@$2" "${NEW_GRAFANA_URL}$1"; }

created_ds=(); skipped_ds=(); failed_ds=()
created_folders=(); skipped_folders=(); failed_folders=()
created_dash=(); skipped_dash=(); failed_dash=()
created_contacts=(); skipped_contacts=(); failed_contacts=()

echo "=== Grafana Safe Restore ==="
echo "Destination: $NEW_GRAFANA_URL"
echo "Backup     : $BACKUP_DIR"
echo "Dry run    : $DRY_RUN"
echo "Policy     : same-name/same-UID resources are skipped; no overwrite/merge"

api_get "/api/health" > "$TMP_DIR/health.json"
api_get "/api/datasources" > "$TMP_DIR/existing-datasources.json"
api_get "/api/search?type=dash-folder&limit=5000" > "$TMP_DIR/existing-folders.json"
api_get "/api/search?type=dash-db&limit=5000" > "$TMP_DIR/existing-dashboards.json"
echo '{}' > "$TMP_DIR/datasource-map.json"
echo '{}' > "$TMP_DIR/folder-map.json"

DS_FILE="$BACKUP_DIR/datasources/all-datasources.json"
while IFS=$'\t' read -r OLD_UID NAME _TYPE; do
  [[ -n "$OLD_UID" ]] || continue
  existing_by_name="$(jq --arg name "$NAME" '[.[] | select(((.name//"")|ascii_downcase)==($name|ascii_downcase))][0] // empty' "$TMP_DIR/existing-datasources.json")"
  if [[ -n "$existing_by_name" ]]; then
    EXIST_UID="$(jq -r '.uid' <<<"$existing_by_name")"
    skipped_ds+=("$NAME | same name exists | existing UID=$EXIST_UID")
    jq --arg old "$OLD_UID" --arg new "$EXIST_UID" '. + {($old):$new}' "$TMP_DIR/datasource-map.json" > "$TMP_DIR/map2" && mv "$TMP_DIR/map2" "$TMP_DIR/datasource-map.json"
    continue
  fi
  existing_uid_name="$(jq -r --arg uid "$OLD_UID" '.[] | select(.uid==$uid) | .name' "$TMP_DIR/existing-datasources.json" | head -1)"
  if [[ -n "$existing_uid_name" ]]; then
    skipped_ds+=("$NAME | UID collision=$OLD_UID | existing name=$existing_uid_name")
    continue
  fi
  payload="$TMP_DIR/ds-${OLD_UID}.json"
  jq --arg uid "$OLD_UID" '.[] | select(.uid==$uid) | {name:.name,uid:.uid,type:.type,access:(.access//"proxy"),url:(.url//""),user:(.user//""),database:(.database//""),basicAuth:(.basicAuth//false),isDefault:(.isDefault//false),jsonData:(.jsonData//{})}' "$DS_FILE" > "$payload"
  jq --arg old "$OLD_UID" --arg new "$OLD_UID" '. + {($old):$new}' "$TMP_DIR/datasource-map.json" > "$TMP_DIR/map2" && mv "$TMP_DIR/map2" "$TMP_DIR/datasource-map.json"
  if [[ "$DRY_RUN" == "true" ]]; then
    created_ds+=("$NAME | UID=$OLD_UID | DRY-RUN")
  elif api_post "/api/datasources" "$payload" >/dev/null; then
    created_ds+=("$NAME | UID=$OLD_UID")
    api_get "/api/datasources" > "$TMP_DIR/existing-datasources.json"
  else
    failed_ds+=("$NAME | UID=$OLD_UID")
    jq --arg old "$OLD_UID" 'del(.[$old])' "$TMP_DIR/datasource-map.json" > "$TMP_DIR/map2" && mv "$TMP_DIR/map2" "$TMP_DIR/datasource-map.json"
  fi
done < <(jq -r '.[] | [.uid,.name,.type] | @tsv' "$DS_FILE")

for f in "$BACKUP_DIR"/folders/*.json; do
  [[ -e "$f" ]] || continue
  OLD_UID="$(jq -r '.uid // empty' "$f")"; TITLE="$(jq -r '.title // empty' "$f")"
  existing="$(jq --arg title "$TITLE" '[.[] | select(((.title//"")|ascii_downcase)==($title|ascii_downcase))][0] // empty' "$TMP_DIR/existing-folders.json")"
  if [[ -n "$existing" ]]; then
    EXIST_UID="$(jq -r '.uid' <<<"$existing")"
    skipped_folders+=("$TITLE | same name exists | existing UID=$EXIST_UID")
    jq --arg old "$OLD_UID" --arg new "$EXIST_UID" '. + {($old):$new}' "$TMP_DIR/folder-map.json" > "$TMP_DIR/fmap2" && mv "$TMP_DIR/fmap2" "$TMP_DIR/folder-map.json"
    continue
  fi
  existing_uid_title="$(jq -r --arg uid "$OLD_UID" '.[] | select(.uid==$uid) | .title' "$TMP_DIR/existing-folders.json" | head -1)"
  if [[ -n "$existing_uid_title" ]]; then skipped_folders+=("$TITLE | UID collision=$OLD_UID"); continue; fi
  payload="$TMP_DIR/folder-${OLD_UID}.json"; jq '{uid:.uid,title:.title}' "$f" > "$payload"
  if [[ "$DRY_RUN" == "true" ]]; then
    created_folders+=("$TITLE | UID=$OLD_UID | DRY-RUN")
    jq --arg old "$OLD_UID" --arg new "$OLD_UID" '. + {($old):$new}' "$TMP_DIR/folder-map.json" > "$TMP_DIR/fmap2" && mv "$TMP_DIR/fmap2" "$TMP_DIR/folder-map.json"
  elif api_post "/api/folders" "$payload" >/dev/null; then
    created_folders+=("$TITLE | UID=$OLD_UID")
    jq --arg old "$OLD_UID" --arg new "$OLD_UID" '. + {($old):$new}' "$TMP_DIR/folder-map.json" > "$TMP_DIR/fmap2" && mv "$TMP_DIR/fmap2" "$TMP_DIR/folder-map.json"
    api_get "/api/search?type=dash-folder&limit=5000" > "$TMP_DIR/existing-folders.json"
  else failed_folders+=("$TITLE | UID=$OLD_UID"); fi
done

for f in "$BACKUP_DIR"/dashboards/*.json; do
  [[ -e "$f" ]] || continue
  DASH_UID="$(jq -r '.dashboard.uid // empty' "$f")"; TITLE="$(jq -r '.dashboard.title // "Unknown"' "$f")"; OLD_FOLDER_UID="$(jq -r '.meta.folderUid // empty' "$f")"
  existing="$(jq --arg title "$TITLE" '[.[] | select(((.title//"")|ascii_downcase)==($title|ascii_downcase))][0] // empty' "$TMP_DIR/existing-dashboards.json")"
  if [[ -n "$existing" ]]; then skipped_dash+=("$TITLE | same name exists | existing UID=$(jq -r '.uid' <<<"$existing")"); continue; fi
  existing_uid_title="$(jq -r --arg uid "$DASH_UID" '.[] | select(.uid==$uid) | .title' "$TMP_DIR/existing-dashboards.json" | head -1)"
  if [[ -n "$existing_uid_title" ]]; then skipped_dash+=("$TITLE | UID collision=$DASH_UID"); continue; fi
  DEST_FOLDER_UID=""; [[ -n "$OLD_FOLDER_UID" ]] && DEST_FOLDER_UID="$(jq -r --arg uid "$OLD_FOLDER_UID" '.[$uid] // empty' "$TMP_DIR/folder-map.json")"
  payload="$TMP_DIR/dashboard-${DASH_UID}.json"
  jq --arg folder "$DEST_FOLDER_UID" '{dashboard:(.dashboard | .id=null),folderUid:$folder,overwrite:false,message:"Imported by safe Grafana migration"}' "$f" > "$payload"
  while IFS=$'\t' read -r OLD NEW; do
    [[ -n "$OLD" && -n "$NEW" && "$OLD" != "$NEW" ]] || continue
    jq --arg old "$OLD" --arg new "$NEW" 'walk(if type=="object" and has("uid") and .uid==$old then .uid=$new elif type=="string" and .==$old then $new else . end)' "$payload" > "$TMP_DIR/remap.json" && mv "$TMP_DIR/remap.json" "$payload"
  done < <(jq -r 'to_entries[] | [.key,.value] | @tsv' "$TMP_DIR/datasource-map.json")
  if [[ "$DRY_RUN" == "true" ]]; then created_dash+=("$TITLE | UID=$DASH_UID | DRY-RUN")
  elif api_post "/api/dashboards/db" "$payload" >/dev/null; then
    created_dash+=("$TITLE | UID=$DASH_UID")
    api_get "/api/search?type=dash-db&limit=5000" > "$TMP_DIR/existing-dashboards.json"
  else failed_dash+=("$TITLE | UID=$DASH_UID"); fi
done

if [[ "$RESTORE_ALERTING" == "true" && -f "$BACKUP_DIR/alerting/contact-points.json" ]]; then
  if api_get "/api/v1/provisioning/contact-points" > "$TMP_DIR/existing-contact-points.json" 2>/dev/null; then
    COUNT="$(jq 'length' "$BACKUP_DIR/alerting/contact-points.json")"
    for ((i=0;i<COUNT;i++)); do
      NAME="$(jq -r ".[${i}].name // empty" "$BACKUP_DIR/alerting/contact-points.json")"; [[ -n "$NAME" ]] || continue
      if jq -e --arg name "$NAME" '.[] | select(((.name//"")|ascii_downcase)==($name|ascii_downcase))' "$TMP_DIR/existing-contact-points.json" >/dev/null; then
        skipped_contacts+=("$NAME | same name exists"); continue
      fi
      payload="$TMP_DIR/contact-${i}.json"; jq ".[${i}]" "$BACKUP_DIR/alerting/contact-points.json" > "$payload"
      if [[ "$DRY_RUN" == "true" ]]; then created_contacts+=("$NAME | DRY-RUN")
      elif api_post "/api/v1/provisioning/contact-points" "$payload" >/dev/null; then created_contacts+=("$NAME"); else failed_contacts+=("$NAME"); fi
    done
  fi
fi

print_group() {
  local title="$1"; shift; local vals=("$@");
  echo "$title (${#vals[@]})"
  if [[ ${#vals[@]} -eq 0 ]]; then echo "  None"; else printf '  - %s\n' "${vals[@]}"; fi
}

echo
echo "=== Final Restore Report ==="
print_group "DATASOURCES CREATED/WOULD CREATE" "${created_ds[@]}"
print_group "DATASOURCES SKIPPED" "${skipped_ds[@]}"
print_group "DATASOURCES FAILED" "${failed_ds[@]}"
print_group "FOLDERS CREATED/WOULD CREATE" "${created_folders[@]}"
print_group "FOLDERS SKIPPED" "${skipped_folders[@]}"
print_group "FOLDERS FAILED" "${failed_folders[@]}"
print_group "DASHBOARDS CREATED/WOULD CREATE" "${created_dash[@]}"
print_group "DASHBOARDS SKIPPED" "${skipped_dash[@]}"
print_group "DASHBOARDS FAILED" "${failed_dash[@]}"
if [[ "$RESTORE_ALERTING" == "true" ]]; then
  print_group "CONTACT POINTS CREATED/WOULD CREATE" "${created_contacts[@]}"
  print_group "CONTACT POINTS SKIPPED" "${skipped_contacts[@]}"
  print_group "CONTACT POINTS FAILED" "${failed_contacts[@]}"
fi

echo
if [[ "$DRY_RUN" == "true" ]]; then
  echo "DRY RUN COMPLETE - no changes were made."
else
  echo "RESTORE COMPLETE - existing same-name/same-UID resources were not overwritten."
fi
