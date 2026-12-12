# Shared by the NixOS and devenv modules.
#
# Keep the user-facing SpacetimeDB options and the `spacetime start` command
# line here so the two integrations cannot drift apart.
{ lib, pkgs }:
let
  # `--listen-addr` takes a `host:port` pair. Bracket IPv6 literals so `::1`
  # does not turn into the ambiguous `::1:3000`.
  formatListenAddress =
    { listenAddress, port }:
    if lib.hasInfix ":" listenAddress then
      "[${listenAddress}]:${toString port}"
    else
      "${listenAddress}:${toString port}";
in
{
  options = {
    enable = lib.mkEnableOption "the SpacetimeDB standalone server";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.spacetimedb;
      defaultText = lib.literalExpression "pkgs.spacetimedb";
      description = ''
        SpacetimeDB package providing the `spacetime` CLI. The CLI execs the
        sibling `spacetimedb-standalone` binary to run the server.
      '';
    };

    listenAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = ''
        Address the server listens on. The default keeps the database off the
        network; bind to `0.0.0.0` (and open the firewall where applicable) or
        put a reverse proxy in front of it to expose it.
      '';
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 3000;
      description = "TCP port the server listens on.";
    };

    extraArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = ''
        Extra arguments appended to `spacetime start`, for example
        `[ "--in-memory" ]` or `[ "--pg-port" "5432" ]`.
      '';
    };
  };

  # Complete argv for `spacetime start`. The data directory holds both the
  # database and its JWT key pair, so it must be writable by the server.
  startCommand =
    {
      package,
      listenAddress,
      port,
      dataDir,
      extraArgs ? [ ],
    }:
    [
      (lib.getExe package)
      "start"
      "--listen-addr"
      (formatListenAddress { inherit listenAddress port; })
      "--data-dir"
      dataDir
      "--jwt-key-dir"
      dataDir
      # Without this the server prompts when the port is taken instead of
      # failing.
      "--non-interactive"
    ]
    ++ extraArgs;
}
