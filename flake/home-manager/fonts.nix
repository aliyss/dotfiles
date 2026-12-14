# User-side font setup: the live drop folder, the fontdb paths the ArtCraft apps
# read, and the Wine prefixes Affinity/DesignCraft see through.
#
# System-wide fontconfig comes from modules/fonts/default.nix; both use the same
# derivations, so native apps and Wine get identical bytes. Documented in
# modules/fonts/README.md.
{
  config,
  lib,
  pkgs,
  fontPackages,
  ...
}:
let
  cfg = config.aliyss.fonts;

  wineFontSync = pkgs.callPackage ../packages/wine-font-sync { };

  # The sources that are actually there, as quoted shell arguments. Both faces
  # are optional: a checkout without the gitignored blobs, or a machine without
  # ~/Documents/fonts, simply has fewer of them.
  wineSyncSources =
    lib.concatStringsSep " " (
      lib.optional (cfg.localFonts != null) "\"$LOCAL_SRC\""
      ++ lib.optional (cfg.catFont != null) "\"$CAT_SRC\""
    );
  wineSyncEnabled = cfg.wineSync && (cfg.localFonts != null || cfg.catFont != null);
in
{
  options.aliyss.fonts = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Wire the user side of the fonts: live drop folder, fontdb paths, Wine sync.";
    };

    localFonts = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = fontPackages.local;
      defaultText = lib.literalExpression "packages/fonts built from flake/packages/fonts, or null when that folder is absent";
      description = ''
        Faces installed from the unified folder (same derivation as the system
        module). `null` when the folder is absent; the Wine sync then registers
        the Cat face only, or nothing.
      '';
    };

    catFont = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = fontPackages.cat;
      defaultText = lib.literalExpression "packages/cat-font built from ~/Documents/fonts, or null when that folder has no face";
      description = ''
        Cat Regular, from the Birdfont working copy. `null` on a machine without
        ~/Documents/fonts; the Wine sync then registers the unified folder only.
      '';
    };

    linkSystemFonts = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Symlink the system fontconfig directories into ~/.fonts. The ArtCraft
        apps (EffectCraft, AniCraft, DesignCraft) do not use fontconfig: their
        fontdb scan reads only /usr/share/fonts, /usr/local/share/fonts,
        ~/.fonts and ~/.local/share/fonts, none of which carry the Nix store
        fonts on NixOS.
      '';
    };

    wineSync = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Register the local faces in the Affinity/DesignCraft Wine prefixes.
        Affinity only enumerates a face that is a file in
        drive_c/windows/Fonts *and* named in the five Fonts registry keys, so
        fontconfig alone is not enough.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    # The live drop folder: anything in ~/.config/fonts is visible to fontconfig
    # and the ArtCraft apps without a rebuild. The directory itself is linked
    # rather than each file, so files added later (and nested folders) are
    # picked up immediately.
    home.activation.linkLocalFonts = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      mkdir -p "$HOME/.local/share/fonts"
      ln -sfn "$HOME/.config/fonts" "$HOME/.local/share/fonts/config"
      ${pkgs.fontconfig}/bin/fc-cache "$HOME/.local/share/fonts" 2>/dev/null || true
    '';

    home.activation.linkSystemFonts = lib.mkIf cfg.linkSystemFonts (
      lib.hm.dag.entryAfter [ "linkLocalFonts" ] ''
        mkdir -p "$HOME/.fonts"
        # Drop links from previous activations so removed font packages disappear.
        find "$HOME/.fonts" -mindepth 1 -maxdepth 1 -type l -name 'fontconfig-*' -delete
        for dir in $(grep -ho '<dir[^>]*>[^<]*</dir>' /etc/fonts/fonts.conf /etc/fonts/conf.d/*.conf 2>/dev/null | sed -e 's#<dir[^>]*>##' -e 's#</dir>##' | sort -u); do
          # Entries like <dir prefix="xdg">fonts</dir> are relative; skip them.
          case "$dir" in /*) ;; *) continue ;; esac
          [ -d "$dir" ] || continue
          src="$dir"
          [ -d "$dir/share/fonts" ] && src="$dir/share/fonts"
          ln -sfn "$src" "$HOME/.fonts/fontconfig-$(basename "$dir")"
        done
      ''
    );

    # The prune pass is scoped to the source directories passed in, so this never
    # removes the Adobe entries from the same prefix, and adding a face to
    # packages/fonts - or redrawing Cat - changes the store path, which is what
    # re-points the symlink and re-registers the key on the next switch. Both
    # local sources go in one call: pruning is per source directory, so Cat's
    # entries survive the local-fonts pass and the other way round.
    home.activation.localFontsWine = lib.mkIf wineSyncEnabled (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        set -euo pipefail
        ${lib.optionalString (cfg.localFonts != null) ''
          LOCAL_SRC="${cfg.localFonts}/share/fonts/truetype"
        ''}
        ${lib.optionalString (cfg.catFont != null) ''
          CAT_SRC="${cfg.catFont}/share/fonts/truetype"
        ''}

        for prefix in "$HOME/.local/share/affinity" "$HOME/.local/share/affinity-v3" "$HOME/.wine"; do
          [ -d "$prefix" ] || continue
          ${wineFontSync}/bin/wine-font-sync "$prefix" ${wineSyncSources}
        done

        # Wine builds its font list once, next to the prefix, and a server that is
        # already up flushes its in-memory view over our edits when it exits.
        for prefix in "$HOME/.local/share/affinity" "$HOME/.local/share/affinity-v3"; do
          [ -d "$prefix" ] || continue
          wineserver -k 2>/dev/null || true
          touch "$prefix/system.reg" 2>/dev/null || true
        done
      ''
    );
  };
}
