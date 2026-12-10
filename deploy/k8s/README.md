# Bike sharing on k3s

On the k3s control plane, verify that Terraform has synced `app-secrets` and
`mysql-secrets` from SSM Parameter Store in the `dv-iassin-zinulla-5483`
namespace. The app uses the EC2 instance profile for S3 uploads and readiness.

```sh
kubectl -n dv-iassin-zinulla-5483 get secret app-secrets mysql-secrets
kubectl apply -k deploy/k8s
kubectl -n dv-iassin-zinulla-5483 rollout status statefulset/mysql
kubectl -n dv-iassin-zinulla-5483 rollout status deployment/bike-sharing-app
```

Traefik routes HTTP requests on port 80 to the app. MySQL uses an internal
ClusterIP and a k3s local-path claim on the control plane. For the worker drain
drill, drain the worker and verify that HTTP requests continue to succeed on the
control plane. MySQL data stays on the control-plane disk.

MySQL runs the schema and account scripts on an empty claim. For an existing
claim, back up the data and apply the schema, grants, and password policy before
switching to these manifests. If the previous StatefulSet is present, recreate
it while retaining the PVC to switch its governing Service to `mysql-headless`.
Updating a Kubernetes Secret for a MySQL account requires changing its password
in MySQL and restarting affected workloads.

## MySQL backups

The CronJob runs daily at 03:38 UTC. It uses the SSM-synced MySQL `admin`
account to dump the `campus` schema and data in one transaction, including
triggers and events. Avoid schema changes while the dump is running. The dump
container checks the gzip archive before the upload container starts. The
upload uses the node instance profile through IMDSv2 and writes to
`s3://dv-iassin-zinulla-5483-backups/mysql/` with SSE-S3. Retries of a Job use
the same object key. The S3 lifecycle expires backups after 14 days.

If the old `dv-iassin-zinulla-5483-mysql-backups` bucket was provisioned,
export any archives you need to retain before applying the Terraform bucket
name change. Terraform replaces the old bucket. Copy retained archives to the
new bucket under `mysql/`.

Run and inspect a one-off backup from the control plane:

```sh
ns=dv-iassin-zinulla-5483
job="$ns-backup-$(date -u +%Y%m%dT%H%M%SZ)"
kubectl -n "$ns" create job --from="cronjob/$ns-mysql-backup" "$job"
kubectl -n "$ns" wait --for=condition=complete "job/$job" --timeout=10m
kubectl -n "$ns" logs "job/$job" -c upload
aws s3 ls "s3://$ns-backups/mysql/"
```

Use `ops/restore.sh <s3-key>` or `ops/restore.sh latest` during a restore
window. The dump contains table definitions and can replace existing data.

## Monitoring and alerts

Bootstrap syncs `/$prefix/grafana_admin_password` from SSM into the Grafana
Secret. On an existing control plane, sync it after provisioning the parameter:

```sh
ns=dv-iassin-zinulla-5483
grafana_password=$(aws ssm get-parameter --region eu-central-1 \
  --name "/$ns/grafana_admin_password" --with-decryption \
  --query Parameter.Value --output text) &&
printf '%s' "$grafana_password" | kubectl -n "$ns" create secret generic \
  "$ns-grafana-secrets" --from-file=admin-password=/dev/stdin \
  --dry-run=client -o yaml | kubectl -n "$ns" apply -f -
unset grafana_password
```

After applying the manifests, use separate terminals to port-forward Grafana
and Prometheus:

```sh
kubectl -n dv-iassin-zinulla-5483 port-forward svc/dv-iassin-zinulla-5483-grafana 3000:3000
kubectl -n dv-iassin-zinulla-5483 port-forward svc/dv-iassin-zinulla-5483-prometheus 9090:9090
```

Sign in to Grafana as `admin` with the SSM password. Open **Bike sharing — RED
and health**. RED queries exclude health checks and metrics scrapes. Prometheus
scrapes each running app replica, the MySQL exporter as `app_ro`, k3s kubelet
resource metrics over HTTPS, and kube-state-metrics for deployment and pod
status. Grafana loads its dashboards and datasources from the repository at
startup. UI changes are stored for the lifetime of the Grafana pod.

In Prometheus, open `/targets` to inspect scrape errors and `/alerts` to see
pending and firing rules. The HTTP alerts use five-minute windows and fire
after five minutes above 4% 5xx or 800 ms p95. To verify the replica alert on a
disposable cluster, pause the HPA, scale the app to zero for over two minutes,
and reapply the manifests to restore both the replicas and HPA.

## Centralized logs

One Alloy pod tails containers in the platform namespace across both k3s nodes.
Loki uses a local-path PVC and keeps logs for seven days to cover a week of
troubleshooting within the node disk budget. Open **Explore** in Grafana with
the **Loki** datasource. Issue a request with a known ID and find its entry:

```sh
curl -H 'X-Request-ID: pr8-log-check' "http://$INGRESS_HOST/info"
```

```logql
{namespace="dv-iassin-zinulla-5483", app="bike-sharing-app", container="app"}
  | json | request_id="pr8-log-check"
```

The JSON entry includes `request_id`, `level`, `status`, and `path`.
`request_id` and `path` are parsed at query time to keep Loki's stream count
bounded.

## Manifest checks

```sh
kubectl kustomize deploy/k8s | kubeconform -strict -summary
trivy config --ignorefile deploy/k8s/.trivyignore.yaml --severity HIGH,CRITICAL --exit-code 1 deploy/k8s
```
