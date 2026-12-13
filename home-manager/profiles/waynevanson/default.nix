{
  config,
  inputs,
  pkgs,
  system,
  ...
}:
let
  deepseek-key = config.sops.secrets.deepseek-token.path;
  # Build Zed from the flake input's own `packages.default` rather than
  # nixpkgs, so the pinned `github:zed-industries/zed` revision is what runs.
  zed = inputs.zed.packages.${system}.default;
  # Zed reads provider API keys from the process environment, so seed
  # DEEPSEEK_API_KEY from the sops secret before launching it.
  #
  # Wrapped in FHS so Zed can find system libraries it dlopens at runtime.
  #
  # `buildFHSEnv` now returns a runnable derivation directly. Its `.env`
  # attribute only exists for interactive `nix-shell` sessions and
  # deliberately fails when built ("User chroot 'env' attributes are
  # intended for interactive nix-shell sessions, not for building!"), so do
  # not select it.
  zed-editor = pkgs.symlinkJoin {
    name = "zed-editor-with-deepseek-key";
    paths = [
      (pkgs.buildFHSEnv {
        name = "zed-editor-fhs";
        # Defaults to `name`, which would produce bin/zed-editor-fhs; the
        # wrapProgram below expects bin/zeditor.
        executableName = "zeditor";
        targetPkgs =
          _: with pkgs; [
            zed
            alsa-lib
            fontconfig
            freetype
            glib
            libdrm
            libgbm
            libglvnd
            libva
            libxkbcommon
            vulkan-loader
            wayland
            libx11
            libxcomposite
            libxdamage
            libxext
            libxfixes
            libxrandr
          ];
        runScript = "zeditor";
      })
    ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/zeditor \
        --run 'export DEEPSEEK_API_KEY="$(${pkgs.coreutils}/bin/tr -d "\n" < ${deepseek-key})"'
    '';
  };
in
{
  imports = [
    ./oh-my-posh
    ./sccache.nix
    inputs.sops-nix.homeManagerModules.sops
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
    secrets.deepseek-token.key = "deepseek/token";
  };

  programs.zed-editor = {
    enable = true;
    # fhs build so Zed can find system libraries it dlopens at runtime.
    package = zed-editor;

    extensions = [
      "biome"
      "catppuccin"
      "catppuccin-icons"
      "dockerfile"
      "html"
      "mermaid"
      "nginx"
      "nix"
      "sql"
      "svelte"
      "toml"
      "tree-sitter-query"
      "tsgo"
    ];

    userSettings = {
      cli_default_open_behavior = "existing_window";
      load_direnv = "shell_hook";
      vim_mode = true;

      # Remote development against the homelab over the tailnet (the same
      # `server` MagicDNS name `ssh server` uses; see modules/hostModules/desktop/tailscale.nix).
      #
      # `port_forwards` is an `ssh -L`: port 5173 on this desktop's loopback is
      # tunnelled to 127.0.0.1:5173 on the server. That is deliberately not
      # `--host 0.0.0.0` on the dev server, which would expose it to every node
      # on the tailnet; here only this machine can reach it.
      #
      # One entry, matching Vite's default port. If Vite has to fall back (port
      # busy) it picks 5174 and this forward silently stops matching, so pin
      # `server.port` + `server.strictPort` in the app's vite config.
      #
      # NOTE: home-manager writes this via `jq '$dynamic * $static'`, and jq's
      # `*` replaces arrays instead of merging them. The Home-Manager-managed
      # list therefore wins over anything Zed writes to settings.json, including
      # connections added through the Remote Projects dialog. Edit the list here
      # rather than in the UI, or the change is lost on the next activation.
      ssh_connections = [
        {
          host = "server";
          username = "waynevanson";
          projects = [ { paths = [ "~/code" ]; } ];
          port_forwards = [
            {
              local_port = 5173;
              remote_port = 5173;
            }
          ];
        }
      ];
      ui_font_size = 16;
      buffer_font_size = 15;
      buffer_font_weight = 400;
      buffer_line_height = {
        custom = 1.2;
      };
      buffer_font_features = {
        calt = false;
      };
      format_on_save = "on";
      show_edit_predictions = false;

      theme = {
        mode = "system";
        light = "Catppuccin Latte - No Italics";
        dark = "Catppuccin Macchiato - No Italics";
      };
      icon_theme = {
        mode = "light";
        light = "Catppuccin Frappé";
        dark = "Catppuccin Mocha";
      };

      vim = {
        use_smartcase_find = true;
        toggle_relative_line_numbers = true;
      };

      terminal = {
        font_size = 13.0;
        font_weight = 400.0;
      };

      indent_guides = {
        active_line_width = 1;
        line_width = 1;
      };
      scrollbar = {
        git_diff = true;
      };

      git = {
        path_style = "file_name_first";
        hunk_style = "staged_hollow";
        git_gutter = "tracked_files";
        inline_blame = {
          enabled = false;
          min_column = 1;
          padding = 1;
        };
      };

      file_finder = {
        modal_max_width = "small";
        file_icons = true;
      };
      title_bar = {
        show_sign_in = false;
        show_branch_status_icon = true;
      };
      tabs = {
        file_icons = true;
      };

      outline_panel = {
        dock = "left";
      };
      collaboration_panel = {
        dock = "left";
      };
      project_panel = {
        dock = "left";
        hide_gitignore = false;
        hide_hidden = false;
        indent_size = 9;
        indent_guides = {
          show = "never";
        };
        entry_spacing = "standard";
      };
      git_panel = {
        dock = "left";
        scrollbar = {
          show = "never";
        };
        collapse_untracked_diff = false;
        sort_by_path = true;
        status_style = "label_color";
        default_width = 360.0;
        tree_view = true;
      };
      agent = {
        dock = "right";
        default_model = {
          provider = "deepseek";
          model = "deepseek-flash";
        };
        favorite_models = [ ];
        model_parameters = [ ];
      };
      language_models.deepseek = {
        api_url = "https://api.deepseek.com/v1";
      };

      lsp.vtsls = {
        enable_lsp_tasks = true;
        settings = {
          typescript.updateImportsOnFileMove.enabled = "always";
          javascript.updateImportsOnFileMove.enabled = "always";
        };
      };

      languages = {
        CSS.formatter.language_server.name = "biome";
        HTML.formatter.language_server.name = "biome";
        JSON = {
          formatter.language_server.name = "biome";
          code_actions_on_format = {
            "source.fixAll.biome" = true;
            "source.organizeImports.biome" = true;
          };
        };
        JSONC = {
          formatter.language_server.name = "biome";
          code_actions_on_format = {
            "source.fixAll.biome" = true;
            "source.organizeImports.biome" = true;
          };
        };
        TypeScript = {
          language_servers = [
            "typescript-ls"
            "!vtsls"
            "!typescript-language-server"
            "..."
          ];
          formatter.language_server.name = "biome";
          code_actions_on_format = {
            "source.fixAll.biome" = true;
            "source.organizeImports.biome" = true;
          };
        };
        JavaScript = {
          language_servers = [
            "typescript-ls"
            "!vtsls"
            "!typescript-language-server"
            "..."
          ];
          formatter.language_server.name = "biome";
          code_actions_on_format = {
            "source.fixAll.biome" = true;
            "source.organizeImports.biome" = true;
          };
        };
        TSX = {
          language_servers = [
            "typescript-ls"
            "!vtsls"
            "!typescript-language-server"
            "..."
          ];
          show_edit_predictions = false;
          formatter.language_server.name = "biome";
          code_actions_on_format = {
            "source.fixAll.biome" = true;
            "source.organizeImports.biome" = true;
          };
        };
      };
    };
  };
}
