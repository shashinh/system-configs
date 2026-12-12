# Luciole — the Noctalia project's native Wayland file manager — as the
# default file manager and the file picker other applications open.
#
# Self-contained: everything Luciole needs is declared here, so importing the
# feature is the whole installation and dropping the import is the whole
# removal. Nothing else in the tree names Luciole except the two places that
# cannot be reached from a Nix module (see "Outside this file" below).
#
# The package comes from nixpkgs. Its wrapper already puts the optional
# helpers on PATH — ffmpeg and ffmpegthumbnailer (video/audio thumbnails),
# poppler-utils (PDF thumbnails), 7zz (encrypted archives), bat (syntax
# highlighted previews) and xdg-terminal-exec — and wires up the GdkPixbuf
# loaders, so thumbnails need no thumbnailer daemon (no tumbler).
#
# What installing the package does NOT do, and this module therefore does:
#
# 1. GVFS. Trash, the trash:// and recent:// locations, network addresses
#    (sftp://, smb://, dav://) and the drive list all go through GIO to the
#    gvfs daemons. Without gvfs, Delete has no Trash to move to and removes
#    files permanently. Luciole talks to GIO directly, so gvfsd-fuse is not
#    involved. udisks2 backs the gvfs volume monitor that lists drives.
#
# 2. DEFAULT FILE MANAGER. Declared system-wide (/etc/xdg/mimeapps.list)
#    rather than in a user's home-manager mimeApps, so the feature does not
#    reach into any user module. A user's own mimeapps.list wins per MIME
#    type, so it must not name inode/directory itself. "Show in folder"
#    requests (org.freedesktop.FileManager1) need no setting: the package's
#    D-Bus service file claims the name, provided no other installed file
#    manager ships one too.
#
# 3. FILE PICKER. Luciole ships an xdg-desktop-portal FileChooser backend
#    (luciole.portal), but a backend is only used when a portals.conf selects
#    it. xdg-desktop-portal reads ONE config file — the first match for the
#    running desktop — and does not merge them, hence two settings:
#      - `common` covers any session without its own file;
#      - `niri` overrides what the niri feature sets (FileChooser=gtk, there
#        to keep the GNOME backend out). The option's values do not merge,
#        hence mkForce; gtk is still the fallback, so that intent holds.
#    gtk stays in the list as the fallback for a session where the Luciole
#    backend is not installed. It does not catch a backend that is installed
#    but fails to start.
#
# The home-manager half owns ~/.config/luciole/config.toml. Luciole never
# writes that file: changes made in its Settings window go to settings.toml
# beside it, which is machine-local and overrides config.toml key by key.
# The file is validated with `luciole config validate` at build time, so a
# mistyped key fails the build instead of being ignored at runtime.
#
# "Open Terminal Here" follows the system terminal without configuration:
# with terminal_command unset Luciole falls back to $TERMINAL, which
# modules/pc/terminal.nix points at xdg-terminal-exec.
#
# Requires home-manager on the host (import `home-shashin`).
#
# Outside this file:
#   - dotfiles/noctalia/.config/noctalia/theme.toml lists "luciole" in
#     theme.templates.builtin_ids. Noctalia then writes the current palette
#     to ~/.config/luciole/colors.toml and Luciole reloads it live. Noctalia
#     replaces that array whole, so it cannot be extended from here.
#   - dotfiles/niri/.config/niri/config.kdl binds Mod+Shift+E to `luciole`.
{ inputs, ... }:
{
  flake.modules.nixos.luciole =
    { lib, pkgs, ... }:
    {
      home-manager.sharedModules = [ inputs.self.modules.homeManager.luciole ];

      environment.systemPackages = [ pkgs.luciole ];

      # See note 1.
      services.gvfs.enable = true;
      services.udisks2.enable = true;

      # See note 2.
      xdg.mime.defaultApplications."inode/directory" = "dev.noctalia.luciole.desktop";

      # See note 3.
      xdg.portal = {
        extraPortals = [
          pkgs.luciole
          pkgs.xdg-desktop-portal-gtk
        ];
        config.common."org.freedesktop.impl.portal.FileChooser" = [
          "luciole"
          "gtk"
        ];
        config.niri."org.freedesktop.impl.portal.FileChooser" = lib.mkForce [
          "luciole"
          "gtk"
        ];
      };
    };

  flake.modules.homeManager.luciole =
    { lib, pkgs, ... }:
    let
      settings = {
        schema_version = 1;
        browser = {
          # Each folder keeps the view mode and sort order it was last given.
          remember_folder_views = true;
        };
      };
      unchecked = (pkgs.formats.toml { }).generate "luciole-config.toml" settings;
      configFile = pkgs.runCommand "luciole-config.toml" { } ''
        ${lib.getExe pkgs.luciole} config validate ${unchecked}
        cp ${unchecked} $out
      '';
    in
    {
      xdg.configFile."luciole/config.toml".source = configFile;
    };
}
