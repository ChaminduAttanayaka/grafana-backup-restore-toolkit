# v1.0.0 - Initial Release

Initial public release of the Grafana Backup & Restore Toolkit.

## Features

- Export Grafana dashboards
- Export folders
- Export datasource definitions
- Export Grafana-managed alerting configuration
- Export user metadata
- Timestamped ZIP backups
- Dry-run restore mode
- Non-destructive restore behavior
- Duplicate detection by name/title and UID
- Datasource UID remapping for new dashboard imports
- CREATED / SKIPPED / FAILED restore report

## Safety

Existing matching resources are skipped rather than overwritten or merged.

## Important

Grafana does not expose plaintext secure datasource values through normal API exports. Passwords, tokens, private keys, and similar secret material must be configured separately.
