# DORMANT: no host imports this. Add `clock-fonts` to a host's imports to bring
# it back.
#
# Tall, condensed face (Big Shoulders Display) for a stacked clock in a
# vertical Noctalia bar: set [widget.clock] font_family to "Big Shoulders
# Display" in that host's dotfiles/noctalia/hosts/<host>/host.toml.
#
# Until 2026-12-17 it was a serenity host fragment. It was unwired when the
# vertical clock went away, because nixpkgs never caches google-fonts
# (hydraPlatforms = []), so even this one-font override was built locally
# after every nixpkgs update.
{
  flake.modules.nixos.clock-fonts =
    { pkgs, ... }:
    {
      fonts.packages = [
        (pkgs.google-fonts.override { fonts = [ "BigShouldersDisplay" ]; })
      ];
    };
}
