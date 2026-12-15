# SpacetimeDB for devenv.
#
# `devenv up` starts a standalone server and the `spacetime` CLI is added to
# the shell. Every top-level `spacetime` subcommand is also exposed as a
# `spacetime-<command>` script. Wrappers for commands that address a server
# default to this module's server; pass `--server`/`-s` to override it. State
# lives under `$DEVENV_STATE` and survives shell restarts.
#
# The raw `spacetime` CLI keeps using your normal CLI config, whose built-in
# `local` server entry points at `127.0.0.1:3000`. Use the wrapper scripts or
# pass `--server local` (or `spacetime server set-default local`) when you use
# the CLI directly and the server is not the default.
#
# SpacetimeDB is licensed under the Business Source License 1.1, which nixpkgs
# classifies as unfree. Allow it in `devenv.yaml` before enabling this module:
#
#   nixpkgs:
#     allow_unfree: true
# OR
#   nixpkgs:
#     permitted_unfree_packages: [ "spacetimedb" ]
#
# To consume this module without recursively fetching the rest of nix-config's
# flake inputs, point at the input-free subflake instead:
#
#   inputs.spacetime.url = "github:waynevanson/nix-config?dir=modules/spacetime";
#
# and import `inputs.spacetime.devenvModules.spacetime`.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.spacetime;
  common = import ./common.nix { inherit lib pkgs; };

  spacetime = lib.getExe cfg.package;

  # A wildcard listen address is not dialable, so clients and readiness probes
  # need a concrete address on the same host.
  clientHost =
    if cfg.listenAddress == "0.0.0.0" then
      "127.0.0.1"
    else if cfg.listenAddress == "::" then
      "::1"
    else
      cfg.listenAddress;

  serverUrl = "http://${
    if lib.hasInfix ":" clientHost then "[${clientHost}]" else clientHost
  }:${toString cfg.port}";

  startCommand = common.mkStartCommand {
    inherit cfg;
    dataDir = cfg.dataDir;
  };

  # Every top-level `spacetime` subcommand. Keep this list in sync with
  # `spacetime --help` when upgrading the package.
  commandDescriptions = {
    auth = "Manage SpacetimeAuth for a database";
    build = "Builds a spacetime module";
    call = "Invokes a function (reducer or procedure) in a database";
    delete = "Deletes a SpacetimeDB database";
    describe = "Describe the structure of a database or entities within it";
    dev = "Watch the module, regenerate client bindings, and auto-publish";
    env = "Inspect published database environment variables";
    generate = "Generate client files for a spacetime module";
    help = "Print help for a SpacetimeDB command";
    init = "Initializes a new spacetime project";
    list = "Lists the databases attached to an identity";
    lock = "Lock a database to prevent accidental deletion";
    login = "Manage your login to the SpacetimeDB CLI";
    logout = "Log out of the SpacetimeDB CLI";
    logs = "Prints logs from a SpacetimeDB database";
    mcp = "Serve SpacetimeDB to MCP-aware agents and editors over stdio";
    publish = "Create and update a SpacetimeDB database";
    rename = "Rename a database";
    server = "Manage the connection to the SpacetimeDB server";
    sql = "Runs a SQL query on the database";
    start = "Start a local SpacetimeDB instance";
    subscribe = "Subscribe to SQL queries on the database";
    unlock = "Unlock a database to allow deletion";
    version = "Manage installed spacetime versions";
  };

  # Top-level subcommands whose CLI accepts `-s`/`--server`.
  serverCommands = [
    "call"
    "delete"
    "describe"
    "dev"
    "list"
    "lock"
    "logs"
    "mcp"
    "publish"
    "rename"
    "sql"
    "subscribe"
    "unlock"
  ];

  # Bash snippet that sets `have_server` when the caller already passed a
  # server flag. The wrappers only add the module default when it is absent so
  # clap does not reject a repeated `--server` option.
  detectServerFlag = ''
    have_server=0
    for arg in "$@"; do
      case "$arg" in
        -s|-s?*|--server|--server=*) have_server=1 ;;
      esac
    done
  '';

  mkServerCommand = command: ''
    set -euo pipefail
    ${detectServerFlag}
    if [ "$have_server" -eq 0 ]; then
      set -- --server ${lib.escapeShellArg serverUrl} "$@"
    fi
    exec ${spacetime} ${command} "$@"
  '';

  mkPlainCommand = command: ''
    set -euo pipefail
    exec ${spacetime} ${command} "$@"
  '';

  commandScripts = lib.mapAttrs' (
    name: description:
    lib.nameValuePair "spacetime-${name}" {
      inherit description;
      exec = if builtins.elem name serverCommands then mkServerCommand name else mkPlainCommand name;
    }
  ) commandDescriptions;

  # `spacetime build` (and therefore `spacetime dev`/`publish`) runs
  # `wasm-opt -all -g -O2` when it finds `wasm-opt` on PATH. Recent binaryen
  # enables compact imports under `-all`, which SpacetimeDB's module inspector
  # rejects, so append the opt-out after the caller's arguments.
  wasmOptFlags =
    cfg.wasm.wasmOptFlags ++ lib.optional cfg.wasm.disableCompactImports "--disable-compact-imports";

  wasmOpt = pkgs.writeShellScriptBin "wasm-opt" ''
    exec ${lib.getExe' cfg.wasm.binaryen "wasm-opt"} "$@" ${lib.escapeShellArgs wasmOptFlags}
  '';

  wasmPackages = lib.optionals cfg.wasm.enable (
    [ wasmOpt ] ++ lib.optional (cfg.wasm.wasmBindgen != null) cfg.wasm.wasmBindgen
  );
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

    wasm = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Add WebAssembly module build tools to the shell. This provides a
          `wasm-opt` wrapper and, when set, `wasm-bindgen-cli`. The Rust
          `wasm32-unknown-unknown` target still comes from your Rust toolchain.
        '';
      };

      binaryen = lib.mkOption {
        type = lib.types.package;
        default = pkgs.binaryen;
        defaultText = lib.literalExpression "pkgs.binaryen";
        description = ''
          Binaryen package providing `wasm-opt`. Override this to pin a
          different binaryen release, for example one compatible with an older
          SpacetimeDB version.
        '';
      };

      wasmOptFlags = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        example = [ "-O3" ];
        description = ''
          Extra arguments appended to every `wasm-opt` invocation, after the
          arguments SpacetimeDB passes.
        '';
      };

      disableCompactImports = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Append `--disable-compact-imports` to `wasm-opt`. Newer binaryen
          enables the compact-imports proposal under `-all`, but SpacetimeDB's
          module inspector does not enable it. Disable this when using a
          SpacetimeDB version that understands compact imports.
        '';
      };

      wasmBindgen = lib.mkOption {
        type = lib.types.nullOr lib.types.package;
        default = null;
        example = lib.literalExpression "pkgs.wasm-bindgen-cli_0_2_130";
        description = ''
          Optional `wasm-bindgen-cli` package for building browser clients.
          The CLI version must match the `wasm-bindgen` crate version in
          `Cargo.lock`; choose a matching nixpkgs attribute when the default
          package differs. When null, no wasm-bindgen CLI is added.
        '';
      };
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = common.assertions cfg;

    packages = [ cfg.package ] ++ wasmPackages;

    env = {
      # Client libraries and generated bindings read this variable.
      SPACETIMEDB_HOST = serverUrl;
    };

    processes.spacetimedb = {
      exec = ''
        set -euo pipefail
        umask 077
        mkdir -p ${lib.escapeShellArg cfg.dataDir}
        exec ${lib.escapeShellArgs startCommand}
      '';

      ready = {
        exec = "${spacetime} server ping ${lib.escapeShellArg serverUrl} >/dev/null 2>&1";
        initial_delay = 1;
        period = 1;
        probe_timeout = 2;
        failure_threshold = 60;
        timeout = 120;
      };

      # The standalone server handles SIGINT to shut down gracefully but does
      # not install a SIGTERM handler.
      shutdown = {
        signal = 2;
        grace = 10;
      };
    };

    scripts = commandScripts // {
      spacetime-start = {
        description = commandDescriptions.start;
        exec = ''
          set -euo pipefail
          umask 077
          mkdir -p ${lib.escapeShellArg cfg.dataDir}
          exec ${lib.escapeShellArgs startCommand} "$@"
        '';
      };

      # `env` subcommands accept `--server` after the subcommand, not before it.
      spacetime-env = {
        description = commandDescriptions.env;
        exec = ''
          set -euo pipefail
          if [ "$#" -eq 0 ]; then
            exec ${spacetime} env
          fi
          subcommand="$1"
          shift
          case "$subcommand" in
            get|list)
              ${detectServerFlag}
              if [ "$have_server" -eq 0 ]; then
                set -- --server ${lib.escapeShellArg serverUrl} "$@"
              fi
              ;;
          esac
          exec ${spacetime} env "$subcommand" "$@"
        '';
      };

      spacetime-server = {
        description = commandDescriptions.server;
        exec = ''
          set -euo pipefail
          if [ "$#" -eq 1 ] && [ "$1" = ping ]; then
            set -- ping ${lib.escapeShellArg serverUrl}
          fi
          exec ${spacetime} server "$@"
        '';
      };

      spacetime-ping = {
        description = "Check that the configured SpacetimeDB server is reachable";
        exec = ''
          set -euo pipefail
          if [ "$#" -eq 0 ]; then
            set -- ${lib.escapeShellArg serverUrl}
          fi
          exec ${spacetime} server ping "$@"
        '';
      };
    };
  };
}
