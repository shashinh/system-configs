# Use serenity's harmonia (nix-cache-server) as an extra substituter, reached by
# its MagicDNS short name so the tailnet domain stays out of this public repo.
# Plan: docs/serenity-binary-cache-plan.md.
#
# When serenity is off, the first failed lookup makes nix skip the cache for
# a while, and connect-timeout caps that first wait. fallback = true builds
# locally when a fetch fails partway, instead of aborting the rebuild.
#
# Sharing only works when both hosts build the SAME flake.lock: update and
# push from one host, pull on the other, and rebuild serenity first.
{
  flake.modules.nixos.nix-cache-client = {
    nix.settings = {
      extra-substituters = [ "http://serenity:5000" ];
      extra-trusted-public-keys = [
        # nix key convert-secret-to-public on the key in secrets/serenity.yaml
        "serenity-cache-1:V5eqiaIhf0Oqf2m5ys3GrDFVe+Ev4szOkuZGWLZRS14="
      ];
      connect-timeout = 5;
      fallback = true;
    };
  };
}
