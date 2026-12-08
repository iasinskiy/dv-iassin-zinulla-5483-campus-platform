# dv-iassin-zinulla-5483-campus-platform

Campus **Bike Sharing** web service and cloud infrastructure for the CSS4003 DevOps Final Project.

## Project Variant & Architecture Parameters

| Parameter | Value |
| :--- | :--- |
| **Resource Prefix** | `dv-iassin-zinulla-5483` |
| **Application Domain** | Bike sharing (`dv-iassin-zinulla-5483-bike-sharing`) |
| **Cloud & Region** | AWS `eu-central-1` (Frankfurt) |
| **VPC CIDR** | `10.200.0.0/16` |
| **Database** | Self-hosted MySQL 8.4 (`mysql+pymysql://`) |
| **Kubernetes Cluster** | `k3s-2-nodes` (1 control-plane + 1 worker) |
| **Observability Stack** | Prometheus, Grafana, `loki-alloy` |
| **Password Policy** | Minimum 15 characters + required special symbol (`!@#$...`) |
| **Autoscaling (HPA)** | Target CPU utilization `70%` |
| **Database Backups** | Daily cron `38 3 * * *` to S3, retention `14` days |

## Local Development (Docker Compose)

1. Copy environment variables and set strong secrets:
   ```bash
   cp .env.example .env
   ```

   Start the FastAPI application and MySQL database:
    Bash

    docker compose up --build

    Verify endpoints:

        GET /healthz — liveness check

        GET /readyz — readiness check (MySQL + object storage)

        GET /metrics — Prometheus metrics

        GET /api/bikes & POST /api/bikes/{id}/rent — Bike sharing API

        POST /api/admin/check-password — 15-character password policy validator

Running Tests & Linter
Bash

pip install -r requirements-dev.txt
ruff check . && ruff format --check .
pytest -q