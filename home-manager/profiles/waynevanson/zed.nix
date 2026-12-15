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
            # Zed shells out to ssh/scp/sftp for remote development; put them in
            # the FHS so they are found regardless of the host session's PATH.
            openssh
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
        # buildFHSEnv only exposes bin/ in its outer output; the upstream
        # package's share/ (desktop entry and icons) stays buried in the
        # internal rootfs unless re-exported. Upstream's .desktop file also
        # runs `zed`, while executableName only creates `zeditor`.
        extraInstallCommands = ''
          ln -s ${zed}/share $out/share
          ln -s zeditor $out/bin/zed
        '';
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

      # Remote development against the homelab. `server` is the SSH alias from
      # home-manager/profiles/waynevanson/ssh.nix, which points at the server's
      # public address now that the tailnet is gone.
      #
      # `port_forwards` is an `ssh -L`: port 5173 on this desktop's loopback is
      # tunnelled to 127.0.0.1:5173 on the server. That is deliberately not
      # `--host 0.0.0.0` on the dev server, which would expose it to the
      # network; here only this machine can reach it.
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
        # Auto-approve every agent tool action, including MCP tools.
        tool_permissions = {
          default = "allow";
          tools = { };
        };
        # Give sandboxed terminal commands unrestricted network and filesystem
        # write access, skip confusable-Unicode warnings, and let the agent run
        # terminal commands outside the sandbox entirely.
        sandbox_permissions = {
          allow_all_hosts = true;
          allow_fs_write_all = true;
          allow_unsandboxed = true;
          warn_confusable_unicode = false;
        };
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

  sops.secrets.deepseek-token.key = "deepseek/token";
}
