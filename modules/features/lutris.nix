# Lutris game launcher on its own, for hosts that don't want the whole
# gaming stack. The gaming feature imports this, so a host takes one or
# the other, not both.
{
  flake.modules.nixos.lutris =
    { pkgs, ... }:
    {
      # lutris's FHS env still lists gtk2, which nixpkgs marks broken ahead of
      # its removal (nixpkgs#410814). Downgrade to a warning; drop this once
      # lutris stops pulling gtk2 in.
      nixpkgs.config.problems.handlers."gtk+".broken = "warn";

      environment.systemPackages = [ pkgs.lutris ];
    };
}
