{
  # Package set to build with. programs.nix passes the flake's overridden set,
  # so `allowUnfree` (the vendor licence is `unfree`) is already set there.
  pkgs ? import <nixpkgs> {},
  # The vendor .deb (absolute path, outside the repo) and its version; see
  # barracuda.nix. They are forwarded rather than dropped, so a missing archive
  # cannot slip through as an empty source.
  deb,
  version ? "5.3.6",
}:
pkgs.callPackage ./barracuda.nix {inherit deb version;}
