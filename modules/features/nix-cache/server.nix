# Serve this host's /nix/store as a signed binary cache to the tailnet, so the
# other host downloads what this one already built instead of building it
# again (zotero, lanzaboote, stremio, steam... everything cache.nixos.org
# lacks). Pairs with nix-cache-client. Plan: docs/serenity-binary-cache-plan.md.
#
# harmonia binds [::]:5000, and the firewall opens 5000 on the tailscale
# interface only. Plain HTTP is fine: WireGuard encrypts the link, and every
# narinfo is signed with the key below, which clients verify.
#
# EVERY path in this store is readable by any tailnet device that can reach
# the port. Secrets never enter the store here (sops decrypts to /run), but
# Tailscale ACLs are what limit access to the hosts.
{
  flake.modules.nixos.nix-cache-server =
    { config, ... }:
    {
      sops.secrets."harmonia/signing-key" = {
        sopsFile = ../../../secrets/serenity.yaml;
        # root:root 0400 is fine: harmonia (DynamicUser) receives it through
        # systemd LoadCredential.
      };

      services.harmonia.cache = {
        enable = true;
        signKeyPaths = [ config.sops.secrets."harmonia/signing-key".path ];
        # Default bind [::]:5000 and priority 50: clients try cache.nixos.org
        # (40) first and come here only for its misses.
      };

      networking.firewall.interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts = [ 5000 ];
    };
}
