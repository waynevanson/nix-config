{
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    # Treat an unreachable self-hosted cache as a warning and build locally
    # rather than failing the whole build; Nix's default is false.
    fallback = true;
    substituters = [
      "https://atticd.waynevanson.com/default"
      "https://nix-community.cachix.org"
      "https://cache.nixos.org/"
    ];
    trusted-public-keys = [
      # Cache signing key imported by atticd-bootstrap on the server; the
      # matching private key is sops secret atticd/cache-signing-key.
      "default-1:1JLrgCaO1w9RNfeCr22K2Qx66YyIWgGLg6fznHxTA2A="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    ];
    trusted-users = [
      "@wheel"
      "waynevanson"
    ];
  };
}
