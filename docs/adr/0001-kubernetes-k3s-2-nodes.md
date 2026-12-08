# ADR 0001: Use k3s-2-nodes on AWS EC2 Instead of Managed EKS

- **Status:** Accepted
- **Date:** 2026-12-08
- **Variant Constraint:** `cluster = k3s-2-nodes`, `vpc_cidr = 10.200.0.0/16`

## Context
The platform requires a multi-node Kubernetes cluster capable of surviving single-node maintenance (`kubectl cordon` + `drain`) while remaining within AWS Learner Lab / Free Tier credit limits.

## Decision
Deploy **k3s** across two EC2 instances (`control-plane` server + `worker` agent) inside VPC `10.200.0.0/16` provisioned via Terraform.

## Consequences
- **Positive:** Eliminates the ~$73/month EKS control-plane fee; uses lightweight binaries (~512 MB RAM overhead) with built-in Traefik Ingress and local-path storage.
- **Negative:** Control-plane upgrades and node join tokens must be managed via Terraform `user_data` and operational scripts.
