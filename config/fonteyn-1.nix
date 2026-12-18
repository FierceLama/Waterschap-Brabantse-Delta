# Sextant console + PostgreSQL, behind nginx with Let's Encrypt.
# Keys, the fleet repository and the OIDC client secret are entered once on
# the console's setup page (journalctl -u sextant | grep setup:), so no
# secret lives in this repository.
{ sextant, ... }:
let
  domain = "sextant.example.com";
in
{
  # 2 vCPU / 4 GB is too small to build NixOS systems: the gate builds on nixbuild.
  imports = [
    sextant.nixosModules.default
    ./nixbuild.nix
  ];

  networking.hostName = "fonteyn-1";

  # Sign-in (issuer, client id, secret) is entered on the setup page: setting
  # only part of it here makes the console refuse to start.
  services.sextant = {
    enable = true;
    publicUrl = "https://${domain}";
    # The fleet repo setup's "Create one for me" made.
    repo = "/var/lib/sextant/sextant-data/overlay";
    write = true; # gate = "eval" (default): nix on this host, builds offloaded below
    # Kanidm only sends the groups claim when asked; Access control grants roles by group.
    extraArgs = [ "--oidc-scopes=openid,profile,email,groups" ];
  };

  # The eval gate runs `nix eval` inside the service. Its DynamicUser has home
  # `/`, which ProtectSystem=strict keeps read-only, so nix fails to create
  # /.cache/nix. Give it a writable HOME/cache in the service's StateDirectory.
  systemd.services.sextant.environment = {
    HOME = "/var/lib/sextant";
    XDG_CACHE_HOME = "/var/lib/sextant/.cache";
  };

  services.nginx = {
    enable = true;
    recommendedProxySettings = true;
    recommendedTlsSettings = true;
    virtualHosts.${domain} = {
      enableACME = true;
      forceSSL = true;
      locations."/" = {
        proxyPass = "http://127.0.0.1:8080";
        proxyWebsockets = true;
      };
    };
  };
}
