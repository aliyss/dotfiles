{
  pkgs,
  lib,
  # The unified font folder (default: this directory). modules/fonts/default.nix
  # passes its `localFonts` (path:) input here: the faces are gitignored, so
  # `./.` - the git-filtered flake source - does not contain them and the build
  # came out empty. Keeping the default lets `nix-build packages/fonts` work by
  # hand. Documented in modules/fonts/README.md.
  src ? ./.,
  ...
}:
let
  # Used only to rewrite the name table of Adobe's real UX faces; see
  # adobe-clean-ux/rename.py and the adobe-clean-ux/ blob folder above.
  pythonWithFonts = pkgs.python3.withPackages (ps: [ps.fonttools]);
in
pkgs.stdenv.mkDerivation {
  pname = "local-fonts";
  version = "1.0.0";
  inherit src;
  dontUnpack = true;
  nativeBuildInputs = [pythonWithFonts];
  # Flat install: only the top level of the folder is scanned, so a subfolder
  # (e.g. unused-autopro/) parks a face without installing it. The one
  # exception is adobe-clean-ux/, handled below on purpose.
  installPhase = ''
    mkdir -p $out/share/fonts/{truetype,opentype}
    find $src -maxdepth 1 -name '*.ttf' -exec cp -t $out/share/fonts/truetype {} \;
    find $src -maxdepth 1 -name '*.otf' -exec cp -t $out/share/fonts/opentype {} \;
    find $src -maxdepth 1 -name '*.woff' -exec cp -t $out/share/fonts/truetype {} \;
    find $src -maxdepth 1 -name '*.woff2' -exec cp -t $out/share/fonts/truetype {} \;

    # Adobe ships the real "Adobe Clean UX" faces in the InDesign tree but
    # names them "Adobe Clean" internally, while InDesign's UI asks for
    # "Adobe Clean UX". The subfolder holds those real OTFs (parked from the
    # flat install above); re-emit them under the family the UI looks for.
    if [ -d "$src/adobe-clean-ux" ]; then
      for f in "$src"/adobe-clean-ux/*.otf; do
        [ -f "$f" ] || continue
        ${pythonWithFonts}/bin/python3 ${../../assets/adobe-clean-ux/rename.py} \
          "$f" "$out/share/fonts/opentype/$(basename "$f")"
      done
    fi
  '';
  meta = with lib; {
    description = "Local fonts: Milky Way, Kenoky, Magilio, Nighty, Artica (Medium/Bold), TheSerif SemiBold, SkySerif Semibold, Glyphter, Catography (Regular), Finnegan LT Pro (8 styles), Myriad Pro (40 styles), Karol (8 styles), Helvetica (6 styles), Segoe UI (real Microsoft TTFs), Adobe Clean UX (10 real Adobe styles)";
    platforms = lib.platforms.all;
  };
}
