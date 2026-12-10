# Umbriel — the Noctalia project's Wayland compositor (wlroots + SceneFX;
# scrolling, dwindle, master and stacking layouts).
#
# Stock install only: the nixpkgs module adds the package, its
# wayland-session entry, the systemd user unit and
# xdg-desktop-portal-umbriel. No config is shipped, so Umbriel runs on its
# built-in defaults until ~/.config/umbriel/config.toml exists.
#
# It sits beside niri rather than replacing it. The session shows up in the
# greeter's session list (F3 in tuigreet); nothing here changes the default
# session, which the niri feature pins.
{
  flake.modules.nixos.umbriel = {
    programs.umbriel.enable = true;
  };
}
