{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.preset.virtualisation.docker.enable = lib.mkEnableOption {
  };
  config = lib.mkIf config.preset.virtualisation.docker.enable {
    virtualisation.docker.enable = true;
    users.users.waynevanson.extraGroups = [ "docker" ];
    environment.systemPackages = with pkgs; [
      docker
      docker-compose
    ];
  };
}
