{ ... }:
{
  imports = [
    ./alacritty.nix
    ./direnv.nix
    ./firefox.nix
    ./git.nix
    ./oh-my-posh
    ./packages.nix
    ./pi-coding-agent
    ./sccache.nix
    ./sops.nix
    ./vim.nix
    ./zed.nix
    ./zsh.nix
  ];
  programs.home-manager.enable = true;
  home.enableNixpkgsReleaseCheck = false;
}
