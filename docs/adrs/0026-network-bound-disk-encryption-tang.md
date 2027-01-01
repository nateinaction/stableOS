# Opt-in Network-Bound Disk Encryption (Clevis and Tang)

- Status: accepted
- Date: 2027-01-01
- Deciders: nateinaction
- Guiding principles: [Immutability and Reliability](../ARCHITECTURE.md#1-immutability-and-reliability), [Portability and Reproducibility](../ARCHITECTURE.md#2-portability-and-reproducibility), [Continuous, Automated Updates](../ARCHITECTURE.md#6-continuous-automated-updates)

## Context and Problem Statement

`stableOS` defaults to LUKS2 full-disk encryption via `disko` ([ADR 0020](0020-build-on-nixos-with-impermanence.md)).
On interactive laptops and desktops, typing a LUKS passphrase at the console on
boot is normal. On headless servers running scheduled kernel updates and
unattended reboots (such as homelab runners and service hosts), requiring a
manual console passphrase either blocks unattended reboots or forces leaving
disks unencrypted even when they hold sensitive service credentials.

How should `stableOS` support unattended LUKS unlock on headless LAN servers
without weakening the default interactive passphrase flow or requiring each
downstream flake to duplicate fragile initrd networking and retry logic?

## Considered Options

- **Disable LUKS on headless servers (`stableos.disk.enableLuks = false`):**
  keeps unattended reboots self-contained, but leaves host secrets (deploy keys,
  API tokens, signing keys, Tailscale state) unencrypted at rest if the machine
  or drive is stolen or retired.
- **TPM2 auto-unlock (`systemd-cryptenroll --tpm2-device=auto`):** unlocks
  unattended without network dependencies, but anyone who steals the intact
  machine can still boot it and unlock the disk unless paired with a PIN (which
  again blocks unattended reboots), and older hardware may lack TPM2.
- **Opt-in Clevis + LAN Tang unlock (`modules/tang-unlock.nix`):** uses
  NixOS's built-in `boot.initrd.clevis` with a dedicated LAN Tang server for
  Network-Bound Disk Encryption (NBDE), keeping the manual console passphrase
  as a fallback and adding IPv4 wait-online plus a bounded retry loop for
  power-outage recovery.

## Decision Outcome

Chosen: **opt-in Clevis + LAN Tang unlock** in `modules/tang-unlock.nix`,
imported into `modules/profiles/base.nix` with `enable = false` by default and
also exported standalone as `nixosModules.tang-unlock` for external NixOS hosts
that do not use `stableOS`'s full impermanence profile.

- **Opt-in and zero overhead by default:** hosts that do not enable
  `stableos.tangUnlock` receive no Clevis packages, no initrd networking, and no
  behavior change.
- **IPv4 wait-online and bounded retry loop:** configures `systemd-networkd` in
  stage-1 initrd to wait specifically for DHCPv4 (`IPv6AcceptRA = false`,
  `RequiredFamilyForOnline = "ipv4"`, configurable `waitOnlineTimeout`) and
  replaces upstream's single-shot `cryptsetup-clevis-<device>` script with a
  bounded retry loop (`maxAttempts` and `retryDelaySeconds`) so a host waits for
  the LAN router and Tang server to finish booting after a power outage before
  falling back to the console LUKS passphrase prompt.
- **Clean handoff to stage 2:** enables `flushBeforeStage2 = true` by default so
  stage-2 `NetworkManager` or `systemd-networkd` takes over cleanly.
- **Manual fallback preserved:** the existing LUKS passphrase slot remains valid
  so the machine is always recoverable at the console if Tang or the LAN is
  unavailable.

### Consequences

- Good: headless servers keep LUKS2 encryption at rest while supporting
  unattended kernel reboots on the home LAN.
- Good: Tang stores no disk keys and keeps no per-client state; removing the
  machine or drive from the LAN leaves the disk locked without the fallback
  passphrase.
- Good: both `stableOS` hosts and external NixOS hosts share one tested module
  with CI evaluation coverage verifying the upstream `cryptsetup-clevis-*` unit
  ordering.
- Bad (security trade-off): anyone with physical access who can boot the
  encrypted disk while connected to the same LAN (while the Tang server is
  reachable) can unlock the disk without the passphrase. Tang protects against
  off-site theft and drive disposal, not a hostile actor operating on the
  trusted LAN.
- Bad: adds a runtime boot dependency on LAN availability and the Tang server
  for unattended boots (mitigated by the manual console passphrase fallback and
  bounded retries).

### Revisit Triggers

- If upstream NixOS adds built-in retry support to `boot.initrd.clevis`, drop
  the `lib.mkForce` override on `cryptsetup-clevis-<device>.script` and use the
  upstream options directly.
- If a host requires protection against on-LAN physical attackers, pair Tang
  with TPM2 PCR binding (Shamir Secret Sharing via Clevis `sss`) or require
  manual console/SSH unlock instead of Tang-only unlock.
