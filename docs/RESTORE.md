# Restore Guide

## Safety Model

The restore script is create-only for conflicting resources:

- same datasource name -> skip
- same datasource UID -> skip
- same folder title -> skip
- same folder UID -> skip
- same dashboard title -> skip
- same dashboard UID -> skip

The script does not intentionally overwrite or merge existing resources.

## 1. Configure destination

```bash
export NEW_GRAFANA_URL="http://localhost:3000"
export NEW_GRAFANA_TOKEN="YOUR_DESTINATION_SERVICE_ACCOUNT_TOKEN"
export BACKUP_DIR="./grafana-backups/grafana-backup-YYYYMMDD-HHMMSS"
```

## 2. Dry run

```bash
export DRY_RUN=true
export RESTORE_ALERTING=false
./scripts/grafana-restore.sh
```

Review the CREATED / SKIPPED / FAILED report.

## 3. Perform restore

```bash
export DRY_RUN=false
./scripts/grafana-restore.sh
```

## Datasource UID Remapping

If the backup contains a datasource named `Prometheus` with one UID, but the destination already has a datasource with the same name and another UID, the datasource is skipped and dashboard payloads are remapped to the destination UID.

This does not modify the existing destination datasource.

## Datasource Credentials

Re-enter or provision datasource secrets separately after restore.
