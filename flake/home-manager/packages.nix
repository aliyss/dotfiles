{ config, lib, pkgs, prismlauncher, ... }:
with lib;
let
  cfg = config.aliyss.profiles;
  standalone = config.aliyss.standaloneApps;
  # Profile membership comes from ../lib/apps.nix, the same registry the
  # wlr-which-key menu is built from. The install lists below stay explicit
  # because several apps need overrides or local callPackage arguments.
  appRegistry = import ../lib/apps.nix;
  profileOf = name:
    (findFirst (a: a.name == name) {profile = null;} appRegistry).profile;
  app = name: cfg.${profileOf name} || elem name standalone;
  isaac = import ./packages/isaac.nix { inherit pkgs; };
  yara = import ./packages/yara.nix { inherit pkgs; };
  lowe = import ./packages/lowe.nix { inherit pkgs; };
  work = import ./packages/work.nix { inherit pkgs; };
  # FontForge with the pieces the plain nixpkgs build leaves out (mirrors
  # ~/Documents/fonts/shell.nix, where the .sfd sources are edited):
  #  * withGTK: GUI on. nixpkgs defaults to withGTK = false, so plain `fontforge`
  #    is the CLI-only build and the wlr-which-key entry opened no window.
  #  * withSpiro: Spiro spline support, used by those font sources.
  #  * python3: fontforge's Python plugin loader imports pkg_resources, which
  #    setuptools no longer ships; fold pkg-resources-backport into the
  #    interpreter's withPackages so plugins/scripts actually load.
  fontforgeGui = let
    python3 = pkgs.python3.overrideAttrs (old: {
      passthru = (old.passthru or {}) // {
        withPackages = f: pkgs.python3.withPackages (ps: (f ps) ++ [ps.pkg-resources-backport]);
      };
    });
  in
    pkgs.fontforge.override {
      withGTK = true;
      withSpiro = true;
      inherit python3;
    };
  effectcraft = pkgs.callPackage ../packages/effectcraft { };
  anicraft = pkgs.callPackage ../packages/anicraft { };
  designcraft = pkgs.callPackage ../packages/designcraft { };
  other = with pkgs; [
    clipse
    libsixel
    sshpass
    httpie
    tridactyl-native
    chawan
    chromium
    sshfs-fuse
    google-chrome
    btop
    yarn-berry
    qbittorrent
    readest
  ];
  eciIcc = pkgs.callPackage ../packages/eci-icc-profiles { };
in {
  home.packages =
    isaac
    ++ yara
    ++ lowe
    ++ work
    ++ other
    # Creative — ICC profiles + Affinity
    ++ optionals (app "affinity") (with pkgs; [ affinity-v3 ])
    ++ optionals cfg.creative [ eciIcc ]
    ++ optionals (app "blender") (with pkgs; [ blender ])
    # Disabled for now: the 3.8 GB DaVinci download was too slow. Restore
    # this line and the "davinci" entry in lib/apps.nix to bring it back.
    # ++ optionals (app "davinci") (with pkgs; [ davinci-resolve ])
    # Raw photo editors. ART is artraweditor/ART, a RawTherapee fork; all three
    # read the same ECI/Adobe ICC profiles installed above, which is what makes
    # them agree on colour with Affinity.
    ++ optionals (app "darktable") (with pkgs; [ darktable ])
    ++ optionals (app "rawtherapee") (with pkgs; [ rawtherapee ])
    ++ optionals (app "art") (with pkgs; [ art ])
    # Typography — GUI + Spiro + plugin-capable Python (see fontforgeGui above).
    ++ optionals (app "fontforge") [ fontforgeGui ]
    # ArtCraft apps: VFX, 2D animation and page layout (packages/effectcraft,
    # anicraft, designcraft; not in nixpkgs, upstream ships prebuilt Linux
    # tarballs, all built through packages/artcraft.nix).
    ++ optionals (app "effectcraft") [ effectcraft ]
    ++ optionals (app "anicraft") [ anicraft ]
    ++ optionals (app "designcraft") [ designcraft ]
    # Gaming - individual
    ++ optionals (app "heroic") (with pkgs; [
      (heroic.override { extraPkgs = pkgs: [pkgs.gamescope]; })
    ])
    # Gaming - full suite
    ++ optionals (cfg.gaming || elem "gaming" standalone) (import ./packages/gaming.nix {
      inherit pkgs prismlauncher;
    })
    ++ optionals (cfg.gaming || elem "gaming" standalone) (with pkgs; [
      mangohud lutris bottles protonup-qt
      wineWow64Packages.staging winetricks wineWow64Packages.waylandFull
    ])
    # Audio
    ++ optionals cfg.audio (with pkgs; [
      (distrho-ports.override {plugins = ["tal-vocoder-2"];})
      # Carla hosts JACK plugins. `services.pipewire.jack` would put PipeWire's
      # libjack on the global LD_LIBRARY_PATH, which NixOS deprecates, so the
      # wrapper adds it to Carla's binaries only (same as `pw-jack carla`).
      (symlinkJoin {
        name = "carla-pipewire";
        paths = [carla];
        nativeBuildInputs = [makeWrapper];
        postBuild = ''
          for prog in $out/bin/*; do
            wrapProgram "$prog" --prefix LD_LIBRARY_PATH : ${pipewire.jack}/lib
          done
        '';
      })
      vmpk
    ]);
}
