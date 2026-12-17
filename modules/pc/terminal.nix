# The default terminal emulator, named in exactly one place.
#
# features.terminal.desktopId is the single setting. It is published through
# xdg-terminal-exec, the launcher behind the XDG Default Terminal proposal:
# it reads /etc/xdg/xdg-terminals.list (written below) and starts the first
# terminal listed there that is installed.
#
# Everything that needs "a terminal" runs `xdg-terminal-exec [command...]`
# instead of naming one, so switching terminals touches none of it:
#   - GLib/gio tries xdg-terminal-exec first for Terminal=true desktop
#     entries, which covers launchers and GTK applications;
#   - $TERMINAL points at it for tools that follow that convention
#     (xdg-terminal-exec accepts and drops a leading -e);
#   - keybinds and scripts in dotfiles call it directly (niri's Mod+T);
#   - Luciole's "Open Terminal Here" follows $TERMINAL
#     (modules/features/luciole.nix); Thunar's reaches it through an exo
#     helper (modules/features/thunar.nix).
#
# To switch terminals: install and configure the new one in its own module,
# then set desktopId here, or per host in modules/hosts/<host>/. The ID is the
# file name of the terminal's entry under share/applications and is not always
# the program name: foot.desktop, but com.mitchellh.ghostty.desktop and
# org.wezfurlong.wezterm.desktop. If the ID matches nothing installed,
# xdg-terminal-exec falls back to any terminal it can find.
{
  flake.modules.nixos.pc =
    { config, lib, ... }:
    {
      options.features.terminal.desktopId = lib.mkOption {
        type = lib.types.str;
        default = "kitty.desktop";
        example = "foot.desktop";
        description = ''
          Desktop entry ID of the default terminal emulator, i.e. the file
          name of its entry under share/applications.
        '';
      };

      config = {
        xdg.terminal-exec = {
          enable = true;
          settings.default = [ config.features.terminal.desktopId ];
        };

        environment.sessionVariables.TERMINAL = "xdg-terminal-exec";
      };
    };
}
