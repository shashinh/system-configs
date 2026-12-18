# The niri scrolling compositor.
{ inputs, ... }:
{
  flake.modules.nixos.niri =
    { lib, pkgs, ... }:
    {
      programs.niri.enable = true;

      # niri doesn't bundle Xwayland itself; X11-only apps (e.g. Zoom) need
      # this running to get a DISPLAY. Spawned at startup from config.kdl.
      environment.systemPackages = [ pkgs.xwayland-satellite ];

      # File chooser from the GTK portal, not the GNOME one. niri's stock
      # portal config sends FileChooser to xdg-desktop-portal-gnome, which
      # delegates the dialog to Nautilus — and Nautilus segfaults in
      # gxdp_wayland_set_x11_parent when the requesting window is X11
      # (Xwayland-satellite), since niri has no Mutter service channel. Seen
      # as "Open File" doing nothing in VLC 3 (Qt on xcb, dialogs via
      # portal). The GTK backend parents X11 windows fine.
      xdg.portal.config.niri."org.freedesktop.impl.portal.FileChooser" = [ "gtk" ];

      # RemoteDesktop from luminous, not the GNOME portal. The GNOME backend
      # advertises the interface but needs org.gnome.Mutter.RemoteDesktop,
      # which niri does not provide, so every session fails to create (seen
      # as KDE Connect's remote input doing nothing: "RemoteDesktop portal
      # not authenticated"). luminous injects input through the wlr
      # virtual-pointer and virtual-keyboard protocols, which niri exposes.
      # Routing table and troubleshooting: docs/portals.md.
      xdg.portal.extraPortals = [ pkgs.xdg-desktop-portal-luminous ];
      xdg.portal.config.niri."org.freedesktop.impl.portal.RemoteDesktop" = [ "luminous" ];

      # mkForce guards against another module setting its own mkDefault
      # session (desktop-manager modules commonly do). NOTE: with the greetd
      # feature, tuigreet doesn't read this option — it remembers whichever
      # session you last picked (--remember-session). Left set as a harmless
      # default for any other display-manager tooling that does honor it.
      services.displayManager.defaultSession = lib.mkForce "niri";

      # Deliver the home-manager half of this feature (dotfiles.nix) to every
      # HM user on the host. Single wiring point for the user-side config —
      # keep it here, in the feature's primary file.
      #
      # Requires the host to enable home-manager (import `home-shashin`).
      home-manager.sharedModules = [ inputs.self.modules.homeManager.niri ];
    };
}
