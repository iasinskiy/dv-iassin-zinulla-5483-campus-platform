# ADR 0002: Self-Hosted MySQL 8.4 with Daily S3 Backups

- **Status:** Accepted
- **Date:** 2026-12-08
- **Variant Constraint:** `db_engine = mysql`, `password_min_length = 15`, `backup_cron_utc = 38 3 * * *`, `backup_retention_days = 14`

## Context
Managed databases (RDS) are prohibited by project rules. The service must enforce least-privilege roles (`admin`, `app_rw`, `app_ro`), a 15-character password policy, and automated off-cluster backups.

## Decision
Run **MySQL 8.4** as a Kubernetes `StatefulSet` backed by a `PersistentVolumeClaim`, paired with a Kubernetes `CronJob` executing `mysqldump` daily at `38 3 * * *` UTC and uploading compressed dumps to S3 with a 14-day lifecycle expiration rule.

## Consequences
- **Positive:** Full control over `validate_password` parameters and database grants; automated point-in-day recovery tested via `ops/restore.sh`.
- **Negative:** Requires explicit StatefulSet PVC management and alert monitoring (`MySQLDown`) since failover is not managed by AWS.
