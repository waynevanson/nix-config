{
  ...
}:
{
  imports = [
    ../../nixosModules
    ./disko-configuration
    ./atticd.nix
    ./garage.nix
    ./jellyfin.nix
    ./keycloak.nix
    ./blog.nix
    ./postgresql.nix
    ./system.nix
    ./web.nix
  ];

  hardware = {
    facter = {
      reportPath = ./facter.json;
      detected.dhcp.interfaces = [ "enp27s0" ];
    };
  };
}
