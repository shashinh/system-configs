# sops: passphrase the personal keys, then make both of them native recipients

Status: **implemented and deployed 2026-12-17.**
Each step below ends with a "Done" note: what changed, how it was tested and
any deviation.

## Context

`sops` failed for the user on both machines:

1. `.sops.yaml` listed the user recipient in `ssh-to-age` X25519 form
   (`age156a3…`). sops 3.13.3 uses `~/.ssh/id_ed25519` only as a native
   `ssh-ed25519` identity and does not convert it, so it never matched. The
   only way in was
   `SOPS_AGE_KEY=$(ssh-to-age -private-key -i ~/.ssh/id_ed25519) sops …`,
   and only on nostromo.
2. serenity's personal key was not a recipient at all. It could read three of
   the four files as root with the host key, and nothing as the user.

Host decryption at activation was never broken.

Decisions taken:

- **Both personal keys go on all four files**, as native `ssh-ed25519`
  recipients. Host recipients stay `age1…` (sops-nix needs that).
- **Passphrases first.** Both keys were passphrase-less and the ciphertext is
  in a public repo, so each key got a passphrase *before* the re-encrypted
  files existed. This closes `docs/secrets.md` open question 2.
- **Passphrase prompt once per login**: the gcr SSH agent asks on first use
  and holds the key for the session. The "unlock automatically at login" box
  stays unticked, because it would store the passphrase in the login keyring,
  where any process of the user can read it.

What the passphrase buys: a stolen key file (disk, backup, copy) is useless
alone, and a process running as `shashin` (including a coding-agent session)
can't run `sops decrypt` unattended, because sops reads the key file itself
and does not use the SSH agent. What it doesn't buy: protection from malware
that can log keystrokes.

Considered and not chosen: least privilege for serenity's key (everything but
`nostromo.yaml`); keeping X25519 recipients plus `SOPS_AGE_KEY_CMD`; one
dedicated age keypair shared by both machines.

## Step 0: pre-checks (throwaway keys in `/dev/shm`)

1. `.sops.yaml` accepts `ssh-ed25519 …` in `key_groups[].age[]`.
2. sops prompts for a passphrase-protected SSH key.
3. The one-time re-encryption path works with a passphrase
   (`ssh-to-age -private-key -stdinpass`).

**Done.** All three passed with throwaway keys; nothing real was touched.
(1) A rule mixing two `ssh-ed25519` entries and one `age1…` entry encrypted
to all three. (2) Under a pty sops asked `Enter passphrase for
"…/.ssh/id_ed25519":` exactly once and decrypted; it did not ask for the other
user's stanza, and with no terminal it failed. (3) `-stdinpass` works with or
without a trailing newline and fails on a wrong passphrase.

## Step 1: passphrases on both personal keys (owner)

```bash
ssh-keygen -p -a 100 -f ~/.ssh/id_ed25519
ssh-keygen -y -f ~/.ssh/id_ed25519 | cut -d' ' -f1,2 | diff - <(cut -d' ' -f1,2 ~/.ssh/id_ed25519.pub) && echo same-key
```

**Done** on serenity and nostromo. Tested: `ssh-keygen -y -P ''` now fails on
both (key is encrypted) and both public keys are unchanged. The gcr SSH agent
is active on both machines. No repo file changed.
Deviation: the first version of the check lacked the `cut` on the left side;
`ssh-keygen -y` prints the key's comment, so `diff` reported a difference that
was only the comment.

Known caveat, not addressed: after a reboot with no desktop login, a shell
reached over Tailscale SSH may have no unlocked agent, so an unattended
`git push` from it would fail until the key is unlocked once.

## Step 2: `.sops.yaml`

Replace `&user_shashin` (X25519) with `&user_shashin_nostromo` and
`&user_shashin_serenity` (native `ssh-ed25519`), list both in all four
creation rules, and rewrite the header to explain the two recipient forms.

**Done.** Changed `.sops.yaml`. Both public keys were re-read on their own
machines. Tested by steps 3 and 4.

## Step 3: re-encrypt on nostromo

Only nostromo's key could open all four files, and only in the old X25519
form. The new `.sops.yaml` was copied to nostromo's checkout with `scp`
(nothing pushed), and the owner ran there:

```bash
read -rs P && SOPS_AGE_KEY=$(printf %s "$P" | ssh-to-age -private-key -stdinpass -i ~/.ssh/id_ed25519) \
  sops updatekeys -y secrets/*.yaml; unset P
```

**Done.** Changed `secrets/{common,utns,nostromo,serenity}.yaml`, `sops:`
metadata only. Tested:

| file | user nostromo | user serenity | host_nostromo | host_serenity |
|---|---|---|---|---|
| common.yaml | ✓ | ✓ | ✓ | ✓ |
| utns.yaml | ✓ | ✓ | ✓ | ✓ |
| nostromo.yaml | ✓ | ✓ | ✓ | ✗ |
| serenity.yaml | ✓ | ✓ | ✗ | ✓ |

- `grep recipient:` matches the table exactly; `age156a3…` is gone.
- Everything above the `sops:` block is byte-identical to `d653b89` in all
  four files (no secret value changed; the data key was not rotated).
- The files copied back to serenity have the same checksums as on nostromo.

## Step 4: decryption checks (before committing)

**Done.** All output went to `/dev/null`; no value was displayed.

- Personal key, no environment variables, on each machine:
  `sops decrypt` of all four files succeeded after the passphrase prompt
  (owner).
- Host key, on each machine:
  `sudo env SOPS_AGE_KEY="$(sudo ssh-to-age -private-key -i /etc/ssh/ssh_host_ed25519_key)" sops decrypt …`
  succeeded for `common`, `utns` and the host's own file (owner).
- With no terminal, `sops decrypt` is refused for all four files on both
  machines.

## Step 5: repo checks

**Done.** `nix flake check --no-build` passed. Both toplevel `drvPath`s
changed; `nix-diff` against `d653b89` shows only the sops `manifest.json`,
`activate`/`dry-activate`, `nixos-status-manifest.json` and the system
derivation. `nix build --no-link` of both toplevels succeeded (this runs
sops-nix's `validateSopsFiles`).

## Step 6: docs

**Done.**

- `docs/secrets.md`: new "Who can open what" section; open questions 2 and 3
  closed.
- `modules/pc/sops.nix`: header comment (personal key is used natively and
  has a passphrase).
- `docs/serenity-binary-cache-plan.md`: sops open item marked done.
- This file.

## Step 7: owner deploys and confirms

`sudo nixos-rebuild switch --flake ~/system-configs#<host>` on each host, then:

- every declared secret exists under `/run/secrets`;
- serenity: harmonia is active, and
  `nix store verify --store http://localhost:5000 --no-contents
  --trusted-public-keys 'serenity-cache-1:V5eqiaIhf0Oqf2m5ys3GrDFVe+Ev4szOkuZGWLZRS14='
  "$(readlink -f /run/current-system)"` passes silently;
- nostromo: the restic backup unit and the claude-utns wrapper still work;
- `sops secrets/common.yaml` opens in the editor on both machines after one
  passphrase prompt.

**Done.** Both hosts were switched to the system built from `4c2d28b`
(`/run/current-system` matches the build on each), with no failed units. On
serenity harmonia is active and the `nix store verify` check passes, so the
signing key was decrypted from the re-encrypted file. The owner confirmed
decryption works. Not checked separately: a restic backup run and the
claude-utns wrapper on nostromo.

## Rollback

`git checkout d653b89 -- .sops.yaml secrets/` and rebuild; the old files
decrypt with the host keys. The passphrases are independent of the repo
change and can stay.
