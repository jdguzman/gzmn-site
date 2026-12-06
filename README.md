# GZMN Limited

Rails consultancy website with a contact form and a private ActiveAdmin enquiries inbox at `/admin`. The original ink/lime design, GZMN wordmark and first-party product section are retained. Contact submissions are saved to SQLite; this version sends no email and needs no worker, Redis, queue or scheduled job.

## Local development

Use Ruby 3.4 (the production image pins 3.4.11), then:

```sh
bundle install
bin/rails db:prepare
bin/rails server
```

Open <http://localhost:3000>. Create your own administrator with a hidden password prompt:

```sh
bin/rails admin:create EMAIL=info@gzmn.io
```

There are no default credentials, public registration, or email password resets. Passwords must be at least 14 characters. Every admin can use **My Account** to change their password by entering their current password and confirming a new one. The current session stays signed in; other sessions using the old password are invalidated. Use `bin/rails admin:reset_password EMAIL=info@gzmn.io` if an account holder forgets their password. Admin sessions expire after 30 minutes of inactivity.

The first account created with `admin:create` is the owner. **Admin Users** is visible only to the owner, who can add, edit and delete other administrators. Set a password when creating an account and share it privately; no invitation email is sent. Leaving both password fields blank when editing another admin preserves their password. New admins can only view enquiries and change their own password. Owner access cannot be granted in the UI, and the owner account cannot be deleted or demoted. The migration that introduces ownership grants it to the oldest existing account; on the live site this is `info@gzmn.io`.

ActiveAdmin can list, search, filter and view submissions; it has no submission editing, deletion or bulk actions.

## Contact protection

The public form validates and limits all fields, uses Rails CSRF protection, a hidden honeypot, an expiring session-bound form token, duplicate-submission protection, and per-IP limits. Visitors must spend at least two seconds on the form before sending it. The email address is not published in the page.

Cloudflare Turnstile is enabled by default in production. Provide `TURNSTILE_SITE_KEY` and `TURNSTILE_SECRET_KEY` for the actual hostname. Verification happens on the server and checks both hostname and the `contact` action; verification failures do not save the enquiry. Development and tests disable Turnstile by default. To test it locally, enable it and use an appropriate pair of Cloudflare test keys.

The app uses one Puma process, so rate limits live in a bounded memory cache and reset when the process restarts. A shared limiter is needed if this architecture changes. The contact limit is five POST attempts per IP per hour; admin sign-in and password changes each have a separate limit of ten attempts per IP per fifteen minutes.

## Configuration

See `.env.example` for environment variable names. Rails does not load that file automatically: export variables or configure the deployment environment. Keep all real secrets out of Git. Production requires `SECRET_KEY_BASE`, the allowed public hostname(s), and the Turnstile keys. `DATABASE_PATH` defaults to `storage/production.sqlite3`.

HTTPS terminates at the Kubernetes Gateway. Rails assumes that trusted proxy and sets secure cookies; the app service should remain private. The public `/up` endpoint is a process health check. Customer data and admin pages are not cached. Add the verified company registration details and an appropriate privacy notice before public launch.

## Deploy to Kubernetes

The production Docker image runs as a non-root user and precompiles ActiveAdmin assets. Database migrations run separately in the Kubernetes init container. The manifests use one StatefulSet replica and a retained 2 GiB DigitalOcean volume. Do not scale beyond one replica while using this SQLite deployment.

Read [the deployment guide](docs/kubernetes.md) for the existing cluster's Gateway integration, secrets, image settings and backup/restore procedure. Production serves `gzmn.io` and `www.gzmn.io`; the production overlay pins the deployed image by digest. The shared Gateway is managed by its existing platform Helm release and uses dhub’s existing Let’s Encrypt issuer with dedicated GZMN listeners and certificates.

## Backups

```sh
BACKUP_PATH=/absolute/path/to/new-backup.sqlite3 bin/rails db:backup
```

The task takes a consistent SQLite snapshot and checks its integrity. Copy snapshots off the cluster: a retained volume alone is not a backup. Backups are manual in this first version. The deployment guide explains restoring while the application is stopped.

## Verification

```sh
bin/rails test
bin/rails zeitwerk:check
SECRET_KEY_BASE_DUMMY=1 RAILS_ENV=production bin/rails assets:precompile
```

Tests cover validation, submission persistence, CSRF, token expiry/session binding/replay, honeypot, failed spam verification, rate limiting, escaped customer content, owner-only account management and authenticated password changes.

## Files and design

- `app/views/site/index.html.erb`: page copy and contact form.
- `public/site/styles.css` and `public/site/script.js`: public site presentation.
- `public/site/assets/`: reusable GZMN SVG logos and generated hero artwork.
- `app/admin/`: enquiries inbox, dashboard, owner-only user management and personal password changes.
- `deploy/kubernetes/`: base resources and environment overlays.
- `dist/`: original static design archive; not the Rails deployment source.

Typography uses Google Fonts with system fallbacks. The existing Sites preview remains a separate static review copy; this Rails application is intended for the DigitalOcean cluster.
