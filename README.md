# Bike sharing | dv-iassin-zinulla-5483

Campus bike rentals and returns through a FastAPI service. The project uses the
`dv-iassin-zinulla-5483` variant in AWS Frankfurt (`eu-central-1`).

## Architecture

```mermaid
flowchart LR
    Users -->|HTTP| Traefik
    GitHub["GitHub Actions"] -->|Push image| GHCR
    GitHub -->|OIDC and SSM Run Command| Control
    subgraph VPC["AWS VPC 10.200.0.0/16"]
        Control["k3s control plane"]
        Worker["k3s worker"]
        Traefik --> App["Bike sharing app · 2–5 replicas"]
        Control --- App
        Worker --- App
        App --> MySQL["MySQL 8.4 · ClusterIP and local PVC"]
        App --> Prometheus
        Alloy --> Loki
        Grafana --> Prometheus
        Grafana --> Loki
        MySQL --> Backup["Backup CronJob"]
    end
    Control -->|Pull image| GHCR
    Worker -->|Pull image| GHCR
    Control -->|Bootstrap reads SecureString| SSM["SSM Parameter Store"]
    App -->|Attachments| Uploads["Private S3 uploads bucket"]
    Backup -->|MySQL dump| Backups["Private S3 backups bucket"]
```

| Component | Configuration |
| --- | --- |
| Network | VPC `10.200.0.0/16` with public and private subnets. The two EC2 nodes run in the public subnet. MySQL is reachable inside the cluster through a ClusterIP. |
| `k3s-2-nodes` | One control-plane EC2 node and one worker. Traefik serves HTTP. The app has readiness and liveness probes, and the HPA targets 70% CPU with 2–5 replicas. |
| MySQL 8.4 | A control-plane StatefulSet with a local PVC. `admin` owns schema operations and backups, `app_rw` can read and modify rows, and `app_ro` can only read. `validate_password` requires 15 or more characters, including a symbol, a digit, and mixed case. |
| Secrets and storage | EC2 instance profiles authorize access to SSM `SecureString` parameters and project S3 buckets. Bootstrap creates Kubernetes Secrets. S3 stores attachments and daily MySQL backups at `38 3 * * *` UTC with 14-day retention. |
| Observability | Prometheus and the Grafana RED dashboard track request rate, errors and duration. Alerts cover 5xx above 4%, p95 above 800 ms and unavailable replicas. Alloy ships container logs to Loki, which retains them for seven days. |

[Dashboard JSON](deploy/k8s/monitoring/bike-sharing-red.json) ·
[Monitoring and log queries](deploy/k8s/README.md#monitoring-and-alerts) ·
[Architecture decisions](docs/adr/) · [Project report](REPORT.md) · [Final report (Markdown)](docs/FINAL-REPORT.md) · [Final report (PDF)](docs/FINAL-REPORT.pdf)

## Run locally

Copy `.env.example` to `.env` and set the local passwords and `SECRET_KEY`. Then
start the service and check readiness from the repository root.

```bash
cp .env.example .env
# Edit .env before starting the service.
docker compose up --build -d
bash ops/healthcheck.sh --url http://localhost:8000
curl -fsS http://localhost:8000/api/bikes
```

Use `docker compose --profile monitoring up --build` to include local
Prometheus and Grafana. Run CI checks locally with Python 3.12.

```bash
python -m pip install -r requirements-dev.txt
ruff check .
ruff format --check .
pytest -q
```

## Deploy from scratch

Use Bash, Terraform 1.6+, Git and AWS CLI v2 with an AWS identity authorized
to provision the resources. Have an SSH key pair ready. Run these commands
from the repository root.

1. Provision the VPC, EC2 nodes, buckets and Parameter Store paths. Keep the
   Terraform state private because it contains the initial secret values.

   ```bash
   export AWS_DEFAULT_REGION=eu-central-1
   export TF_VAR_ssh_public_key="$(cat ~/.ssh/id_ed25519.pub)"
   terraform -chdir=infra/terraform init
   terraform -chdir=infra/terraform plan
   terraform -chdir=infra/terraform apply
   server_ip=$(terraform -chdir=infra/terraform output -raw k3s_server_public_ip)
   server_id=$(terraform -chdir=infra/terraform output -raw k3s_server_instance_id)
   aws ssm describe-instance-information \
     --filters "Key=InstanceIds,Values=$server_id" \
     --query 'InstanceInformationList[0].PingStatus' --output text
   ```

   Wait for SSM status `Online`. On Ubuntu, inspect the agent with
   `sudo snap services amazon-ssm-agent` and bootstrap with
   `sudo journalctl -u cloud-final -n 100 --no-pager`.

2. Connect with `ssh "ubuntu@$server_ip"`. On the control plane, clone the
   project and wait for bootstrap to register both nodes and populate the
   Secrets. Set the public IP from step 1 as `INGRESS_HOST` in this shell.

   ```bash
   git clone https://github.com/iasinskiy/dv-iassin-zinulla-5483-campus-platform.git
   cd dv-iassin-zinulla-5483-campus-platform
   export ns=dv-iassin-zinulla-5483 AWS_DEFAULT_REGION=eu-central-1
   kubectl get nodes -o wide
   kubectl -n "$ns" get secret app-secrets mysql-secrets "$ns-grafana-secrets"
   ```

3. Confirm that the pinned image in the base manifests can be pulled from
   GHCR, then apply the manifests. On an existing cluster, see the [MySQL
   migration notes](deploy/k8s/README.md#bike-sharing-on-k3s) before applying.
   To bootstrap with the current `sha-<commit>` image, run the main-branch CD
   after completing the GitHub configuration below. It applies the same
   manifests with the image tag set before submission.

   ```bash
   kubectl apply -k deploy/k8s/
   kubectl -n "$ns" rollout status statefulset/mysql --timeout=5m
   kubectl -n "$ns" rollout status deployment/bike-sharing-app --timeout=5m
   kubectl -n "$ns" get ingress,pods,hpa
   ```

4. From your workstation, check Traefik and confirm that the app can reach
   MySQL and S3. Keep the public IP available for incident checks.

   ```bash
   export INGRESS_HOST="$server_ip"
   bash ops/healthcheck.sh --url "http://$INGRESS_HOST"
   curl -fsS "http://$INGRESS_HOST/api/bikes"
   ```

## Configure GitHub Actions and AWS OIDC

Use a public GHCR package so the nodes can pull the app. In the package
settings, grant this repository write access under **Manage Actions access**
if the package is already present.

1. In AWS IAM, add or reuse the GitHub OIDC provider
   `token.actions.githubusercontent.com` with audience `sts.amazonaws.com`.
   Create a deploy role with the following trust policy. The two subjects
   bind assumption to the repository's deploy environments.

   ```json
   {
     "Version": "2012-10-17",
     "Statement": [{
       "Effect": "Allow",
       "Principal": {
         "Federated": "arn:aws:iam::<account-id>:oidc-provider/token.actions.githubusercontent.com"
       },
       "Action": "sts:AssumeRoleWithWebIdentity",
       "Condition": {
         "StringEquals": {
           "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
           "token.actions.githubusercontent.com:sub": [
             "repo:iasinskiy/dv-iassin-zinulla-5483-campus-platform:environment:continuous",
             "repo:iasinskiy/dv-iassin-zinulla-5483-campus-platform:environment:production"
           ]
         }
       }
     }]
   }
   ```

2. Attach this permissions policy to the deploy role. Replace
   `<account-id>` and `<server-instance-id>` with the account and Terraform
   output from step 1 of deployment. Update the policy and repository variable
   if Terraform replaces the control plane.

   ```json
   {
     "Version": "2012-10-17",
     "Statement": [
       {
         "Effect": "Allow",
         "Action": "ssm:SendCommand",
         "Resource": [
           "arn:aws:ssm:eu-central-1::document/AWS-RunShellScript",
           "arn:aws:ec2:eu-central-1:<account-id>:instance/<server-instance-id>"
         ]
       },
       {
         "Effect": "Allow",
         "Action": "ssm:GetCommandInvocation",
         "Resource": "*"
       }
     ]
   }
   ```

3. In **Settings → Secrets and variables → Actions**, add repository variables.

   | Variable or secret | Value |
   | --- | --- |
   | `AWS_DEPLOY_ROLE_ARN` (variable) | ARN of the IAM role configured above. |
   | `K3S_CONTROL_PLANE_INSTANCE_ID` (variable) | `terraform -chdir=infra/terraform output -raw k3s_server_instance_id`. |
   | `GITHUB_TOKEN` (automatic) | GitHub supplies this token for CI and GHCR publishing. OIDC supplies short-lived AWS credentials. |

4. In **Settings → Environments**, create `continuous` and `production` before
   enabling deployment. Set **Deployment branches and tags** to **Selected
   branches and tags**. Allow only branch `main` for `continuous`. Allow branch
   `main` and tag pattern `v*` for `production`. In `production`, add a
   **Required reviewer**, enable **Prevent self-review**, and disable
   administrator bypass. The reviewer verifies the tag points to a commit
   from protected `main` with a successful CI build, then selects **Review
   deployments → Approve and deploy** in the Actions run.

   [GitHub OIDC on AWS](https://docs.github.com/en/actions/how-tos/secure-your-work/security-harden-deployments/oidc-in-aws) ·
   [GitHub deployment environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)

### Deployments and releases

A push to `main` runs CI, then publishes the scanned image to
`ghcr.io/iasinskiy/dv-iassin-zinulla-5483-campus-platform:sha-<commit>`.
CD renders the Kustomize manifests with that image reference and applies
them via AWS SSM Run Command. The workflow waits for MySQL and the app to
complete their rollouts.

A `vX.Y.Z` tag on a built `main` commit starts a `production` deployment.
After approval, CD tags the existing SHA image with the version and deploys
it to the same cluster. Push each version tag once. For each approved
version, publish a GitHub Release with the relevant [changelog](CHANGELOG.md)
entries.

```bash
git switch main
git pull --ff-only
# Confirm that CI published the SHA image for HEAD before creating the tag.
git tag -a v0.1.0 -m "Release v0.1.0"
git push origin v0.1.0
```

## Operational runbook

Run the `kubectl` commands on the control plane from the repository root.
Set `ns=dv-iassin-zinulla-5483` and `AWS_DEFAULT_REGION=eu-central-1` as in
deployment step 2, and set `INGRESS_HOST` to the control-plane public IP.

### Availability and troubleshooting

```bash
bash ops/healthcheck.sh --url "http://$INGRESS_HOST"
kubectl get nodes
kubectl -n "$ns" get ingress,svc,pods -o wide
kubectl -n "$ns" get events --sort-by=.lastTimestamp
kubectl -n "$ns" describe deployment bike-sharing-app
kubectl -n "$ns" logs -l app=bike-sharing-app --all-containers --tail=50
kubectl -n "$ns" logs statefulset/mysql --tail=50
sudo journalctl -u k3s -n 100 --no-pager
sudo ss -lntp | grep -E ':(80|443|6443)\b'
```

If CD fails, check the Actions log for the SSM command ID. In AWS Systems
Manager → **Run Command**, open the invocation and inspect its output.
Use `kubectl describe pod` for scheduling, image pull or probe failures.
Use the [monitoring guide](deploy/k8s/README.md#monitoring-and-alerts) to
port-forward Grafana and Prometheus and inspect their dashboards and alerts.

### HPA and worker drain

Run a load test against a test deployment. Watch CPU utilization and the
replica count in another terminal until the HPA scales up, then watch it
return to two replicas after the load stops.

```bash
kubectl -n "$ns" top pods -l app=bike-sharing-app
kubectl -n "$ns" get hpa bike-sharing-hpa -w
# In another terminal with hey installed:
hey -z 3m -c 30 "http://$INGRESS_HOST/api/bikes"
```

With both nodes Ready, keep probing readiness while draining the worker.
The single MySQL instance depends on the control-plane disk.

```bash
# In a separate terminal, keep this running through the drill:
while sleep 1; do
  curl -fsS --max-time 5 -o /dev/null "http://$INGRESS_HOST/readyz" ||
    date -u '+%FT%TZ readiness probe failed'
done
```

```bash
worker=$(kubectl get nodes -l '!node-role.kubernetes.io/control-plane' \
  -o jsonpath='{.items[0].metadata.name}')
kubectl cordon "$worker"
kubectl drain "$worker" --ignore-daemonsets --delete-emptydir-data --timeout=5m
kubectl -n "$ns" get pods -l app=bike-sharing-app -o wide
kubectl -n "$ns" rollout status deployment/bike-sharing-app --timeout=5m
kubectl uncordon "$worker"
```

### Back up and restore MySQL

Trigger a manual run of the scheduled backup and record the S3 object key
printed by the upload container.

```bash
job="$ns-mysql-backup-$(date -u +%Y%m%dT%H%M%SZ)"
kubectl -n "$ns" create job --from="cronjob/$ns-mysql-backup" "$job"
kubectl -n "$ns" wait --for=condition=complete "job/$job" --timeout=10m
kubectl -n "$ns" logs "job/$job" -c upload
aws s3 ls "s3://$ns-backups/mysql/"
```

Restore in a maintenance window. Confirm the archive and take a fresh
pre-restore backup using the commands above. Use the selected key explicitly
so the safety backup remains available. Pause CD and suspend the scheduled
backup, then wait for any active backup jobs to finish before restoring.

```bash
backup_key='mysql/mysql-campus-<chosen-timestamp>.sql.gz'
aws s3api head-object --bucket "$ns-backups" --key "$backup_key"
kubectl -n "$ns" patch cronjob "$ns-mysql-backup" \
  --type=merge -p '{"spec":{"suspend":true}}'
kubectl -n "$ns" get jobs
hpa_file=$(mktemp)
kubectl -n "$ns" get hpa bike-sharing-hpa -o json |
  jq '{apiVersion, kind, metadata: {name: .metadata.name, namespace: .metadata.namespace}, spec}' > "$hpa_file"
kubectl -n "$ns" delete hpa bike-sharing-hpa
kubectl -n "$ns" scale deployment/bike-sharing-app --replicas=0
kubectl -n "$ns" rollout status deployment/bike-sharing-app --timeout=5m
kubectl -n "$ns" get pods -l app=bike-sharing-app
```

Once the app pods and backup jobs have stopped, restore the selected archive.

```bash
bash ops/restore.sh "$backup_key"
```

The archive replaces tables in `campus`. Once the restore completes, start
the app, check the restored records and resume normal operation. If the
restore fails, keep writes paused and recover using the pre-restore archive.

```bash
kubectl -n "$ns" scale deployment/bike-sharing-app --replicas=2
kubectl -n "$ns" rollout status deployment/bike-sharing-app --timeout=5m
curl -fsS "http://$INGRESS_HOST/api/bikes"
kubectl apply -f "$hpa_file"
rm -f "$hpa_file"
kubectl -n "$ns" patch cronjob "$ns-mysql-backup" \
  --type=merge -p '{"spec":{"suspend":false}}'
```

### Rotate the MySQL application password in SSM

Use a maintenance window because MySQL restarts to reload its probe
environment. Run the block with shell tracing disabled. Use an authorized
operator AWS profile for `ssm:PutParameter` and `ssm:GetParameter`. The node
profile can read the existing parameter. This procedure retains the old MySQL
password until the new one works in both MySQL and the app.

```bash
(
  set +x
  set -euo pipefail
  param="/$ns/mysql_app_rw_password"
  new_password="Aa1!$(openssl rand -hex 24)"

  mysql_root() {
    kubectl -n "$ns" exec -i mysql-0 -- sh -ec \
      'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql --protocol=socket --user=root'
  }

  printf "ALTER USER 'app_rw'@'%%' IDENTIFIED BY '%s' RETAIN CURRENT PASSWORD;\n" "$new_password" |
    mysql_root

  printf '%s' "$new_password" |
    jq -Rs --arg name "$param" '{Name: $name, Value: ., Type: "SecureString", Overwrite: true}' |
    aws ssm put-parameter --cli-input-json file:///dev/stdin

  synced=$(aws ssm get-parameter --name "$param" --with-decryption \
    --query Parameter.Value --output text)
  test "$synced" = "$new_password"
  for entry in mysql-secrets:mysql-app-rw-password app-secrets:db-password; do
    printf '%s' "$synced" |
      jq -Rs --arg key "${entry#*:}" '{data: {($key): (@base64)}}' |
      kubectl -n "$ns" patch secret "${entry%:*}" --type=merge --patch-file=/dev/stdin
  done

  kubectl -n "$ns" rollout restart statefulset/mysql
  kubectl -n "$ns" rollout status statefulset/mysql --timeout=5m
  kubectl -n "$ns" rollout restart deployment/bike-sharing-app
  kubectl -n "$ns" rollout status deployment/bike-sharing-app --timeout=5m
  bash ops/healthcheck.sh --url "http://$INGRESS_HOST"
  printf "ALTER USER 'app_rw'@'%%' DISCARD OLD PASSWORD;\n" | mysql_root
)
```

If a step fails before the discard, keep the secondary password active. If
SSM contains the new value, use it to resume from the Secret patches. If the
SSM write failed and the parameter contains the old value, restore that value
as the primary MySQL password before beginning another rotation. Terraform
seeds this parameter at creation and preserves subsequent rotations.

### Roll back a deployment

In **Actions → cd → Run workflow**, choose `main` and fill one input.
Use `rollback_revision` with a revision from rollout history, or `0` for
the previous revision. Use `image_tag` to redeploy a known-good
`sha-<commit>` or `vX.Y.Z` image. Approve the `production` deployment
and check the rollout and health endpoints.

For a direct rollback on the control plane, run the following with CD idle.

```bash
kubectl -n "$ns" rollout history deployment/bike-sharing-app
kubectl -n "$ns" rollout undo deployment/bike-sharing-app
kubectl -n "$ns" rollout status deployment/bike-sharing-app --timeout=5m
bash ops/healthcheck.sh --url "http://$INGRESS_HOST"
```

If an incident also requires reverting manifests, revert the change via a
pull request so the next main deployment reapplies the intended configuration.
Keep database recovery in the restore procedure above.
