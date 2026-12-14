{ config, lib, pkgs, fontPackages, ... }:
with lib;
let
  cfgSystem = config.aliyss.adobeFonts;
  cfgProfile = config.aliyss.profiles;
  # Use same derivation as system – keep in sync via adobeFonts.enable
  adobeFonts = pkgs.callPackage ../../packages/adobe-fonts { };
  # Shared with linDobeFonts below. One implementation for every prefix: it
  # symlinks the faces into <prefix>/drive_c/windows/Fonts, registers them in
  # the five Fonts keys of system.reg, prunes what it no longer writes and
  # drops Wine's font cache. Writing this twice is how the old Creative Cloud
  # prefix drifted away - 24 Auto Pro keys on stale store paths, no Segoe UI,
  # two of the five Fonts keys. Naming rules and the .reg backslash trap:
  # packages/wine-font-sync/registry.py.
  wineFontSync = pkgs.callPackage ../../packages/wine-font-sync { };
  enabled = cfgSystem.enable && (cfgProfile.creative || true);

  # InDesign's Print dialog never maps under Wine, but its print engine works.
  # This script goes into the Scripts panel and prints the active document to
  # BA14 with the settings the dialog was supposed to provide.
  printBa14 = pkgs.writeTextFile {
    name = "Print BA14.jsx";
    text = builtins.readFile ../../assets/lindobe/print-ba14.jsx;
  };
  linDobePrefix = "$HOME/.var/app/io.github.le_birnes.AdobeWine/data/adobewine/prefix";

  # The unified folder is read by flake.nix and is null on a checkout without
  # the gitignored blobs; then only the Adobe faces go into the prefix.
  localFontArgs =
    optionalString (fontPackages.local != null) ''
        "${fontPackages.local}/share/fonts/truetype" \
        "${fontPackages.local}/share/fonts/opentype"'';
in
mkIf enabled {
  # Single source of truth for Auto Pro = the Nix derivation output
  # (packages/adobe-fonts/retag.py). It already carries the GDI-split naming,
  # fsSelection=REGULAR and fsType=0 (embeddable), so we no longer generate a
  # second copy under ~/.local/share/fonts/adobe. That duplicate had different
  # bytes for the same "Auto Pro" family, which left fontconfig with two
  # conflicting candidates. The system still exposes the same derivation via
  # fonts.packages, so native apps and Wine see identical files.
  #
  # Affinity on Linux (affinity-nix, Wine). Wine's font subsystem looks in
  # drive_c/windows/Fonts and enumerates the Fonts registry keys as well; the
  # registry entries are what make the faces show up, which is why they are
  # written explicitly rather than left to the prefix's creation-time state.
  home.activation.adobeFontsWine = hm.dag.entryAfter ["writeBoundary"] ''
    set -euo pipefail
    ADOBE_SRC="${adobeFonts}/share/fonts/opentype"

    # Drop the legacy generated duplicate (different bytes, same family) so
    # fontconfig sees exactly one "Auto Pro".
    if [ -d "$HOME/.local/share/fonts/adobe" ]; then
      echo "adobe-fonts: removing legacy duplicate $HOME/.local/share/fonts/adobe"
      rm -rf "$HOME/.local/share/fonts/adobe"
    fi

    echo "adobe-fonts: syncing $ADOBE_SRC to Wine prefixes..."

    for prefix in "$HOME/.local/share/affinity" "$HOME/.local/share/affinity-v3" "$HOME/.wine"; do
      [ -d "$prefix" ] || continue
      ${wineFontSync}/bin/wine-font-sync "$prefix" "$ADOBE_SRC"
    done

    # Kill the wineserver so the next launch re-reads system.reg. The script has
    # already dropped .win32-font-cache, but a server that is already up would
    # just re-flush its in-memory view over our edits when it exits.
    for prefix in "$HOME/.local/share/affinity" "$HOME/.local/share/affinity-v3"; do
      if [ -d "$prefix" ]; then
        wineserver -k 2>/dev/null || true
        touch "$prefix/system.reg" 2>/dev/null || true
      fi
    done

    # Refresh fontconfig caches for native and Wine
    mkdir -p "$HOME/.local/share/fonts"
    ${pkgs.fontconfig}/bin/fc-cache -f "$HOME/.local/share/fonts" 2>/dev/null || true

    # Verify at least the Text_idml used fonts are present
    for ps in "AutoPro-Black.otf" "AutoPro-BlackItalic1.otf" "AutoPro-BlackItalic2.otf"; do
      if [ ! -f "$ADOBE_SRC/$ps" ]; then
        echo "warn: $ps missing in $ADOBE_SRC (HM adobeFontsWine)" >&2
      fi
      for prefix in "$HOME/.local/share/affinity-v3" "$HOME/.local/share/affinity"; do
        if [ -d "$prefix" ] && [ ! -e "$prefix/drive_c/windows/Fonts/$ps" ]; then
          echo "warn: $ps missing in $prefix/drive_c/windows/Fonts" >&2
        fi
      done
    done
  '';

  # Adobe's apps now run through the LinDobe Flatpak, whose Wine prefix lives
  # under ~/.var/app instead of the Nix-managed prefixes above, so the Affinity
  # sync never reaches it. Same implementation, same sources: the real Segoe UI
  # TTFs and the Adobe Clean UX face InDesign's UI asks for by family. The app
  # must be restarted afterwards to re-enumerate.
  home.activation.linDobeFonts = hm.dag.entryAfter ["writeBoundary"] ''
    prefix="${linDobePrefix}"
    if [ -f "$prefix/system.reg" ]; then
      ${wineFontSync}/bin/wine-font-sync \
        "$prefix" \
        "${adobeFonts}/share/fonts/opentype"${localFontArgs}

      for d in "$prefix"/drive_c/users/*/AppData/Roaming/Adobe/InDesign/Version\ */en_US; do
        [ -d "$d" ] || continue
        rm -f "$d/FontsTemp.lst" "$d/AdobeFntComposite.lst" \
              "$d/CMapsTemp.lst" "$d/cooltypeTemp.lst"
        ${pkgs.coreutils}/bin/mkdir -p "$d/Scripts/Scripts Panel"
        ${pkgs.coreutils}/bin/install -m 0644 ${printBa14} "$d/Scripts/Scripts Panel/Print BA14.jsx"
      done
    fi
  '';
}
