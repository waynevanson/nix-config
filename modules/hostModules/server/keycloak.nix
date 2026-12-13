# Keycloak (keycloak.waynevanson.com)
#
# Identity and access management (OIDC/OAuth2/SAML) for the services on this
# host. Keycloak listens on loopback only; nginx terminates TLS with the shared
# `waynevanson.com` certificate and forwards X-Forwarded-* on top.
#
# The store/cache lives in /var/lib/keycloak (OS SSD), users/clients live in
# PostgreSQL. Back that database up before a reinstall: losing it loses every
# configured realm, client and user.
{
  config,
  ...
}:
{
  services.keycloak = {
    enable = true;

    # PostgreSQL is already running for JuiceFS. The module creates the
    # `keycloak` role and database itself, and Keycloak connects as its own
    # system user over the local socket (`/run/postgresql`), which `postgresql.nix`
    # authenticates with `peer`. No database password is needed: the role is
    # only reachable by the keycloak service's dynamic user.
    database = {
      type = "postgresql";
      createLocally = true;
    };

    settings = {
      hostname = "keycloak.waynevanson.com";

      # nginx is the only client and speaks plain HTTP from loopback, so keep
      # Keycloak off the network and tell it to trust nginx's X-Forwarded-*
      # headers when it builds public URLs.
      http-enabled = true;
      http-host = "127.0.0.1";
      http-port = 8080;
      proxy-headers = "xforwarded";

      # Only read on the very first start, while the master realm has no users.
      # `initialAdminPassword` would put the password in the world-readable Nix
      # store, so it comes from sops instead.
      bootstrap-admin-username = "admin";
      bootstrap-admin-password = {
        _secret = config.sops.secrets.keycloak-admin-password.path;
      };
    };
  };

  sops.secrets.keycloak-admin-password.key = "keycloak/admin-password";

  # The bootstrap admin password is a sops secret, so the service has to wait
  # for the secrets to be installed before it starts.
  systemd.services.keycloak = {
    wants = [ "sops-install-secrets.service" ];
    after = [ "sops-install-secrets.service" ];
  };

  # The name must be on the shared certificate, so its DNS record has to exist
  # or renewal fails for every site on the certificate (blog, S3, WordPress).
  security.acme.certs."waynevanson.com".extraDomainNames = [ "keycloak.waynevanson.com" ];

  services.nginx.virtualHosts."keycloak.waynevanson.com" = {
    useACMEHost = "waynevanson.com";
    forceSSL = true;
    locations."/" = {
      proxyPass = "http://127.0.0.1:8080";
      proxyWebsockets = true;
      extraConfig = ''
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-Host $host;
        proxy_set_header X-Forwarded-Port $server_port;

        # Keycloak sessions add up to several cookies on the admin console,
        # which overflow nginx's default 8k response header buffer and show up
        # as unexplained 502s.
        proxy_buffer_size 16k;
        proxy_buffers 8 16k;

        # Theme jars and realm files are uploaded through the admin console.
        client_max_body_size 100m;
      '';
    };
  };
}
