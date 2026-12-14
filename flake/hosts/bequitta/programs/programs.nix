{pkgs, lib, ...}: let
  # Vendor Barracuda VPN client: a proprietary .deb from the portal (see
  # packages/barracudavpn/README.md). It cannot live in the repo: `.gitignore`
  # drops `*.deb`, and a gitignored file is not part of the flake source, so the
  # build found no archive. It is read from ~/Downloads/vpn by absolute path,
  # and the newest file wins. No .deb there means the package and the program
  # are skipped, so a clean checkout still builds.
  debDir = /home/aliyss/Downloads/vpn;
  isDeb = name: builtins.match "barracudavpn_.*_amd64\\.deb" name != null;
  debs =
    if builtins.pathExists debDir
    then lib.sort (a: b: lib.versionOlder a b) (builtins.filter isDeb (builtins.attrNames (builtins.readDir debDir)))
    else [];
  debName = if debs == [] then null else lib.last debs;
  debVersion =
    if debName == null
    then null
    else lib.removeSuffix "_amd64.deb" (lib.removePrefix "barracudavpn_" debName);
in {
  nixpkgs.config.packageOverrides = pkg:
    lib.optionalAttrs (debName != null) {
      barracudavpn = pkg.callPackage ../../../packages/barracudavpn/default.nix {
        deb = debDir + "/${debName}";
        version = debVersion;
      };
    };

  environment.systemPackages =
    with pkgs;
      [
        openrgb-with-all-plugins
      ]
      ++ lib.optional (debName != null) barracudavpn;
}
