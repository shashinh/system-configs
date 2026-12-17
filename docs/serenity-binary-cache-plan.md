# Plan: serenity as a binary cache for nostromo

Status: **deployed on both hosts** (2026-12-17, commit `52c22a2`).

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

With serenity serving its store, nostromo downloads those 120 over the tailnet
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

## Procedure

Kept as the reference for rotating the key or adding a client host.

### 1. Signing key

The secret lives in `secrets/serenity.yaml` under `harmonia/signing-key`,
encrypted for `user_shashin` and `host_serenity` (rule in `.sops.yaml`). The
public key is
`serenity-cache-1:V5eqiaIhf0Oqf2m5ys3GrDFVe+Ev4szOkuZGWLZRS14=`.

To generate or rotate, without the secret ever reaching a terminal:

```bash
cd ~/system-configs
umask 077
tmp=$(mktemp -p /dev/shm)
nix key generate-secret --key-name serenity-cache-2 > "$tmp"   # bump the suffix when rotating
nix key convert-secret-to-public < "$tmp"                      # → public key, for step 2
printf 'harmonia:\n    signing-key: %s\n' "$(cat "$tmp")" \
  | sops --encrypt --filename-override secrets/serenity.yaml \
         --input-type yaml --output-type yaml /dev/stdin > secrets/serenity.yaml.new \
  && mv secrets/serenity.yaml.new secrets/serenity.yaml
shred -u "$tmp"
```

The key name is part of the public key, so clients must trust the new one
before the server switches to it.

### 2. Public key on the client

`modules/features/nix-cache/client.nix`, in `extra-trusted-public-keys`. The
public key is not a secret.

### 3. Wiring

- `modules/hosts/serenity/host.nix`: `nix-cache-server` in `imports`.
- `modules/hosts/<client>/host.nix`: `nix-cache-client` in `imports`.

### 4. Verify, then deploy

```bash
nix flake check --no-build
nix eval --raw .#nixosConfigurations.serenity.config.system.build.toplevel.drvPath
nix eval --raw .#nixosConfigurations.nostromo.config.system.build.toplevel.drvPath
```

Deploy the server first:

```bash
sudo nixos-rebuild switch --flake ~/system-configs#serenity
curl -s http://localhost:5000/nix-cache-info     # expect StoreDir and Priority: 50
```

A new client's first switch is built before its client config is active, so
pass the cache on the command line for that one run (shashin is a trusted
user):

```bash
curl -s http://serenity:5000/nix-cache-info      # tailnet + MagicDNS + firewall check
sudo nixos-rebuild switch --flake ~/system-configs#nostromo \
  --option extra-substituters http://serenity:5000 \
  --option extra-trusted-public-keys 'serenity-cache-1:V5eqiaIhf0Oqf2m5ys3GrDFVe+Ev4szOkuZGWLZRS14='
```

### 5. Confirm it works

On serenity, check that the sops-decrypted key matches the public key. The
verify passes silently, and prints "untrusted" if the keys differ:

```bash
p=$(readlink -f /run/current-system)
nix store verify --store http://localhost:5000 --no-contents \
  --trusted-public-keys 'serenity-cache-1:V5eqiaIhf0Oqf2m5ys3GrDFVe+Ev4szOkuZGWLZRS14=' "$p"
```

On a client, paths fetched from serenity carry its signature:

```bash
nix path-info -r --sigs /run/current-system | grep -c serenity-cache-1
```

## Update routine

Sharing works only when both hosts build the **same `flake.lock`**:

1. On serenity: `nixup`, switch, then commit and push `flake.lock`.
2. On nostromo: `git pull`, then `nixup --no-update`.

Don't run plain `nixup` on nostromo: it would update the lock on its own, and
nothing would match serenity's builds. Before rebuilding, close any terminal
still at a nixup `Proceed?` prompt: aborting that run (`a` or Ctrl-C) writes
back the lock it started from. If nostromo builds a lock serenity hasn't,
it falls back to building locally. Nothing breaks, it is just slower.

## Risks and notes

- **Exposure:** any tailnet device that can reach serenity:5000 can read
  every store path. Repo policy keeps secrets out of the store; a Tailscale
  ACL limiting port 5000 to nostromo would close this.
- **Garbage collection:** serenity's weekly GC (older than 30 days) can only
  remove paths that no live generation uses. Anything nostromo needs from a
  recent update is still referenced by serenity's current system.
- **Rollback:** remove the two imports and rebuild. Nothing else depends on the
  cache.
- **Not covered:** serenity-only builds (rpcs3, the comfyui stack, gufo) have no
  second consumer, so this plan doesn't speed them up.

## Open items

- Restrict port 5000 to nostromo with a Tailscale ACL.
- Editing secrets from serenity needs serenity's personal SSH key added as a
  sops recipient (`.sops.yaml`, then `sops updatekeys secrets/*.yaml` from a
  machine that can already decrypt).

## Implementation log

- 2026-12-17: drafted `modules/features/nix-cache/{server,client}.nix` and
  eval-tested them in a throwaway worktree with a placeholder secret:
  `nix flake check --no-build` passed; harmonia gets `LoadCredential =
  sign-key-0:/run/secrets/harmonia/signing-key`, `tailscale0` allows TCP 5000,
  and the client's `nix.settings` has the substituter, the key,
  `connect-timeout = 5` and `fallback = true`.
- 2026-12-17: generated the signing key straight into sops (procedure step 1;
  the original plan had the owner do it by hand), filled in the public key,
  wired both hosts. nix-diff against the previous commit: serenity gains only
  `unit-harmonia.{service,socket}`, the firewall rule and `serenity.yaml` in
  the sops manifest; nostromo changes only `nix.conf`. Committed as `52c22a2`.
- 2026-12-17: deployed. On serenity, `nix-cache-info` answers with Priority 50,
  and `nix store verify` passes with the public key and reports "untrusted"
  with a random key. On nostromo, the client config is active and every path
  it still needed came from serenity, signed `serenity-cache-1` (claude-code,
  stremio-linux-shell, stremio-server, the lutris rootfs, the neovim wrapper);
  the switch built only small config derivations. The larger shared builds
  (zotero, steam, lanzaboote...) were already on nostromo from a build made
  before the cache existed, so the next nixpkgs update is the first full test.
