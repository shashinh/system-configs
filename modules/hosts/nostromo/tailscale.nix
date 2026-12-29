# Let the laptop use the tailnet's subnet routes when asked to, so the home
# LAN (and the TrueNAS shares on it, see modules/features/truenas.nix) is
# reachable while away.
#
# Accepting routes is deliberately NOT enabled here. On Linux an accepted
# route outranks the local network, so with it always on the laptop would
# reach home-LAN devices through the subnet router even at home, and lose
# local 192.168.0.x addresses on any other network using that range. Toggle
# it by hand when away and the NAS is needed:
#
#   sudo tailscale set --accept-routes          # on
#   sudo tailscale set --accept-routes=false    # off
#
# The setting persists across reboots until turned off again.
{
  flake.modules.nixos.nostromo = {
    # Loosens reverse-path filtering, which otherwise drops the replies that
    # come back through tailscale0 for a routed subnet. No effect while
    # routes are not accepted.
    services.tailscale.useRoutingFeatures = "client";
  };
}
