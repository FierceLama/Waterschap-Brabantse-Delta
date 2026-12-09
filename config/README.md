# DAWO Sextant infrastructure

> The addresses here are placeholders: `203.0.113.x` (RFC 5737) and
> `example.com`. Replace them with your own before deploying.

| Host | What | Deploy |
|---|---|---|
| fonteyn-1 (203.0.113.10) | Sextant console, `sextant.example.com` | `nixos-rebuild switch --flake .#fonteyn-1 --target-host root@203.0.113.10` |
| fonteyn-2 (203.0.113.11) | Kanidm, `id.example.com` | `nixos-rebuild switch --flake .#fonteyn-2 --target-host root@203.0.113.11` |
| station (Pi 5 #2) | PXE imaging station for x86 PCs | `nixos-rebuild switch --flake .#station --target-host root@station --use-substitutes` |

Everything builds on this laptop or on nixbuild.net, never on the servers or the Pi.

## Imaging station

```
 LAN ── USB Ethernet adapter ── [Pi 5 station] end0 ── unmanaged switch ── PCs to image
                                                10.42.0.1, DHCP + PXE
```

The onboard Ethernet port runs DHCP. Plug it **only** into its own switch with
the PCs to image, never into a normal LAN.

### First setup

1. Build and flash (`/dev/sdX` = the whole SD card; check with `lsblk`):
   ```
   nix build --accept-flake-config .#stationImage -o result-station
   zstdcat result-station/sd-image/*.img.zst | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
   ```
2. On the card's FAT partition (`FIRMWARE`), create `tailscale-authkey.txt`
   (and, only without a LAN cable, `wifi.txt`: Wi-Fi name, newline, password; WPA-Personal).
   `firstboot.nix` moves them into place at boot and deletes them from the card.
3. Boot the Pi. It joins the tailnet as `station`, so `ssh root@station` works from the laptop.
4. Console → **Organisation → Imaging stations → Set up a station by hand**:
   tag `station-pi` → **Register station** → **Mint credential**. Then:
   ```
   ssh root@station 'umask 077; cat > /var/lib/sextant-station/credential'   # paste, Enter, Ctrl-D
   ssh root@station systemctl restart sextant-station
   ```
5. Optional, so the station can rebuild itself through nixbuild:
   `ssh root@station 'ssh-keygen -t ed25519 -N "" -C station-nixbuild -f /root/.ssh/nixbuild && cat /root/.ssh/nixbuild.pub'`,
   then add that key on nixbuild.net.

### Imaging a PC

In the PC's firmware, turn on TPM2 and clear it, and put Secure Boot in setup mode.
Then PXE-boot it (UEFI network boot) on the station's switch. It appears under
**Enrollment**; dispatch it there.

Check the station: `ssh root@station journalctl -u sextant-station -u dnsmasq -f`.
