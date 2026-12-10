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

```sh
trivy config --ignorefile deploy/k8s/.trivyignore.yaml --severity HIGH,CRITICAL --exit-code 1 deploy/k8s
```
