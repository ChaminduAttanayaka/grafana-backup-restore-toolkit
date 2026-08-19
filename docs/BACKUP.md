# Backup Guide

## 1. Connect to Grafana

For Kubernetes, port-forward the Grafana pod or service:

```bash
kubectl get pods -A | grep -i grafana
kubectl get svc -A | grep -i grafana

kubectl port-forward -n <namespace> pod/<grafana-pod> 3000:3000
```

Test:

```bash
curl -sS http://localhost:3000/api/health | jq .
```

## 2. Configure authentication

```bash
export GRAFANA_URL="http://localhost:3000"
export GRAFANA_TOKEN="YOUR_SERVICE_ACCOUNT_TOKEN"
```

## 3. Run the backup

```bash
./scripts/grafana-backup.sh
```

The script exports dashboards, folders, datasources, and Grafana-managed alerting configuration into a timestamped directory and ZIP archive.

## 4. Verify

```bash
ls -lah grafana-backups/
unzip -t grafana-backups/grafana-backup-*.zip
```

## Important

Secure datasource fields are not exported in plaintext. Keep passwords and other credentials in a separate secret-management solution.
