{
  description = "Aliyss' flake.nix configuration file!";

  nixConfig = {
    extra-substituters = [
      "https://cache.forall.systems"
      "https://hyprland.cachix.org"
    ];
    extra-trusted-public-keys = [
      "cache.forall.systems:5PmD7QO4MSF8YgyRZtkSGXRDo96H3bybIf2SsQh8ScI="
      "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc="
    ];
  };

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # playit-nixos-module.url = "github:pedorich-n/playit-nixos-module";
    prismlauncher.url = "github:Diegiwg/PrismLauncher-Cracked";
    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    tridactyl-native-messenger = {
      url = "github:tridactyl/native_messenger";
      flake = false;
    };
    hyprland = {
      url = "github:hyprwm/Hyprland";
    };
    hyprland-plugins = {
      url = "github:hyprwm/hyprland-plugins";
      inputs.hyprland.follows = "hyprland";
    };
    hyprland-dynamic-cursors = {
      url = "github:VirtCode/hypr-dynamic-cursors";
      inputs.hyprland.follows = "hyprland";
    };
    affinity-nix.url = "github:mrshmllow/affinity-nix";
    tidalcycles-nix = {
      url = "github:DivitMittal/tidalcycles-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    herdr = {
      url = "github:ogulcancelik/herdr";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    forticlient-nixos.url = "github:jplana/forticlient-nixos";
    # Cisco AnyConnect with Azure AD / SAML MFA over NetworkManager+openconnect
    # (vpn-connect / vpn-disconnect); wired up in modules/core/networking.nix.
    # nixpkgs follows so the module evaluates against the host pkgs — it only
    # ships a .nix file and builds nothing from its own input.
    anyconnect-webauth = {
      url = "github:z10n-dev/nixos-anyconnect-webauth";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Android APK packages (used on the Termux phone): thousands of apps pinned
    # by app-id, e.g. `nix build .#com-darkempire78-opencalculator`.
    aliyss-android-pkgs.url = "github:aliyss/aliyss-android-pkgs";
    # Declarative Android settings + hook services engine (used on the
    # Termux phone, same pattern as android-pkgs).
    aliyss-android-settings.url = "github:aliyss/aliyss-android-settings";
  };

  outputs = {
    nixpkgs,
    nur,
    home-manager,
    tidalcycles-nix,
    affinity-nix,
    ...
  } @ inputs: let
    system = "x86_64-linux";
    davinciOverlay = import ./overlays/davinci-resolve.nix;
    pkgs = import nixpkgs {
      localSystem = {inherit system;};
      config.allowUnfree = true;
      config.cudaSupport = false;
      overlays = [
        affinity-nix.overlays.default
        nur.overlays.default
        davinciOverlay
      ];
    };

    # Termux phone (Android, aarch64): Nix runs inside the existing Termux app
    # via chroot. Keep this pkgs minimal — only the phone home-manager config uses it.
    phoneSystem = "aarch64-linux";
    pkgsPhone = import nixpkgs {
      localSystem = {system = phoneSystem;};
      config.allowUnfree = true;
    };

    androidPkgs = inputs.aliyss-android-pkgs;

    lib = nixpkgs.lib;

    # The Cat face is drawn in Birdfont on top of Inter and lives in
    # ~/Documents/fonts, outside the repo. It is read from there and not taken
    # as a `path:` input: an input that points at a missing folder fails the
    # whole flake, and that folder only exists on the machine where the face is
    # drawn. When the face is absent, the package is null and the font modules
    # skip it. Reading an out-of-store path needs `--impure` (update-system
    # passes it): pure evaluation reports every outside path as missing.
    # `packages/cat-font/rename.py` rewrites the name table to
    # Cat-Regular at build time (the source still says Inter).
    catFontDir = /home/aliyss/Documents/fonts;
    catFontSource =
      if builtins.pathExists (catFontDir + "/Inter-Regular.ttf")
      then catFontDir
      else null;

    # The local faces (Catography, Artica, MilkyWalky, Finnegan, Myriad, ...)
    # are proprietary blobs kept out of git by `.gitignore`
    # (/flake/packages/fonts/*). They are read straight from this checkout and
    # are not a `path:` input: an input's narHash goes into flake.lock, and a
    # machine whose folder holds a different set of blobs (they are never
    # committed) then cannot evaluate the flake at all. Reading the folder needs
    # `--impure` (update-system and the update-home alias pass it); a checkout
    # without it gets null and the font modules skip the package.
    localFontsDir = /home/aliyss/.config/flake/packages/fonts;
    localFontsSource =
      if builtins.pathExists localFontsDir
      then localFontsDir
      else null;

    # The face packages installed from the unified font folder. Built here, at
    # the flake root, so the relative `./packages/...` path resolves against the
    # flake source; the NixOS and Home Manager font modules consume the result
    # and only decide where the faces go (modules/fonts/README.md).
    fontPackages = {
      local =
        if localFontsSource == null
        then null
        else pkgs.callPackage ./packages/fonts { src = localFontsSource; };
      cat =
        if catFontSource == null
        then null
        else pkgs.callPackage ./packages/cat-font { src = catFontSource; };
    };

    # LLM (llama-cpp) is unified in modules/profiles/llm.nix — CUDA on bequitta, Vulkan on blisspla
    # Vulkan helper is added conditionally via the profile module; no per-host flakeside export needed.

    sharedConfigurationModules = [
      ./modules/default.nix
      home-manager.nixosModules.home-manager
    ];
  in {
    # Android APK packages from aliyss-android-pkgs, re-exported so they can be
    # built directly from this flake on any supported system (e.g. the phone).
    packages = {
      ${system} = androidPkgs.packages.${system};
      ${phoneSystem} = androidPkgs.packages.${phoneSystem};
    };

    # NixOS configurations
    nixosConfigurations = {
      # Desktop
      aliyss-bequitta = lib.nixosSystem {
        specialArgs = {
          inherit system;
          inherit inputs;
          inherit fontPackages;
        };
        modules =
          [
            ./hosts/bequitta/hardware-configuration.nix
            ./hosts/bequitta/configuration.nix
          ]
          ++ sharedConfigurationModules;
      };
      # Laptop: Not yet merged
      aliyss-blade = lib.nixosSystem {
        specialArgs = {
          inherit system;
          inherit inputs;
          inherit fontPackages;
        };
        modules =
          [
            ./hosts/blade/hardware-configuration.nix
            ./hosts/blade/configuration.nix
          ]
          ++ sharedConfigurationModules;
      };
      # Desktop
      aliyss-blisspla = lib.nixosSystem {
        specialArgs = {
          inherit system;
          inherit inputs;
          inherit fontPackages;
        };
        modules =
          [
            ./hosts/blisspla/hardware-configuration.nix
            ./hosts/blisspla/configuration.nix
          ]
          ++ sharedConfigurationModules;
      };
    };

    # FORMATTER
    formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt;

    # HOME CONFIGURATIONS
    homeConfigurations = {
      # Aliyss' User Profile
      aliyss = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules = [
          ./home-manager/home.nix
        ];
        extraSpecialArgs = inputs // {inherit fontPackages;};
      };
      # Aliyss' phone (Termux on Android, Nix via chroot). Activated on-device by
      # aliyss-phone/update-phone.sh after aliyss-phone/nix-install.sh bootstrapped Nix.
      aliyss-termux = home-manager.lib.homeManagerConfiguration {
        pkgs = pkgsPhone;
        modules = [
          ./hosts/termux/home.nix
          # Declarative Android app installs, shipped by the
          # aliyss-android-pkgs flake (the phone aliyss.androidPkgs option).
          # Added here, not in the host module: an `imports` entry cannot
          # depend on `pkgs`, whose value comes from `config`.
          inputs.aliyss-android-pkgs.homeManagerModules.${phoneSystem}.default
        ];
        extraSpecialArgs = inputs // {inherit fontPackages;};
      };
    };
  };
}
