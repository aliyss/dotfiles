{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  alsa-lib,
  dbus,
  libGL,
  libX11,
  libXcursor,
  libXi,
  libXinerama,
  libXrandr,
  libxkbcommon,
  vulkan-loader,
  wayland,
  zenity,
}:
# Shared builder for the ArtCraft apps (getartcraft.com): EffectCraft and
# AniCraft. None of them are in nixpkgs, and upstream only ships prebuilt Rust
# releases, but every one of them uses the same release layout, so this is the
# common packaging logic:
#
# tarball -> bin/${pname} (+ headless `${pname}-cli`) and share/{applications,
# icons,metainfo,mime,man,bash-completion}, already FHS-shaped, so it is just
# repacked.
#
# The binaries only link against libc/libm/libgcc_s and libasound. Everything
# else the window and GPU stack needs is dlopen'd at runtime (winit loads the
# Wayland or X11 client library, wgpu loads the Vulkan loader), which
# autoPatchelf cannot see, so those libraries are declared as
# runtimeDependencies to land on the RPATH too. Without them the app dies with
# e.g. "The wayland library could not be loaded".
{
  pname,
  version,
  hash,
  description,
}:
stdenv.mkDerivation (finalAttrs: {
  inherit pname version;

  src = fetchurl {
    url = "https://github.com/storytold/${finalAttrs.pname}/releases/download/v${finalAttrs.version}/${finalAttrs.pname}-${finalAttrs.version}-linux-x86_64.tar.gz";
    inherit hash;
  };

  sourceRoot = "${finalAttrs.pname}-${finalAttrs.version}-linux-x86_64";

  nativeBuildInputs = [autoPatchelfHook makeWrapper];

  # libgcc_s (Rust unwinder) is only pulled in through stdenv's gcc, so it has
  # to be named explicitly for autoPatchelf to resolve it.
  buildInputs = [
    alsa-lib
    stdenv.cc.cc.lib
  ];

  runtimeDependencies = [
    # The file chooser goes through rfd, whose xdg-desktop-portal backend
    # dlopens libdbus-1 to reach org.freedesktop.portal.FileChooser. Without it
    # rfd can't connect to the portal and silently falls back to zenity, which
    # these apps don't ship or depend on, so "Import files..." does nothing
    # (the wrapper below adds zenity to PATH for that fallback).
    # Use the lib output: plain `dbus` in nixpkgs has no lib/ at all, and an
    # RPATH entry pointing at a missing directory is silently useless.
    dbus.lib
    libGL
    libX11
    libXcursor
    libXi
    libXinerama
    libXrandr
    libxkbcommon
    vulkan-loader
    wayland
  ];

  installPhase = ''
    runHook preInstall

    # The GUI binary plus the headless/CLI companion the desktop entry does not
    # use; both are named batteries-included tarball members under bin/.
    for f in bin/*; do
      install -Dm755 "$f" "$out/bin/$(basename "$f")"
    done

    cp -r share "$out/share"

    # rfd opens the file chooser through the desktop portal and only falls back
    # to zenity, which these apps do not ship or depend on. When the portal is
    # not reachable (no running xdg-desktop-portal, a session without D-Bus
    # activation) the fallback finds no zenity, and "File > Open" or "Import
    # files..." shows nothing at all. Put zenity on the apps' own PATH so the
    # fallback always works, whatever session starts them.
    for f in "$out"/bin/*; do
      wrapProgram "$f" --suffix PATH : ${lib.makeBinPath [zenity]}
    done

    runHook postInstall
  '';

  meta = {
    inherit description;
    homepage = "https://getartcraft.com/apps/${finalAttrs.pname}";
    license = with lib.licenses; [
      mit
      asl20
    ];
    sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    platforms = ["x86_64-linux"];
    mainProgram = pname;
  };
})
