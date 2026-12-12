{
  config,
  lib,
  pkgs,
  ...
}:
let
  config' = config.preset.virtualisation.containerd;
in
{
  options.preset.virtualisation.containerd.enable = lib.mkEnableOption {
  };
  config = lib.mkIf config'.enable {
    virtualisation = {
      containerd = {
        enable = true;
        # Optional: Enable default CNI plugins
        settings = {
          plugins."io.containerd.grpc.v1.cri".cni = {
            bin_dir = "${pkgs.cni-plugins}/bin";
            conf_dir = "/etc/cni/net.d";
          };
        };
      };
    };
    environment.systemPackages = with pkgs; [
      nerdctl
    ];
  };
}
