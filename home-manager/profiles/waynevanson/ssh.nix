# `server` used to resolve through the Headscale tailnet's MagicDNS. Keep the
# same alias now that the tailnet is gone by pointing it at the public address,
# so `ssh server`, `nix run .#server switch` and Zed remote development all use
# the same target.
{ ... }:
{
  programs.ssh = {
    enable = true;
    # Avoid home-manager's deprecated implicit `Host *` block; OpenSSH's own
    # defaults are what we want for everything except `server`.
    enableDefaultConfig = false;
    settings."server" = {
      HostName = "115.186.205.123";
      User = "waynevanson";
      IdentityFile = "~/.ssh/id_ed25519";
      IdentitiesOnly = true;
    };
  };
}
