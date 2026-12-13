# Keycloak (`keycloak.waynevanson.com`)

[Keycloak](https://www.keycloak.org/) provides OIDC/OAuth2/SAML for the other
services on the server. It runs from `modules/hostModules/server/keycloak.nix`:

- nginx terminates TLS with the shared `waynevanson.com` certificate and
  reverse-proxies to `127.0.0.1:8080`.
- Keycloak listens on loopback only, with `proxy-headers = xforwarded` so it
  builds `https://keycloak.waynevanson.com` URLs.
- Data lives in the local PostgreSQL instance (`keycloak` role and database are
  provisioned by the NixOS module). State/cache is in `/var/lib/keycloak`.
- Keycloak connects through the local PostgreSQL socket (`/run/postgresql`) and
  authenticates with peer auth as its dynamic `keycloak` system user. No
  database password is needed, and `postgresql.nix` never has to accept
  Keycloak over TCP.

The bootstrap admin password is in `.sops.secrets.yaml` as
`keycloak/admin-password` and is installed at
`/run/secrets/keycloak-admin-password`. The old `keycloak/db-password` entry is
no longer used because socket/peer authentication needs no password.

## 1. DNS (do this first)

Create an `A` record for `keycloak.waynevanson.com` at the same address as
`waynevanson.com`. The name is part of the shared `waynevanson.com` ACME
certificate, so **a missing record makes renewal fail for every site on it**
(blog, S3, Jellyfin, WordPress), not just Keycloak.

## 2. Deploy

```sh
nix run .#server switch

curl -I https://keycloak.waynevanson.com
systemctl status keycloak.service nginx.service
```

If the page does not load, check `journalctl -u keycloak -n 100` for the
database connection first. The module orders Keycloak after
`postgresql.target`, and `postgresql-setup` creates the role and database on
boot.

## 3. First login

The `admin` user in the `master` realm is created on the first start with the
password from sops:

```sh
# on the server
sudo cat /run/secrets/keycloak-admin-password
```

Open <https://keycloak.waynevanson.com> and log in as `admin`. There is no
self-service recovery for `admin` from the UI, so change the password and add a
real email address under *Users -> admin* straight away.

`bootstrap-admin-password` is only read while the master realm has no users, so
leaving it in the config is harmless; it is also the fallback if the `admin`
account is ever lost (delete the master realm's users in the database and
restart to re-bootstrap).

## 4. Backups

The `keycloak` database is included in `services.postgresqlBackup`
(`/srv/data/backups/postgresql`, on the RAID array, daily zstd dumps). The
database — not `/var/lib/keycloak` — is the source of truth for realms, clients
and users. On a reinstall, restore the newest `keycloak.sql.zst` after
`postgresql` has started and before starting Keycloak.

## Database credentials

Keycloak authenticates over the local Unix socket with peer auth, so there is no
database password to rotate. Only processes running as the `keycloak` dynamic
user can connect as the `keycloak` role.
