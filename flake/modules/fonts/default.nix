# Font setup: one place that turns the unified font folder into fontconfig
# packages, plus the fallback families every app here assumes.
#
# Workflow, folder layout, licensing and troubleshooting: ./README.md
{
  config,
  lib,
  pkgs,
  fontPackages,
  ...
}:
let
  cfg = config.aliyss.fonts;

  # The faces are proprietary blobs, gitignored (/flake/packages/fonts/* in
  # .gitignore). They reach the build through the absolute `localFonts` `path:`
  # input in flake.nix, which is what pins the folder's contents in flake.lock -
  # `update-system` re-locks it after a face is added. flake.nix builds the
  # packages (`fontPackages`) because only the flake root can resolve
  # `./packages/fonts`; see modules/fonts/README.md.

  # Fetched from https://use.typekit.net/<kitId>.css at build; the Adobe EULA
  # forbids vendoring the files.
  adobeFonts = pkgs.callPackage ../../packages/adobe-fonts { };
in
{
  options.aliyss.fonts = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install the font setup (unified folder, Cat, fallback set).";
    };

    localFonts = lib.mkOption {
      type = lib.types.package;
      default = fontPackages.local;
      defaultText = lib.literalExpression "packages/fonts built from inputs.localFonts";
      description = ''
        Package installing every face of the unified font folder
        (`flake/packages/fonts`, the `localFonts` input in {file}`flake.nix`).
        Override to install a different folder.
      '';
    };

    catFont = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = fontPackages.cat;
      defaultText = lib.literalExpression "packages/cat-font built from ~/Documents/fonts, or null when that folder has no face";
      description = ''
        Cat Regular, built from the Birdfont working copy in ~/Documents/fonts.
        `null` on a machine without that folder; the package is then skipped.
      '';
    };

    packages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = with pkgs; [
        inter
        nerd-fonts.jetbrains-mono
        # `noto-fonts` is deliberately absent: 229 files / 229 families of
        # rare-script Noto, which is what made every font menu enormous. CJK and
        # emoji are separate packages below (also supplied by
        # fonts.enableDefaultPackages); DejaVu/FreeFont/unifont cover the rest of
        # the fallback chain.
        noto-fonts-cjk-sans
        noto-fonts-color-emoji
        liberation_ttf
        # Courier New (and Arial/Times/...) for the typography templates'
        # `*_Manuskript` variants, which embed CourierNewPSMT.
        corefonts
        fira-code
        fira-code-symbols
        mplus-outline-fonts.githubRelease
        dina-font
        proggyfonts
      ];
      description = ''
        nixpkgs font packages installed next to the unified folder. The Adobe
        Fonts kit is added automatically while `aliyss.adobeFonts.enable` is on.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    fonts.packages = [
      cfg.localFonts
    ]
    ++ lib.optional (cfg.catFont != null) cfg.catFont
    ++ cfg.packages
    ++ lib.optionals config.aliyss.adobeFonts.enable [ adobeFonts ];

    # Handy when debugging a kit: `echo $ADOBE_FONTS_KIT`.
    environment.sessionVariables = lib.mkIf config.aliyss.adobeFonts.enable {
      ADOBE_FONTS_KIT = config.aliyss.adobeFonts.kitId;
    };
  };
}
