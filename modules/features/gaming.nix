# Gaming stack: Steam and friends, emulators, controller/mouse tooling.
{
  flake.modules.nixos.gaming =
    { lib, pkgs, ... }:
    {
      # lutris's FHS env still lists gtk2, which nixpkgs marks broken ahead of
      # its removal (nixpkgs#410814). Downgrade to a warning; drop this once
      # lutris stops pulling gtk2 in.
      nixpkgs.config.problems.handlers."gtk+".broken = "warn";

      environment.systemPackages = with pkgs; [
        steam
        lutris
        steamtinkerlaunch
        mangohud
        # ffmpeg 9.0 (nixpkgs default) removed AVCodec.pix_fmts/sample_fmts, which
        # rpcs3's recording_settings_dialog.cpp still reads directly, so it stays
        # pinned to ffmpeg_7 until patched upstream.
        # pcsx2 needs no override anymore: nixpkgs pins it to ffmpeg_8 itself
        # (the argument was renamed ffmpeg -> ffmpeg_8), and ffmpeg 8 still has
        # pix_fmts (pcsx2 upstream fix pending: PCSX2/pcsx2#14831).
        pcsx2
        ((pkgs.rpcs3.override { ffmpeg = pkgs.ffmpeg_7; }).overrideAttrs (prev: {
          cmakeFlags = prev.cmakeFlags ++ [ (lib.cmakeBool "BUILD_SHARED_LIBS" false) ];
        }))
        ppsspp
      ];

      #ratbagd -- logitech G series mice config tool service
      services.ratbagd.enable = true;

      # optimized driver for Xbox One controller
      hardware.xpadneo.enable = true;

      # xpadneo presents the pad as 045e:028e (Xbox 360) and remaps its
      # reports, so anything reading the raw hidraw node decodes the wrong
      # format. Upstream ships a rule that hides hidraw to push SDL/Steam onto
      # evdev; the nixpkgs package installs no udev rules, and moonshine's
      # rule grants uaccess on every uhid hidraw node (which is how Bluetooth
      # LE pads arrive), so Steam opened it and got no usable input
      # (2026-11-28). Must sort after 60-moonshine and before 73-seat-late,
      # which applies the uaccess ACL; extraRules (99-local) is too late.
      services.udev.packages = [
        (pkgs.writeTextFile {
          name = "xpadneo-disable-hidraw-rules";
          destination = "/etc/udev/rules.d/70-xpadneo-disable-hidraw.rules";
          text = ''
            ACTION!="remove", DRIVERS=="xpadneo", SUBSYSTEM=="hidraw", MODE:="0000", TAG-="uaccess"
          '';
        })
      ];

      # hidraw access for 8BitDo controllers (vendor 2dc8) so firmware updaters
      # can talk to them without root
      services.udev.extraRules = ''
        SUBSYSTEM=="hidraw", ATTRS{idVendor}=="2dc8", MODE="0666"
      '';
    };
}
