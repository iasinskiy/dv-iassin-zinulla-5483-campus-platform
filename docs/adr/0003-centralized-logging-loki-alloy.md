# ADR 0003: Centralized Logging with Grafana Loki and Grafana Alloy

- **Status:** Accepted
- **Date:** 2026-12-08
- **Variant Constraint:** `logging_stack = loki-alloy`

## Context
FastAPI emits structured JSON logs to `stdout` containing a `request_id` per HTTP request. Logs from multiple app replicas and database pods must be searchable in one interface without vendor lock-in.

## Decision
Deploy **Grafana Loki** (SingleBinary mode with filesystem retention) and **Grafana Alloy** as a Kubernetes `DaemonSet` tailing `/var/log/pods` and shipping logs to Loki for querying inside Grafana.

## Consequences
- **Positive:** Seamless correlation between Prometheus metrics and Loki logs inside a single Grafana UI using `request_id` filters; zero CloudWatch ingestion charges.
- **Negative:** Log retention must be bounded (7 days) to prevent disk exhaustion on the k3s worker node.
