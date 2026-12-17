# virt-manager — GUI for creating and running KVM/QEMU virtual machines
# through the system libvirt daemon (the VirtualBox-style front end).
#
# VMs, disk images and networks belong to the system instance
# (qemu:///system, images under /var/lib/libvirt/images), so membership of
# the `libvirtd` group is what lets the user manage them without a password
# prompt.
#
# The default NAT network (virbr0) is defined by libvirt but not autostarted;
# once per machine: `virsh -c qemu:///system net-autostart default` and
# `net-start default`.
{ inputs, ... }:
{
  flake.modules.nixos.virt-manager = {
    virtualisation.libvirtd = {
      enable = true;
      # Software TPM, which Windows 11 guests require.
      qemu.swtpm.enable = true;
    };
    programs.virt-manager.enable = true;

    # Pass host USB devices through to a guest from the viewer window.
    virtualisation.spiceUSBRedirection.enable = true;

    users.users.shashin.extraGroups = [ "libvirtd" ];

    # Guests get DHCP and DNS from the dnsmasq libvirt runs on the bridge;
    # the host firewall would otherwise drop those requests.
    networking.firewall.trustedInterfaces = [ "virbr0" ];

    home-manager.sharedModules = [ inputs.self.modules.homeManager.virt-manager ];
  };

  # Connect to the system daemon on first launch instead of showing an
  # empty connection list.
  flake.modules.homeManager.virt-manager = {
    dconf.settings."org/virt-manager/virt-manager/connections" = {
      autoconnect = [ "qemu:///system" ];
      uris = [ "qemu:///system" ];
    };
  };
}
