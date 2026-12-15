# Lightweight subflake for consuming the SpacetimeDB modules without fetching
# the rest of nix-config's flake inputs:
#
#   inputs.spacetime.url = "github:waynevanson/nix-config?dir=modules/spacetime";
#
# This flake intentionally has no inputs. The modules receive `pkgs` and `lib`
# from the consuming configuration.
{
  description = "SpacetimeDB modules for devenv and NixOS";

  outputs = { ... }: {
    devenvModules = {
      default = ./devenv.nix;
      spacetime = ./devenv.nix;
    };

    nixosModules = {
      default = ./nixos.nix;
      spacetime = ./nixos.nix;
    };
  };
}
