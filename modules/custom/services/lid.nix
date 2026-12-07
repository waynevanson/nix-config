{
  config,
  lib,
  pkgs,
  ...
}:
let
  config' = config.custom.services.lid;
in
{
  options.custom.services.lid = {
    enable = lib.mkEnableOption { };
    lockOnClose = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Lock the session when the lid closes. GNOME's screen shield then blanks
        the display, which is the only reliable way to make the compositor stop
        scanning out - Mutter's `PowerSaveMode` D-Bus property is applied on the
        next page flip, so setting it on an idle screen often does nothing.
        Costs an unlock prompt when the lid is opened again.
      '';
    };
  };
  config = lib.mkIf config'.enable {
    # Closing the lid keeps the machine awake. All three are set explicitly
    # because the *ExternalPower*/*Docked* variants fall back to
    # HandleLidSwitch, but behaved as "suspend" when unset before systemd 256.
    services.logind.settings.Login = {
      HandleLidSwitch = "ignore";
      HandleLidSwitchExternalPower = "ignore";
      HandleLidSwitchDocked = "ignore";
    };
    # logind can only *ignore* the lid, so the display side is up to us: the
    # panel backlight is the bulk of display power and is cheap to drive from a
    # watcher, while drawing no frames at all requires the compositor (see
    # `lockOnClose`). The switch state is only exposed as a file, with no kernel
    # event to subscribe to, hence the polling loop.
    systemd.services.lid-panel = {
      description = "Dim the panel while the lid is closed";
      wantedBy = [ "multi-user.target" ];
      path = with pkgs; [
        bash
        coreutils
        systemd
      ];
      serviceConfig = {
        Type = "simple";
        Restart = "always";
        RestartSec = 2;
      };
      script = ''
        set -o errexit
        set -o nounset
        set -o pipefail

        # Brightness values are saved here so that a restart of this unit (or a
        # lid that is already shut when it starts) never loses the setting.
        state_dir=/run/lid-panel

        log() {
          printf 'lid-panel: %s\n' "$*" >&2
        }

        # The kernel reports lid position as "state: open" / "state: closed".
        lid_state() {
          local f keyword value
          for f in /proc/acpi/button/lid/*/state; do
            [ -r "$f" ] || continue
            read -r keyword value < "$f" || return 1
            printf '%s\n' "$value"
            return 0
          done
          return 1
        }

        # Mirrors logind's notion of "docked": shutting the lid with an
        # external output attached must not lock the screen the user is using.
        external_monitor_connected() {
          local status
          for status in /sys/class/drm/card*-*/status; do
            case "$status" in
              *-eDP-* | *-LVDS-* | *-DSI-* | *-Writeback-*) continue ;;
            esac
            [ "$(cat "$status")" = connected ] && return 0
          done
          return 1
        }

        dim() {
          local device
          mkdir -p "$state_dir"
          for device in /sys/class/backlight/*; do
            [ -w "$device/brightness" ] || continue
            brightness="$state_dir/$(basename "$device")"
            # Keep the first saved value: a second close must not save "0".
            [ -e "$brightness" ] || cat "$device/brightness" > "$brightness"
            echo 0 > "$device/brightness"
            log "dimmed $(basename "$device") to 0"
          done
        }

        undim() {
          local device brightness
          for device in /sys/class/backlight/*; do
            [ -w "$device/brightness" ] || continue
            brightness="$state_dir/$(basename "$device")"
            [ -e "$brightness" ] || continue
            cat "$brightness" > "$device/brightness"
            rm -f "$brightness"
            log "restored $(basename "$device")"
          done
        }

        lock_on_close=${if config'.lockOnClose then "1" else "0"}

        last=
        while :; do
          if current=$(lid_state); then
            if [ "$current" != "$last" ]; then
              case "$current" in
                closed)
                  log "lid closed"
                  dim
                  # Make the compositor stop scanning out. Failing here is not
                  # fatal: the panel is already dark.
                  if [ "$lock_on_close" = 1 ] && ! external_monitor_connected; then
                    loginctl lock-sessions || log "could not lock the session"
                  fi
                  ;;
                open)
                  log "lid open"
                  undim
                  ;;
              esac
              last=$current
            fi
          else
            log "no ACPI lid switch found"
            sleep 60
            continue
          fi
          sleep 0.5
        done
      '';
    };
  };
}
