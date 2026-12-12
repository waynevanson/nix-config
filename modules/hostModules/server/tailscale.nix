# The server joins its own tailnet as node `server`.
#
# Headscale (headscale.waynevanson.com) is only the control plane; the data path
# is WireGuard between the nodes themselves, direct where NAT traversal works and
# through Headscale's embedded DERP relay where it does not. Being on the tailnet
# is what lets the desktop reach this host from anywhere as `server` /
# `server.ts.waynevanson.com` rather than over the public address.
#
# This is the only host that opts into automatic enrolment, and it is the only
# one that safely can: `headscale-bootstrap.service` (modules/hostModules/server/headscale.nix)
# mints the key on this machine, so there is no "wait for the control plane to
# produce a key that only the control plane can produce" loop. Every other host
# is enrolled by hand — see modules/nixosModules/preset/services/headscale-client.nix.
{ ... }:
{
  preset.services.headscale-client = {
    enable = true;

    # Written by headscale-bootstrap.service. Not a pre-distributed secret: it
    # never travels, and it exists only on the host that mints it.
    authKeyFile = "/var/lib/headscale/preauth-key";

    # Keep systemd-resolved in charge here: nginx, ACME and every service on this
    # host resolve names through it, so a Headscale restart must not be able to
    # take DNS away from them. Other nodes still get MagicDNS, so
    # `server.ts.waynevanson.com` resolves from the desktop.
    extraUpFlags = [ "--accept-dns=false" ];
  };

  # The key only exists once the control plane is up and provisioned, so order
  # the client behind that instead of letting it start with an unreadable file.
  systemd.services.tailscaled-autoconnect = {
    wants = [ "headscale-bootstrap.service" ];
    after = [ "headscale-bootstrap.service" ];
  };

  # Every port over the tailnet, and nothing beyond it.
  #
  # Ranges rather than `networking.firewall.trustedInterfaces`: trusting the
  # interface would also skip the module's less obvious rules (it becomes a
  # `-i tailscale0 -j ACCEPT` ahead of the checks, rather than a port list).
  # A full-range allow is the same reachability with the firewall module still
  # in charge of the interface.
  #
  # This covers SSH plus whatever a dev server binds (e.g. `pnpm run dev` on any
  # port), so a new port no longer needs a config change. Services that bind
  # loopback stay unreachable here regardless: the firewall does not decide
  # whether a listener answers on the tailnet address, only whether packets are
  # dropped. Reach the host as `server` / `server.ts.waynevanson.com`.
  networking.firewall.interfaces.tailscale0 = {
    allowedTCPPortRanges = [
      {
        from = 1;
        to = 65535;
      }
    ];
    allowedUDPPortRanges = [
      {
        from = 1;
        to = 65535;
      }
    ];
  };

  # Port 22 is still open on every interface because `services.openssh.openFirewall`
  # defaults to true (the `nix run .#server` app relies on that to reach the
  # public address), so the tailnet rule is not yet the sole way in. Uncomment
  # the line below only after `tailscale status` lists the node and `ssh server`
  # works from the desktop — until then the public port is the only session.
  #
  # services.openssh.openFirewall = false;
}
