# Fonts

Everything font-related lives in three places:

| Piece | File |
| --- | --- |
| System fontconfig packages (fontconfig, GTK, Wine, native apps) | `modules/fonts/default.nix` |
| User wiring: live drop folder, `~/.fonts` for the ArtCraft apps, Wine prefixes | `home-manager/fonts.nix` |
| Builders for the face sources | `packages/fonts`, `packages/cat-font`, `packages/adobe-fonts` |

The local faces are read from disk by `flake.nix` — `packages/fonts` (the
unified folder) and `~/Documents/fonts` (the Cat working copy) — so no font
folder is pinned in `flake.lock` and no face is ever committed. Reading them
needs `--impure`, which `update-system` and `update-home` pass; a folder that is
not there is skipped. The Adobe kit is fetched at build time and configured
through `aliyss.adobeFonts`.

## The unified folder

```
/home/aliyss/.config/flake/packages/fonts
```

That is the one place local faces are added. `flake.nix` reads it by this
absolute path (`localFontsDir`) — change the path there to move the folder.

It is **flat**: only files at the top level are installed, subfolders are
ignored. Use a subfolder to park a face that is not in use (for example
`unused-autopro/`); nothing in it reaches fontconfig.

Extensions handled: `.ttf`, `.otf` (installed to `share/fonts/opentype`),
`.woff`, `.woff2` (installed to `share/fonts/truetype`).

The blobs are proprietary and gitignored (`/flake/packages/fonts/*` in
`.gitignore`, with `default.nix` exempted), so they never enter git. A fresh
clone brings the machinery, not the faces.

### Adding a face

```bash
cp ~/Downloads/Foo-Regular.otf ~/.config/flake/packages/fonts/
cd ~/.config/flake && ./scripts/update-system -s blisspla      # builds, switches
```

The folder is read from disk at build time, so there is nothing to re-lock: the
new bytes are in the next build. Manual equivalent:

```bash
sudo nixos-rebuild switch --impure --flake ~/.config/flake#aliyss-blisspla
home-manager switch --impure --flake ~/.config/flake#aliyss
```

Verify:

```bash
fc-list | grep -i foo
fc-scan --format '%{family}|%{style[0]}|%{postscriptname}\n' \
  ~/.config/flake/packages/fonts/Foo-Regular.otf
```

then restart the app (DesignCraft: *Reload Fonts*).

### The live drop folder (no rebuild)

`~/.config/fonts` is symlinked to `~/.local/share/fonts/config` by
`aliyss.fonts`'s `linkLocalFonts` activation. Both fontconfig and the
fontdb-based ArtCraft apps scan that path, so a face dropped there is usable
immediately, without a switch. It is not tracked by the flake though — it does
not survive a fresh install. Use it for trying a font; move it into the unified
folder once it should be permanent.

## Where a face ends up

1. **System fontconfig** — `fonts.packages` in `modules/fonts/default.nix`:
   `blisspla.fonts.localFonts` (the unified folder), `catFont`, the Adobe kit
   while `aliyss.adobeFonts.enable`, then `aliyss.fonts.packages` (Inter,
   JetBrains Mono, CJK/emoji, Liberation, `corefonts`, Fira Code, …).
2. **`~/.fonts`** — `linkSystemFonts` links every fontconfig `<dir>` there.
   DesignCraft/EffectCraft/AniCraft do not use fontconfig (their fontdb scan
   reads `/usr/share/fonts`, `/usr/local/share/fonts`, `~/.fonts`,
   `~/.local/share/fonts`), and on NixOS the store fonts are only in the
   fontconfig tree.
3. **Wine prefixes** — `localFontsWine` (`aliyss.fonts.wineSync`) symlinks the
   faces into `drive_c/windows/Fonts` and registers them in the five
   `Fonts` registry keys with `packages/wine-font-sync`. Affinity and
   DesignCraft only list a face that is both a file and a registry entry.
   The Adobe faces do the same through `home-manager/profiles/adobe-fonts.nix`.

## Module options

System (`modules/fonts/default.nix`):

* `aliyss.fonts.enable` — install the font setup.
* `aliyss.fonts.localFonts` — package for the unified folder
  (default: `packages/fonts`, built from `flake/packages/fonts`; `null` when
  that folder is absent, the package is then skipped). Override to install faces
  from somewhere else.
* `aliyss.fonts.catFont` — package for the Cat face, or `null` when
  `~/Documents/fonts` is absent; the package is then skipped.
* `aliyss.fonts.packages` — extra nixpkgs font packages.
* `aliyss.adobeFonts.enable`, `.kitId` — Adobe kit fetched from
  `https://use.typekit.net/<kitId>.css` (default kit `whl2slc`).

Home Manager (`home-manager/fonts.nix`), same `aliyss.fonts` namespace:

* `aliyss.fonts.enable` — enable the activations.
* `aliyss.fonts.localFonts`, `.catFont` — same derivations as the system
  module, so native apps and Wine see identical bytes. Both can be `null`; the
  Wine sync then runs with the sources that exist.
* `aliyss.fonts.linkSystemFonts` (default `true`) — the `~/.fonts` links.
* `aliyss.fonts.wineSync` (default `true`) — the Wine registration pass.

## Other sources

* **Cat Regular** — `~/Documents/fonts` (the Birdfont working copy, outside the
  repo), read by `flake.nix` when `Inter-Regular.ttf` is there and skipped when
  it is not; `packages/cat-font/rename.py` rewrites the name table from `Inter`
  to `Cat` at build time, so editing the drawing and rebuilding is the whole
  loop.
* **Adobe Fonts** — `packages/adobe-fonts` fetches the kit's CSS and OTFs at
  build time (the Adobe EULA allows fetching, not vendoring) and retags them to
  the PostScript names the IDML/InDesign documents ask for. See
  `packages/adobe-fonts/README.md`.

## Matching what the documents ask for

DesignCraft (like InDesign) matches on **family + style** from the file's name
table, and falls back to a substitute when only one of the two is missing.
When a kit's naming does not match the documents:

* Rename the name table instead of editing the documents. `Helvetica-*.otf`
  are the Monotype "Helvetica LT Pro" faces with family `Helvetica` and Adobe
  style names (`Regular`, `Oblique`, `Bold`, `Bold Oblique`, `Light`,
  `Light Oblique`). Only the name table changed — glyphs, kerning and the
  copyright/trademark/licence records are untouched.
* The FontForge recipe (version 20251009): open the face, set
  `familyname`/`fontname`/`fullname`, write name IDs 1, 2, 4, 6 (and 16/17 when
  present), then `generate(path, flags=("opentype",))`. `save()` writes an SFD,
  not an OTF. An empty or non-empty ID 17 (`Preferred Styles`) makes fontconfig
  report a different style than the one you want — drop it.
* `packages/cat-font/rename.py` is the scripted version of the same idea.
* An empty **style** in the document itself (`family "Finnegan LT Pro",
  style ""`) is not a font problem: every installed face is `exact`, the
  document carries a second, style-less font record. `designcraft-cli
  font.replace` maps it to `Regular`.

## Troubleshooting

* **`local-fonts` builds empty** — the source was `./.` instead of the folder's
  absolute path. Paths inside this repo are git-filtered, so the ignored blobs
  are absent; only the absolute path carries them, and reading it needs
  `--impure`.
* **A new face does not appear** — the switch ran without `--impure` (the
  folder is then skipped), or the app cached its list: DesignCraft needs
  *Reload Fonts* or a restart, Wine needs `wineserver -k`.
* **Font menus are enormous** — do not add `noto-fonts`; it is 229 families.
  CJK sans and colour emoji are the intended subset.
* **DesignCraft shows `missing: 1` with `styleMissing`** — read
  `font.list` (`missing`, `styleMissing`, `matchStatus`) to tell a missing face
  from a style substitution before touching the folder.

## Handy commands

```bash
# what is installed from the folder
nix build --no-link --print-out-paths --impure --expr '
  let f = builtins.getFlake "/home/aliyss/.config/flake";
      pkgs = f.inputs.nixpkgs.legacyPackages.x86_64-linux;
  in pkgs.callPackage /home/aliyss/.config/flake/packages/fonts {
       src = /home/aliyss/.config/flake/packages/fonts;
     }'

# what DesignCraft sees for a document
designcraft-cli run --in FILE.designcraft --cmd font.list

# register a document's fonts in its companion "Document Fonts" folder
# (DesignCraft reads that folder before the system fonts)
```
