# SpacetimeDB for devenv.
#
# `devenv up` starts a standalone server and the `spacetime` CLI is added to
# the shell. The CLI's built-in `local` server entry points at
# `127.0.0.1:3000`, so use `--server local` (or
# `spacetime server set-default local`) for commands that address a server.
# State lives under `$DEVENV_STATE` and survives shell restarts.
#
# SpacetimeDB is licensed under the Business Source License 1.1, which nixpkgs
# classifies as unfree. Allow it in `devenv.yaml` before enabling this module:
#
#   nixpkgs:
#     allow_unfree: true
# OR
#   nixpkgs:
#     permitted_unfree_packages: [ "spacetimedb" ]
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.spacetime;
  common = import ../spacetime/common.nix { inherit lib pkgs; };
in
{
  options.services.spacetime = common.options // {
    dataDir = lib.mkOption {
      type = lib.types.str;
      default = "${config.devenv.state}/spacetimedb";
      defaultText = lib.literalExpression ''"''${config.devenv.state}/spacetimedb"'';
      description = ''
        Directory for the database, JWT keys, and logs. Defaults to a
        `spacetimedb` directory inside the project's `$DEVENV_STATE`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    packages = [ cfg.package ];

    processes.spacetimedb.exec = ''
      umask 077
      mkdir -p ${lib.escapeShellArg cfg.dataDir}
      exec ${
        lib.escapeShellArgs (
          common.startCommand {
            inherit (cfg)
              package
              listenAddress
              port
              extraArgs
              ;
            dataDir = cfg.dataDir;
          }
        )
      }
    '';
  };
}
