# User Export Guide

Grafana user metadata can be exported, but plaintext passwords cannot.

## Requirements

The Admin API used by the script requires a Grafana Server Admin account.

```bash
export GRAFANA_URL="http://localhost:3000"
export GRAFANA_ADMIN_USER="admin"
export GRAFANA_ADMIN_PASSWORD="YOUR_ADMIN_PASSWORD"
```

Run:

```bash
./scripts/grafana-user-backup.sh
```

Generated files:

```text
grafana-user-backup/
├── users.json
├── users.tsv
├── org-users.json
└── org-users.tsv
```

The files can contain names, logins, email addresses, role information, and IDs. Treat them as sensitive operational data and do not commit real exports to a public repository.
