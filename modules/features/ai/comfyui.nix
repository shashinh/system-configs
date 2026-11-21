# ComfyUI on ROCm (gfx1151) from github.com/shashinh/nix-comfyui-strix, run as an
# on-demand comfyui.service that llama-swap starts and stops as its reserved
# `comfyui_auto` model (route /comfyui/), so the GPU is arbitrated against the
# LLMs. DEPENDS on the llama-swap feature (it adds to services.llama-swap.settings
# and the module asserts services.llama-swap.enable).
#
# Built from AMD's prebuilt ROCm PyTorch wheels (~1.6 GB of downloads, nothing
# compiled); the input follows our nixpkgs. Option reference: the input's
# README.md / nix/module.nix.
#
# Matrix: `image` lets ComfyUI share the GPU with the always-resident gemma4;
# anything else loaded evicts it (and vice versa).
#
# Exposure: an nginx vhost on 8190 maps every path to llama-swap's /comfyui/
# route only (no LLM endpoint), opened on the interfaces set host-side.
# ComfyUI has NO authentication: trusted networks only.
#
# Models live in /data/models/comfyui (never in the store); `comfyui-models
# check` runs before every start and fails listing anything missing.
{ inputs, ... }:
{
  flake-file.inputs.comfyui-strix = {
    url = "github:shashinh/nix-comfyui-strix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake.modules.nixos.comfyui = {
    imports = [ inputs.comfyui-strix.nixosModules.default ];

    services.comfyui-strix = {
      enable = true;
      user = "shashin";
      llamaSwap.enable = true;
      # `gemma4` is the matrix var of the preloaded gemma4 in llama-swap.nix.
      llamaSwap.sets.image = "gemma4 & comfy";
      expose.enable = true;
      # Port 8190; interfaces are hardware-bound, see hosts/serenity/comfyui.nix.
    };
  };
}
