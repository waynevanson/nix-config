# Attic binary cache

`atticd` runs on the server and stores NAR content in the `attic` bucket of the
self-hosted Garage S3 instance. Metadata lives in SQLite on the server; the S3
bucket holds the content-addressed NAR files/chunks, not a browsable binary
cache.

```
client ──TLS──> nginx (atticd.waynevanson.com) ──> atticd ──> Garage S3
                                                             (attic bucket)
```

## Components

- `modules/hostModules/server/atticd.nix` — atticd, the nginx vhost, and the
  `atticd-bootstrap` unit that creates and signs the public `default` cache.
- `modules/hostModules/server/garage.nix` — creates the `attic` bucket and the
  dedicated `atticd` Garage key.
- `modules/nixosModules/preset/nix.nix` — adds the cache to `substituters` and trusts
  its public signing key on every host.
- `modules/nixosModules/preset/services/attic-client.nix` — the `watch-store`
  service that pushes locally built paths to the cache.

## Deploy

```sh
nix run .#server switch
```

The first activation runs `atticd-bootstrap`, which:

1. mints a short-lived admin token with `atticd-atticadm`;
2. creates the public `default` cache with the signing key from sops secret
   `atticd/cache-signing-key`;
3. re-applies the signing key and priority if the cache already exists.

Verify it:

```sh
curl -fsS https://atticd.waynevanson.com/
curl -fsS https://atticd.waynevanson.com/default/nix-cache-info
systemctl status atticd atticd-bootstrap
sudo journalctl -u atticd-bootstrap -b
```

Caches are public to pull, so `nix.settings.substituters` needs no credentials.
Only push calls require a token.

## Push paths

Both hosts push automatically through `attic-client.service`
(`attic watch-store default`), enabled on the server in
`modules/hostModules/server/atticd.nix` and on the desktop in
`modules/hostModules/desktop/default.nix`. A token with push permission can also
be used manually:

```sh
attic login wayne https://atticd.waynevanson.com <token>
attic push default /nix/store/<path>
```

Do not run `attic use` on a host managed by this flake: it rewrites
`nix.conf` imperatively. The substituter and public key are already declared in
`modules/nixosModules/preset/nix.nix`.

## Tokens

Tokens are JWTs signed by sops secret `atticd/secret`. The client token in
`sops.secrets.attic-client-token` is read by the watch-store service. Mint a new
one on the server with:

```sh
sudo /run/current-system/sw/bin/atticd-atticadm make-token \
  --sub waynevanson \
  --validity 2y \
  --pull default \
  --push default
```

Store the output in sops (the value must be JSON-quoted):

```sh
sops set .sops.secrets.yaml \
  '["attic-client"]["token"]' "\"$TOKEN\""
```

Changing `atticd/secret` invalidates every existing token.

## Cache signing key

Attic signs each narinfo with an Ed25519 key. The private key is imported from
sops when `atticd-bootstrap` runs, and its public half is listed in
`modules/nixosModules/preset/nix.nix`:

```
default-1:1JLrgCaO1w9RNfeCr22K2Qx66YyIWgGLg6fznHxTA2A=
```

If you rotate `atticd/cache-signing-key`, the bootstrap unit imports the new key
on its next run. Update the public key in `nix.nix` (derive it with `nix key
convert-secret-to-public`) and redeploy clients before they try to substitute.
Narinfos are signed on request, so cached content does not need to be re-pushed.

## Storage and retention

- Garage bucket: `attic`, accessed with the `atticd` key
  (`garage/atticd-access-key` and `garage/atticd-secret-key` in sops).
- atticd metadata: `/var/lib/atticd/server.db` on the server.
- Generated cache data is garbage-collected with a 3-month default retention
  period (`garbage-collection.default-retention-period` in `atticd.nix`).
