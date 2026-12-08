# ADR 0004: Cloud Secret Delivery and CI Security Gates

- **Status:** Accepted
- **Date:** 2026-12-09
- **Variant Constraint:** `resource_prefix = dv-iassin-zinulla-5483`, `password_min_length = 15`

## Context
Hardcoding database credentials or `SECRET_KEY` in Git manifests or container images violates security requirements. Additionally, pull requests must block leaked secrets, vulnerable dependencies, and insecure container images.

## Decision
Store production secrets in **AWS SSM Parameter Store (SecureString) / Secrets Manager**, inject them into Kubernetes `Secret` objects via IAM Instance Profile without static AWS keys on nodes, and mount them into pods via `*_FILE` environment variables. Enforce `gitleaks`, `pip-audit`, `trivy` (image + IaC config), and password policy checks in GitHub Actions.

## Consequences
- **Positive:** Zero static credentials on EC2 VMs or in Git history; automated blocking of vulnerable builds before merge.
- **Negative:** Requires secret sync execution whenever a credential is rotated in AWS.
