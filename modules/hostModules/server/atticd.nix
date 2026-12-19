# Attic binary cache backed by Garage (S3).
#
# atticd keeps its metadata in SQLite on this host and stores NAR chunks in the
# dedicated `attic` Garage bucket. The bucket and a dedicated Garage key are
# provisioned declaratively in garage.nix.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  port = "2884";
  cache = "default";

  # Single-chunk NARs are served as a redirect to a presigned URL, so this
  # endpoint has to resolve for clients, not just for atticd. On the server,
  # system.nix maps every nginx vhost name to loopback, which keeps atticd's own
  # requests off the public internet.
  s3Endpoint = "https://s3.waynevanson.com";
in
{
  # Push paths that are built on the server into the cache.
  preset.services.attic-client.enable = true;

  # The pusher reaches the API through the public vhost, which resolves to
  # loopback on this host and needs nginx (and the certificate) to be up. It
  # also waits for the bootstrap unit so the cache exists before the first push.
  systemd.services.attic-client = {
    wants = [
      "nginx.service"
      "atticd-bootstrap.service"
    ];
    after = [
      "nginx.service"
      "atticd-bootstrap.service"
    ];
  };

  security.acme.certs."waynevanson.com".extraDomainNames = [ "atticd.waynevanson.com" ];

  sops = {
    # The cache signing key is imported by atticd-bootstrap below, so the public
    # key in modules/nixosModules/preset/nix.nix stays valid across reinstalls.
    secrets = {
      atticd-secret.key = "atticd/secret";
      # Read by the attic-client watch-store service enabled below.
      attic-client-token.key = "attic-client/token";
      atticd-cache-signing-key = {
        key = "atticd/cache-signing-key";
        restartUnits = [ "atticd-bootstrap.service" ];
      };
    };

    templates.atticd-environment-file = {
      content = ''
        ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64=${config.sops.placeholder.atticd-secret}
        AWS_ACCESS_KEY_ID=${config.sops.placeholder.garage-atticd-access-key}
        AWS_SECRET_ACCESS_KEY=${config.sops.placeholder.garage-atticd-secret-key}
      '';
      restartUnits = [ "atticd.service" ];
    };
  };

  services = {
    atticd = {
      enable = true;
      environmentFile = config.sops.templates.atticd-environment-file.path;
      settings = {
        # Only nginx and the bootstrap unit talk to atticd, so keep the API off
        # the public interfaces.
        listen = "127.0.0.1:${port}";
        # The bootstrap service talks to the API over loopback, so its Host
        # header includes the port.
        allowed-hosts = [
          "atticd.waynevanson.com"
          "127.0.0.1:${port}"
          "localhost:${port}"
        ];
        # Must end with a slash; used for cache-config responses.
        api-endpoint = "https://atticd.waynevanson.com/";
        storage = {
          type = "s3";
          region = "garage";
          bucket = "attic";
          endpoint = s3Endpoint;
        };
        garbage-collection.default-retention-period = "3 months";
      };
    };

    nginx.virtualHosts."atticd.waynevanson.com" = {
      useACMEHost = "waynevanson.com";
      forceSSL = true;
      locations."/" = {
        proxyPass = "http://127.0.0.1:${port}";
        extraConfig = ''
          proxy_set_header Host $host;
          proxy_set_header X-Real-IP $remote_addr;
          proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
          proxy_set_header X-Forwarded-Proto $scheme;
          proxy_max_temp_file_size 0;
          client_max_body_size 0;
          # Stream NAR uploads straight to atticd instead of spooling whole
          # closures to disk. Pushing large paths takes longer than nginx's
          # 60s default proxy timeouts while atticd writes chunks to Garage.
          proxy_http_version 1.1;
          proxy_request_buffering off;
          proxy_buffering off;
          proxy_read_timeout 12h;
          proxy_send_timeout 12h;
          client_body_timeout 12h;
        '';
      };
    };
  };

  # Wait for the bucket and key to exist before serving, so the first client
  # request does not race garage-client-keys.
  systemd.services.atticd = {
    wants = [ "garage-client-keys.service" ];
    after = [ "garage-client-keys.service" ];
  };

  # atticd has no declarative cache creation. This unit creates the public
  # `default` cache on first boot and re-applies its signing key and priority on
  # later boots; both operations are idempotent.
  systemd.services.atticd-bootstrap = {
    description = "Create and configure the public Attic cache";
    wantedBy = [ "multi-user.target" ];
    wants = [
      "atticd.service"
      "garage-client-keys.service"
      "network-online.target"
    ];
    after = [
      "atticd.service"
      "garage-client-keys.service"
      "network-online.target"
    ];
    path = [
      config.system.path
      config.systemd.package
      pkgs.coreutils
      pkgs.curl
      pkgs.jq
    ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      UMask = "0077";
    };
    script = ''
      set -eu

      # The wrapper runs atticadm through systemd-run so it sees the same
      # environment file as atticd.
      token=$(atticd-atticadm make-token \
        --sub atticd-bootstrap \
        --validity 10m \
        --pull '*' \
        --create-cache '*' \
        --configure-cache '*')

      keypair=$(cat ${lib.escapeShellArg config.sops.secrets.atticd-cache-signing-key.path})

      payload=$(mktemp)
      trap 'rm -f "$payload"' EXIT

      endpoint="http://127.0.0.1:${port}/_api/v1/cache-config/${cache}"

      # The token can be minted before atticd listens, but the API calls cannot.
      ready=false
      for _ in $(seq 1 30); do
        if curl --fail --silent --output /dev/null "http://127.0.0.1:${port}/"; then
          ready=true
          break
        fi
        sleep 1
      done

      if [ "$ready" != true ]; then
        echo "atticd-bootstrap: atticd did not start listening within 30s" >&2
        exit 1
      fi

      jq --null-input --arg keypair "$keypair" '{
        keypair: { Keypair: $keypair },
        is_public: true,
        store_dir: "/nix/store",
        priority: 10,
        upstream_cache_key_names: ["cache.nixos.org-1"]
      }' > "$payload"

      status=$(curl --silent --show-error --output /dev/null --write-out '%{http_code}' \
        --request POST \
        --header "Authorization: Bearer $token" \
        --header 'Content-Type: application/json' \
        --data @"$payload" \
        "$endpoint") || status=000

      case "$status" in
        2??)
          exit 0
          ;;
        400)
          # CacheAlreadyExists; enforce the configuration below.
          ;;
        *)
          echo "atticd-bootstrap: creating cache failed with HTTP $status" >&2
          exit 1
          ;;
      esac

      jq --null-input --arg keypair "$keypair" '{
        keypair: { Keypair: $keypair },
        is_public: true,
        priority: 10,
        upstream_cache_key_names: ["cache.nixos.org-1"]
      }' > "$payload"

      status=$(curl --silent --show-error --output /dev/null --write-out '%{http_code}' \
        --request PATCH \
        --header "Authorization: Bearer $token" \
        --header 'Content-Type: application/json' \
        --data @"$payload" \
        "$endpoint") || status=000

      case "$status" in
        2??)
          ;;
        *)
          echo "atticd-bootstrap: configuring cache failed with HTTP $status" >&2
          exit 1
          ;;
      esac
    '';
  };
}
