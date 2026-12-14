{ inputs, ... }: {
  nixpkgs.config.allowUnfree = true;
  # cudaSupport is host-specific: bequitta (NVIDIA) enables it, blisspla/blade (Intel) use false for cache hits
  nixpkgs.config.cudaSupport = false;
  nixpkgs.config.permittedInsecurePackages = [
    "qtwebengine-5.15.19"
  ];
  # gtk2 is flagged as a problem ("broken") since NixOS 27.05 because upstream
  # stopped at 2.24.33. The proprietary FortiClient GUI still links against it
  # (modules/services/forticlient.nix), and no gtk3/gtk4 build of it exists, so
  # downgrade the error to a warning until FortiClient drops gtk2.
  nixpkgs.config.problems.handlers = {
    "gtk+".broken = "warn";
  };

  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      extra-substituters = [
        "https://cache.forall.systems"
        "https://hyprland.cachix.org"
      ];
      extra-trusted-public-keys = [
        "cache.forall.systems:5PmD7QO4MSF8YgyRZtkSGXRDo96H3bybIf2SsQh8ScI="
        "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc="
      ];
      # flake.nix's nixConfig adds the same substituter keys, but Nix drops a
      # client-set public key with "not a trusted user", so the user's own
      # builds (home-manager) could not use those caches. Trust the admins.
      trusted-users = [
        "@wheel"
      ];
    };
    registry.nixpkgs.flake = inputs.nixpkgs;
    nixPath = [ "nixpkgs=${inputs.nixpkgs}" ];
  };
}
