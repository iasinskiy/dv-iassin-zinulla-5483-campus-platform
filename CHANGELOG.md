# Changelog

All notable changes to `dv-iassin-zinulla-5483-campus-platform` (Bike Sharing) are documented in this file.

## [0.3.0] - 2026-12-09
### Added
- Operational Bash scripts (`ops/backup.sh`, `ops/restore.sh`, `ops/healthcheck.sh`) with `set -euo pipefail`.
- Architecture Decision Records (`docs/adr/0001` through `0004`).

## [0.2.0] - 2026-12-08
### Added
- Terraform IaC for AWS `eu-central-1` (`VPC 10.200.0.0/16`, S3 lifecycle 14 days, `k3s-2-nodes` instances).
- Kubernetes manifests (`Deployment`, `HPA` at 70% CPU, `StatefulSet` MySQL 8.4, `CronJob` `38 3 * * *`, `loki-alloy`).
- GitHub Actions CI pipeline with `ruff`, `pytest`, `terraform validate`, Trivy image scan, and GHCR publish.

## [0.1.0] - 2026-12-08
### Added
- Bike sharing domain configuration (`dv-iassin-zinulla-5483-bike-sharing`).
- MySQL 8.4 database backend with least-privilege SQL roles (`admin`, `app_rw`, `app_ro`).
- 15-character password policy enforcement and unit tests.
