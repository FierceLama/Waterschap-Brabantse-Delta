# Kanidm: the OIDC provider the Sextant console signs in with.
{ pkgs, ... }:
let
  domain = "id.example.com";
  certDir = "/var/lib/acme/${domain}";
  secrets = "/var/lib/kanidm-secrets";
in
{
  networking.hostName = "fonteyn-2";

  # Kanidm terminates TLS itself; lego answers the HTTP-01 challenge on :80.
  security.acme.certs.${domain} = {
    listenHTTP = ":80";
    group = "kanidm";
    reloadServices = [ "kanidm.service" ];
  };

  # Generated on the server once, never in the repo or the Nix store.
  systemd.services.kanidm-secrets = {
    wantedBy = [ "kanidm.service" ];
    before = [ "kanidm.service" ];
    serviceConfig.Type = "oneshot";
    script = ''
      install -d -m 0700 -o kanidm -g kanidm ${secrets}
      for f in idm-admin-password sextant-client-secret; do
        [ -s ${secrets}/$f ] || (umask 077; ${pkgs.openssl}/bin/openssl rand -hex 32 > ${secrets}/$f)
        chown kanidm:kanidm ${secrets}/$f
      done
    '';
  };

  systemd.services.kanidm = {
    wants = [ "acme-${domain}.service" ];
    after = [ "acme-${domain}.service" ];
  };

  services.kanidm = {
    package = pkgs.kanidmWithSecretProvisioning_1_12;
    server.enable = true;
    server.settings = {
      origin = "https://${domain}";
      inherit domain;
      bindaddress = "0.0.0.0:443";
      tls_chain = "${certDir}/fullchain.pem";
      tls_key = "${certDir}/key.pem";
    };

    provision = {
      enable = true;
      idmAdminPasswordFile = "${secrets}/idm-admin-password";
      persons.operator-b.displayName = "operator-b";
      persons.operator-a.displayName = "Operator A";
      groups.sextant-owners.members = [
        "operator-b"
        "operator-a"
      ];
      systems.oauth2.sextant = {
        displayName = "Sextant";
        originUrl = "https://sextant.example.com/callback";
        originLanding = "https://sextant.example.com";
        basicSecretFile = "${secrets}/sextant-client-secret";
        preferShortUsername = true;
        scopeMaps.sextant-owners = [
          "openid"
          "profile"
          "email"
          "groups"
        ];
      };
    };
  };
}
