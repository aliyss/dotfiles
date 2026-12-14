{
  stdenv,
  lib,
  dpkg,
  # The vendor .deb, downloaded from the portal (README.md). It is a
  # proprietary blob and stays outside the repo: `.gitignore` drops `*.deb`,
  # and a gitignored file is never part of the flake source, so the old
  # `src = ./.` handed the build an empty folder ("dpkg-deb: error: failed to
  # read archive ... No such file or directory"). programs.nix passes the file
  # in by absolute path instead.
  deb,
  # Must match the file name: barracudavpn_<version>_amd64.deb.
  version,
}:
# Omg thanks to Rik Bastiaens for the original Nix expression
# https://github.com/rawtbastiaens/nix/blob/main/build/barracudavpn/barracuda.nix
# https://www.youtube.com/watch?v=CqFcl4BmbN4
stdenv.mkDerivation {
  pname = "barracudavpn";
  inherit version;

  # Nothing to unpack: the .deb is opened by dpkg-deb below, and it is a single
  # store path, not a source tree.
  dontUnpack = true;

  nativeBuildInputs = [dpkg];

  installPhase = ''
    runHook preInstall
    mkdir -p $out/bin
    dpkg-deb --fsys-tarfile ${deb} | \
      tar -x --no-same-owner
    mv usr/local/bin/barracudavpn $out/bin
    rm -r usr
    runHook postInstall
  '';

  meta = with lib; {
    description = "Barracuda VPN Client ${version} for Linux";
    homepage = "https://dlportal.barracudanetworks.com/";
    license = licenses.unfree;
    maintainers = [];
    platforms = ["x86_64-linux"];
    sourceProvenance = [sourceTypes.binaryNativeCode];
  };
}
