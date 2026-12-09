# Pi 5 #2: the imaging station. It PXE-boots x86 PCs into Sextant's installer.
#
# There is no managed switch, so no VLAN. The onboard port is the imaging
# network: plug it ONLY into its own unmanaged switch with the PCs to image,
# never into a LAN, because the station runs DHCP there. The uplink is a USB
# Ethernet adapter (any name; NetworkManager does DHCP on it), or Wi-Fi from
# wifi.txt. The PCs reach the console and the binary caches through NAT.
#
# Registered "by hand": Console -> Organisation -> Imaging stations ->
# "Set up a station by hand", tag below, then "Mint credential" and write the
# credential to credentialFile on the station.
{
  lib,
  sextant,
  nixpkgs,
  ...
}:
let
  imaging = "end0";
in
{
  imports = [
    sextant.nixosModules.station
    ./nixbuild.nix
    ./firstboot.nix # Wi-Fi + Tailscale from files on the SD card
  ];

  networking.hostName = "station";
  system.stateVersion = "26.05";
  time.timeZone = "Europe/Amsterdam";
  boot.supportedFilesystems.zfs = lib.mkForce false;
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  networking.networkmanager.enable = true;
  networking.networkmanager.unmanaged = [ imaging ];

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false;
    settings.PermitRootLogin = "prohibit-password";
  };
  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDVgotLIY0boebYCUrt0BbqAcZqkMJSqViVbAeCGJB+K"
  ];

  services.sextant-station = {
    enable = true;
    interface = imaging;
    console = "https://sextant.example.com";
    tag = "station-pi";
    credentialFile = "/var/lib/sextant-station/credential";
    netboot = sextant.lib.mkNetboot { }; # x86_64 installer
  };
  # The module's NAT needs a fixed uplink name; a USB adapter's name isn't
  # known ahead, so masquerade out of whichever interface has the route.
  networking.nat = {
    enable = true;
    internalInterfaces = [ imaging ];
  };
  # The module serves the host's iPXE, which is aarch64 here; the PCs are x86.
  services.dnsmasq.settings.tftp-root = lib.mkForce "${nixpkgs.legacyPackages.x86_64-linux.ipxe}";
}
