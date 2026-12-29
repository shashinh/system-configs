# Temporary fixes for packages broken in the pinned nixpkgs. Each entry names
# the upstream issue; delete it once the fix reaches nixos-unstable.
# home-manager uses the global pkgs, so these cover both package lists.
{
  flake.modules.nixos.pc = {
    nixpkgs.overlays = [
      (final: prev: {
        # The new pythonMetadataCheckHook fails: pname "onedrivegui" does not
        # match the dist name. Not yet fixed upstream as of 2026-12-29;
        # tracking issue: https://github.com/NixOS/nixpkgs/issues/608011
        onedrivegui = prev.onedrivegui.overrideAttrs {
          dontCheckPythonMetadata = true;
        };
      })
    ];
  };
}
