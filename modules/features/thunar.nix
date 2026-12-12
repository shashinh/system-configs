# Thunar file manager, with its archive plugin actually functional.
#
# DORMANT: no host imports this feature; Luciole (modules/features/luciole.nix)
# is the file manager. It is kept complete so Thunar can come back by adding
# `thunar` to a host's imports and nothing else. Everything Thunar needs is
# declared in this file.
#
# Running it beside Luciole works, with two things to know:
#   - Luciole stays the default file manager: the inode/directory default
#     here is a mkDefault and yields to the one Luciole sets.
#   - Both packages ship a D-Bus service file for org.freedesktop.FileManager1
#     ("show in folder"), and which one D-Bus activates is not defined.
# For Thunar alone, swap the import. Applications' file pickers then fall
# back to the GTK portal dialog, which is what Thunar always used.
#
# Three separate NixOS gotchas are handled here, plus the desktop services
# Thunar expects a full Xfce or GNOME session to provide.
#
# 1. PLUGIN DISCOVERY. Thunar loads plugins only from its own lib/thunarx-3
#    directory, fixed at build time, and thunarx offers no environment
#    variable to extend that path. A plugin installed as its own package
#    therefore lands in a store path Thunar never reads and silently does
#    nothing. The NixOS module is the only correct route: it rebuilds Thunar
#    with the plugins merged in
#        finalPackage = package.override { thunarPlugins = plugins; }
#    Consequently Thunar must NOT also be in home.packages — that unwrapped
#    copy shadows this one in PATH and has no plugins.
#
# 2. THE ARCHIVE BACKEND. thunar-archive-plugin does not compress anything
#    itself, and does not use zip/unzip. It scans its own
#    libexec/thunar-archive-plugin/*.tap helper scripts and runs the first one
#    whose matching binary is on PATH. Version 0.6.0 ships helpers for exactly
#    three managers — ark, engrampa, file-roller (plus aliases) — and notably
#    NO xarchiver.tap. With only xarchiver installed the menu entries appear
#    but fail with "a suitable application was not found". file-roller is the
#    GTK one, so it matches Thunar; ark would drag in KDE.
#
# 3. "OPEN TERMINAL HERE". The context-menu entry runs
#        exo-open --working-directory %f --launch TerminalEmulator
#    and since Xfce 4.16 exo-open no longer resolves the category itself: it
#    execs xfce4-mime-helper, which ships in xfce4-settings. Outside a full
#    Xfce session that is not installed, and the entry fails with "Could not
#    find fallback TerminalEmulator application". Three pieces are needed:
#      - xfce4-mime-helper on PATH,
#      - a helper definition under XDG_DATA_DIRS in share/xfce4/helpers
#        (share/xfce4 is not in the default environment.pathsToLink),
#      - a helpers.rc selecting that helper; without one xfce4-mime-helper
#        opens a "choose preferred application" dialog instead of launching.
#    The helpers xfce4-settings ships each name one specific terminal, from a
#    fixed list. The single helper defined here runs xdg-terminal-exec
#    instead, so Thunar follows features.terminal.desktopId
#    (modules/pc/terminal.nix) and never names a terminal itself. Only the
#    xfce4-mime-helper binary is taken from xfce4-settings: installing the
#    whole package would add its settings dialogs to the launcher and an
#    xfsettingsd autostart entry.
#
# 4. SESSION SERVICES. Outside Xfce nothing provides these, and Thunar
#    degrades silently without them:
#      - gvfs: the trash:// backend. Without it Delete bypasses Trash and is
#        permanent. Also network locations and the drive list (with udisks2).
#      - xfconf: where Thunar persists its preferences and per-folder view
#        settings (list/icon/compact).
#      - tumbler: the thumbnailer daemon Thunar asks for thumbnails over
#        D-Bus. It is D-Bus activated, so enabling the service is enough.
#
# An fstab network mount that can be offline should carry x-gvfs-hide: gvfs
# and Thunar stat every fstab mount point on launch and navigation, which
# fires automounts and blocks on an unreachable server (see
# modules/features/nas.nix).
{
  flake.modules.nixos.thunar =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      terminalHelper = pkgs.writeTextDir "share/xfce4/helpers/xdg-terminal-exec.desktop" ''
        [Desktop Entry]
        Version=1.0
        Type=X-XFCE-Helper
        Name=Default terminal (xdg-terminal-exec)
        Icon=utilities-terminal
        StartupNotify=false
        X-XFCE-Category=TerminalEmulator
        X-XFCE-Binaries=${lib.getExe config.xdg.terminal-exec.package};
        X-XFCE-Commands=%B;
        X-XFCE-CommandsWithParameter=%B %s;
      '';
      mimeHelper = pkgs.runCommand "xfce4-mime-helper" { } ''
        mkdir -p $out/bin
        ln -s ${pkgs.xfce4-settings}/bin/xfce4-mime-helper $out/bin/
      '';
    in
    {
      environment.pathsToLink = [ "/share/xfce4" ];
      environment.etc."xdg/xfce4/helpers.rc".text = ''
        TerminalEmulator=xdg-terminal-exec
      '';

      # See note 4.
      services.gvfs.enable = true;
      services.udisks2.enable = true;
      programs.xfconf.enable = true;
      services.tumbler.enable = true;

      # Default file manager, system-wide (/etc/xdg/mimeapps.list). A user's
      # own mimeapps.list wins per MIME type, so it must not name
      # inode/directory itself.
      xdg.mime.defaultApplications."inode/directory" = lib.mkDefault "thunar.desktop";

      programs.thunar = {
        enable = true;
        plugins = with pkgs; [
          thunar-archive-plugin # "Extract Here" / "Create Archive" entries
        ];
      };

      # The backend the archive plugin actually drives (see note 2 above).
      environment.systemPackages = [
        pkgs.file-roller
        mimeHelper # see note 3 above
        terminalHelper
      ];
    };
}
