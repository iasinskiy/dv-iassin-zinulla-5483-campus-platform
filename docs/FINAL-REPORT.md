# CSS4003 · Final Project Report

## Bike Sharing Campus Platform

**Student:** Zinulla Iassin (5483)  
**Resource prefix:** dv-iassin-zinulla-5483  
**Repository:** [iasinskiy/dv-iassin-zinulla-5483-campus-platform](https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform)  
**Final platform commit / tag:** [1c2dbf0ce79c1f4e8e3bab791f7cac87db3bc8ee](https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform/commit/1c2dbf0ce79c1f4e8e3bab791f7cac87db3bc8ee), tag [v0.1.0](https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform/tree/v0.1.0). Required `final` tag has no recorded evidence.  
**Track:** AWS, eu-central-1 (Frankfurt); account type unverified.  
**Demo video:** No link supplied.  
**Live URL:** http://3.66.232.234 (control-plane address recorded in screenshot 02, 18 December 2026; current reachability unverified).  
**Evidence date:** 18 December 2026.

The project runs the Bike sharing FastAPI service for campus bicycle inventory, rental, return and attachment storage. This report follows the course's report template (sections 0–16). Implementation claims reference the platform commit above. Screenshots document the recorded cloud deployment. Items requiring further runtime evidence are explicitly identified.

## 0. My variant

| Field | My value | Where applied |
| --- | --- | --- |
| theme | Bike sharing | [App](../app/main.py), ConfigMap, Fig. 04 |
| resource_prefix | dv-iassin-zinulla-5483 | [Terraform variables](../infra/terraform/variables.tf), namespace |
| vpc_cidr | 10.200.0.0/16 | [Network](../infra/terraform/main.tf) |
| db_engine | mysql (8.4.6) | [StatefulSet](../deploy/k8s/mysql.yaml) |
| clickhouse_required | no | MySQL-only deployment |
| cluster | k3s-2-nodes | Terraform, Figs. 02–03 |
| logging_stack | loki-alloy | [Logging](../deploy/k8s/loki-alloy.yaml), Fig. 07 |
| password_min_length | 15 | [SQL](../deploy/k8s/sql/mysql_roles.sql), app security, CI |
| password_require_symbol | yes | SQL, [app security](../app/security.py), CI |
| hpa_cpu_target | 70% | [HPA](../deploy/k8s/app-deployment-hpa.yaml) |
| alert_error_rate_pct | 4% | [Alert rules](../deploy/k8s/monitoring/alert-rules.yml) |
| alert_p95_ms | 800 ms | Alert rules (0.8 seconds) |
| backup_cron_utc | 38 3 * * * | [CronJob](../deploy/k8s/mysql-backup.yaml), Etc/UTC |
| backup_retention_days | 14 | Terraform S3 lifecycle |

## 1. Architecture

```text
Internet users --> HTTP :80 --> Traefik Ingress
                                  |
AWS eu-central-1 | VPC 10.200.0.0/16
+-- Public subnet 10.200.1.0/24 -----------------------+
| EC2 t3.small (server)       EC2 t3.small (worker)    |
| k3s control-plane <-------> k3s agent               |
|              App Service --> App pods (2–5)         |
|                                    |                |
|              MySQL ClusterIP :3306 <+                |
|              StatefulSet mysql-0 + local PVC 10Gi   |
|              Backup CronJob --> gzip SQL            |
| App/node/DB metrics --> Prometheus --> Grafana     |
| Pod stdout --> Alloy --> Loki --> Grafana           |
+-----------------------------------------------------+
Private subnet 10.200.11.0/24 (reserved; no nodes)

GitHub Actions --> GHCR (SHA / semver) --> k3s image pull
GitHub Actions --> AWS SSM Run Command --> control-plane
SSM SecureString --> EC2 instance profile --> K8s Secrets
App --> private S3 uploads | CronJob --> private S3 backups
```

Two Ubuntu 24.04 EC2 instances host a lightweight two-node k3s cluster in one availability zone; Traefik distributes HTTP to replicated application pods. MySQL 8.4.6 is self-hosted on the control-plane node, with a persistent local-path volume and an internal ClusterIP service. AWS S3 stores attachments and compressed database backups, while SSM Parameter Store supplies application secrets through an instance profile and a bootstrap sync. GitHub Actions builds and deploys via GHCR and AWS SSM; Prometheus, Grafana, Alloy and Loki provide in-cluster operational visibility. Public subnet placement minimizes networking cost, with database isolation at the Security Group and Kubernetes Service layers. A single control plane, local storage and a single AZ are availability limitations.

![Figure 02. AWS EC2 console](screenshots/02-aws-ec2-instances.png)

**Figure 02.** Two running t3.small instances in eu-central-1a, each with 3/3 status checks passed. Both have public IPv4 addresses and provide the cloud VM layer for k3s.

## 2. Linux operations

Operational scripts: [backup.sh](../ops/backup.sh), [restore.sh](../ops/restore.sh), [healthcheck.sh](../ops/healthcheck.sh). Each uses Bash strict mode (`set -euo pipefail`), usage/help handling and nonzero exits on failures. Backup and restore accept namespace/bucket options; healthcheck accepts the base URL and checks readiness. The [CronJob](../deploy/k8s/mysql-backup.yaml) runs at 03:38 UTC daily, disallows concurrent jobs, retains three successful and three failed Job records, and retries failed jobs twice.

Automated [VM bootstrap](../infra/terraform/main.tf) installs dependencies and AWS CLI, retrieves the k3s join token via SSM, installs the server and agent, and creates the namespace and Secrets. The [README runbook](../README.md#operational-runbook) covers incident diagnosis:

```bash
bash ops/healthcheck.sh --url "http://$INGRESS_HOST"
kubectl get nodes
kubectl -n "$ns" get pods,events
kubectl -n "$ns" logs deployment/bike-sharing-app --tail=50
sudo journalctl -u k3s -n 100 --no-pager
sudo ss -lntp
```

Evidence: Fig. 03 shows HTTP 200 health/readiness and active cluster workloads; Fig. 08 shows a manual backup object. Scheduled execution history remains unverified (capture `kubectl -n "$ns" get cronjob,jobs` after 03:38 UTC).

## 3. Git workflow

The repository follows the feature-branch / pull-request workflow; [merged PRs](https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform/pulls?q=is%3Apr+is%3Amerged) include at least ten merge commits across 9, 10 and 18 December 2026. Examples are [#1](https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform/pull/1) (domain), [#5](https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform/pull/5) (security), [#6](https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform/pull/6) (IaC), [#8](https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform/pull/8) (monitoring), [#9](https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform/pull/9) (CD), [#10](https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform/pull/10) (instance sizing), [#11](https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform/pull/11) (AWS authentication). Conventional commits include `fix(terraform): set default instance_type to t3.small` and `fix: use AWS access keys for CD`.

Branch protection requires PR-based changes according to the project workflow. GitHub settings evidence for required checks and disabled force-push, and issue-to-PR linkage, has not been captured. The [gitignore](../.gitignore) excludes .env, Terraform state, tfvars and private key extensions. CI checks out full history for Gitleaks (section 9; Fig. 09 shows successful security-gates). An independent full-history scan output is unavailable.

[CHANGELOG](../CHANGELOG.md) has entries 0.1.0, 0.2.0 and 0.3.0. The [tags](https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform/tags) and local Git listing establish v0.1.0 only. [GitHub Releases](https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform/releases) has no supplied evidence of three published releases. The three-release rubric remains incomplete.

![Figure 11. GitHub tag v0.1.0](screenshots/11-github-tags-v0.1.0.png)

**Figure 11.** Verified v0.1.0 tag at commit 1c2dbf0, matching the audited cloud platform revision.

## 4. Cloud & network

[Terraform network](../infra/terraform/main.tf) creates the prefixed VPC, internet gateway, public subnet 10.200.1.0/24, reserved private subnet 10.200.11.0/24 and public default route. Both EC2 nodes use the public subnet; MySQL runs within the private cluster network but its host is in the public subnet.

| Rule | Source/destination | Port | Reason / status |
| --- | --- | --- | --- |
| HTTP ingress | Internet | TCP 80 | Traefik application traffic |
| HTTPS ingress | Internet | TCP 443 | Reserved HTTPS entry; TLS unconfigured |
| SSH ingress | Internet | TCP 22 | Key-based admin; overly broad |
| Kubernetes API | Internet | TCP 6443 | k3s API; overly broad |
| Cluster internal | Same security group | All | Flannel, kubelet, cluster traffic |
| Outbound | Internet | All | Bootstrap, registry, AWS APIs |
| MySQL | ClusterIP; no public SG rule | TCP 3306 | Internal app, exporter, backup only |

The public SSH and API source ranges are current IaC limitations against least-privilege criteria. The database has neither NodePort nor LoadBalancer, and no internet-facing 3306 ingress rule. Private-subnet placement and independent external failure evidence remain outstanding. To verify, run from a workstation `Test-NetConnection 3.66.232.234 -Port 3306` and record TcpTestSucceeded=False if observed.

Both nodes use `dv-iassin-zinulla-5483-k3s-node-profile`, with IMDSv2 required and hop limit 2. AWS permissions come from the instance role scoped to project SSM paths and S3 resources. See [IAM definitions](../infra/terraform/secrets_iam.tf). The independent identity proof is pending: run `aws sts get-caller-identity` on each node and verify assumed-role identity. No AWS access key environment variables are declared for app/backup pods.

## 5. Docker & registry

The [Dockerfile](../Dockerfile) uses Python 3.12 slim in two stages, copies the built virtual environment into the runtime image, runs as app (UID 10001), listens on 8000 and provides a Docker health check. The runtime image removes apt lists and includes only required runtime dependencies and app files. [Compose](../compose.yaml) supports local MySQL and optional monitoring; [tests](../tests/test_app.py) exercise the API.

The registry is [GHCR](https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform/pkgs/container/dv-iassin-zinulla-5483-campus-platform), a deviation from the rubric's AWS ECR registry. CI builds and scans an image with the full commit SHA, publishes `sha-<commit>` on main, and CD aliases the same digest as v0.1.0 on release. The application reports version 0.2.0 via ConfigMap; this is its application version, while the deployment tags identify builds. No :latest app image is deployed. Screenshot 04 establishes version 0.2.0 running; 09–10 establish successful pipeline execution. A registry listing, measured final image size, runtime id output and fresh local Compose execution are still required as independent proof.

```bash
docker compose up --build -d
docker image inspect IMAGE --format '{{.Size}}'
docker run --rm --entrypoint id IMAGE
docker buildx imagetools inspect IMAGE
```

Replace IMAGE with the published GHCR SHA or release reference.

## 6. Orchestration (cluster)

The repository's Kubernetes directory is [deploy/k8s](../deploy/k8s/), applied with Kustomize using [kustomization.yaml](../deploy/k8s/kustomization.yaml). The [app manifest](../deploy/k8s/app-deployment-hpa.yaml) is a two-replica Deployment with soft hostname topology spreading, a ClusterIP Service and Traefik Ingress.

| Configuration | Value |
| --- | --- |
| Deployment | bike-sharing-app; replicas 2 |
| Rolling strategy | maxSurge 1; maxUnavailable 0 |
| CPU request / limit | 100m / 500m |
| Memory request / limit | 256Mi / 512Mi |
| Liveness | GET /healthz, port 8000; every 15s |
| Readiness | GET /readyz, port 8000; every 10s; DB and storage checks |
| HPA | 2–5 replicas at average CPU utilization 70% |
| Config / credentials | bike-sharing-config; app-secrets |
| DB | mysql StatefulSet; local-path 10Gi RWO PVC |

Full inventory evidence (`kubectl get deploy,svc,ingress,hpa,pvc -A`) is not supplied. The following documented acceptance tests must be recorded on the cloud cluster; no successful test results are asserted.

```bash
ns=dv-iassin-zinulla-5483
kubectl get nodes -o wide
kubectl get deploy,svc,ingress,hpa,pvc -A
kubectl -n "$ns" get hpa bike-sharing-hpa -w
# Separate terminal: hey -z 3m -c 30 http://$INGRESS_HOST/api/bikes
```

HPA: record CPU and replicas before, during and after load; Fig. 06 establishes two available replicas, without observed scale-up. Node failure: continuously probe readiness, cordon and drain the worker, verify app pods rescheduled and uncordon. Rolling update: run continuous HTTP checks during a SHA deployment and record failed requests and rollout status, then execute `kubectl rollout undo` and recheck. The [runbook](../README.md#hpa-and-worker-drain) specifies the full drill. The single MySQL local disk means control-plane failure is not covered by application redundancy.

![Figure 03. Health endpoints and k3s inventory](screenshots/03-endpoints-and-k3s.png)

**Figure 03.** HTTP 200 from health and readiness, including db=true and storage=true; k3s v1.37.4+k3s1 reports both nodes Ready. Two app pods and MySQL, Alloy, Grafana, Loki, exporters and Prometheus are Running with zero restarts in this capture.

![Figure 04. Bike sharing application](screenshots/04-app-web-ui.png)

**Figure 04.** Live web page displays the personal theme, resource prefix, owner and running application version 0.2.0; the serving pod name is present.

## 7. Database: roles, policy, backups

[MySQL manifest](../deploy/k8s/mysql.yaml) pins mysql:8.4.6, selects the control-plane, uses a 10Gi local-path PVC, and exposes TCP 3306 only via ClusterIP and headless Service. Startup/liveness are TCP probes; readiness performs a real SELECT against campus.items as app_rw. CPU request/limit is 250m/1 and memory 512Mi/1Gi. [SQL initialization](../deploy/k8s/sql/mysql_roles.sql) creates the campus schema and items table; [account setup](../deploy/k8s/sql/mysql_accounts.sh) assigns privileges.

| Account | Permissions | Use |
| --- | --- | --- |
| admin | ALL PRIVILEGES on campus.* | Schema and dump |
| app_rw | SELECT, INSERT, UPDATE, DELETE | API, no DDL |
| app_ro | SELECT only | MySQL exporter/reporting |
| root | Local administration | Initialization and maintenance |

Least-privilege evidence from SQL is present. Runtime negative tests are pending. On a disposable test schema, connect as app_ro and attempt INSERT, and as app_rw attempt DROP TABLE; both should be denied. For DB password policy, initialization installs component_validate_password and persists MEDIUM policy, length 15, mixed case, digit and special character counts of 1. A rejected weak CREATE USER statement and SHOW VARIABLES output are pending.

The application [password checker](../app/security.py) rejects short, common or insufficiently complex passwords. [CI](../.github/workflows/ci.yml) checks five weak cases and one strong sample through POST /api/admin/check-password. `SECRET_KEY` is generated at 40 characters and the app requires at least 32. Successful security-gates are shown in Fig. 09.

Backup: the [CronJob](../deploy/k8s/mysql-backup.yaml) runs `mysqldump --single-transaction --quick` as admin with gzip, verifies gzip integrity, and uploads with the AWS CLI and AES256 encryption. Its key is under mysql/ in `dv-iassin-zinulla-5483-backups`. Terraform blocks public access and expires backups after 14 days.

![Figure 08. S3 database backup](screenshots/08-s3-mysql-backup.png)

**Figure 08.** S3 mysql/ prefix contains mysql-campus-manual-backup-test.sql.gz (793 bytes, modified 18 December 2026). This demonstrates an uploaded manual dump artifact; it does not establish scheduled execution or restored data.

Restore test procedure: take a fresh safety backup, select a verified archive, pause CD and the backup schedule, remove HPA temporarily and scale app to zero. In a test database delete known rows, invoke [restore.sh](../ops/restore.sh), compare pre/post row count and known records, then restore two replicas, HPA and CronJob. Record query output before deletion and after restore. The test result has not been captured. See [restore runbook](../README.md#back-up-and-restore-mysql).

ClickHouse is not required by this variant.

## 8. Secret management

[Terraform secrets and IAM](../infra/terraform/secrets_iam.tf) defines seven SSM SecureString parameters under /dv-iassin-zinulla-5483/: k3s_token, mysql_root_password, mysql_admin_password, mysql_app_rw_password, mysql_app_ro_password, secret_key and grafana_admin_password. Random password resources generate 20-character DB credentials meeting the required complexity.

The control-plane bootstrap decrypts parameters using its EC2 role and creates `mysql-secrets`, `app-secrets` and the prefixed Grafana Secret in Kubernetes. Pods use secretKeyRef; [app configuration](../app/config.py) supports environment/file-based secrets and DB URL substitution. The backup and storage paths obtain temporary AWS credentials from the instance profile. The design has no static AWS keys embedded in cluster manifests.

Rotation is documented in [README](../README.md#rotate-the-mysql-application-password-in-ssm): change app_rw with RETAIN CURRENT PASSWORD, update the SecureString, synchronize both Kubernetes Secret entries, restart MySQL/app, verify health and discard the previous password only after success. Terraform ignores subsequent changes to the rotated parameter. No rotation capture or masked SSM inventory was provided. Gitleaks success is indirect evidence (Fig. 09); standalone scan and image-history evidence are missing. Terraform local state contains initial secret values and must be protected; .gitignore excludes it.

## 9. Security checks (CI gates)

[ci.yml](../.github/workflows/ci.yml) runs on pull requests and is reusable by CD. Build and publication depend on test, security-gates and terraform-validate succeeding.

| Gate | Tool | Workflow / blocking |
| --- | --- | --- |
| Secrets | Gitleaks, checkout depth 0 | ci.yml / yes |
| Image | Trivy HIGH, CRITICAL | ci.yml / yes, fixed vulnerabilities |
| Dependencies | pip-audit | ci.yml / yes |
| IaC | Trivy config CRITICAL (repo); HIGH/CRITICAL (K8s) | ci.yml / yes |
| Password | FastAPI TestClient weak/strong samples | ci.yml / yes |
| Lint and tests | Ruff, pytest | ci.yml / yes |
| Terraform | fmt, init -backend=false, validate | ci.yml / yes |

Exceptions: [.trivyignore](../.trivyignore) documents AWS-0104 for unrestricted egress needed for OS updates, k3s and image downloads. Kubernetes [.trivyignore.yaml](../deploy/k8s/.trivyignore.yaml) excludes KSV-0109 for public password-policy settings in ConfigMap. Image scanning uses ignore-unfixed=true, so open HIGH/CRITICAL findings without fixes are excluded; this narrows the gate. The workflow's successful security-gates run is visible in Fig. 09. A specific PR blocked by a security gate and the corrective run have not been evidenced; PR #11 addresses deployment authentication, not a failed security gate.

## 10. Monitoring

[Prometheus configuration](../deploy/k8s/monitoring/prometheus.yml) discovers app pods on /metrics, scrapes kubelet node metrics, mysqld-exporter and kube-state-metrics. Prometheus persists data on a 3Gi PVC with seven-day/2GB retention. Grafana provisions Prometheus and Loki sources and the [Bike sharing RED & Health JSON dashboard](../deploy/k8s/monitoring/bike-sharing-red.json). Metrics include request rate, HTTP 5xx percentage, p95/p99 duration, MySQL health, available/desired replicas, container restarts, node CPU and memory.

![Figure 05. Grafana RED and MySQL health](screenshots/05-grafana-red-health.png)

**Figure 05.** Real request rate is plotted, 5xx is at 0% for displayed samples, latency around 5 ms and MySQL health at 1. The gaps in HTTP series correspond to intervals without displayed measurements; this is a snapshot rather than a sustained load/SLO test.

![Figure 06. Grafana resources and availability](screenshots/06-grafana-resources.png)

**Figure 06.** Desired and available replicas are two; the dashboard displays historical restart counts and CPU/memory time series for both nodes. This confirms resource monitoring and observed steady replica availability.

[Alert rules](../deploy/k8s/monitoring/alert-rules.yml) use 5-minute recording rules for HTTP metrics, excluding metrics and probe paths.

| Alert | Condition | For / severity |
| --- | --- | --- |
| BikeSharingHighErrorRate | HTTP 5xx > 4% | 5m / warning |
| BikeSharingHighLatency | p95 > 0.8 s (800 ms) | 5m / warning |
| BikeSharingDatabaseUnavailable | mysql_up = 0 or absent | 2m / critical |
| BikeSharingNoAvailableReplicas | available = 0 or absent | 2m / critical |

The figures demonstrate data from app, nodes and database. A direct Prometheus Targets screenshot is missing. To demonstrate firing, use a test environment to stop MySQL temporarily, wait over two minutes for the database alert and record the Prometheus Alerts page, then restart MySQL and verify recovery. No fired alert screenshot is supplied.

## 11. Logging

[Alloy config](../deploy/k8s/monitoring/config.alloy) discovers pods in the project namespace and reads Kubernetes logs, labeling namespace, app, pod and container. It forwards to Loki on 3100. [Loki config](../deploy/k8s/monitoring/loki.yml) uses TSDB on filesystem and enables compactor retention at 168h (seven days), balancing incident investigation and local disk budget.

![Figure 07. Centralized logs in Grafana Explore](screenshots/07-loki-logs.png)

**Figure 07.** Loki-backed Grafana Explore shows log volume and timestamped log lines from the project namespace. The visible entries are mainly infrastructure logs and establish central collection, without a request_id correlation result.

[App middleware](../app/main.py) accepts or generates x-request-id, returns it in the HTTP header and logs a structured JSON request record. Fig. 03 contains request ID 94ffddfce53d4b9d. Query example in Grafana Explore (select the screenshot's time interval):

```logql
{namespace="dv-iassin-zinulla-5483",app="bike-sharing-app"}
| json | request_id="94ffddfce53d4b9d"
```

A matching application log should contain method, route/path, status and duration. The exact query result is not present in the supplied evidence; record a fresh request and query if retention has expired.

## 12. CI/CD

Workflows: [CI](../.github/workflows/ci.yml), [CD](../.github/workflows/cd.yml), [Actions history](https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform/actions). PR CI runs lint, tests, security gates, Terraform validation and image build/scan. A main push calls CI, publishes the scanned SHA-tagged image to GHCR, checks the current main commit, renders a Kustomize overlay and sends compressed manifests to the control-plane via SSM AWS-RunShellScript. The workflow waits for MySQL and app rollout, checks SSM command status and serializes deployments. The main target Environment is continuous.

![Figure 09. Successful main CD run](screenshots/09-github-cd-main.png)

**Figure 09.** CD run #3 at commit 1c2dbf0 succeeded in 4m 24s, including test, security-gates, terraform-validate, build-and-scan and deploy. This shows a successful full main pipeline after PR #11. A separate PR CI run link or capture is still required.

A v* tag triggers a production deployment. The workflow verifies semver format and ancestry on main, resolves the existing SHA digest, creates the release tag if needed, and deploys the version through SSM. Existing tag/digest mismatch fails. The README describes setting required reviewers and disabling self-review/bypass in production; approval settings and reviewer action are not shown in the screenshots.

![Figure 10. v0.1.0 release deployment](screenshots/10-github-cd-release-v0.1.0.png)

**Figure 10.** CD run #5 on v0.1.0 completed successfully in 1m 23s at the same commit as main. This establishes a tag-triggered deploy, with approval status unverified.

Rollback can run via workflow_dispatch on main with exactly one input: `rollback_revision=0` (previous revision) or `image_tag=v0.1.0` (known version). Alternatively, on the control plane:

```bash
kubectl -n dv-iassin-zinulla-5483 rollout history deployment/bike-sharing-app
kubectl -n dv-iassin-zinulla-5483 rollout undo deployment/bike-sharing-app
kubectl -n dv-iassin-zinulla-5483 rollout status deployment/bike-sharing-app
```

Follow with health checks; rollback proof is pending.

Cloud authentication limitation: after PR #11, the deployed cd.yml uses AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY from GitHub Secrets, rather than the OIDC approach still described in README. There is no evidence these are short-lived Learner Lab credentials. This does not fulfill the no-long-lived-CI-keys criterion. Workloads separately use the EC2 role with temporary credentials.

## 13. Infrastructure as code

[infra/terraform](../infra/terraform/) contains:
- [main.tf](../infra/terraform/main.tf): VPC, subnets, routes, SG, key pair, two EC2 instances with 30GiB gp3 roots, user data, private S3 uploads/backups and lifecycle.
- [secrets_iam.tf](../infra/terraform/secrets_iam.tf): random credentials, SecureString parameters, scoped role, instance profile and AmazonSSMManagedInstanceCore.
- [versions.tf](../infra/terraform/versions.tf): Terraform/provider constraints.
- [variables.tf](../infra/terraform/variables.tf): prefix, region, CIDR, instance type and SSH public key (supply real public key at apply).
- [outputs.tf](../infra/terraform/outputs.tf): VPC ID, control-plane public/private IP and instance ID, worker public IP, bucket names and SSM parameter prefix.

GHCR is published by CI, so a Terraform-provisioned cloud registry is absent. The k3s Kubernetes configuration is versioned separately under deploy/k8s.

![Figure 01. Terraform apply completed](screenshots/01-terraform-apply.png)

**Figure 01.** Terraform reports successful worker creation and Apply complete: 2 added, 0 changed, 0 destroyed. This is evidence of a completed apply operation; Fig. 02 confirms the resulting running instances. A clean post-apply plan and a complete destroy/apply cycle have not been captured.

Reproduce from zero using the [deployment runbook](../README.md#deploy-from-scratch), supplying the SSH public key and AWS authorization. After apply, wait for SSM Online and both k3s nodes Ready, then deploy via main CD and check readiness, backup and observability.

```bash
terraform -chdir=infra/terraform init
terraform -chdir=infra/terraform plan
terraform -chdir=infra/terraform apply
terraform -chdir=infra/terraform plan -detailed-exitcode
```

A clean plan must return exit 0. For a real reproducibility drill, preserve backup data and record destroy/apply timestamps and full output before restoring workloads. State defaults to local Terraform state; the repo excludes *.tfstate and *.tfstate.*. No remote backend is configured.

## 14. Decisions (ADRs)

| ADR | Decision | Alternatives and rationale |
| --- | --- | --- |
| [0001](adr/0001-kubernetes-k3s-2-nodes.md) | Two-node k3s on EC2 | EKS adds cost; k3s meets the variant and enables scheduling drills. |
| [0002](adr/0002-self-hosted-mysql-and-backup-strategy.md) | MySQL 8.4 + S3 daily dumps | Managed DB is excluded; local PVC and object storage offer inexpensive recovery. |
| [0003](adr/0003-centralized-logging-loki-alloy.md) | Alloy + Loki | CloudWatch/other stacks were alternatives; Loki meets the variant and integrates with Grafana. |
| [0004](adr/0004-secret-management-and-ci-security-gates.md) | SSM sync with EC2 role; blocking CI | Static in-cluster credentials would increase exposure; managed secret delivery and early checks reduce risk. |

## 15. Cost and teardown

Indicative monthly on-demand estimate for Frankfurt, USD, 730 hours, before credits/tax. [AWS Pricing Calculator](https://calculator.aws/#/) can reproduce the inputs below; no saved calculator estimate or billing export was supplied.

| Service | Calculation/assumption | USD/month |
| --- | --- | --- |
| EC2 Linux t3.small x2 | 2 x 730 x $0.024/hr | 35.04 |
| Public IPv4 x2 | 2 x 730 x $0.005/hr | 7.30 |
| gp3 storage 60 GB | Estimate $0.10/GB-month | 6.00 |
| S3 Standard | Assume 1 GB and low request volume | 0.10 |
| Total estimated baseline | Before transfer/burst charges | 48.44 |

Sources: [Frankfurt EC2 rates](https://aws-pricing.com/t3.small.html), [AWS VPC IPv4 pricing](https://aws.amazon.com/vpc/pricing/). EBS and S3 figures are explicit budgeting assumptions; actual usage, burst CPU credits, data transfer and storage requests vary. There is no managed Kubernetes, NAT Gateway or managed DB cost in this IaC. The 14-day backup lifecycle and seven-day telemetry retention limit storage growth.

Teardown status: no terraform destroy output, date or billing/budget screenshot was supplied; resources were running in Fig. 02. Before teardown, preserve required evidence and export backups for retention. S3 buckets must be emptied or retained intentionally before destroy; run `terraform -chdir=infra/terraform destroy` only after confirming the data retention decision, then verify affected EC2, S3 and EBS resources and record the result.

## 16. Reflection

The hardest integration was fitting the application, self-hosted database, monitoring and logs onto a two-node cloud cluster while preserving reliable deployment and secret delivery. Resource limits and local persistent storage make the footprint predictable, and the separation between Terraform provisioning, Kustomize workloads and SSM-driven CD provides repeatable deployment steps. The successful main and tag pipelines, running nodes, readiness, dashboards and backup artifact establish the core working system.

With more time, priority would be narrowing SSH/API exposure and switching CD to OIDC, followed by moving database hosting into a genuinely private network and improving control-plane/data availability. The final assessment still requires live HPA, drain, rolling update/rollback, least-privilege and password rejection, restore, rotation, deliberate alert and request_id demonstrations. Remaining submission items are the three Releases, final tag, approved-environment evidence, saved cost estimate, teardown/reprovision proof and the 3–5 minute demo video linked in README. These are outstanding evidence or implementation gaps, so full rubric credit cannot yet be claimed. The README provides architecture, deploy and rollback instructions, dashboard links and four ADRs; the recorded cloud evidence supports preparation for the seven-minute presentation and oral defence.
