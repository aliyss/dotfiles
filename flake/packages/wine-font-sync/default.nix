{
  lib,
  python3,
  fontconfig,
  coreutils,
  gnused,
  writeShellScriptBin,
}:

# Registers the Adobe Fonts faces inside a Wine prefix. Deliberately not part of
# packages/adobe-fonts: that derivation is a fixed-output derivation, and a FOD
# cannot reference python3/fontconfig from the store without breaking its hash.
writeShellScriptBin "wine-font-sync" ''
  export PATH=${lib.makeBinPath [
    python3
    fontconfig
    coreutils
    gnused
  ]}:$PATH
  WINE_FONT_SYNC_REGISTRY_PY=${./registry.py}

  ${builtins.readFile ./sync.sh}
''
