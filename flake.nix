# We should stay on stable nixos-versions, so we don't break our server between updates.
# How to use separate for profiles?
{
  inputs = {
    nixpkgs = {
      url = "github:nixos/nixpkgs/nixos-26.11";
    };
    nixpkgs-unstable = {
      url = "github:nixos/nixpkgs/nixos-unstable";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-anywhere = {
      url = "github:nix-community/nixos-anywhere";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    juicefs-nix = {
      url = "github:abdulrahman1s/juicefs-nix";
      # Reuse our nixpkgs instead of pulling a second copy.
      inputs.nixpkgs.follows = "nixpkgs";
    };
    blog = {
      url = "github:waynevanson/blog";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    zed = {
      url = "github:zed-industries/zed";
      # home-manager evaluates against nixpkgs-unstable, so track that build.
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    vocalinux = {
      url = "github:VocaHQ/vocalinux";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      blog,
      disko,
      home-manager,
      juicefs-nix,
      nixos-anywhere,
      nixpkgs-unstable,
      nixpkgs,
      self,
      sops-nix,
      ...
    }@inputs:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        config = {
          allowUnfree = true;
        };
      };
      createNixosConfigurations = nixpkgs.lib.mapAttrs (
        _hostname: hostModule:
        nixpkgs.lib.nixosSystem {
          inherit system;
          modules = [
            {
              nixpkgs.config.allowUnfree = true;
            }
            disko.nixosModules.default
            sops-nix.nixosModules.sops
            hostModule
          ];
          specialArgs = {
            inherit inputs system self;
          };
        }
      );
      createAppScripts = pkgs.lib.mapAttrs (
        scriptName: scriptBody: {
          type = "app";
          program = "${pkgs.writeShellScriptBin scriptName scriptBody}/bin/${scriptName}";
        }
      );
      createHomeConfigurations = pkgs.lib.mapAttrs (
        username: profileModule:
        home-manager.lib.homeManagerConfiguration {
          pkgs = import nixpkgs-unstable { inherit system; };
          extraSpecialArgs = {
            inherit system;
            inputs = inputs // {
              nixpkgs = nixpkgs-unstable;
            };
          };
          modules = [
            {
              home = {
                username = username;
                homeDirectory = "/home/${username}";
                stateVersion = "25.05";
                enableNixpkgsReleaseCheck = false;
              };
            }
            profileModule
          ];
        }
      );
      createPackages = pkgs.lib.mapAttrs (packageName: modulePath: pkgs.callPackage modulePath { });
    in
    {
      devShells.${system}.default = pkgs.mkShell {
        buildInputs = with pkgs; [
          age
          biome
          nixos-anywhere.packages.${system}.default
          disko.packages.${system}.default
          sops
          ssh-to-age
          yq
        ];
      };
      apps.${system} = createAppScripts {
        server = ''
          nixos-rebuild \
          $1 \
          --flake .#server \
          --build-host 115.186.205.123 \
          --target-host 115.186.205.123 \
          --sudo
        '';
      };
      nixosConfigurations = createNixosConfigurations {
        bootable = ./modules/hostModules/bootable;
        nixos = ./modules/hostModules/desktop;
        server = ./modules/hostModules/server;
      };
      homeModules = {
        waynevanson = ./home-manager/profiles/waynevanson;
      };
      homeConfigurations = createHomeConfigurations {
        inherit (self.homeModules) waynevanson;
      };
      packages.${system} = (
        createPackages {
          bitwig = ./packages/bitwig.nix;
        }
      );
      nixosModules = {
        default = ./modules/nixosModules;
        preset = ./modules/nixosModules/preset;
        spacetime = ./modules/spacetime/nixos.nix;
      };
      devenvModules = {
        default = ./modules/devenvModules;
        spacetime = ./modules/spacetime/devenv.nix;
      };
    };
}
