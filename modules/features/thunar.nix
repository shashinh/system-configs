# Thunar file manager, with its archive plugin actually functional.
#
# Two separate NixOS gotchas are handled here.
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
# Enabling this also turns on programs.xfconf, which Thunar uses to persist
# per-folder view settings.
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
