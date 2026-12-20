# Host side of the moonshine feature: which interfaces get the
# Moonlight/GameStream ports (plus mDNS) opened. Wi-Fi, ethernet, and
# Tailscale on this machine. Never expose these to the internet.
#
# Rate control is VBR because AV1 with moonshine's default CBR hangs this GPU's
# video encoder (Radeon 8060S, VCN 4.0.5): the kernel logs
# "ring vcn_unified_0 timeout", moonshine loses the Vulkan device, and the
# client gets audio over a black screen until it gives up. It reproduces with
# pixelforge 0.15.0 alone, at any resolution, on Mesa 26.3.2 / kernel 7.3.9;
# AV1 with VBR or CQP, and H.264/HEVC with either mode, encode fine
# (2026-12-18). VBR is capped at the stream bitrate, so the per-frame budget
# is the same; frames are just no longer padded with filler. Drop this once
# AV1 CBR stops hanging.
{
  flake.modules.nixos.serenity = {
    services.moonshine.firewallInterfaces = [ "wlp192s0" "enp191s0" "tailscale0" ];
    services.moonshine.settings.stream.video.rate_control = "vbr";
  };
}
