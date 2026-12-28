{
  config,
  inputs,
  pkgs,
  system,
  ...
}:
{
  imports = [
    ./oh-my-posh
    ./sccache.nix
    ./zed.nix
    inputs.sops-nix.homeManagerModules.sops
    inputs.vocalinux.homeManagerModules.vocalinux
  ];

  home.enableNixpkgsReleaseCheck = false;
  programs.home-manager.enable = true;

  home.packages = with pkgs; [
    ast-grep
    inputs.self.packages.${system}.bitwig
    curl
    discord
    fd
    fzf
    gnutar
    lunar-client
    nerd-fonts.jetbrains-mono
    nil
    nixd
    nixos-container
    openscad
    openssl
    prusa-slicer
    ripgrep
    s5cmd
    unzip
    vscode-fhs
    wget
    wl-clipboard
    xz
    zip
  ];

  # GNOME Shell extensions are installed system-wide by the desktop host.
  # AppIndicator provides the StatusNotifierWatcher Vocalinux needs for its
  # tray icon.
  dconf.settings."org/gnome/shell".enabled-extensions = [
    "appindicatorsupport@rgcjonas.gmail.com"
    "just-perfection-desktop@just-perfection"
  ];

  programs.alacritty = {
    enable = true;
    theme = "catppuccin_mocha";
  };

  programs.direnv = {
    enable = true;
    silent = true;
  };

  programs.firefox = {
    enable = true;
    configPath = ".mozilla/firefox";
  };

  programs.git = {
    enable = true;
    package = pkgs.git;
  };

  programs.vim = {
    enable = true;
    defaultEditor = true;
  };

  programs.vocalinux.enable = true;

  programs.zsh = {
    enable = true;
    enableCompletion = true;
    initContent = ''
      if [[ -z "$TMUX" && "$TTY" == /dev/tty* ]]; then
        exec tmux new-session -A -s main
      fi
    '';
  };

  sops = {
    defaultSopsFile = ../../../.sops.secrets.yaml;
    age.keyFile = "${config.home.homeDirectory}/.config/sops/age/keys.txt";
  };
}
