# DAWO Sextant on Hetzner: admin guide

Two Hetzner Cloud servers run DAWO Sextant. Sextant is a web console that
manages and installs a fleet of NixOS computers.

> **Anonymised example.** The IP addresses (`203.0.113.x`, the RFC 5737
> documentation range) and the domains (`example.com`) are placeholders.
> Replace them with your own before deploying anything from this repository.

| Server | Type, location | IP | Address | Runs | Hetzner backup window |
|---|---|---|---|---|---|
| **Fonteyn-1** | CX23, nbg1 | 203.0.113.10 | https://sextant.example.com | Sextant console, its PostgreSQL database, nginx | 22–02 |
| **Fonteyn-2** | CX23, nbg1 | 203.0.113.11 | https://id.example.com | Kanidm: the accounts you sign in to Sextant with | 02–06 |

**Fonteyn-main** (CX33, fsn1) in the same Hetzner project is something else.
Don't touch it.

The `config/` folder next to this file is the complete configuration of both
servers as of 9 December 2026. It contains no passwords or keys.

## How the pieces connect

```
 browser ──https──▶ sextant.example.com  (Fonteyn-1: nginx ▶ Sextant ▶ PostgreSQL)
    │                       │
    │  "Sign in" sends you  │  checks the sign-in (OIDC, client "sextant")
    ▼  to Kanidm and back   ▼
 id.example.com  (Fonteyn-2: Kanidm)

 Fonteyn-1 ──ssh──▶ nixbuild.net        builds NixOS systems (the server is too small)
 imaging station (Raspberry Pi) ──https──▶ sextant.example.com
```

- Only Kanidm accounts in the group **`sextant-owners`** can sign in to Sextant.
- DNS for both names is at Porkbun and is managed by me. If a server's IP ever
  changes, the DNS record must change too.
- Both certificates come from Let's Encrypt and renew automatically. The
  current ones are valid until 2 March 2027. Port 80 must stay open for
  renewals.
- Firewall: each server's own NixOS firewall, open on ports 22, 80 and 443.
  No Hetzner Cloud firewall is attached to these two.

## 1. Getting in

The servers run **NixOS** and only accept SSH keys. root has no password, so
the Hetzner web console can show the screen but can't log you in.

1. Make a key if you don't have one: `ssh-keygen -t ed25519`.
2. Send me the **public** half (the `.pub` file). I add it to
   `config/hetzner.nix` and deploy.
3. Then: `ssh root@203.0.113.10` (Fonteyn-1) or `ssh root@203.0.113.11` (Fonteyn-2).

> **NixOS is declarative.** Whatever you change by hand on a server (installed
> packages, edited files in `/etc`) is undone by the next deploy. Every change
> goes into `config/` and is then deployed (section 2).

## 2. Changing something

1. Edit the right file in `config/`:

   | File | What's in it |
   |---|---|
   | `hetzner.nix` | shared by both: disk layout, SSH keys, firewall |
   | `fonteyn-1.nix` | Sextant console and nginx |
   | `fonteyn-2.nix` | Kanidm, accounts and groups |
   | `nixbuild.nix` | build offloading to nixbuild.net (Fonteyn-1) |
   | `flake.nix` / `flake.lock` | versions: Sextant is pinned to `v0.95.1`, NixOS 26.11 |
   | `station.nix`, `firstboot.nix` | the Raspberry Pi imaging station, not a Hetzner server |

2. Deploy. The easiest way is **on the server itself**. You only need SSH:
   ```
   scp -r config root@203.0.113.10:/root/dawo-sextant
   ssh root@203.0.113.10
   cd /root/dawo-sextant
   nixos-rebuild build  --flake .#fonteyn-1    # check first: builds, changes nothing
   nixos-rebuild switch --flake .#fonteyn-1    # apply
   ```
   For Fonteyn-2, use `203.0.113.11` and `.#fonteyn-2`.

   From a Linux machine with Nix, this works too:
   `nix run nixpkgs#nixos-rebuild -- switch --flake .#fonteyn-1 --target-host root@203.0.113.10`

3. **Undo:** `nixos-rebuild switch --rollback` on the server. If it no longer
   boots: Hetzner Console → server → **Console**, reboot, and pick the previous
   NixOS entry in the boot menu.

**Keep one copy of `config/`.** If you and I both change our own copies, we
overwrite each other's work. Tell me before you change something, until it's
in a shared git repository.

## 3. Checking health

```
systemctl --failed                                  # should list nothing
systemctl status sextant postgresql nginx           # Fonteyn-1
systemctl status kanidm                             # Fonteyn-2
journalctl -u sextant -f                            # Sextant's log, live
curl -s https://id.example.com/status           # Kanidm answers "true"
```

Certificate problems: `systemctl status acme-sextant.example.com` (Fonteyn-1)
or `acme-id.example.com` (Fonteyn-2).

**Updates:** in `config/`, run `nix flake update`, then deploy both servers
(section 2). For a new Sextant version, change the tag in `flake.nix` and
read its release notes first.

## 4. Accounts: who can sign in

Accounts live in Kanidm on Fonteyn-2 and are defined in `config/fonteyn-2.nix`.

**Adding a person:**
1. In `fonteyn-2.nix`, under `provision`:
   ```nix
   persons.jdoe.displayName = "Jane Doe";
   groups.sextant-owners.members = [ "operator-b" "jdoe" ];
   ```
2. Deploy Fonteyn-2.
3. On Fonteyn-2, make a link where they set their own password. It's valid
   for 24 hours:
   ```
   bin=$(dirname $(readlink -f $(systemctl show -p ExecStart --value kanidm | grep -o "/nix/store/[^ ;]*kanidmd" | head -1)))
   export HOME=$(mktemp -d) KANIDM_URL=https://id.example.com
   KANIDM_PASSWORD=$(cat /var/lib/kanidm-secrets/idm-admin-password) $bin/kanidm login -D idm_admin
   $bin/kanidm person credential create-reset-token jdoe --ttl 86400 -D idm_admin
   ```
   Send them the link it prints.

**Removing a person:** take them out of `fonteyn-2.nix` and deploy. Kanidm
**deletes** accounts that are no longer in the config.

**Rights inside Sextant** are separate. A new account can sign in, but sees
nothing until an owner gives it a role: in the console, **Organisation →
Access control → Grant access**. Type the group **exactly** as it appears under IdP groups on
your own **Profile** page (Kanidm may add a domain, e.g. `…@id.example.com`),
pick role `owner` (or `editor` / `viewer`) and scope Organisation, then click
**Stage binding**. It applies right away, as a commit in the fleet repository.
At setup, owner rights went to my account only.

## 5. What lives only on the servers

The `config/` folder can rebuild the software, but **not this data**:

| Where | What | If lost |
|---|---|---|
| Fonteyn-1 `/var/lib/sextant/sextant-data/` | the console's keys, its settings, and **the fleet repository** (every managed computer's configuration) | devices can't be managed |
| Fonteyn-1 PostgreSQL database `sextant` | check-ins, imaging jobs, devices' disk recovery phrases (sealed) | history and recovery phrases gone |
| Fonteyn-1 `/root/.ssh/nixbuild` | key for nixbuild.net | new key needed on nixbuild.net |
| Fonteyn-2 `/var/lib/kanidm/` | all accounts and passwords | everyone needs new accounts |
| Fonteyn-2 `/var/lib/kanidm-secrets/` | Kanidm admin password, Sextant's sign-in secret | sign-in to Sextant breaks |

The **Sextant recovery key** was downloaded once at setup and is kept by me.
It's needed to read sealed data from a restored database.

**Backups:** Hetzner makes a daily backup of both servers (7 are kept). To
restore: Hetzner Console → server → **Backups** → Restore. This overwrites
that server's disk with the backup.

## 6. When it's really broken

- **Server unreachable:** Hetzner Console → server → **Power** → reset. Watch
  the boot through **Console**.
- **Sextant sign-in fails:** check `https://id.example.com/status` and
  `systemctl status kanidm` on Fonteyn-2.
- **Disk lost or server deleted:** restore a Hetzner backup (section 5). Only
  without a backup, reinstall from `config/`. This erases the disk, and the
  data from section 5 is then lost. From a Linux machine with Nix:
  ```
  hcloud server enable-rescue --type linux64 --ssh-key <your key in the Hetzner project> Fonteyn-1
  hcloud server reboot Fonteyn-1
  nix run github:nix-community/nixos-anywhere -- --flake .#fonteyn-1 root@203.0.113.10
  ```
