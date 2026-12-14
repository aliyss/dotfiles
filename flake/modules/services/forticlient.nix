{
  pkgs,
  inputs,
  lib,
  ...
}: let
  # forticlient-nixos still reaches the X11 libraries through the deprecated
  # `xorg` set (xorg.libX11, xorg.libxcb, ...). The old names still resolve,
  # but nixpkgs prints one deprecation warning per library on every
  # evaluation. Point the old names at the renamed top-level packages: same
  # values, no warnings. Drop this once the input uses `libx11` and friends.
  xorgRenames = {
    libX11 = "libx11";
    libxcb = "libxcb";
    libXcomposite = "libxcomposite";
    libXcursor = "libxcursor";
    libXdamage = "libxdamage";
    libXext = "libxext";
    libXfixes = "libxfixes";
    libXi = "libxi";
    libXrandr = "libxrandr";
    libXrender = "libxrender";
    libXScrnSaver = "libxscrnsaver";
    libXtst = "libxtst";
    libxshmfence = "libxshmfence";
  };
in {
  imports = [
    inputs.forticlient-nixos.nixosModules.forticlient
  ];

  nixpkgs.overlays = [
    (final: prev: {
      xorg = prev.xorg // (lib.mapAttrs (_old: new: final.${new}) xorgRenames);
    })
  ];

  systemd.tmpfiles.rules = [
    "L+ /usr/bin/modutil - - - - ${pkgs.nssTools}/bin/modutil"
    # FortiClient GUI's unlock flow hardcodes /usr/bin/pkexec (absent on NixOS).
    "L+ /usr/bin/pkexec - - - - ${pkgs.polkit}/bin/pkexec"
  ];

  # The GUI shows an "Unlock" tab on install (sidebar.js checks
  # `isManaged && !managed_by_ems` — true for any standalone client) and auto-runs
  # `/usr/bin/pkexec /opt/forticlient/unlock-gui.sh`. unlock-gui.sh is a no-op; it
  # only exists for the SUCCESS status callback to flip `locked.isNotElevated`.
  # There's no polkit agent (and no prompt would even show) on Hyprland, so grant
  # exactly this script via a scoped rule instead of prompting.
  security.polkit.extraConfig = ''
    polkit.addRule(function (action, subject) {
      if (
        action.id == "org.freedesktop.policykit.exec" &&
        subject.user == "aliyss" &&
        action.lookup("program") == "/opt/forticlient/unlock-gui.sh"
      ) {
        return polkit.Result.YES;
      }
    });
  '';

  services.forticlient = {
    enable = true;
    extraLibraries = with pkgs; [libgbm gtk2];
    gnomeKeyring.pamServices = ["login" "greetd"];
    package = inputs.forticlient-nixos.packages.x86_64-linux.forticlient.override {
      # VPN-ONLY client (forticlient_vpn_7.4.3.5411). The full "forticlient"
      # build bundles the EMS/endpoint machinery whose license gate kills the
      # tunnel ~10s after connect ("IPsec VPN has been disabled while
      # registered to EMS"). The stripped VPN-only build may not enforce
      # that gate. Same sha256 as the original links.fortinet.com redirect.
      version = "7.4.3.5411";
      url = "https://links.fortinet.com/forticlient/deb/vpnagent";
      sha256 = "d2c0366decbf0b907fbf0d9306b8ac0b705d2d9cb4eb7b946ae06ce5388d4e5a";
    };
  };
}
