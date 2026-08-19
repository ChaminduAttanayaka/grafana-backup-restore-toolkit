# Examples

This directory intentionally contains no real Grafana backup data.

Example backup environment:

```bash
export GRAFANA_URL="http://localhost:3000"
export GRAFANA_TOKEN="YOUR_TOKEN"
./scripts/grafana-backup.sh
```

Example safe restore:

```bash
export NEW_GRAFANA_URL="http://localhost:3000"
export NEW_GRAFANA_TOKEN="YOUR_DESTINATION_TOKEN"
export BACKUP_DIR="./grafana-backups/grafana-backup-YYYYMMDD-HHMMSS"
export DRY_RUN=true
./scripts/grafana-restore.sh
```
