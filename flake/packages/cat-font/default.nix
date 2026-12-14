{
  lib,
  stdenv,
  python3,
  # Directory holding the working copy (the flake's `catFont` path: input):
  # ~/Documents/fonts, where the face is still being drawn. Passed in rather
  # than vendored so editing there is enough - no copy to keep in sync.
  src,
}:
let
  pythonWithFonts = python3.withPackages (ps: [ps.fonttools]);
in
stdenv.mkDerivation {
  pname = "cat-font";
  version = "1.0.0";

  inherit src;
  dontUnpack = true;
  nativeBuildInputs = [ pythonWithFonts ];

  # The name table still says "Inter" (see rename.py), so the install copies
  # the face out under its new name instead of pointing at the source file.
  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/fonts/truetype
    ${pythonWithFonts}/bin/python3 ${./rename.py} \
      "$src/Inter-Regular.ttf" "$out/share/fonts/truetype/Cat-Regular.ttf"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Cat Regular - the Inter Regular working copy from ~/Documents/fonts, renamed to the Cat family";
    platforms = platforms.all;
  };
}
