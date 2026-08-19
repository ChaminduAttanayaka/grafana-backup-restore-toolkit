# Grafana Backup & Restore Toolkit

A Bash-based toolkit for backing up and safely restoring Grafana configuration through the Grafana HTTP API.

## Features

- Export dashboards
- Export folders
- Export datasource definitions
- Export Grafana-managed alerting configuration
- Export user metadata
- Create timestamped ZIP backups
- Dry-run restore mode
- Non-destructive restore behavior
- Same-name and same-UID duplicate detection
- Datasource UID remapping for imported dashboards
- Final CREATED / SKIPPED / FAILED report

## Repository Structure

```text
grafana-backup-restore-toolkit/
├── README.md
├── LICENSE
├── .gitignore
├── .env.example
├── scripts/
│   ├── grafana-backup.sh
│   ├── grafana-restore.sh
│   └── grafana-user-backup.sh
├── docs/
│   ├── BACKUP.md
│   ├── RESTORE.md
│   ├── USERS.md
│   └── SECURITY.md
└── examples/
    └── README.md
```

## Requirements

- Bash
- curl
- jq
- zip
- Grafana API access

Example package installation on Amazon Linux 2023:

```bash
sudo dnf install -y jq zip
```

## Authentication

Use a Grafana service-account token for backup and restore operations.

```bash
export GRAFANA_URL="http://localhost:3000"
export GRAFANA_TOKEN="YOUR_TOKEN"
```

For restore:

```bash
export NEW_GRAFANA_URL="http://localhost:3000"
export NEW_GRAFANA_TOKEN="YOUR_DESTINATION_TOKEN"
```

Never commit real tokens.

## Backup

```bash
chmod +x scripts/*.sh

export GRAFANA_URL="http://localhost:3000"
export GRAFANA_TOKEN="YOUR_TOKEN"

./scripts/grafana-backup.sh
```

Output:

```text
grafana-backups/
├── grafana-backup-YYYYMMDD-HHMMSS/
└── grafana-backup-YYYYMMDD-HHMMSS.zip
```

## Restore

Always start with a dry run:

```bash
export NEW_GRAFANA_URL="http://localhost:3000"
export NEW_GRAFANA_TOKEN="YOUR_DESTINATION_TOKEN"
export BACKUP_DIR="./grafana-backups/grafana-backup-YYYYMMDD-HHMMSS"
export DRY_RUN=true
export RESTORE_ALERTING=false

./scripts/grafana-restore.sh
```

After reviewing the report:

```bash
export DRY_RUN=false
./scripts/grafana-restore.sh
```

### Safe Restore Policy

The restore script is intentionally non-destructive.

| Condition | Action |
|---|---|
| Same datasource name exists | Skip |
| Same datasource UID exists | Skip |
| Same folder title exists | Skip |
| Same folder UID exists | Skip |
| Same dashboard title exists | Skip |
| Same dashboard UID exists | Skip |

Existing resources are not intentionally overwritten or merged.

If a datasource with the same name already exists but has a different UID, new dashboard payloads are remapped to the destination datasource UID without modifying that datasource.

## Datasource Secrets

Grafana does not expose plaintext values for secure datasource fields through normal API export. Examples include:

- Database passwords
- API keys
- Bearer tokens
- OAuth client secrets
- TLS private keys
- Secure headers

These values must be configured separately on the destination Grafana instance.

## User Export

User metadata can be exported with a Grafana Server Admin account:

```bash
export GRAFANA_URL="http://localhost:3000"
export GRAFANA_ADMIN_USER="admin"
export GRAFANA_ADMIN_PASSWORD="YOUR_ADMIN_PASSWORD"

./scripts/grafana-user-backup.sh
```

Passwords are not exported.

## Security

Do not commit backup directories, tokens, database credentials, internal hostnames, or environment-specific configuration to a public repository.

See [docs/SECURITY.md](docs/SECURITY.md).

## License

MIT
