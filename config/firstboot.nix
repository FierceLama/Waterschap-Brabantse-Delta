# Setup files someone drops on the SD card's FAT partition ("FIRMWARE",
# readable from Windows and macOS) are moved into place at boot and deleted
# from the card, so no secret is ever in the image or the Nix store:
#   wifi.txt               line 1: Wi-Fi name, line 2: Wi-Fi password
#   tailscale-authkey.txt  a Tailscale auth key; the Pi joins the tailnet
# ponytail: the same file lives in ~/Projects/dawo and ~/Projects/dawo-sextant; change both.
{ pkgs, ... }:
{
  services.tailscale = {
    enable = true;
    authKeyFile = "/var/lib/tailscale-authkey";
  };
  # No key on the card: stay off the tailnet instead of waiting for an interactive login.
  systemd.services.tailscaled-autoconnect.unitConfig.ConditionPathExists = "/var/lib/tailscale-authkey";

  systemd.services.firstboot-files = {
    wantedBy = [ "multi-user.target" ];
    before = [
      "NetworkManager.service"
      "tailscaled-autoconnect.service"
    ];
    unitConfig.RequiresMountsFor = "/boot/firmware";
    serviceConfig.Type = "oneshot";
    path = [ pkgs.networkmanager ];
    script = ''
      umask 077
      fw=/boot/firmware
      if [ -s $fw/tailscale-authkey.txt ]; then
        tr -d '\r\n ' < $fw/tailscale-authkey.txt > /var/lib/tailscale-authkey
        rm $fw/tailscale-authkey.txt
      fi
      if [ -s $fw/wifi.txt ]; then
        { IFS= read -r ssid; IFS= read -r psk; } < <(tr -d '\r' < $fw/wifi.txt)
        mkdir -p /etc/NetworkManager/system-connections
        nmcli --offline connection add type wifi con-name wifi ssid "$ssid" \
          wifi-sec.key-mgmt wpa-psk wifi-sec.psk "$psk" \
          > /etc/NetworkManager/system-connections/wifi.nmconnection
        rm $fw/wifi.txt
      fi
    '';
  };
}
