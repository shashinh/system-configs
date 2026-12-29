# SMB shares of the TrueNAS box, mounted on demand under /mnt/truenas.
#
# Lazy by construction: each share is a systemd automount, so nothing is
# contacted at boot or login. The first access to /mnt/truenas/<share> mounts
# it, and it is unmounted again after a minute of inactivity. With the NAS
# unreachable an access fails after x-systemd.mount-timeout instead of
# hanging. Listing /mnt/truenas itself does not trigger a mount.
#
# Hidden from gvfs (x-gvfs-hide): gvfs-based file managers probe every fstab
# mount they list, which would fire all the automounts on launch and block on
# each one while the NAS is away. The paths still mount when navigated to.
#
# The NAS is addressed by its LAN IP. Away from home that address is reached
# through the tailnet's subnet router, which needs `--accept-routes` on the
# client. That is toggled by hand (see modules/hosts/nostromo/tailscale.nix).
#
# The password comes from sops (secrets/common.yaml, key truenas/smb_password)
# and is rendered into a root-only credentials file under /run/secrets, so it
# never enters the store. The secret must exist before the first build: sops-nix
# checks at build time that the key is present in the file.
{
  flake.modules.nixos.truenas =
    { config, lib, ... }:
    let
      address = "192.168.0.247";
      shares = [
        "media"
        "downloads"
        "documents"
        "backups"
        "photos"
        "archive"
      ];
    in
    {
      sops.secrets."truenas/smb_password".sopsFile = ../../secrets/common.yaml;

      # mount.cifs credentials file. Root-only (the default): only the mount
      # helper reads it.
      sops.templates."truenas-smb-credentials".content = ''
        username=shashin
        password=${config.sops.placeholder."truenas/smb_password"}
      '';

      fileSystems = lib.listToAttrs (
        map (
          share:
          lib.nameValuePair "/mnt/truenas/${share}" {
            device = "//${address}/${share}";
            fsType = "cifs";
            options = [
              "credentials=${config.sops.templates."truenas-smb-credentials".path}"
              "uid=shashin"
              "gid=users"
              "noauto"
              "x-systemd.automount"
              "x-systemd.idle-timeout=60"
              "x-systemd.mount-timeout=5s"
              "x-gvfs-hide"
              "nofail"
              "_netdev"
            ];
          }
        ) shares
      );
    };
}
