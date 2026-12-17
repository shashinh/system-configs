# Noctalia — Quickshell-based desktop shell (bar, launcher, notifications,
# control center) and the desktop services the niri+Noctalia session needs.
# Required services (NetworkManager, Bluetooth, UPower,
# power-profiles-daemon) are already enabled in the pc baseline, so
# recommendedServices is left off rather than re-asserting them opaquely.
{ inputs, ... }:
{
  flake.modules.nixos.noctalia = {
    # Deliver the home-manager half of this feature (dotfiles.nix, and the
    # sops-rendered plugin settings in wallhaven-secret.nix) to every HM user
    # on the host. This is the single wiring point for the user-side config —
    # keep it here, not in a sibling that a future cleanup might delete.
    #
    # Requires the host to enable home-manager (import `home-shashin`).
    home-manager.sharedModules = [ inputs.self.modules.homeManager.noctalia ];

    programs.noctalia.enable = true;

    # ── Removable media ─────────────────────────────────────────────────────
    # udiskie (desktop-packages.nix) automounts through udisks2. It is already
    # forced on by services.fwupd.enable (pc baseline, needed for disk
    # firmware updates), but it's enabled explicitly here too so the desktop's
    # dependency on it isn't implicit. gvfs (trash, network locations) is
    # declared by the file manager feature that needs it.
    services.udisks2.enable = true;

    # ── Secrets ─────────────────────────────────────────────────────────────
    # Standalone GNOME Keyring (Secret Service D-Bus API), for Chromium/
    # Electron apps' libsecret backend now that KDE's kwalletd6 is gone. Just
    # the daemon + PAM auto-unlock wiring; no GNOME desktop required.
    # Consumer: home-manager's signal-desktop-libsecret wrapper.
    services.gnome.gnome-keyring.enable = true;
  };
}
