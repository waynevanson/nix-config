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

  # The module intentionally manages the standalone edition. `spacetime start
  # --edition` is not exposed because nixpkgs only ships
  # `spacetimedb-standalone`.
  startCommand =
    {
      package,
      listenAddress,
      port,
      dataDir,
      jwtKeyDir ? null,
      jwtPubKeyPath ? null,
      jwtPrivKeyPath ? null,
      inMemory ? false,
      pagePoolMaxSize ? null,
      pgPort ? null,
      enableTracy ? false,
      nonInteractive ? true,
      ...
    }:
    [
      (lib.getExe package)
      "start"
      "--listen-addr"
      (formatListenAddress { inherit listenAddress port; })
      "--data-dir"
      dataDir
    ]
    # The explicit key pair takes precedence over a key directory, so only
    # pass one or the other.
    ++ lib.optionals (jwtPubKeyPath == null) [
      "--jwt-key-dir"
      (if jwtKeyDir != null then jwtKeyDir else dataDir)
    ]
    ++ lib.optionals (jwtPubKeyPath != null) [
      "--jwt-pub-key-path"
      jwtPubKeyPath
      "--jwt-priv-key-path"
      jwtPrivKeyPath
    ]
    ++ lib.optionals inMemory [ "--in-memory" ]
    ++ lib.optionals (pagePoolMaxSize != null) [
      "--page_pool_max_size"
      pagePoolMaxSize
    ]
    ++ lib.optionals (pgPort != null) [
      "--pg-port"
      (toString pgPort)
    ]
    ++ lib.optionals enableTracy [ "--enable-tracy" ]
    # Without this the server prompts when the port is taken instead of
    # failing.
    ++ lib.optionals nonInteractive [ "--non-interactive" ];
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

    jwtKeyDir = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Directory containing the server's `id_ecdsa` and `id_ecdsa.pub` JWT
        key pair. Defaults to the data directory. The directory must exist and
        be writable by the server.

        Ignored when `jwtPubKeyPath` and `jwtPrivKeyPath` are set.
      '';
    };

    jwtPubKeyPath = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Path to the public JWT key used to verify identities. Must be set
        together with `jwtPrivKeyPath`.
      '';
    };

    jwtPrivKeyPath = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Path to the private JWT key used to issue identities. Must be set
        together with `jwtPubKeyPath`.
      '';
    };

    inMemory = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Run entirely in memory. All data is lost when the server exits.
      '';
    };

    pagePoolMaxSize = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "8GiB";
      description = ''
        Maximum size of the page pool, as a binary byte size accepted by the
        server (for example `"8GiB"`). Must be a multiple of 64KiB. The server
        default is 8GiB.
      '';
    };

    pgPort = lib.mkOption {
      type = lib.types.nullOr (lib.types.ints.between 1024 65534);
      default = null;
      description = ''
        Port for the built-in PostgreSQL wire protocol server. Disabled when
        null.
      '';
    };

    enableTracy = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable Tracy profiling.";
    };

    nonInteractive = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Run non-interactively, failing immediately when the listen port is in
        use. Keep this enabled for services and `devenv up`; disabling it lets
        the server prompt on stdin.
      '';
    };
  };

  assertions = cfg: [
    {
      assertion = (cfg.jwtPubKeyPath == null) == (cfg.jwtPrivKeyPath == null);
      message = ''
        services.spacetime.jwtPubKeyPath and services.spacetime.jwtPrivKeyPath
        must be set together.
      '';
    }
  ];

  mkStartCommand =
    { cfg, dataDir }:
    startCommand (cfg // { inherit dataDir; });
}
