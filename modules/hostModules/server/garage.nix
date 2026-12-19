{
  config,
  lib,
  pkgs,
  ...
}:
let
  group = "garage";
  port = {
    s3 = "3900";
    rpc = "3901";
  };
  defaultBucket = "files";
in
{
  security.acme.certs."waynevanson.com".extraDomainNames = [
    "s3.waynevanson.com"
    "*.s3.waynevanson.com"
  ];

  # Garage's own S3 and RPC credentials.
  sops.secrets = {
    garage-rpc-secret.key = "garage/rpc-secret";
    garage-access-key.key = "garage/access-key";
    garage-secret-key.key = "garage/secret-key";
  };

  sops.templates.garage-environment-file = {
    content = ''
      GARAGE_RPC_SECRET=${config.sops.placeholder.garage-rpc-secret}
      GARAGE_DEFAULT_ACCESS_KEY=${config.sops.placeholder.garage-access-key}
      GARAGE_DEFAULT_SECRET_KEY=${config.sops.placeholder.garage-secret-key}
      GARAGE_DEFAULT_BUCKET=${defaultBucket}
    '';
    owner = group;
    restartUnits = [ "garage.service" ];
  };

  users = {
    groups.${group} = { };
    users.${group} = {
      isSystemUser = true;
      group = group;
    };
  };

  services = {
    garage = {
      enable = true;
      package = pkgs.garage_2;
      environmentFile = config.sops.templates.garage-environment-file.path;
      settings = {
        replication_factor = 1;
        consistency_mode = "consistent";
        metadata_dir = "/srv/data/garage/meta";
        data_dir = "/srv/data/garage";
        rpc_bind_addr = "[::]:${port.rpc}";
        s3_api = {
          api_bind_addr = "[::]:${port.s3}";
          s3_region = "garage";
        };
      };
    };

    nginx.virtualHosts."s3.waynevanson.com" = {
      useACMEHost = "waynevanson.com";
      forceSSL = true;
      locations."/" = {
        proxyPass = "http://localhost:${port.s3}";
        extraConfig = ''
          proxy_set_header Host $host;
          proxy_set_header X-Real-IP $remote_addr;
          proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
          proxy_set_header X-Forwarded-Proto $scheme;
          proxy_max_temp_file_size 0;
          client_max_body_size 0;
          # atticd uploads chunks through this vhost; stream them and allow
          # long transfers so slow Garage writes are not cut off at 60s.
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

  # Key material for the bucket-scoped S3 keys lives in sops, so it can be
  # provisioned in advance (see preset.services.garage-client-keys below)
  # instead of being created by hand once the host is up. The server's own
  # default key is not handed out to clients.
  sops.secrets.garage-desktop-access-key.key = "garage/desktop-access-key";
  sops.secrets.garage-desktop-secret-key.key = "garage/desktop-secret-key";
  sops.secrets.garage-atticd-access-key = {
    key = "garage/atticd-access-key";
    restartUnits = [ "garage-client-keys.service" ];
  };
  sops.secrets.garage-atticd-secret-key = {
    key = "garage/atticd-secret-key";
    restartUnits = [ "garage-client-keys.service" ];
  };

  preset.services.garage-client-keys = {
    enable = true;

    keys = {
      desktop-files = {
        accessKeyFile = config.sops.secrets.garage-desktop-access-key.path;
        secretKeyFile = config.sops.secrets.garage-desktop-secret-key.path;
      };

      # atticd's S3 credentials. It only needs access to its own bucket.
      atticd = {
        accessKeyFile = config.sops.secrets.garage-atticd-access-key.path;
        secretKeyFile = config.sops.secrets.garage-atticd-secret-key.path;
      };
    };

    # The desktop only ever talks to its own bucket, so it gets no admin/owner
    # rights and no CreateBucket right.
    buckets.${defaultBucket}.keys.desktop-files = {
      read = true;
      write = true;
    };

    # JuiceFS stores a volume as its own content-addressed object layout plus
    # metadata backups, so it gets a dedicated bucket instead of sharing `files`
    # with arbitrary objects. The volume was formatted once from the desktop;
    # autoFormat is now disabled, but the bucket still has to exist because the
    # desktop key has no CreateBucket right.
    buckets.juicefs = {
      create = true;
      keys.desktop-files = {
        read = true;
        write = true;
      };
    };

    # Attic's NAR chunks live here. atticd owns the bucket; nothing else should
    # read or write it.
    buckets.attic = {
      create = true;
      keys.atticd = {
        read = true;
        write = true;
      };
    };
  };

  systemd = {
    tmpfiles.rules = [
      "d /srv/data/garage 0750 ${group} ${group} -"
      "d /srv/data/garage/meta 0750 ${group} ${group} -"
    ];

    services.garage = {
      unitConfig.RequiresMountsFor = [ "/srv/data" ];
      serviceConfig = {
        ExecStart = lib.mkForce "${config.services.garage.package}/bin/garage server --single-node --default-bucket";
        DynamicUser = lib.mkForce false;
        User = group;
        Group = group;
      };
    };
  };
}
