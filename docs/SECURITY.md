# Security Guide

This repository is intended to contain tooling only, not real Grafana backup data.

## Never Commit

- Grafana service-account tokens
- Grafana admin passwords
- Database passwords
- API keys
- OAuth secrets
- TLS private keys
- Kubernetes Secrets
- Real datasource export JSON files
- Real dashboard backups if they reveal private infrastructure
- Backup ZIP files
- Internal DNS names
- Customer-specific infrastructure values

## Before Publishing

Run:

```bash
git status

grep -RniE 'glsa_|password|secret|token|arn:aws|\.rds\.amazonaws\.com|internal-' . \
  --exclude-dir=.git
```

Review every match manually.

## Secret Rotation

If a real credential was ever committed, removing it from the current files is not enough. Rotate the credential and remove it from Git history before publishing.
