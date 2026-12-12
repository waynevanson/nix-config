# Standalone SpacetimeDB server.
#
# SpacetimeDB is licensed under the Business Source License 1.1, which nixpkgs
# classifies as unfree. Enable `nixpkgs.config.allowUnfree` (or allow the
# `spacetimedb` package specifically) before turning the service on.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.spacetime;
  common = import ../../spacetime/common.nix { inherit lib pkgs; };

  stateDir = "/var/lib/${cfg.stateDirectory}";
in
{
  options.services.spacetime = common.options // {
    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Open `port` in the NixOS firewall.";
    };

    stateDirectory = lib.mkOption {
      type = lib.types.str;
      default = "spacetimedb";
      description = ''
        Name of the systemd state directory under `/var/lib` that holds the
        database, JWT keys, and logs.
      '';
    };

    user = lib.mkOption {
      type = lib.types.str;
      default = "spacetimedb";
      description = "System user that runs the server and owns the state directory.";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = "spacetimedb";
      description = "System group that runs the server and owns the state directory.";
    };

    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = ''
        Extra environment variables for the server. `HOME` is always pointed at
        the state directory so the CLI can locate its per-user files.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    users.groups.${cfg.group} = { };
    users.users.${cfg.user} = {
      isSystemUser = true;
      group = cfg.group;
      home = stateDir;
      description = "SpacetimeDB server";
    };

    systemd.services.spacetimedb = {
      description = "SpacetimeDB standalone server";
      wantedBy = [ "multi-user.target" ];
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];

      environment = cfg.environment // {
        HOME = stateDir;
      };

      serviceConfig = {
        Type = "simple";
        User = cfg.user;
        Group = cfg.group;
        WorkingDirectory = stateDir;

        # systemd creates and chowns this before ExecStart, so the CLI can
        # create the database and its JWT key pair on first boot.
        StateDirectory = cfg.stateDirectory;
        StateDirectoryMode = "0700";

        ExecStart = lib.escapeShellArgs (
          common.startCommand {
            inherit (cfg)
              package
              listenAddress
              port
              extraArgs
              ;
            dataDir = stateDir;
          }
        );

        Restart = "on-failure";
        RestartSec = 5;

        # The standalone server handles SIGINT to shut down gracefully but does
        # not install a SIGTERM handler.
        KillSignal = "SIGINT";
        TimeoutStopSec = 30;

        NoNewPrivileges = true;
        PrivateDevices = true;
        PrivateTmp = true;
        ProtectHome = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectSystem = "strict";
        # Before binding, SpacetimeDB enumerates listening sockets with
        # netstat2, which uses netlink on Linux.
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_NETLINK"
          "AF_UNIX"
        ];
      };
    };

    networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall [ cfg.port ];
  };
}
