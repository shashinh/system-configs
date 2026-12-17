{
  flake.modules.homeManager.shashin =
    { ... }:

# Ports the mime associations KDE had set up imperatively in
# ~/.config/mimeapps.list into home-manager.
#
# inode/directory is deliberately absent: the file manager feature sets the
# default file manager system-wide (/etc/xdg/mimeapps.list), and an entry
# here would override it.
#
# Video types are absent for the same reason: the video player feature
# (modules/features/mpv.nix) declares them.
#
let
  associations = {
    "application/x-extension-htm" = "firefox.desktop";
    "application/x-extension-html" = "firefox.desktop";
    "application/x-extension-shtml" = "firefox.desktop";
    "application/x-extension-xht" = "firefox.desktop";
    "application/x-extension-xhtml" = "firefox.desktop";
    "application/xhtml+xml" = "firefox.desktop";
    "text/html" = "firefox.desktop";
    "x-scheme-handler/chrome" = "firefox.desktop";
    "x-scheme-handler/http" = "firefox.desktop";
    "x-scheme-handler/https" = "firefox.desktop";

    "image/avif" = "org.gnome.Loupe.desktop";
    "image/bmp" = "org.gnome.Loupe.desktop";
    "image/heif" = "org.gnome.Loupe.desktop";
    "image/jpeg" = "org.gnome.Loupe.desktop";
    "image/png" = "org.gnome.Loupe.desktop";
    "image/webp" = "org.gnome.Loupe.desktop";

    "x-scheme-handler/claude-cli" = "claude-code-url-handler.desktop";
    "x-scheme-handler/geo" = "google-maps-geo-handler.desktop";
    "x-scheme-handler/obsidian" = "obsidian.desktop";
    "x-scheme-handler/slack" = "slack.desktop";
  };
in
{
  xdg.mimeApps = {
    enable = true;
    associations.added = associations;
    defaultApplications = associations // {
      # TODO, here, or in associations?
      "application/pdf" = "org.kde.okular.desktop";
    };
  };
}
;
}
