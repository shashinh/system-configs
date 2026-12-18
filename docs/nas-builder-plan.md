# Plan: a builder VM on the NAS that updates, builds and caches every host

Status: **proposed, nothing implemented.** Supersedes the serenity-as-cache
arrangement in `docs/serenity-binary-cache-plan.md` once deployed.

## Why

Today serenity is both a desktop and the build machine. After each nixpkgs
update it builds about 196 derivations that cache.nixos.org lacks, and
nostromo downloads the 120 it shares and builds 9 of its own. That works, with
three costs:

- The cache exists only while serenity is on.
- Updates have an order: update and switch on serenity, push the lock, then
  pull on nostromo. A host that updates out of turn builds everything itself.
- A lock update that fails to build is discovered in the middle of a rebuild,
  on a machine someone is using.

A dedicated builder removes all three. One always-on machine updates
`flake.lock`, builds every host's closure, and pushes the lock only if every
build succeeded. A pushed lock therefore always has a warm cache behind it,
and no desktop builds anything.

## Overview

```
                 Sat 12:00                       every 15 min
              ┌──────────────┐                ┌───────────────┐
              │ update job   │                │ build job     │
              │ flake update │                │ branch moved? │
              │ build all    │                │ build all     │
              │ push lock    │                └───────┬───────┘
              └──────┬───────┘                        │
                     │      builder VM (NixOS)        │
                     ▼                                ▼
              GitHub branch                    /nix/store ── harmonia :5000
                     │                                           │ tailnet
                     ▼                                           ▼
        nostromo, serenity: git pull, nixup --no-update ◄── substitutes
```

- **Update job** (weekly): fetch the branch, `nix flake update`, build every
  `nixosConfigurations.*` toplevel, and on full success commit and push
  `flake.lock`.
- **Build job** (polling): when the branch head differs from the last head
  built, build every host at that head. This keeps the cache warm after
  ordinary config commits, which the weekly job alone would miss: a host only
  gets a cache hit for the exact derivation the builder built.
- **Cache**: harmonia serves the builder's store to the tailnet, exactly as
  serenity does now.

## Platform: a NixOS VM on TrueNAS

The NAS runs TrueNAS (Community Edition, 25.10 or later), so the builder is a
guest. The options:

| Option | Verdict |
|---|---|
| **KVM virtual machine running NixOS** | **Chosen.** The builder is an ordinary host in this flake: same modules, sops-nix, harmonia, systemd timers, Tailscale. Full kernel, so the nix build sandbox works unmodified. |
| LXC container | TrueNAS marks containers experimental and warns they may not survive upgrades ([docs](https://www.truenas.com/docs/scale/25.10/gettingstarted/configure/vmandappconfigscale/)). NixOS in LXC also needs nesting for the build sandbox. |
| Docker app with the `nixos/nix` image | Not NixOS: no modules, so harmonia, sops, the timers and Tailscale would each be hand-built containers outside this repo. The sandbox needs a privileged container. |

The VM costs a fixed slice of RAM and a few percent of CPU. In exchange the
whole builder is declared in this repo and can be reinstalled from it.

### VM sizing

The NAS has an i5-13500H (4 P-cores, 8 E-cores, 16 threads) and 32 GB.

| Resource | Value | Reason |
|---|---|---|
| vCPUs | 12 | Leaves 4 threads for TrueNAS, ZFS and file serving during a build. |
| RAM | 16 GB | By default TrueNAS reserves VM memory in full, so this is taken from the ZFS ARC permanently. 16 GB leaves the other half for ZFS. |
| Swap | zram in the guest | Covers the occasional link step that overshoots. |
| nix | `max-jobs = 3`, `cores = 4` | 12 threads total, bounded memory per job. |
| Disk | virtio, UEFI | No Secure Boot or lanzaboote: there is no physical access to defend. |
| NIC | virtio on the LAN bridge | Tailscale runs inside the guest, so clients reach it by MagicDNS short name as they reach serenity today. |

Most of the builds are repackaged unfree binaries and are light. The heavy
from-source ones (the comfyui stack, rpcs3) will be slower than on serenity,
which is acceptable for an unattended job.

## Storage

### Where the store lives

On TrueNAS a VM disk is always a zvol in some pool, so "in the NAS pool" and
"reserved storage for the VM" are the same mechanism. The real choices are
which pool, how large, and whether the zvol takes part in snapshots and
replication.

**The store does not need redundancy.** Every path in it is a pure function of
this repo and its lock. Losing the disk loses nothing that cannot be rebuilt:

| Lost | Recovery |
|---|---|
| Store contents | One run of the build job. Until then clients build locally (`fallback = true`), as they did before any cache existed. |
| Cache signing key, GitHub deploy key | Not lost: both live encrypted in `secrets/` in this repo. |
| VM SSH host key (its sops identity) | Reinstall generates a new one; re-key `secrets/<builder>.yaml` for it. |
| Tailscale node state | Re-authenticate the node. |

So a pool failure costs about an hour of reinstalling and one rebuild. RAID
buys nothing here, and backup of the zvol is actively wasteful (below).

**Recommendation:**

1. **If the NAS has an SSD or NVMe pool** (the usual home for apps and VMs),
   put the zvol there, single-disk or not. Builds are small-file, random I/O;
   on flash they are several times faster than on a spinning RAIDZ, and the
   array stays idle between file-serving use.
2. **Otherwise put it on the HDD pool.** It works, more slowly. The redundancy
   comes along for free but is not the reason to do it. Note that zvols on
   RAIDZ lose space to padding at small block sizes; use a `volblocksize` of
   at least 16K, or 64K on RAIDZ.

Either way:

- **Exclude the zvol from snapshot and replication tasks.** The store churns
  by tens of GB a week; snapshots would pin every deleted path and replicate
  data that has no value off the machine.
- **Sparse (thin) zvol, with discard enabled** on the virtio disk and
  `services.fstrim` in the guest, so space freed by garbage collection returns
  to the pool.
- **lz4 compression** on the zvol (the TrueNAS default). Store paths compress
  well.
- **One disk, ext4**, holding the guest root and `/nix`. No impermanence on
  this host: the VM is already disposable.

Not an option: a dataset shared into the guest (NFS or virtiofs) as
`/nix/store`. The store relies on hard links, an SQLite database with strict
locking, and fast metadata operations, and network or pass-through
filesystems handle those poorly.

### How large

20 GB is too small. Measured on 2026-12-18, nostromo's system closure alone is
**26.9 GiB**. serenity's is not yet measured and is larger (comfyui, rpcs3,
gufo, llama-swap).

| Component | Estimate |
|---|---|
| nostromo closure | 27 GiB (measured) |
| serenity closure, minus what it shares with nostromo | 30–50 GiB |
| builder's own closure | 3 GiB |
| **One generation of all hosts** | **60–80 GiB** |
| Second generation after a nixos-unstable bump (most paths change) | +50–70 GiB |
| Build-time dependencies and temporary build trees | +10–20 GiB |

**Size the zvol at 200 GiB, sparse.** It consumes pool space only as used,
`auto-optimise-store` hard-links identical files across generations, and lz4
reduces the on-pool footprint further. Revisit after the first month with real
numbers.

### Retention

Each successful build registers the host's toplevel as a new generation of a
per-host profile on the builder:

```
/nix/var/nix/profiles/ci/nostromo-<n>-link
/nix/var/nix/profiles/ci/serenity-<n>-link
/nix/var/nix/profiles/ci/<builder>-<n>-link
```

Profiles are GC roots, so retention is ordinary generation pruning followed by
`nix-collect-garbage`:

- **Keep by age, default 14 days**, rather than by count. The build job adds a
  generation for every config commit; a count of "last 3" could expire last
  week's lock after three small commits in one afternoon. Generations between
  lock updates share nearly all their paths, so keeping many of them is cheap.
  The newest generation is always kept regardless of age.
- **`min-free` / `max-free`** in `nix.settings` as a safety net: if the disk
  runs low during a build, nix collects garbage on the spot instead of failing.

Old generations matter only to a host that rebuilds an old commit. Rollback on
a host uses that host's own store and never touches the builder.

## The CI jobs

One feature module, `flake-ci`, with one script and two timers. Both jobs take
the same `flock`, so they never overlap.

Options (names provisional):

| Option | Default | Meaning |
|---|---|---|
| `repo` | `git@github.com:<owner>/system-configs.git` | Repository to track. |
| `branch` | `dendritic` | Branch to build and push to. |
| `updateSchedule` | `Sat 12:00` | `OnCalendar` for the update job. |
| `pollInterval` | `15min` | How often the build job checks the branch. |
| `keepDays` | `14` | Generation retention. |

### Build job (polling)

1. `git fetch`; stop if the branch head equals the last head built.
2. Check out the head in a clean worktree under `/var/lib/flake-ci`.
3. For every name in `nixosConfigurations`, build
   `config.system.build.toplevel` with `--keep-going`.
4. For each success, set the host's CI profile to the result.
5. Record head, per-host result and time in a status file.
6. Prune generations and collect garbage.

### Update job (weekly)

1. Fetch and check out the branch head.
2. `nix flake update`. Stop if the lock did not change.
3. Build every host as above.
4. **Only if every host built:** commit `flake.lock` and push, without force.
   If the push is rejected because the branch moved, discard the commit; the
   next run starts again from the new head.
5. On any failure, push nothing. Whatever did build stays in the store, so a
   retry after the upstream fix is quick.

The bot commits as a distinct author (for example `flake-ci <flake-ci@builder>`)
with a subject such as `flake.lock: weekly update`, so its commits are easy to
tell apart and to filter.

### Failure reporting

"All hosts must build" means one dead download URL for an unfree package
blocks the week's update, so a failure has to be visible. The status file and
the failed systemd unit are the baseline. Surfacing them on the nixos-status
page or through a push notification is an open item.

A manual run after a fix: `ssh <builder> sudo systemctl start flake-ci-update`.

## Hosts as clients

- `nix-cache-client` points at `http://<builder>:5000` with the builder's
  public key. serenity imports it too and drops `nix-cache-server`.
- `nix-cache-server` moves to the builder unchanged apart from the sops file.
  The builder gets a **new signing key**; serenity's is retired.
- Routine on any host, in any order: `git pull`, then `nixup --no-update`.

### Keeping `nix flake update` on the builder

Nothing in a NixOS config can forbid a command, and a hard block would be
wrong anyway: an urgent security bump should not have to wait for Saturday.
The design makes a stray update harmless and the right path the easy one:

- **Harmless:** if a host does push an updated lock, the build job picks it up
  within one poll interval and builds it. The only loss is that the host that
  updated built its own closure locally.
- **Soft guard:** a wrapper around `nixup` (and a shell function around
  `nix flake update`) on every host except the builder prints a warning and
  asks for confirmation when run inside this repo. The intended way to update
  out of schedule is the manual run above.
- **Detection:** the build job logs a warning when `flake.lock` changed in a
  commit not authored by the bot.

A git pre-commit hook is not used: home-manager installs hooks through a
global `core.hooksPath`, which would override the hooks of every other
repository on the machine.

## Security

The builder holds two credentials, each equivalent to root on every host:

- **The cache signing key.** Hosts install anything it signs.
- **A GitHub key that can push to the branch.** Hosts build and activate
  whatever the branch contains.

serenity already holds the first. Controls:

- **Deploy key, not a personal token**: write access to this one repository,
  stored in `secrets/<builder>.yaml`, readable only by the CI service user.
- **Separate machine boundary**: the credentials live in the VM, not on
  TrueNAS. Apps and shares on the NAS cannot read the guest's disk without
  first compromising the TrueNAS host itself.
- **Nothing else runs in the VM.** No shares, no apps, SSH by key on the
  tailnet only, harmonia's port open on `tailscale0` only.
- **Store exposure** is unchanged from today: any tailnet device that can
  reach port 5000 can read every store path. Secrets stay out of the store by
  repo policy; a Tailscale ACL can narrow the port to the client hosts.
- **Builds succeeding is not review.** The lock update is pushed unreviewed. A
  malicious or broken upstream reaches the hosts at their next rebuild, as it
  does today with a manual `nixup`. Generations are the rollback.

## Changes to this repo

- **`modules/hosts/<builder>/`**: `host.nix`, `hardware.nix` (virtio, qemu
  guest profile), `disko.nix` (single ext4 disk).
- **A lean base module.** `pc` bundles desktop concerns (graphics, audio,
  bluetooth, fonts, portals, TPM, impermanence) that a headless VM must not
  import. Extract the server-safe parts (`nix-settings`, `locale`, `sops`,
  Tailscale, SSH) into a `base` module that `pc` imports, and have the builder
  import `base` only. Verify with `tools/drv-equiv.sh` that nostromo and
  serenity evaluate to the same derivations after the split.
- **`modules/features/flake-ci.nix`**: the options, script, timers and service
  user described above.
- **`modules/features/nix-cache/`**: parameterise the server's sops file and
  the client's URL and key instead of hard-coding serenity.
- **`secrets/<builder>.yaml`** and a `.sops.yaml` rule: signing key and deploy
  key, encrypted for both personal keys and the builder's host key.
- **Docs**: mark `serenity-binary-cache-plan.md` superseded; replace the
  update routine in `README.md`; relax the `nixup` warning in
  `skills/nixos-config/SKILL.md` to match.

## Rollout

1. Split `base` out of `pc`; confirm both hosts are derivation-equivalent.
2. Create the zvol and the VM in TrueNAS; install NixOS from this flake
   (`INSTALL.md` procedure, or nixos-anywhere over SSH from the installer ISO).
3. Join the tailnet, add the VM's host key as a sops recipient, generate the
   signing key and the deploy key into `secrets/<builder>.yaml`.
4. Enable `nix-cache-server` on the builder. Check `nix-cache-info` from a
   client.
5. Enable `flake-ci` with the build job only. Let it build the current head
   and compare its toplevel paths with what the hosts are running.
6. Point both hosts at the builder; keep serenity's server running for one
   cycle as a second substituter.
7. Enable the update job. After its first successful push and a rebuild on
   both hosts with no local builds, remove `nix-cache-server` from serenity
   and retire its key.

## Open items

- Host name for the builder.
- Measure serenity's closure and confirm the 200 GiB figure.
- Confirm which pools the NAS will have, and place the zvol accordingly.
- Failure notification channel.
- Whether the builder switches itself to each new generation it builds (a
  `system.autoUpgrade` equivalent that uses the just-built closure), or is
  rebuilt by hand like the other hosts.
- Tailscale ACL restricting port 5000 to the client hosts.
