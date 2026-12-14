# mpv as the video player, with a graphical interface on top.
#
# Self-contained: the player, its interface scripts, their settings, the key
# bindings and the video MIME defaults are all declared here, so importing the
# feature is the whole installation and dropping the import is the whole
# removal. Nothing is written to ~/.config/mpv by hand.
#
# What is bundled:
#
#   uosc       replaces mpv's built-in on-screen controller with a full UI:
#              a menu (right click), a file browser that starts in the
#              playing file's directory, a playlist panel (jump, reorder,
#              remove), audio/subtitle track and chapter pickers, and
#              buttons for all of it on the control bar.
#   thumbfast  preview thumbnails while hovering the seek bar. uosc finds it
#              on its own; it has no interface of its own.
#   mpris      exposes mpv on the session bus as an MPRIS player, so the
#              media keys (playerctl binds in dotfiles/niri) and the shell's
#              media widget control it like any other player.
#
# uosc draws everything itself, so mpv's own controller and seek bar are
# switched off below; leaving them on stacks two interfaces on each other.
#
# uosc binds no keys or mouse buttons of its own outside its menus. The
# bindings below are the entry points:
#
#   right click, Menu   the uosc menu (everything is reachable from here)
#   Ctrl+O              open a file
#   F8                  playlist (replaces mpv's text-only playlist dump)
#
# All of mpv's stock bindings stay as they are.
#
# DEFAULT VIDEO PLAYER. Set in the user's mimeapps.list for every video type
# mpv's own desktop entry claims. modules/users/shashin/home/default-apps.nix
# deliberately names no video type, so there is nothing to override. With
# this feature absent no default is declared and the desktop falls back to
# whichever installed player advertises the type.
#
# Requires home-manager on the host (import `home-shashin`).
{ inputs, ... }:
{
  flake.modules.nixos.mpv = {
    home-manager.sharedModules = [ inputs.self.modules.homeManager.mpv ];
  };

  flake.modules.homeManager.mpv =
    { lib, pkgs, ... }:
    let
      # The video (and video container/playlist) types from the MimeType=
      # line of mpv.desktop. Audio types are left to the audio player.
      videoTypes = [
        "application/mxf"
        "application/vnd.apple.mpegurl"
        "application/vnd.ms-asf"
        "application/vnd.rn-realmedia"
        "application/vnd.rn-realmedia-vbr"
        "application/x-extension-mp4"
        "application/x-matroska"
        "application/x-mpegurl"
        "application/x-ogm"
        "application/x-ogm-video"
        "video/3gp"
        "video/3gpp"
        "video/3gpp2"
        "video/avi"
        "video/divx"
        "video/dv"
        "video/fli"
        "video/flv"
        "video/mkv"
        "video/mp2t"
        "video/mp4"
        "video/mp4v-es"
        "video/mpeg"
        "video/msvideo"
        "video/ogg"
        "video/quicktime"
        "video/vnd.avi"
        "video/vnd.divx"
        "video/vnd.mpegurl"
        "video/vnd.rn-realvideo"
        "video/webm"
        "video/x-avi"
        "video/x-flc"
        "video/x-flic"
        "video/x-flv"
        "video/x-m4v"
        "video/x-matroska"
        "video/x-mpeg2"
        "video/x-mpeg3"
        "video/x-ms-afs"
        "video/x-ms-asf"
        "video/x-ms-wmv"
        "video/x-ms-wmx"
        "video/x-msvideo"
        "video/x-ogm"
        "video/x-ogm+ogg"
        "video/x-theora"
        "video/x-theora+ogg"
      ];
    in
    {
      programs.mpv = {
        enable = true;

        scripts = with pkgs.mpvScripts; [
          uosc
          thumbfast
          mpris
        ];

        config = {
          # uosc replaces both.
          osc = "no";
          osd-bar = "no";
          # Hardware decoding where the driver is known to be reliable.
          hwdec = "auto-safe";
        };

        bindings = {
          "MBTN_RIGHT" = "script-binding uosc/menu";
          "MENU" = "script-binding uosc/menu";
          "Ctrl+o" = "script-binding uosc/open-file";
          "F8" = "script-binding uosc/playlist";
        };
      };

      xdg.mimeApps.defaultApplications = lib.genAttrs videoTypes (_: "mpv.desktop");
    };
}
