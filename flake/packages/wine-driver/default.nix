{ lib, python3, writeShellApplication }:
# Selects the Wine display driver for a prefix.
#
# Wine's X11 driver is what makes a Wine app look soft on a HiDPI Wayland
# session: XWayland gives it a 1x surface and the compositor doubles that bitmap,
# and Xorg cannot re-rasterise it.  Wine's Wayland driver paints through the
# compositor at the monitor's real resolution instead, so the UI keeps its size
# and stops being upscaled.  The choice is stored in the prefix
# (HKCU\Software\Wine\Drivers\Graphics) rather than in a launcher's environment
# because Wine reads it before any wrapper of ours runs, and affinity-nix
# launches wine itself.
#
# See set-graphics-driver.py for the rationale and the CEF caveat.
writeShellApplication {
  name = "wine-graphics-driver";
  runtimeInputs = [ python3 ];
  text = ''
    exec python3 ${./set-graphics-driver.py} "$@"
  '';

  meta = {
    description = "Set HKCU\\Software\\Wine\\Drivers\\Graphics in Wine prefixes";
    platforms = lib.platforms.linux;
  };
}
