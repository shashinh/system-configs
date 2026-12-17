# Plan: serenity as a binary cache for nostromo

Status: **implemented and built, not yet deployed or committed** (2026-12-17).
Both hosts import their feature; steps 1–3 are done, and steps 4–5 (switch and
confirm) are the owner's.

## Why

cache.nixos.org never holds unfree packages, insecure ones, or anything built
from our own flake inputs. Each host therefore builds them itself after every
nixpkgs update. Measured on 2026-12-17 (dry-run against an empty store, after
commit `abeca02` removed the avoidable overlays):

| | real local builds |
|---|---|
| serenity | 196 |
| nostromo | 129 |
| **identical derivations on both** | **120** |

So 120 of nostromo's 129 builds are byte-for-byte the same derivation serenity
has already built. They include zotero and its six npm builds, lanzaboote,
sops-install-secrets, stremio-linux-shell, steam, lutris, vscode, obsidian,
slack, spotify, zoom, claude-code, nixos-status, nixup and the vim plugins.
The rest (texlive-combined, the backup scripts, kernel modules-shrunk and
initrd) are specific to nostromo and stay local.

If serenity serves its store, nostromo downloads those 120 over the tailnet
instead of building them.

## Design

- **Server: harmonia on serenity** (`services.harmonia.cache`, nixpkgs
  harmonia 3.3.0). It serves `/nix/store` directly with no separate cache to
  fill. It signs each narinfo on the fly with a key from sops, which systemd
  passes in through `LoadCredential`, so the secret can stay root-only 0400.
- **Transport: plain HTTP on port 5000, tailnet only.** The firewall opens 5000
  on `tailscale0` only. WireGuard encrypts the link and the signatures
  authenticate the content.
  - Not `tailscale serve`: its HTTPS ports are 443, 8443 and 10000, and the
    first two are taken (open-webui and llama-swap). It also needs the full
    `*.ts.net` name, which would put the tailnet domain in this public repo.
- **Client: nostromo** adds `http://serenity:5000` (the MagicDNS short name)
  as an extra substituter and trusts the public key.
  - harmonia advertises priority 50, after cache.nixos.org at 40. Nix
    therefore fetches from upstream when it can and asks serenity only for
    upstream's misses.
  - `connect-timeout = 5` keeps rebuilds on the road quick: when serenity is
    unreachable, the first failed lookup makes nix skip that cache for a while.
  - `fallback = true` builds locally if a fetch fails partway.
- **Two features** in `modules/features/nix-cache/`, so the roles can be
  swapped or moved between hosts by editing import lists:
  - `nix-cache-server` (`server.nix`): imported by serenity.
  - `nix-cache-client` (`client.nix`): imported by nostromo.

## Steps

### 1. Signing key

> Done 2026-12-17: generated and piped straight into `sops --encrypt` from
> a 0600 file in /dev/shm (shredded afterwards), so the secret never appeared in
> any output. `secrets/serenity.yaml` is encrypted for `user_shashin` and
> `host_serenity`. Public key: `serenity-cache-1:V5eqiaIhf0Oqf2m5ys3GrDFVe+Ev4szOkuZGWLZRS14=`.
> Deviation: the plan had the owner run this; Claude ran it without seeing
> the secret. The commands below remain the procedure for rotation.

```bash
cd ~/system-configs
umask 077
k=$(nix key generate-secret --key-name serenity-cache-1)
echo "$k" | nix key convert-secret-to-public   # → public key, for step 2
sops secrets/serenity.yaml                     # new file; .sops.yaml already has its rule
#   harmonia:
#     signing-key: <paste $k>
unset k
git add secrets/serenity.yaml
```

The key name (`serenity-cache-1`) is part of the public key. Bump the suffix
when rotating.

### 2. Fill in the public key

> Done 2026-12-17: `modules/features/nix-cache/client.nix`.

In `modules/features/nix-cache/client.nix`, replace
`serenity-cache-1:REPLACE_WITH_PUBLIC_KEY` with the output of step 1. The public
key is not a secret.

### 3. Wire the features

> Done 2026-12-17: `nix-cache-server` added to
> `modules/hosts/serenity/host.nix`, `nix-cache-client` to
> `modules/hosts/nostromo/host.nix`; all new files staged.

- `modules/hosts/serenity/host.nix`: add `nix-cache-server` to `imports`.
- `modules/hosts/nostromo/host.nix`: add `nix-cache-client` to `imports`.
- `git add modules/features/nix-cache` (a flake only sees tracked files).

### 4. Verify, then deploy

> Verified 2026-12-17: `nix flake check --no-build` passed. nix-diff
> against HEAD: serenity gains only `unit-harmonia.{service,socket}`, the
> firewall rule and `serenity.yaml` in the sops manifest; nostromo changes only
> `nix.conf` (plus the nix-daemon restart trigger). The serenity toplevel and
> nostromo's `nix.conf` were built (no root needed). Deployment is pending.

```bash
nix flake check --no-build
nix eval --raw .#nixosConfigurations.serenity.config.system.build.toplevel.drvPath
nix eval --raw .#nixosConfigurations.nostromo.config.system.build.toplevel.drvPath
```

Both drvPaths should change: serenity gains harmonia, a sops secret and a
firewall rule; nostromo's `nix.conf` changes.

Deploy serenity first:

```bash
sudo nixos-rebuild switch --flake ~/system-configs#serenity
curl -s http://localhost:5000/nix-cache-info     # expect StoreDir and Priority: 50
```

nostromo's first switch is built before the client config is active. Pass the
cache on the command line for that one run (shashin is a trusted user):

```bash
# on nostromo, after pulling the commit
curl -s http://serenity:5000/nix-cache-info      # tailnet + MagicDNS + firewall check
sudo nixos-rebuild switch --flake ~/system-configs#nostromo \
  --option extra-substituters http://serenity:5000 \
  --option extra-trusted-public-keys 'serenity-cache-1:<public key>'
```

### 5. Confirm it works

First, on serenity after its switch, confirm the signing key round-trips
(this fails if the decrypted key does not match the public key in client.nix):

```bash
p=$(readlink -f /run/current-system)
nix path-info --store http://localhost:5000 --sigs "$p" | grep -o 'serenity-cache-1:[^ ]*'
nix store verify --store http://localhost:5000 --no-contents \
  --trusted-public-keys 'serenity-cache-1:V5eqiaIhf0Oqf2m5ys3GrDFVe+Ev4szOkuZGWLZRS14=' "$p"
```


On nostromo, in the next rebuild after a nixpkgs update (serenity rebuilt
first):

```bash
nix build --dry-run ~/system-configs#nixosConfigurations.nostromo.config.system.build.toplevel
```

"will be built" should drop to the ~9 derivations specific to nostromo, plus
the usual small config files. zotero, lanzaboote and the others should appear
under "will be fetched" with `copying path ... from 'http://serenity:5000'` in
the real rebuild.

## Workflow change

Sharing works only when both hosts build the **same `flake.lock`**:

1. Update the lock on one host (e.g. `nixup` on serenity), commit and push.
2. Rebuild serenity, which builds whatever cache.nixos.org lacks.
3. On nostromo: `git pull`, then rebuild, which fetches it all.

If nostromo updates its own lock independently, or rebuilds before serenity
has, it falls back to building locally, exactly as today. Nothing breaks, it
is just slower.

## Risks and notes

- **Exposure:** any tailnet device that can reach serenity:5000 can read
  every store path. Repo policy keeps secrets out of the store, but consider a
  Tailscale ACL that limits port 5000 to nostromo.
- **Garbage collection:** serenity's weekly GC (older than 30 days) can only
  remove paths that no live generation uses. Anything nostromo needs from a
  recent update is still referenced by serenity's current system.
- **Mullvad:** both hosts run Mullvad next to Tailscale. Step 4's `curl`
  from nostromo confirms serenity is reachable, and the existing tailnet
  services (open-webui, llama-swap) suggest it is.
- **Rollback:** remove the two imports and rebuild. Nothing else depends on the
  cache.
- **Not covered:** serenity-only builds (rpcs3, the comfyui stack, gufo) have no
  second consumer, so this plan doesn't speed them up.

## Implementation log

- 2026-12-17: drafted `modules/features/nix-cache/server.nix` and
  `client.nix` (not imported, not committed). Eval-tested in a throwaway
  worktree with a placeholder `secrets/serenity.yaml`, both hosts importing the
  features: `nix flake check --no-build` passed and both toplevels evaluated.
  Checked the results: harmonia gets `LoadCredential =
  sign-key-0:/run/secrets/harmonia/signing-key`, `tailscale0` allows TCP 5000,
  and nostromo's `nix.settings` has the extra substituter, the key,
  `connect-timeout = 5` and `fallback = true`.
- 2026-12-17: implemented steps 1–3 (see the notes under each step) and
  verified as in step 4. Finding: on serenity, `sops --decrypt` fails for
  every file (`common.yaml` too). serenity's `~/.ssh/id_ed25519` converts to
  `age16yf46…`, which is not the `user_shashin` recipient (`age156a3…`), so
  secrets can only be edited from the machine holding that key. Hosts are
  unaffected: they decrypt with their host keys. So the round-trip check moves
  to step 5: harmonia's signatures must verify against the public key.
