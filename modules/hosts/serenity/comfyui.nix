# Host side of the comfyui feature: which interfaces get the ComfyUI vhost port
# (8190) opened. Wired ethernet and Tailscale only; never the internet.
# ComfyUI has no authentication.
{
  flake.modules.nixos.serenity = {
    services.comfyui-strix.expose.interfaces = [ "enp191s0" "tailscale0" ];
  };
}
