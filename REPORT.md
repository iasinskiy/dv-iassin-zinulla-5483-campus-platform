# Final Project Report — CSS4003 DevOps in Production

- **Student:** Zinulla Iassin (`5483`)
- **Resource Prefix:** `dv-iassin-zinulla-5483`
- **Domain / Theme:** Bike sharing (`dv-iassin-zinulla-5483-bike-sharing`)
- **Repository:** https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform

---

## 1. Variant Configuration

| Parameter | Variant Value | Implementation in Repository |
| :--- | :--- | :--- |
| **theme** | Bike sharing | `app/main.py`, `app/config.py`, `README.md` |
| **resource_prefix** | `dv-iassin-zinulla-5483` | `infra/terraform/variables.tf`, `deploy/k8s/*.yaml` |
| **vpc_cidr** | `10.200.0.0/16` | `infra/terraform/variables.tf`, `infra/terraform/main.tf` |
| **db_engine** | `mysql` (MySQL 8.4) | `compose.yaml`, `app/sql/mysql_roles.sql`, `deploy/k8s/mysql-and-backup.yaml` |
| **cluster** | `k3s-2-nodes` | `infra/terraform/main.tf`, `deploy/k8s/*.yaml` |
| **logging_stack** | `loki-alloy` | `deploy/k8s/loki-alloy.yaml` |
| **password_min_length** | `15` | `app/security.py`, `tests/test_app.py` |
| **hpa_cpu_target** | `70` (%) | `deploy/k8s/app-deployment-hpa.yaml` |
| **backup_cron_utc** | `38 3 * * *` | `deploy/k8s/mysql-and-backup.yaml` |
| **backup_retention_days** | `14` | `infra/terraform/main.tf`, `deploy/k8s/mysql-and-backup.yaml` |

---

## 2. Completed Milestones (PR #1 & PR #2)

1. **PR #1 (`feat/pr1-bike-sharing-app` → `main`, commit `2143c21`):**
   - Adapted the FastAPI campus platform to the **Bike sharing** domain (`dv-iassin-zinulla-5483-bike-sharing`).
   - Configured **MySQL 8.4** connectivity and least-privilege database roles (`admin`, `app_rw`, `app_ro` in `mysql_roles.sql`).
   - Implemented password policy enforcement (minimum **15 characters** + complexity rules) verified by `pytest` and `ruff`.

2. **PR #2 (`feat/pr2-infra-k8s-cicd` → `main`, commit `ef633a0`):**
   - Provisioned AWS `eu-central-1` infrastructure in **Terraform** (`infra/terraform/`): VPC `10.200.0.0/16`, subnets, Security Groups, 2 EC2 nodes for `k3s-2-nodes`, and S3 buckets with a 14-day backup lifecycle policy.
   - Authored **Kubernetes** manifests (`deploy/k8s/`): Namespace `dv-iassin-zinulla-5483`, application Deployment with `/healthz` and `/readyz` probes, HPA targeting `70%` CPU, MySQL 8.4 StatefulSet, daily backup CronJob (`38 3 * * *`), and `loki-alloy` DaemonSet.
   - Configured **GitHub Actions CI/CD** (`.github/workflows/ci.yml`): automated linting/tests (`test`), Terraform formatting & validation (`terraform-validate`), container vulnerability scanning via **Trivy** (`build-and-scan`), and image publishing to GHCR.

---

## 3. Verification & Evidence (Work in Progress)

- **CI/CD & Container Registry:** PR #1 and PR #2 merged to `main` with all status checks passing (`ci #8`); container image built and published to `ghcr.io/iasinskiy/dv-iassin-zinulla-5483-campus-platform`.
- **Local Stack Verification (`docker compose --profile mysql --profile monitoring`):** Verified HTTP endpoints (`/`, `/info`, `/healthz`, `/readyz`, `/metrics`) and Prometheus/Grafana dashboards (`DB up = 1`, request rate, p95 latency).
- **Next Steps (PR #3 – PR #8):** Linux ops scripts (`ops/`), ADRs (`docs/adr/`), full CI security gates (`gitleaks`, `pip-audit`, IaC scan), AWS deployment & chaos/backup drills, alerting rules, and demo video.
