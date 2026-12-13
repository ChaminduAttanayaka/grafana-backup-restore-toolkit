#!/usr/bin/env bats
# Input validation tests. They run without a Grafana server.

setup() {
  SCRIPTS="$BATS_TEST_DIRNAME/../scripts"
  unset GRAFANA_URL GRAFANA_TOKEN NEW_GRAFANA_URL NEW_GRAFANA_TOKEN BACKUP_DIR \
        GRAFANA_ADMIN_USER GRAFANA_ADMIN_PASSWORD
}

@test "backup fails when GRAFANA_URL is missing" {
  run bash "$SCRIPTS/grafana-backup.sh"
  [ "$status" -eq 1 ]
  [[ "$output" == *"GRAFANA_URL"* ]]
}

@test "backup fails when GRAFANA_TOKEN is missing" {
  GRAFANA_URL="http://localhost:3000" run bash "$SCRIPTS/grafana-backup.sh"
  [ "$status" -eq 1 ]
  [[ "$output" == *"GRAFANA_TOKEN"* ]]
}

@test "restore fails when NEW_GRAFANA_URL is missing" {
  run bash "$SCRIPTS/grafana-restore.sh"
  [ "$status" -eq 1 ]
  [[ "$output" == *"NEW_GRAFANA_URL"* ]]
}

@test "restore fails when BACKUP_DIR does not exist" {
  NEW_GRAFANA_URL="http://localhost:3000" NEW_GRAFANA_TOKEN="x" BACKUP_DIR="/nonexistent" \
    run bash "$SCRIPTS/grafana-restore.sh"
  [ "$status" -eq 1 ]
  [[ "$output" == *"BACKUP_DIR not found"* ]]
}

@test "user backup fails when admin password is missing" {
  GRAFANA_URL="http://localhost:3000" GRAFANA_ADMIN_USER="admin" \
    run bash "$SCRIPTS/grafana-user-backup.sh"
  [ "$status" -eq 1 ]
  [[ "$output" == *"GRAFANA_ADMIN_PASSWORD"* ]]
}
