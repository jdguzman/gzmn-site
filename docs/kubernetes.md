# Kubernetes deployment

These manifests run the Rails web application as one StatefulSet replica. The
SQLite database is on the `gzmn-data` persistent volume at
`/rails/storage/production.sqlite3`; there are no worker, queue, or CronJob
resources. Do not scale this workload above one replica while SQLite is in use.

The production overlay serves `gzmn.io` and `www.gzmn.io`. It pins the published image by immutable digest. See
[`kustomization.yaml`](../deploy/kubernetes/overlays/production/kustomization.yaml) for the current tag and digest. The base and
production overlay target namespace `gzmn`; the staging overlay creates and
targets `gzmn-staging` and keeps example hostnames until staging is chosen.

## Current rollout status (30 September 2026)

The shared `platform` Helm release was upgraded to revision 5 using the reviewed
GZMN values override. Both domains resolve to the shared load balancer, and
`platform/gzmn-tls` and `platform/gzmn-www-tls` are Ready. Their certificates
expire on 29 December 2026 and are managed by the existing cert-manager issuer.
TLS verification against the Gateway succeeds for both hostnames; HTTP redirects
to HTTPS with status 301. Existing CRM listeners and certificates remain healthy.

The Rails application is deployed in `gzmn` as StatefulSet `gzmn` with one
healthy pod. Its `gzmn-data` claim is Bound to a retained 2 GiB volume. Both
HTTPS route parents are accepted. Homepage, `/up` and `/admin/login` return
HTTP 200 on both hostnames, with certificate validation passing. Requests from
the cluster also verified public DNS and HTTPS without address overrides.

The Turnstile keys are populated. A real browser submission on `www.gzmn.io`
passed Turnstile, displayed confirmation and was verified in SQLite. That
specific temporary test enquiry was removed afterward. The initial
`info@gzmn.io` administrator was created with explicit user approval; sign-in
and authenticated inbox access passed. Its generated credentials are stored
only in the ignored, owner-readable `.local/admin-login.txt` file. An initial
consistent database backup was copied off the cluster to
`.local/backups/gzmn-20260930-initial.sqlite3` and passed an integrity check;
backups remain manual after this initial snapshot.

Admin-user management is deployed. The ownership migration preserves the initial
`info@gzmn.io` account as the owner without changing its password. The owner can
create, edit and remove other admins under **Admin Users**. Other admins have
read-only enquiry access and **My Account** for changing their own password.
Changing a password requires the current password; account creation sends no
email. Owner access cannot be assigned through the UI and the owner cannot be
deleted. The account-management tests cover direct requests as well as menus.

Before the ownership migration, a consistent snapshot was copied to
`.local/backups/gzmn-20260930-before-user-management.sqlite3`. Its integrity check
passed, and the migration was rehearsed on a separate copy before deployment.
The production migration completed successfully and the web pod became Ready;
the existing login and both account-management pages were verified in a browser.

At verification, the local network resolver still returned no address for the
apex hostname, while public resolvers and the cluster resolved both names.
The `www` hostname worked in the local browser. This is separate from the
healthy deployed service; no DNS configuration was changed to work around it.

## Prerequisites

The cluster is `do-nyc2-chusa-k8s-cluster`. Its `do-block-storage-retain`
StorageClass provides a retained, expandable `ReadWriteOnce` DigitalOcean
volume. The manifest requests 2 GiB. `gzmn-data` is an explicit PVC rather than
a StatefulSet claim template, so its lifecycle is independent of the
StatefulSet. The retained StorageClass provides the volume's retention behavior.

Before applying an overlay, create its namespace secret by your approved secret
delivery system. The manifests intentionally contain no secret values.

| Secret | Required keys |
| --- | --- |
| `gzmn-secrets` | `SECRET_KEY_BASE` |
| `gzmn-secrets` | `TURNSTILE_SITE_KEY` and `TURNSTILE_SECRET_KEY` only when Turnstile is enabled |

`APP_HOST` and `ALLOWED_HOSTS` are non-secret ConfigMap values. `ALLOWED_HOSTS`
is a comma-separated list. `TURNSTILE_ENABLED` is set to `true` in the
production-oriented base, so both Turnstile keys are required for the public
contact form to accept submissions. The application still boots if they are
absent, but the form returns a meaningful failure. Set the value to `false` in
an environment where Turnstile is deliberately unavailable.

The pod runs as UID/GID 1000 and mounts the PVC as `/rails/storage`. Both the
migration init container and the web container receive the same environment and
mount. The init container runs `bundle exec rails db:prepare` before the web
server starts. It has the same modest resource request and memory limit as the
web container, since migrations can load the Rails application. A headless
`gzmn-headless` Service governs the StatefulSet; the ordinary cluster-IP
`gzmn` Service remains the HTTPRoute backend. The web container keeps the
image's normal command, listens on port 3000, and exposes `/up` as its
process-health endpoint. TLS terminates at the Gateway and requests then reach
Rails over the cluster network. Rails uses `assume_ssl` and `force_ssl`; `/up`
is exempt from that redirect so the kubelet's HTTP probes remain valid.

## Gateway integration

`platform/shared` is a Cilium Gateway managed by the dhub platform Helm
release. Do not apply a replacement Gateway manifest or change its live object
directly. The existing CRM listeners and certificates must remain untouched.

[`values.yaml`](../deploy/kubernetes/platform-gateway/values.yaml) is a narrow
dhub chart override that adds two enabled hosts: `gzmn.io` and `www.gzmn.io`.
The chart creates `gzmn-https` and `gzmn-www-https` listeners, separate
`gzmn-tls` and `gzmn-www-tls` Certificates and Secrets in `platform`, and HTTP
to HTTPS redirect routes. Certificate renewal is managed by cert-manager through the existing `platform/letsencrypt-live` Issuer; no second ACME setup is needed. The
listeners admit only the `gzmn` namespace, matching the application route.

Pass the override last with the complete, tracked platform values-file set. Do
not use `--reuse-values` or `--reset-values`: either can unintentionally discard
or preserve stale live configuration. If the current release relies on an
untracked local ACME values file, include it in every command without committing
its contents. Future platform upgrades must retain the same complete values-file
set and this GZMN override.

Set the chart directory and context explicitly. This render-only command does
not change the cluster:

```sh
DHUB_DIR=/Users/jdg/development/personal/work-projects/dhub
KUBE_CONTEXT=do-nyc2-chusa-k8s-cluster
helm template platform "$DHUB_DIR/deploy/helm/platform" --namespace platform \
  -f "$DHUB_DIR/deploy/helm/platform/values.yaml" \
  -f "$DHUB_DIR/deploy/platform/live-certificates.yaml" \
  -f "$DHUB_DIR/deploy/platform/production-cutover.yaml" \
  -f deploy/kubernetes/platform-gateway/values.yaml
```

For a reviewed live upgrade, use the same complete file order:

```sh
helm upgrade --install platform "$DHUB_DIR/deploy/helm/platform" \
  --kube-context "$KUBE_CONTEXT" --namespace platform \
  -f "$DHUB_DIR/deploy/helm/platform/values.yaml" \
  -f "$DHUB_DIR/deploy/platform/live-certificates.yaml" \
  -f "$DHUB_DIR/deploy/platform/production-cutover.yaml" \
  -f deploy/kubernetes/platform-gateway/values.yaml
```

Include the current local ACME values file in its established position when one
is in use. Compare the rendered manifest and live release values before the upgrade.

## Render, review, and apply

Use an immutable registry tag in place of `replace-me` before applying. DNS must
be ready before the platform chart requests HTTP-01 certificates: create an A
record for `gzmn.io` (`@`) pointing to `159.89.218.146`, and a CNAME for
`www.gzmn.io` pointing to `gzmn.io`. Change only these web records; do not alter
mail records. Render and inspect the intended application environment first:

```sh
kubectl kustomize deploy/kubernetes/overlays/production
kubectl create --dry-run=client --validate=false -k deploy/kubernetes/overlays/production
```

After DNS is visible, use the reviewed dhub platform Helm upgrade above to add
the listeners, HTTP-01 Certificates, and redirects. Then create the namespace
secret, set the image tag, and apply the selected overlay:

```sh
kubectl apply -k deploy/kubernetes/overlays/production
kubectl -n gzmn rollout status statefulset/gzmn
kubectl -n gzmn get httproute gzmn
```

Wait for both GZMN Certificates to become Ready and check that the route has an
accepted parent and resolved references. Verify `/up` through both HTTPS
hostnames and separately verify the ActiveAdmin login. Bootstrap the administrator once after the first
rollout with `bin/rails admin:create EMAIL=info@gzmn.io`, supplying the password
through the approved secret-aware execution path (the task accepts hidden stdin
or `ADMIN_PASSWORD`; never commit either value). There is no initial email or
SMTP delivery path; contact submissions are handled in ActiveAdmin. The database
migration runs with each new pod, so review migration compatibility before a
rollback to an older image.

## Updating secrets in Headlamp

In the raw YAML editor, `data` values are base64 encoded. To paste the Turnstile
keys as plain text, keep the existing `data.SECRET_KEY_BASE` unchanged, remove
only the two Turnstile entries from `data`, and add a top-level `stringData` map
containing `TURNSTILE_SITE_KEY` and `TURNSTILE_SECRET_KEY`. Kubernetes encodes
those values on save. Never replace the Rails signing key during a routine
Turnstile update. Once an application pod exists, restart the StatefulSet after
updating environment-backed secrets so the process receives the new values.

## SQLite backup and restore

Backups are manual by design; there is no in-cluster backup CronJob. Run the
Rails task with a dated target below `/rails/storage/backups`; it uses SQLite's
online backup API rather than copying a live database file:

```sh
BACKUP_PATH=/rails/storage/backups/gzmn-YYYYMMDD.sqlite3 bin/rails db:backup
```

Then copy that completed backup from the pod and upload the copied file to
approved off-cluster storage. Confirm the uploaded backup can be read before
considering it usable.

For a restore, schedule a maintenance window and make sure no application pod
can open the database:

```sh
kubectl -n gzmn scale statefulset/gzmn --replicas=0
kubectl -n gzmn get pods
```

Wait until the GZMN pod is gone, restore a verified off-cluster backup onto the
`gzmn-data` volume at `/rails/storage/production.sqlite3` with ownership UID/GID
1000, then scale back to one replica and wait for rollout. Preserve the current
database as a separately uploaded rollback copy before replacing it. With every database connection stopped, also move any old `production.sqlite3-wal` and `production.sqlite3-shm` sidecars aside with the old database; never pair those files with the restored snapshot. Perform
the volume file operation using an approved one-off recovery pod or a volume
attachment procedure; do not run it while the StatefulSet has replicas.

```sh
kubectl -n gzmn scale statefulset/gzmn --replicas=1
kubectl -n gzmn rollout status statefulset/gzmn
```
